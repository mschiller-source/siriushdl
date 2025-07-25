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
    g_ing_port_id          : natural;
    g_num_egr_ports        : natural;
    g_num_streams_log      : natural;
    g_max_frame_size_bytes : natural;
    g_min_frame_size_bytes : natural
  );
  port(
    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_axi_clk              : in  std_logic;
    i_axi_reset            : in  std_logic;

    -------------------------
    -- LU Table AXI IF (AXI clock domain)
    -------------------------
    i_lu_tbl_axi_c_to_w    : in  t_axi_mm_lite32_c_to_w;
    o_lu_tbl_axi_w_to_c    : out t_axi_mm_lite32_w_to_c;

    -------------------------
    -- Eth Clock/Reset
    -------------------------
    i_eth_clk              : in  std_logic;
    i_eth_rst              : in  std_logic;

    -- Config
    i_lu_mode               : in  unsigned(1 downto 0);

    -- Source
    i_src_seg_bus_if        : in  seg_bus_if_record;
    i_src_pkt_abort         : in  std_logic_vector;
    i_src_pkt_meta_valid    : in  std_logic;
    i_src_pkt_meta_stream_id: in  std_logic_vector(c_pkt_attr_record_null.stream_id'range);
    
    -- Destination
    o_dest_seg_bus_if       : out seg_bus_if_record_array(g_num_egr_ports-1 downto 0);
    o_dest_pkt_attr_valid   : out std_logic_vector(g_num_egr_ports-1 downto 0);
    o_dest_pkt_attr         : out pkt_attr_record_array(g_num_egr_ports-1 downto 0);

    -- Stats
    o_src_pad_event         : out std_logic;
    o_src_drop_event        : out std_logic;
    o_src_drop_cnt          : out std_logic_vector(1 downto 0);
    o_src_drop_2_sops       : out std_logic;
    o_src_drop_2_eops       : out std_logic;
    o_src_drop_congestion   : out std_logic;
    o_src_drop_short        : out std_logic;
    o_src_drop_prev_pad     : out std_logic

  );
end entity ingress_port_1_0;

architecture rtl of ingress_port_1_0 is
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant c_pkt_filt_lat           : natural := 6;
  constant c_seg_bus_width          : natural := i_src_seg_bus_if.data'length * i_src_seg_bus_if.data(0)'length;
  constant c_num_segs               : natural := i_src_seg_bus_if.data'length;
  constant c_num_segs_log           : natural := f_log2_ceil(c_num_segs);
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
  signal meta_valid_pipe           : std_logic_vector(c_pkt_filt_lat-1 downto 0);
  signal meta_stream_id_pipe       : slv_array(c_pkt_filt_lat-1 downto 0)(c_pkt_attr_record_null.stream_id'range);

  -- Pkt filter
  signal pkt_filt_seg_bus_if       : seg_bus_if_record(
                                      inframe(c_num_segs-1 downto 0),
                                      data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                      eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                     );
  signal pkt_filt_abort            : std_logic_vector(c_num_segs-1 downto 0);

  -- Parser
  signal parser_seg_bus_if         : seg_bus_if_record(
                                      inframe(c_num_segs-1 downto 0),
                                      data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                      eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                     );
  signal parser_pkt_attr_valid     : std_logic;
  signal parser_pkt_attr           : pkt_attr_record;

  -- Classifier
  signal classifier_seg_bus_if     : seg_bus_if_record(
                                      inframe(c_num_segs-1 downto 0),
                                      data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                      eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                     );
  signal classifier_pkt_attr_valid : std_logic;
  signal classifier_pkt_attr       : pkt_attr_record;

  -- Lookup Table AXI Management
  signal lu_tbl_ram_state            : t_lu_tbl_ram_state;
  signal axi_rd_cnt                  : unsigned(c_lu_tbl_ram_rd_lat_log-1 downto 0);
  signal lu_tbl_axi_wr_addr_valid    : std_logic;
  signal lu_tbl_axi_wr_addr          : unsigned(g_num_streams_log-1 downto 0);
  signal lu_tbl_axi_wr_data_valid    : std_logic;
  signal lu_tbl_axi_wr_data          : std_logic_vector(31 downto 0);
  signal lu_tbl_axi_rd_addr_valid    : std_logic;
  signal lu_tbl_axi_rd_addr          : unsigned(g_num_streams_log-1 downto 0);
  signal pkt_gen_lu_tbl_ram_rd_en    : std_logic;
  signal pkt_gen_lu_tbl_ram_rd_addr  : unsigned(g_num_streams_log-1 downto 0);
  signal pkt_gen_lu_tbl_ram_rd_valid : std_logic_vector(c_lu_tbl_ram_rd_lat-1 downto 0);
  signal sched_lu_tbl_ram_rd_valid   : std_logic_vector(c_lu_tbl_ram_rd_lat-1 downto 0);

  -- LU Table RAM
  signal lu_tbl_ram_wr_en            : std_logic;
  signal lu_tbl_ram_addr             : unsigned(g_num_streams_log-1 downto 0);
  signal lu_tbl_ram_wr_data          : std_logic_vector(31 downto 0);
  signal lu_tbl_ram_rd_data          : std_logic_vector(31 downto 0);
  
  -- LU Table Search IF
  signal lu_tbl_search               : std_logic;
  signal lu_tbl_search_data          : std_logic_vector(g_num_streams_log-1 downto 0);
  signal lu_tbl_result               : std_logic_vector(c_lu_tbl_ram_rd_lat-1 downto 0);
  signal lu_tbl_result_data          : std_logic_vector(31 downto 0);

begin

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
      src_pad_event            => o_src_pad_event,
      src_drop_event           => o_src_drop_event,
      src_drop_cnt             => o_src_drop_cnt,
      src_drop_2_sops          => o_src_drop_2_sops,
      src_drop_2_eops          => o_src_drop_2_eops,
      src_drop_congestion      => o_src_drop_congestion,
      src_drop_short           => o_src_drop_short,
      src_drop_prev_pad        => o_src_drop_prev_pad,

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
      g_ing_port_id => g_ing_port_id
    )
    port map(
      i_clk                   => i_eth_clk,
      i_rst                   => i_eth_rst,

      i_src_seg_bus_if        => pkt_filt_seg_bus_if,
      i_src_pkt_abort         => pkt_filt_abort,
      i_src_pkt_meta_valid    => meta_valid_pipe(c_pkt_filt_lat-1),
      i_src_pkt_meta_stream_id=> unsigned(meta_stream_id_pipe(c_pkt_filt_lat-1)),

      o_dest_seg_bus_if       => parser_seg_bus_if,
      o_dest_pkt_attr_valid   => parser_pkt_attr_valid,
      o_dest_pkt_attr         => parser_pkt_attr

    );

  ing_classifier : entity siriushdl.ingress_classifier_1_0
    generic map(
      g_num_streams_log => g_num_streams_log
    )
    port map(
      i_clk                   => i_eth_clk,
      i_rst                   => i_eth_rst,

      -- Config
      i_lu_mode               => i_lu_mode,
   
      -- LU Table
      o_lu_search             => lu_tbl_search,
      o_lu_search_data        => lu_tbl_search_data,
      i_lu_result             => lu_tbl_result(c_lu_tbl_ram_rd_lat-1),
      i_lu_result_data        => lu_tbl_result_data,

      -- Source
      i_src_seg_bus_if        => parser_seg_bus_if,
      i_src_pkt_attr_valid    => parser_pkt_attr_valid,
      i_src_pkt_attr          => parser_pkt_attr,

      -- Destination
      o_dest_seg_bus_if       => classifier_seg_bus_if,
      o_dest_pkt_attr_valid   => classifier_pkt_attr_valid,
      o_dest_pkt_attr         => classifier_pkt_attr

    );

  -- Process Description:
  --  - Manages access to the classifier's LU table
  --  - Converts from AXI to RAM control signals
  --  - Generates lu_tbl_axi_w_to_c
  process(i_axi_clk)
    procedure reset is
    begin
      lu_tbl_ram_state            <= idle;
      lu_tbl_ram_wr_en            <= '0';
      lu_tbl_ram_addr             <= (others=>'0');
      lu_tbl_ram_wr_data          <= (others=>'0');
      o_lu_tbl_axi_w_to_c.awready <= '0';
      o_lu_tbl_axi_w_to_c.wready  <= '0';
      o_lu_tbl_axi_w_to_c.bvalid  <= '0';
      o_lu_tbl_axi_w_to_c.bresp   <= "00";
      o_lu_tbl_axi_w_to_c.arready <= '0';
      o_lu_tbl_axi_w_to_c.rvalid  <= '0';
      o_lu_tbl_axi_w_to_c.rdata   <= (others=>'0');
      o_lu_tbl_axi_w_to_c.rresp   <= "00";
      lu_tbl_axi_wr_addr_valid    <= '0';
      lu_tbl_axi_wr_addr          <= (others=>'0');
      lu_tbl_axi_wr_data_valid    <= '0';
      lu_tbl_axi_wr_data          <= (others=>'0');
      lu_tbl_axi_rd_addr_valid    <= '0';
      lu_tbl_axi_rd_addr          <= (others=>'0');
      axi_rd_cnt                  <= (others=>'0');
    end procedure;
  begin
    if(i_axi_clk'event and i_axi_clk='1') then
      if(i_axi_reset='1') then
        reset;
      else
        lu_tbl_ram_wr_en   <= '0'; -- DEFAULT
        lu_tbl_ram_wr_data <= (others=>'0');
        lu_tbl_ram_addr    <= (others=>'0');
        case(lu_tbl_ram_state) is
          when idle =>
            axi_rd_cnt <= to_unsigned(0, axi_rd_cnt'length);
            o_lu_tbl_axi_w_to_c.bvalid  <= '0';
            o_lu_tbl_axi_w_to_c.bresp   <= "00";
            o_lu_tbl_axi_w_to_c.rvalid  <= '0';
            o_lu_tbl_axi_w_to_c.rdata   <= (others=>'0');
            o_lu_tbl_axi_w_to_c.rresp   <= "00";

            -- Capture the wr address
            if(i_lu_tbl_axi_c_to_w.awvalid='1') then
              -- Convert from 32-bit regs to 256-bit regs (which requires read/modify/write on writes)
              lu_tbl_axi_wr_addr       <= i_lu_tbl_axi_c_to_w.awaddr(g_num_streams_log+2-1 downto 2); -- Convert from byte-addr to word-addr
              lu_tbl_axi_wr_addr_valid <= '1';
            end if;

            -- Hold-off on accepting more wr addresses until the current op is completed
            if(i_lu_tbl_axi_c_to_w.awvalid='1' or
               lu_tbl_axi_wr_addr_valid='1') then
              o_lu_tbl_axi_w_to_c.awready <= '0';
            else
              o_lu_tbl_axi_w_to_c.awready <= '1';
            end if;

            -- Capture the wr data
            if(i_lu_tbl_axi_c_to_w.wvalid='1') then
              -- Convert from 32-bit regs to 256-bit regs (which requires read/modify/write on writes)
              lu_tbl_axi_wr_data       <= i_lu_tbl_axi_c_to_w.wdata;
              lu_tbl_axi_wr_data_valid <= '1';
            end if;

            -- Hold-off on accepting more wr data until the current op is completed
            if(i_lu_tbl_axi_c_to_w.wvalid='1' or
               lu_tbl_axi_wr_data_valid='1') then
              o_lu_tbl_axi_w_to_c.wready <= '0';
            else
              o_lu_tbl_axi_w_to_c.wready  <= '1';
            end if;

            -- Capture the rd address
            if(i_lu_tbl_axi_c_to_w.arvalid='1') then
              -- Convert from 32-bit regs to 256-bit regs
              lu_tbl_axi_rd_addr       <= i_lu_tbl_axi_c_to_w.araddr(g_num_streams_log+2-1 downto 2); -- Convert from byte-addr to word-addr
              lu_tbl_axi_rd_addr_valid <= '1';
            end if;

            -- Hold-off on accepting more rd addresses until the current op is completed
            if(i_lu_tbl_axi_c_to_w.arvalid='1' or
               lu_tbl_axi_rd_addr_valid = '1') then
              o_lu_tbl_axi_w_to_c.arready <= '0';
            else
              o_lu_tbl_axi_w_to_c.arready <= '1';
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
              o_lu_tbl_axi_w_to_c.rvalid <= '1'; -- DEFAULT
              o_lu_tbl_axi_w_to_c.rdata <= lu_tbl_ram_rd_data;
            else
              axi_rd_cnt <= axi_rd_cnt + 1;
            end if;

          when axi_rd_ack =>
            -- Clean up from the last read
            axi_rd_cnt <= to_unsigned(0, axi_rd_cnt'length);
            lu_tbl_axi_rd_addr_valid <= '0';
            -- Wait until controller is ready to receive rd data
            if(i_lu_tbl_axi_c_to_w.rready='1') then
              -- rvalid was accepted
              o_lu_tbl_axi_w_to_c.rvalid <= '0';
              lu_tbl_ram_state <= idle;
            end if;

          when axi_wr =>
            lu_tbl_ram_state <= axi_wr_ack;
            lu_tbl_ram_wr_en   <= '1';
            lu_tbl_ram_addr    <= lu_tbl_axi_wr_addr;
            o_lu_tbl_axi_w_to_c.bvalid <= '1'; -- DEFAULT
            lu_tbl_ram_wr_data <= lu_tbl_axi_wr_data;

          when axi_wr_ack =>
            -- Clean up from the last write
            axi_rd_cnt <= to_unsigned(0, axi_rd_cnt'length);
            lu_tbl_axi_wr_data_valid <= '0';
            lu_tbl_axi_wr_addr_valid <= '0';
            -- Wait until controller is ready to receive wr ACK
            -- bresp is always "00"
            if(i_lu_tbl_axi_c_to_w.bready='1') then
              -- bvalid was accepted
              o_lu_tbl_axi_w_to_c.bvalid <= '0';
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
      i_clkA                      => i_axi_clk,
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
      i_clk                    => i_eth_clk,
      i_rst                    => i_eth_rst,

      -- Source
      i_src_seg_bus_if         => classifier_seg_bus_if,
      i_src_pkt_attr_valid     => classifier_pkt_attr_valid,
      i_src_pkt_attr           => classifier_pkt_attr,

      -- Destination
      o_dest_seg_bus_if        => o_dest_seg_bus_if,
      o_dest_pkt_attr_valid    => o_dest_pkt_attr_valid,
      o_dest_pkt_attr          => o_dest_pkt_attr

    );

end architecture;