--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Uses packet attributes to feed a match->action engine for controlling flow of data
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.seg_bus_package_common.all;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_c_to_w;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_w_to_c;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.slv_array;

entity ingress_port_1_0 is
  generic(
    g_port_id              : natural;
    g_num_egr_ports        : natural;
    g_allow_hairpin        : std_logic;
    g_allow_egr            : std_logic_vector;
    g_num_streams_log      : natural;
    g_max_frame_size_bytes : natural;
    g_min_frame_size_bytes : natural;
    g_stats_bits           : natural;
    g_tod_bits             : natural
  );
  port(
    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_aximm_clk             : in  std_logic;
    i_aximm_reset           : in  std_logic;

    -- AXI IF (AXI clock domain)
    i_aximm_c_to_w          : in  t_axi_mm_lite32_c_to_w;
    o_aximm_w_to_c          : out t_axi_mm_lite32_w_to_c;

    -------------------------
    -- Eth Clock/Reset
    -------------------------
    i_eth_clk               : in  std_logic;
    i_eth_rst               : in  std_logic;

    -- Source
    i_src_seg_bus_if        : in  seg_bus_if_record;
    i_src_pkt_abort         : in  std_logic_vector;
    i_src_pkt_meta_valid    : in  std_logic;
    i_src_pkt_meta_stream_id: in  std_logic_vector(c_pkt_attr_record_null.stream_id'range);
    
    -- Destination
    o_dest_seg_bus_if       : out seg_bus_if_record_array(g_num_egr_ports-1 downto 0);
    o_dest_pkt_abort        : out slv_array(g_num_egr_ports-1 downto 0);
    o_dest_pkt_attr_valid   : out std_logic_vector(g_num_egr_ports-1 downto 0);
    o_dest_pkt_attr         : out pkt_attr_record_array(g_num_egr_ports-1 downto 0)

  );
end entity ingress_port_1_0;

architecture rtl of ingress_port_1_0 is

  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant c_pkt_filt_lat           : natural := 6;
  constant c_seg_bus_width          : natural := i_src_seg_bus_if.data'length * i_src_seg_bus_if.data(0)'length;
  constant c_num_segs               : natural := i_src_seg_bus_if.data'length;
  constant c_num_segs_log           : natural := f_log2_ceil(c_num_segs); -- @suppress "Unused declaration"
  constant c_seg_width_bits         : natural := i_src_seg_bus_if.data(0)'length;
  constant c_eop_empty_bits         : natural := i_src_seg_bus_if.eop_empty(0)'length;
  constant c_lu_tbl_ram_rd_lat      : natural := 4;
  constant c_lu_tbl_ram_rd_lat_log  : natural := f_log2_ceil(c_lu_tbl_ram_rd_lat);

  ----------------------
  -- Types
  ----------------------
  type t_lu_tbl_ram_state is (
    idle,
    axi_wr,
    axi_wr_ack,
    axi_rd,
    axi_rd_ack
  );

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  -- Pipelines
  signal meta_valid_pipe              : std_logic_vector(c_pkt_filt_lat-1 downto 0);
  signal meta_stream_id_pipe          : slv_array(c_pkt_filt_lat-1 downto 0)(c_pkt_attr_record_null.stream_id'range);

  -- Pkt filter
  signal pkt_filt_seg_bus_if          : seg_bus_if_record(
                                         inframe(c_num_segs-1 downto 0),
                                         data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                         eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                        );
  signal pkt_filt_abort               : std_logic_vector(c_num_segs-1 downto 0);
  signal pkt_filt_drop_event          : std_logic;
  signal pkt_filt_drop_cnt            : std_logic_vector(1 downto 0);
  signal pkt_filt_drop_2_sops_eth     : std_logic;
  signal pkt_filt_drop_2_eops_eth     : std_logic;
  signal pkt_filt_drop_short_eth      : std_logic;
  signal pkt_filt_drop_prev_pad_eth   : std_logic;

  -- Parser
  signal parser_seg_bus_if            : seg_bus_if_record(
                                         inframe(c_num_segs-1 downto 0),
                                         data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                         eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                        );
  signal parser_abort                 : std_logic_vector(c_num_segs-1 downto 0);
  signal parser_pkt_attr_valid        : std_logic;
  signal parser_pkt_attr              : pkt_attr_record;

  -- Classifier
  signal classifier_seg_bus_if        : seg_bus_if_record(
                                         inframe(c_num_segs-1 downto 0),
                                         data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                         eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                        );
  signal classifier_abort             : std_logic_vector(c_num_segs-1 downto 0);
  signal classifier_pkt_attr_valid    : std_logic;
  signal classifier_pkt_attr          : pkt_attr_record;
  signal lu_tbl_search                : std_logic;
  signal lu_tbl_search_data           : std_logic_vector(g_num_streams_log-1 downto 0);
  signal lu_tbl_result                : std_logic_vector(c_lu_tbl_ram_rd_lat-1 downto 0);
  signal lu_tbl_result_data           : std_logic_vector(31 downto 0);

  -- Output Selector
  signal output_selector_drop_event   : std_logic_vector(0 downto 0);

  -------------------------
  -- Ingress Port Cheby Regs
  -------------------------
  -- AXI clock domain
  signal lu_mode_axi                   : std_logic_vector(1 downto 0);

  signal status_eth_to_axi_slv         : std_logic_vector(4 downto 0);
  signal status_axi_slv                : std_logic_vector(4 downto 0);
  signal pkt_filt_drop_2_sops_axi      : std_logic;
  signal pkt_filt_drop_2_eops_axi      : std_logic;
  signal pkt_filt_drop_short_axi       : std_logic;
  signal pkt_filt_drop_prev_pad_axi    : std_logic;
  signal output_selector_drop_axi      : std_logic;

  -- AXI to Eth crossing
  signal   lu_mode_eth                  : std_logic_vector(1 downto 0);
  constant c_lu_mode_lsb                : natural := 0;
  constant c_lu_mode_msb                : natural := c_lu_mode_lsb + lu_mode_eth'length-1;
  constant c_regs_cc_axi_to_eth_slv_len : natural := c_lu_mode_msb + 1;
  signal   regs_cc_axi_to_eth_slv_axi   : std_logic_vector(c_regs_cc_axi_to_eth_slv_len-1 downto 0);
  signal   regs_cc_axi_to_eth_slv_eth   : std_logic_vector(c_regs_cc_axi_to_eth_slv_len-1 downto 0);
  signal   axi_to_eth_req               : std_logic;

  -------------------------
  -- Eth Stats (AXI clock domain)
  -------------------------
  signal eth_stats_axi_c_to_w           : t_axi_mm_lite32_c_to_w;
  signal eth_stats_axi_w_to_c           : t_axi_mm_lite32_w_to_c;
  signal drop_event                     : std_logic;
  signal drop_cnt                       : unsigned(2 downto 0);

  -- Lookup Table AXI Management
  -------------------------
  -- LU Table AXI IF (AXI clock domain)
  -------------------------
  signal lu_tbl_axi_c_to_w           : t_axi_mm_lite32_c_to_w;
  signal lu_tbl_axi_w_to_c           : t_axi_mm_lite32_w_to_c;

  signal lu_tbl_ram_state            : t_lu_tbl_ram_state;
  signal axi_rd_cnt                  : unsigned(c_lu_tbl_ram_rd_lat_log-1 downto 0);
  signal lu_tbl_axi_wr_addr_valid    : std_logic;
  signal lu_tbl_axi_wr_addr          : unsigned(g_num_streams_log-1 downto 0);
  signal lu_tbl_axi_wr_data_valid    : std_logic;
  signal lu_tbl_axi_wr_data          : std_logic_vector(31 downto 0);
  signal lu_tbl_axi_rd_addr_valid    : std_logic;
  signal lu_tbl_axi_rd_addr          : unsigned(g_num_streams_log-1 downto 0);

  -- LU Table RAM
  signal lu_tbl_ram_wr_en            : std_logic;
  signal lu_tbl_ram_addr             : unsigned(g_num_streams_log-1 downto 0);
  signal lu_tbl_ram_wr_data          : std_logic_vector(31 downto 0);
  signal lu_tbl_ram_rd_data          : std_logic_vector(31 downto 0);
  
  -- TOD
  signal tod_src                     : unsigned(g_tod_bits-1 downto 0);

begin
  ing_port_regs : entity siriushdl.dbe_switch_ingress_port_cheby_1_0
    port map(
      aclk                             => i_aximm_clk,
      areset_n                         => not(i_aximm_reset),

      awvalid                          => i_aximm_c_to_w.awvalid,
      awaddr                           => std_logic_vector(i_aximm_c_to_w.awaddr(8 downto 2)),
      awprot                           => i_aximm_c_to_w.awprot,
      wvalid                           => i_aximm_c_to_w.wvalid,
      wdata                            => i_aximm_c_to_w.wdata ,
      wstrb                            => i_aximm_c_to_w.wstrb ,
      bready                           => i_aximm_c_to_w.bready,
      arvalid                          => i_aximm_c_to_w.arvalid,
      araddr                           => std_logic_vector(i_aximm_c_to_w.araddr(8 downto 2)),
      arprot                           => i_aximm_c_to_w.arprot,
      rready                           => i_aximm_c_to_w.rready,

      awready                          => o_aximm_w_to_c.awready,
      wready                           => o_aximm_w_to_c.wready,
      bvalid                           => o_aximm_w_to_c.bvalid,
      bresp                            => o_aximm_w_to_c.bresp ,
      arready                          => o_aximm_w_to_c.arready,
      rvalid                           => o_aximm_w_to_c.rvalid,
      rdata                            => o_aximm_w_to_c.rdata ,
      rresp                            => o_aximm_w_to_c.rresp ,

      -- REG class_con
      class_con_lu_mode_o              => lu_mode_axi,

      -- REG drops
      drops_pkt_filt_drop_2_sops_i     => pkt_filt_drop_2_sops_axi,
      drops_pkt_filt_drop_2_eops_i     => pkt_filt_drop_2_eops_axi,
      drops_pkt_filt_drop_congestion_i => '0', -- No congestion drops in ingress
      drops_pkt_filt_drop_short_i      => pkt_filt_drop_short_axi,
      drops_pkt_filt_drop_prev_pad_i   => pkt_filt_drop_prev_pad_axi,
      drops_ouput_selector_drop_i      => output_selector_drop_axi,

      -- AXI-4 lite bus eth_stats
      eth_stats_awvalid_o              => eth_stats_axi_c_to_w.awvalid,
      unsigned(eth_stats_awaddr_o)     => eth_stats_axi_c_to_w.awaddr(5 downto 2),
      eth_stats_awprot_o               => eth_stats_axi_c_to_w.awprot,
      eth_stats_wvalid_o               => eth_stats_axi_c_to_w.wvalid,
      eth_stats_wdata_o                => eth_stats_axi_c_to_w.wdata ,
      eth_stats_wstrb_o                => eth_stats_axi_c_to_w.wstrb ,
      eth_stats_bready_o               => eth_stats_axi_c_to_w.bready,
      eth_stats_arvalid_o              => eth_stats_axi_c_to_w.arvalid,
      unsigned(eth_stats_araddr_o)     => eth_stats_axi_c_to_w.araddr(5 downto 2),
      eth_stats_arprot_o               => eth_stats_axi_c_to_w.arprot,
      eth_stats_rready_o               => eth_stats_axi_c_to_w.rready,

      eth_stats_awready_i              => eth_stats_axi_w_to_c.awready,
      eth_stats_wready_i               => eth_stats_axi_w_to_c.wready,
      eth_stats_bvalid_i               => eth_stats_axi_w_to_c.bvalid,
      eth_stats_bresp_i                => eth_stats_axi_w_to_c.bresp ,
      eth_stats_arready_i              => eth_stats_axi_w_to_c.arready,
      eth_stats_rvalid_i               => eth_stats_axi_w_to_c.rvalid,
      eth_stats_rdata_i                => eth_stats_axi_w_to_c.rdata ,
      eth_stats_rresp_i                => eth_stats_axi_w_to_c.rresp,

      -- AXI-4 lite bus lu_config
      lu_config_awvalid_o              => lu_tbl_axi_c_to_w.awvalid,
      unsigned(lu_config_awaddr_o)     => lu_tbl_axi_c_to_w.awaddr(g_num_streams_log+2-1 downto 2), -- @suppress "Incorrect array size in assignment: expected (<6>) but was (<g_num_streams_log>)"
      lu_config_awprot_o               => lu_tbl_axi_c_to_w.awprot,
      lu_config_wvalid_o               => lu_tbl_axi_c_to_w.wvalid,
      lu_config_wdata_o                => lu_tbl_axi_c_to_w.wdata ,
      lu_config_wstrb_o                => lu_tbl_axi_c_to_w.wstrb ,
      lu_config_bready_o               => lu_tbl_axi_c_to_w.bready,
      lu_config_arvalid_o              => lu_tbl_axi_c_to_w.arvalid,
      unsigned(lu_config_araddr_o)     => lu_tbl_axi_c_to_w.araddr(g_num_streams_log+2-1 downto 2), -- @suppress "Incorrect array size in assignment: expected (<6>) but was (<g_num_streams_log>)"
      lu_config_arprot_o               => lu_tbl_axi_c_to_w.arprot,
      lu_config_rready_o               => lu_tbl_axi_c_to_w.rready,

      lu_config_awready_i              => lu_tbl_axi_w_to_c.awready,
      lu_config_wready_i               => lu_tbl_axi_w_to_c.wready,
      lu_config_bvalid_i               => lu_tbl_axi_w_to_c.bvalid,
      lu_config_bresp_i                => lu_tbl_axi_w_to_c.bresp ,
      lu_config_arready_i              => lu_tbl_axi_w_to_c.arready,
      lu_config_rvalid_i               => lu_tbl_axi_w_to_c.rvalid,
      lu_config_rdata_i                => lu_tbl_axi_w_to_c.rdata ,
      lu_config_rresp_i                => lu_tbl_axi_w_to_c.rresp
    );

  ----------------------
  -- AXI to Ethernet
  ----------------------
  regs_cc_axi_to_eth_slv_axi(c_lu_mode_msb downto c_lu_mode_lsb) <= lu_mode_axi;

  axi_to_eth_cc : entity siriushdl.cc_bus_ack_sync_1_0
    generic map(
      g_delay_valid_clkb_cycles     => 3,
      g_extra_pipe_regs             => 0,
      g_data_width                  => c_regs_cc_axi_to_eth_slv_len
    )
    port map(
      i_clkA                        => i_aximm_clk,
      i_reset_clkA                  => i_aximm_reset,
      i_data_clkA                   => regs_cc_axi_to_eth_slv_axi,
      i_data_valid_clkA             => axi_to_eth_req,
      o_data_ready_clkA             => axi_to_eth_req,
      o_data_ack_clkA               => open,

      i_clkB                        => i_eth_clk,
      i_reset_clkB                  => i_eth_rst,
      o_data                        => regs_cc_axi_to_eth_slv_eth,
      o_data_valid                  => open
    );

   lu_mode_eth <= regs_cc_axi_to_eth_slv_eth(c_lu_mode_msb downto c_lu_mode_lsb);

  ----------------------
  -- Ethernet to AXI
  ----------------------
  status_eth_to_axi_slv(0) <= pkt_filt_drop_2_sops_eth;
  status_eth_to_axi_slv(1) <= pkt_filt_drop_2_eops_eth;
  status_eth_to_axi_slv(2) <= pkt_filt_drop_short_eth;
  status_eth_to_axi_slv(3) <= pkt_filt_drop_prev_pad_eth;
  status_eth_to_axi_slv(4) <= output_selector_drop_event(0);

  g_event_pulse_cc : for event in status_eth_to_axi_slv'range generate
  begin
    status_eth_to_axi : entity siriushdl.cc_pulse_sync_1_0
      port map(
        i_clkA                   => i_eth_clk,
        i_clkA_reset             => i_eth_rst,
        i_input_pulse_clkA       => status_eth_to_axi_slv(event),
        o_ready_for_pulse_clkA   => open,
        o_pulse_ack_clkA         => open,

        i_clkB                   => i_aximm_clk,
        i_clkB_reset             => i_aximm_reset,
        o_output_pulse_clkB      => status_axi_slv(event)
      );
  end generate;

  pkt_filt_drop_2_sops_axi   <= status_axi_slv(0);
  pkt_filt_drop_2_eops_axi   <= status_axi_slv(1);
  pkt_filt_drop_short_axi    <= status_axi_slv(2);
  pkt_filt_drop_prev_pad_axi <= status_axi_slv(3);
  output_selector_drop_axi   <= status_axi_slv(4);

  -- Process Description:
  --  - Misc. logic for eth_stats
  --  - Free-running counter based on the source eth clock to provide rudimentary TOD
  --  - Summarizes drops
  p_tod_src : process(i_eth_clk)
    procedure reset is
    begin
      tod_src    <= (others=>'0');
      drop_event <= '0';
      drop_cnt   <= (others=>'0');
    end procedure;
  begin
    if(i_eth_clk'event and i_eth_clk='1') then
      if(i_eth_rst='1') then
        reset;
      else
        tod_src <= tod_src + 1;
        -- 2 drop sources for now
        drop_event <= pkt_filt_drop_event or output_selector_drop_event(0);
        drop_cnt   <= resize(unsigned(pkt_filt_drop_cnt),drop_cnt'length) + resize(unsigned(output_selector_drop_event), drop_cnt'length);
      end if;
    end if;
  end process;

  ing_port_stats : entity siriushdl.eth_stats_1_0
    generic map(
      g_include_pkts  => true,
      g_include_bytes => true,
      g_include_drops => true,
      g_include_tod   => true,
      g_stats_bits    => g_stats_bits,
      g_drop_bits     => drop_cnt'length,
      g_tod_bits      => g_tod_bits
    )
    port map(
      -------------------------
      -- AXI Clock/Reset
      -------------------------
      i_aximm_clk             => i_aximm_clk,
      i_aximm_reset           => i_aximm_reset,

      -------------------------
      -- AXI IF (AXI clock domain)
      -------------------------
      i_aximm_c_to_w          => eth_stats_axi_c_to_w,
      o_aximm_w_to_c          => eth_stats_axi_w_to_c,

      -------------------------
      -- Ethernet Clock/Reset
      -------------------------
      i_eth_clk               => i_eth_clk,
      i_eth_rst               => i_eth_rst,

      -- Source
      i_src_seg_bus_if        => i_src_seg_bus_if,

      -- Drops
      i_drop_event            => drop_event,
      i_drop_cnt              => drop_cnt,

      -- TOD
      i_tod                   => std_logic_vector(tod_src)

    );

  -- Process Description:
  -- - Delay-matches ing_pkt_filter so that metadata from the ingress port can be
  --   handed off to ing_parser directly
  p_pkt_filter_pipelines : process(i_eth_clk)
    procedure reset is
    begin
      meta_valid_pipe     <= (others=>'0');
      meta_stream_id_pipe <= (others=>(others=>'0'));
    end procedure;
  begin
    if(i_eth_clk'event and i_eth_clk='1') then
      if(i_eth_rst='1') then
        reset;
      else
        meta_valid_pipe(c_pkt_filt_lat-1 downto 0) <= meta_valid_pipe(c_pkt_filt_lat-2 downto 0) & i_src_pkt_meta_valid;
        meta_stream_id_pipe(c_pkt_filt_lat-1 downto 0) <= meta_stream_id_pipe(c_pkt_filt_lat-2 downto 0) & i_src_pkt_meta_stream_id;
      end if;
    end if;
  end process;

  ing_pkt_filter : entity siriushdl.packet_filter_1_0
    generic map(
      arst0_srst1          => '1',
      rst_act_lvl          => '1',
      seg_bus_width        => c_seg_bus_width,
      num_segs             => c_num_segs,
      max_frame_size_bytes => g_max_frame_size_bytes,
      min_frame_size_bytes => g_min_frame_size_bytes
    )
    port map(
      ----------------------
      -- Source Interface
      ----------------------
      src_clk                  => i_eth_clk,
      src_arst                 => '0',
      src_srst                 => i_eth_rst,

      -- Source Segmented Buses
      src_seg_bus_if           => i_src_seg_bus_if,
      src_pkt_abort            => i_src_pkt_abort,

      -- Source Status
      src_pad_event            => open,
      src_drop_event           => pkt_filt_drop_event,
      src_drop_cnt             => pkt_filt_drop_cnt,
      src_drop_2_sops          => pkt_filt_drop_2_sops_eth,
      src_drop_2_eops          => pkt_filt_drop_2_eops_eth,
      src_drop_congestion      => open,
      src_drop_short           => pkt_filt_drop_short_eth,
      src_drop_prev_pad        => pkt_filt_drop_prev_pad_eth,

      ----------------------
      -- Filtered Interface
      ----------------------
      -- Destination Segmented Bus
      dest_port_ready          => '1', -- Egress Ports are always ready
      dest_seg_bus_if          => pkt_filt_seg_bus_if,
      dest_pkt_abort           => pkt_filt_abort,
      dest_sop                 => open,
      dest_eop                 => open

    );

  ing_parser : entity siriushdl.ingress_parser_1_0
    generic map(
      g_port_id => g_port_id
    )
    port map(
      i_clk                   => i_eth_clk,
      i_rst                   => i_eth_rst,

      i_src_seg_bus_if        => pkt_filt_seg_bus_if, -- @suppress "Incorrect array size in assignment: expected (data((<16>)(<64>)), inframe((<16>)), eop_empty((<16>)(<3>))) but was (data((<c_num_segs>)(<c_seg_width_bits>)), inframe((<c_num_segs>)), eop_empty((<c_num_segs>)(<c_eop_empty_bits>)))"
      i_src_pkt_abort         => pkt_filt_abort, -- @suppress "Incorrect array size in assignment: expected (<16>) but was (<c_num_segs>)"
      i_src_pkt_meta_valid    => meta_valid_pipe(c_pkt_filt_lat-1),
      i_src_pkt_meta_stream_id=> unsigned(meta_stream_id_pipe(c_pkt_filt_lat-1)),

      o_dest_seg_bus_if       => parser_seg_bus_if, -- @suppress "Incorrect array size in assignment: expected (data((<16>)(<64>)), inframe((<16>)), eop_empty((<16>)(<3>))) but was (data((<c_num_segs>)(<c_seg_width_bits>)), inframe((<c_num_segs>)), eop_empty((<c_num_segs>)(<c_eop_empty_bits>)))"
      o_dest_pkt_abort        => parser_abort, -- @suppress "Incorrect array size in assignment: expected (<16>) but was (<c_num_segs>)"
      o_dest_pkt_attr_valid   => parser_pkt_attr_valid,
      o_dest_pkt_attr         => parser_pkt_attr

    );

  ing_classifier : entity siriushdl.ingress_classifier_1_0
    generic map(
      g_port_id         => g_port_id,
      g_num_egr_ports   => g_num_egr_ports,
      g_allow_hairpin   => g_allow_hairpin,
      g_allow_egr       => g_allow_egr,
      g_num_streams_log => g_num_streams_log
    )
    port map(
      i_clk                   => i_eth_clk,
      i_rst                   => i_eth_rst,

      -- Config
      i_lu_mode               => unsigned(lu_mode_eth),
   
      -- LU Table
      o_lu_search             => lu_tbl_search,
      o_lu_search_data        => lu_tbl_search_data,
      i_lu_result             => lu_tbl_result(c_lu_tbl_ram_rd_lat-1),
      i_lu_result_data        => lu_tbl_result_data,

      -- Source
      i_src_seg_bus_if        => parser_seg_bus_if,
      i_src_pkt_abort         => parser_abort, -- @suppress "Incorrect array size in assignment: expected (<16>) but was (<c_num_segs>)"
      i_src_pkt_attr_valid    => parser_pkt_attr_valid,
      i_src_pkt_attr          => parser_pkt_attr,

      -- Destination
      o_dest_seg_bus_if       => classifier_seg_bus_if,
      o_dest_pkt_abort        => classifier_abort, -- @suppress "Incorrect array size in assignment: expected (<16>) but was (<c_num_segs>)"
      o_dest_pkt_attr_valid   => classifier_pkt_attr_valid,
      o_dest_pkt_attr         => classifier_pkt_attr

    );

  -- Process Description:
  --  - Manages access to the classifier's LU table
  --  - Converts from AXI to RAM control signals
  --  - Generates lu_tbl_axi_w_to_c
  process(i_aximm_clk)
    procedure reset is
    begin
      lu_tbl_ram_state            <= idle;
      lu_tbl_ram_wr_en            <= '0';
      lu_tbl_ram_addr             <= (others=>'0');
      lu_tbl_ram_wr_data          <= (others=>'0');
      lu_tbl_axi_w_to_c.awready <= '0';
      lu_tbl_axi_w_to_c.wready  <= '0';
      lu_tbl_axi_w_to_c.bvalid  <= '0';
      lu_tbl_axi_w_to_c.bresp   <= "00";
      lu_tbl_axi_w_to_c.arready <= '0';
      lu_tbl_axi_w_to_c.rvalid  <= '0';
      lu_tbl_axi_w_to_c.rdata   <= (others=>'0');
      lu_tbl_axi_w_to_c.rresp   <= "00";
      lu_tbl_axi_wr_addr_valid    <= '0';
      lu_tbl_axi_wr_addr          <= (others=>'0');
      lu_tbl_axi_wr_data_valid    <= '0';
      lu_tbl_axi_wr_data          <= (others=>'0');
      lu_tbl_axi_rd_addr_valid    <= '0';
      lu_tbl_axi_rd_addr          <= (others=>'0');
      axi_rd_cnt                  <= (others=>'0');
    end procedure;
  begin
    if(i_aximm_clk'event and i_aximm_clk='1') then
      if(i_aximm_reset='1') then
        reset;
      else
        lu_tbl_ram_wr_en   <= '0'; -- DEFAULT
        lu_tbl_ram_wr_data <= (others=>'0');
        lu_tbl_ram_addr    <= (others=>'0');
        case(lu_tbl_ram_state) is
          when idle =>
            axi_rd_cnt <= to_unsigned(0, axi_rd_cnt'length);
            lu_tbl_axi_w_to_c.bvalid  <= '0';
            lu_tbl_axi_w_to_c.bresp   <= "00";
            lu_tbl_axi_w_to_c.rvalid  <= '0';
            lu_tbl_axi_w_to_c.rdata   <= (others=>'0');
            lu_tbl_axi_w_to_c.rresp   <= "00";

            -- Capture the wr address
            if(lu_tbl_axi_c_to_w.awvalid='1') then
              -- Convert from 32-bit regs to 256-bit regs (which requires read/modify/write on writes)
              lu_tbl_axi_wr_addr       <= lu_tbl_axi_c_to_w.awaddr(g_num_streams_log+2-1 downto 2); -- Convert from byte-addr to word-addr
              lu_tbl_axi_wr_addr_valid <= '1';
            end if;

            -- Hold-off on accepting more wr addresses until the current op is completed
            if(lu_tbl_axi_c_to_w.awvalid='1' or
               lu_tbl_axi_wr_addr_valid='1') then
              lu_tbl_axi_w_to_c.awready <= '0';
            else
              lu_tbl_axi_w_to_c.awready <= '1';
            end if;

            -- Capture the wr data
            if(lu_tbl_axi_c_to_w.wvalid='1') then
              -- Convert from 32-bit regs to 256-bit regs (which requires read/modify/write on writes)
              lu_tbl_axi_wr_data       <= lu_tbl_axi_c_to_w.wdata;
              lu_tbl_axi_wr_data_valid <= '1';
            end if;

            -- Hold-off on accepting more wr data until the current op is completed
            if(lu_tbl_axi_c_to_w.wvalid='1' or
               lu_tbl_axi_wr_data_valid='1') then
              lu_tbl_axi_w_to_c.wready <= '0';
            else
              lu_tbl_axi_w_to_c.wready  <= '1';
            end if;

            -- Capture the rd address
            if(lu_tbl_axi_c_to_w.arvalid='1') then
              -- Convert from 32-bit regs to 256-bit regs
              lu_tbl_axi_rd_addr       <= lu_tbl_axi_c_to_w.araddr(g_num_streams_log+2-1 downto 2); -- Convert from byte-addr to word-addr
              lu_tbl_axi_rd_addr_valid <= '1';
            end if;

            -- Hold-off on accepting more rd addresses until the current op is completed
            if(lu_tbl_axi_c_to_w.arvalid='1' or
               lu_tbl_axi_rd_addr_valid = '1') then
              lu_tbl_axi_w_to_c.arready <= '0';
            else
              lu_tbl_axi_w_to_c.arready <= '1';
            end if;

            -- Give packet generator highest prio on reading from the stream config RAM
            if(lu_tbl_axi_rd_addr_valid='1') then
              -- Op only takes one cycle to multiplex
              lu_tbl_ram_wr_en <= '0';
              lu_tbl_ram_addr  <= lu_tbl_axi_rd_addr;
              lu_tbl_ram_state <= axi_rd;
            elsif(lu_tbl_axi_wr_addr_valid='1' and lu_tbl_axi_wr_data_valid='1') then
              -- Need to read/modify/write to adjust to 256-bit width
              lu_tbl_ram_wr_en <= '0';
              lu_tbl_ram_addr  <= lu_tbl_axi_wr_addr;
              lu_tbl_ram_state <= axi_wr;
            end if;

          when axi_rd =>
            -- Wait for read to come back
            if(axi_rd_cnt=c_lu_tbl_ram_rd_lat-1) then
              -- Read data now back
              lu_tbl_ram_state <= axi_rd_ack;
              lu_tbl_axi_w_to_c.rvalid <= '1'; -- DEFAULT
              lu_tbl_axi_w_to_c.rdata <= lu_tbl_ram_rd_data;
            else
              axi_rd_cnt <= axi_rd_cnt + 1;
            end if;

          when axi_rd_ack =>
            -- Clean up from the last read
            axi_rd_cnt <= to_unsigned(0, axi_rd_cnt'length);
            lu_tbl_axi_rd_addr_valid <= '0';
            -- Wait until controller is ready to receive rd data
            if(lu_tbl_axi_c_to_w.rready='1') then
              -- rvalid was accepted
              lu_tbl_axi_w_to_c.rvalid <= '0';
              lu_tbl_ram_state <= idle;
            end if;

          when axi_wr =>
            lu_tbl_ram_state <= axi_wr_ack;
            lu_tbl_ram_wr_en   <= '1';
            lu_tbl_ram_addr    <= lu_tbl_axi_wr_addr;
            lu_tbl_axi_w_to_c.bvalid <= '1'; -- DEFAULT
            lu_tbl_ram_wr_data <= lu_tbl_axi_wr_data;

          when axi_wr_ack =>
            -- Clean up from the last write
            axi_rd_cnt <= to_unsigned(0, axi_rd_cnt'length);
            lu_tbl_axi_wr_data_valid <= '0';
            lu_tbl_axi_wr_addr_valid <= '0';
            -- Wait until controller is ready to receive wr ACK
            -- bresp is always "00"
            if(lu_tbl_axi_c_to_w.bready='1') then
              -- bvalid was accepted
              lu_tbl_axi_w_to_c.bvalid <= '0';
              lu_tbl_ram_state <= idle;
            end if;
        end case;
      end if;
    end if;
  end process;

  lu_tbl : entity siriushdl.dual_port_memory_1_0(dual_port_memory_1_0_arch)
    generic map(
      -- standard parameters
      g_data_width                => lu_tbl_ram_wr_data'length,
      g_size                      => 2**g_num_streams_log,
      g_reg_inputs_clka           => true,
      g_reg_outputs_clka          => true,
      g_reg_inputs_clkb           => true,
      g_reg_outputs_clkb          => true,
      g_with_byte_enable          => false,
      g_addr_conflict_resolution  => "read_first",
      g_init_file                 => "",
      g_dual_clock                => true,
      g_fail_if_file_not_found    => false
    )
    port map(
      -- Port A
      i_clkA                      => i_aximm_clk,
      i_resetA                    => '0',
      i_byte_write_enable_clkA    => (others=>'1'),
      i_write_enable_clkA         => lu_tbl_ram_wr_en,
      i_address_clkA              => lu_tbl_ram_addr,
      i_wr_data_clkA              => lu_tbl_ram_wr_data,
      o_rd_data_clkA              => lu_tbl_ram_rd_data,

      -- Port B is Read only
      i_clkB                      => i_eth_clk,
      i_resetB                    => '0',
      i_byte_write_enable_clkB    => (others=>'0'),
      i_write_enable_clkB         => '0',
      i_address_clkB              => unsigned(lu_tbl_search_data),
      i_wr_data_clkB              => (others=>'0'),
      o_rd_data_clkB              => lu_tbl_result_data
    );

  -- Process Description:
  -- - Delay-matches output of the LUT result data
  p_lut_delay_match : process(i_eth_clk)
    procedure reset is
    begin
      lu_tbl_result <= (others=>'0');
    end procedure;
  begin
    if(i_eth_clk'event and i_eth_clk='1') then
      if(i_eth_rst='1') then
        reset;
      else
        lu_tbl_result(c_lu_tbl_ram_rd_lat-1 downto 1) <= lu_tbl_result(c_lu_tbl_ram_rd_lat-2 downto 1) & lu_tbl_search;
      end if;
    end if;
  end process;

  ing_output_selector : entity siriushdl.ingress_output_selector_1_0
    generic map(
      g_num_egr_ports => g_num_egr_ports
    )
    port map(
      i_clk                                    => i_eth_clk,
      i_rst                                    => i_eth_rst,

      -- Source
      i_src_seg_bus_if                         => classifier_seg_bus_if,
      i_src_pkt_abort                          => classifier_abort, -- @suppress "Incorrect array size in assignment: expected (<16>) but was (<c_num_segs>)"
      i_src_pkt_attr_valid                     => classifier_pkt_attr_valid,
      i_src_pkt_attr                           => classifier_pkt_attr,

      -- Destination
      o_dest_seg_bus_if                        => o_dest_seg_bus_if,
      o_dest_pkt_abort                         => o_dest_pkt_abort,
      o_dest_pkt_attr_valid                    => o_dest_pkt_attr_valid,
      o_dest_pkt_attr                          => o_dest_pkt_attr,

      -- Status
      o_drop                                   => output_selector_drop_event(0)

    );

end architecture;