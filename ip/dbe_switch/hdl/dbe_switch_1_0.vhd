--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- DBE Switch
-- Classifies traffic on each ingress port to determine egress port.
-- Forwards traffic to the appropriate egress port.
-- Egress port multiplexes ingressing traffic as efficiently as possible.
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.seg_bus_package_common.all;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_c_to_w;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_w_to_c;
  use siriushdl.pkg_sirius_axi_def.t_array_axi_mm_lite32_c_to_w;
  use siriushdl.pkg_sirius_axi_def.t_array_axi_mm_lite32_w_to_c;

entity dbe_switch_1_0 is
  generic(
    g_num_ing_ports        : natural;
    g_dist_pipe_len        : natural;
    g_num_egr_ports        : natural;
    g_num_streams_log      : natural;
    g_buffer_depth_bytes   : natural;
    g_max_frame_size_bytes : natural;
    g_min_frame_size_bytes : natural;
    g_async                : boolean
  );
  port(
    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_axi_clk              : in  std_logic;
    i_axi_reset            : in  std_logic;

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    i_axi_c_to_w           : in  t_axi_mm_lite32_c_to_w;
    o_axi_w_to_c           : out t_axi_mm_lite32_w_to_c;

    -------------------------
    -- Source Ethernet Clock/Reset
    -------------------------
    i_src_clk               : in  std_logic;
    i_src_rst               : in  std_logic;

    i_src_seg_bus_if        : in  seg_bus_if_record_array(g_num_ing_ports-1 downto 0);
    i_src_pkt_abort         : in  slv_array(g_num_ing_ports-1 downto 0);
    i_src_pkt_meta_valid    : in  std_logic_vector(g_num_ing_ports-1 downto 0);
    i_src_pkt_meta_stream_id: in  slv_array(g_num_ing_ports-1 downto 0)(c_pkt_attr_record_null.stream_id'range);

    -------------------------
    -- Dest Ethernet Clock/Reset
    -------------------------
    i_dest_clk               : in  std_logic;
    i_dest_rst               : in  std_logic;

    i_dest_port_ready        : in  std_logic_vector(g_num_egr_ports-1 downto 0);
    o_dest_seg_bus_if        : out seg_bus_if_record_array(g_num_egr_ports-1 downto 0)

  );
end entity dbe_switch_1_0;

architecture rtl of dbe_switch_1_0 is
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant c_seg_bus_width      : natural := i_src_seg_bus_if(0).data'length * i_src_seg_bus_if(0).data(0)'length;
  constant c_num_segs           : natural := i_src_seg_bus_if(0).data'length;
  constant c_num_segs_log       : natural := f_log2_ceil(c_num_segs);
  constant c_seg_width_bits     : natural := i_src_seg_bus_if(0).data(0)'length;
  constant c_eop_empty_bits     : natural := i_src_seg_bus_if(0).eop_empty(0)'length;

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  -- Hard-code the size of these signals since the cheby regs don't necessarily change based on the sizing of the generic
  signal ing_port_lu_mode         : slv_array(3 downto 0)(1 downto 0);
  signal lu_tbl_axi_c_to_w        : t_array_axi_mm_lite32_c_to_w(3 downto 0);
  signal lu_tbl_axi_w_to_c        : t_array_axi_mm_lite32_w_to_c(3 downto 0);

  signal dist_pipe_seg_bus_input  : seg_bus_if_record_tensor(g_num_ing_ports-1 downto 0)(g_num_egr_ports-1 downto 0)(
                                     inframe(c_num_segs-1 downto 0),
                                     data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                     eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                    );
  signal dist_pipe_seg_bus_if     : seg_bus_if_record_tensor_pipe(g_dist_pipe_len-1 downto 0)(g_num_ing_ports-1 downto 0)(g_num_egr_ports-1 downto 0)(
                                     inframe(c_num_segs-1 downto 0),
                                     data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                     eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                    );
  signal dist_pipe_seg_bus_output : seg_bus_if_record_tensor(g_num_ing_ports-1 downto 0)(g_num_egr_ports-1 downto 0)(
                                     inframe(c_num_segs-1 downto 0),
                                     data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                     eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                    );

begin
  axi_regs : entity siriushdl.dbe_switch_cheby_1_0
    port map(
      aclk                               => i_axi_clk,
      areset_n                           => i_axi_reset,

      awvalid                            => i_axi_c_to_w.awvalid,
      awaddr                             => std_logic_vector(i_axi_c_to_w.awaddr(10 downto 2)),
      awprot                             => i_axi_c_to_w.awprot,
      wvalid                             => i_axi_c_to_w.wvalid,
      wdata                              => i_axi_c_to_w.wdata ,
      wstrb                              => i_axi_c_to_w.wstrb ,
      bready                             => i_axi_c_to_w.bready,
      arvalid                            => i_axi_c_to_w.arvalid,
      araddr                             => std_logic_vector(i_axi_c_to_w.araddr(10 downto 2)),
      arprot                             => i_axi_c_to_w.arprot,
      rready                             => i_axi_c_to_w.rready,
                                         
      awready                            => o_axi_w_to_c.awready,
      wready                             => o_axi_w_to_c.wready,
      bvalid                             => o_axi_w_to_c.bvalid,
      bresp                              => o_axi_w_to_c.bresp ,
      arready                            => o_axi_w_to_c.arready,
      rvalid                             => o_axi_w_to_c.rvalid,
      rdata                              => o_axi_w_to_c.rdata ,
      rresp                              => o_axi_w_to_c.rresp ,

      -- REG class_con
      ing_ports_0_class_con_lu_mode_o    => ing_port_lu_mode(0),
      ing_ports_1_class_con_lu_mode_o    => ing_port_lu_mode(1),
      ing_ports_2_class_con_lu_mode_o    => ing_port_lu_mode(2),
      ing_ports_3_class_con_lu_mode_o    => ing_port_lu_mode(3),

      -- AXI-4 lite bus lu_config
      lu_tbls_0_lu_config_awvalid_o      => lu_tbl_axi_c_to_w(0).awvalid,
      unsigned(lu_tbls_0_lu_config_awaddr_o)=> lu_tbl_axi_c_to_w(0).awaddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_0_lu_config_awprot_o       => lu_tbl_axi_c_to_w(0).awprot,
      lu_tbls_0_lu_config_wvalid_o       => lu_tbl_axi_c_to_w(0).wvalid,
      lu_tbls_0_lu_config_wdata_o        => lu_tbl_axi_c_to_w(0).wdata ,
      lu_tbls_0_lu_config_wstrb_o        => lu_tbl_axi_c_to_w(0).wstrb ,
      lu_tbls_0_lu_config_bready_o       => lu_tbl_axi_c_to_w(0).bready,
      lu_tbls_0_lu_config_arvalid_o      => lu_tbl_axi_c_to_w(0).arvalid,
      unsigned(lu_tbls_0_lu_config_araddr_o)=> lu_tbl_axi_c_to_w(0).araddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_0_lu_config_arprot_o       => lu_tbl_axi_c_to_w(0).arprot,
      lu_tbls_0_lu_config_rready_o       => lu_tbl_axi_c_to_w(0).rready,
                                         
      lu_tbls_0_lu_config_awready_i      => lu_tbl_axi_w_to_c(0).awready,
      lu_tbls_0_lu_config_wready_i       => lu_tbl_axi_w_to_c(0).wready,
      lu_tbls_0_lu_config_bvalid_i       => lu_tbl_axi_w_to_c(0).bvalid,
      lu_tbls_0_lu_config_bresp_i        => lu_tbl_axi_w_to_c(0).bresp ,
      lu_tbls_0_lu_config_arready_i      => lu_tbl_axi_w_to_c(0).arready,
      lu_tbls_0_lu_config_rvalid_i       => lu_tbl_axi_w_to_c(0).rvalid,
      lu_tbls_0_lu_config_rdata_i        => lu_tbl_axi_w_to_c(0).rdata ,
      lu_tbls_0_lu_config_rresp_i        => lu_tbl_axi_w_to_c(0).rresp ,

      lu_tbls_1_lu_config_awvalid_o      => lu_tbl_axi_c_to_w(1).awvalid,
      unsigned(lu_tbls_1_lu_config_awaddr_o)=> lu_tbl_axi_c_to_w(1).awaddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_1_lu_config_awprot_o       => lu_tbl_axi_c_to_w(1).awprot,
      lu_tbls_1_lu_config_wvalid_o       => lu_tbl_axi_c_to_w(1).wvalid,
      lu_tbls_1_lu_config_wdata_o        => lu_tbl_axi_c_to_w(1).wdata ,
      lu_tbls_1_lu_config_wstrb_o        => lu_tbl_axi_c_to_w(1).wstrb ,
      lu_tbls_1_lu_config_bready_o       => lu_tbl_axi_c_to_w(1).bready,
      lu_tbls_1_lu_config_arvalid_o      => lu_tbl_axi_c_to_w(1).arvalid,
      unsigned(lu_tbls_1_lu_config_araddr_o)=> lu_tbl_axi_c_to_w(1).araddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_1_lu_config_arprot_o       => lu_tbl_axi_c_to_w(1).arprot,
      lu_tbls_1_lu_config_rready_o       => lu_tbl_axi_c_to_w(1).rready,
                                         
      lu_tbls_1_lu_config_awready_i      => lu_tbl_axi_w_to_c(1).awready,
      lu_tbls_1_lu_config_wready_i       => lu_tbl_axi_w_to_c(1).wready,
      lu_tbls_1_lu_config_bvalid_i       => lu_tbl_axi_w_to_c(1).bvalid,
      lu_tbls_1_lu_config_bresp_i        => lu_tbl_axi_w_to_c(1).bresp ,
      lu_tbls_1_lu_config_arready_i      => lu_tbl_axi_w_to_c(1).arready,
      lu_tbls_1_lu_config_rvalid_i       => lu_tbl_axi_w_to_c(1).rvalid,
      lu_tbls_1_lu_config_rdata_i        => lu_tbl_axi_w_to_c(1).rdata ,
      lu_tbls_1_lu_config_rresp_i        => lu_tbl_axi_w_to_c(1).rresp ,
      
      lu_tbls_2_lu_config_awvalid_o      => lu_tbl_axi_c_to_w(2).awvalid,
      unsigned(lu_tbls_2_lu_config_awaddr_o)=> lu_tbl_axi_c_to_w(2).awaddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_2_lu_config_awprot_o       => lu_tbl_axi_c_to_w(2).awprot,
      lu_tbls_2_lu_config_wvalid_o       => lu_tbl_axi_c_to_w(2).wvalid,
      lu_tbls_2_lu_config_wdata_o        => lu_tbl_axi_c_to_w(2).wdata ,
      lu_tbls_2_lu_config_wstrb_o        => lu_tbl_axi_c_to_w(2).wstrb ,
      lu_tbls_2_lu_config_bready_o       => lu_tbl_axi_c_to_w(2).bready,
      lu_tbls_2_lu_config_arvalid_o      => lu_tbl_axi_c_to_w(2).arvalid,
      unsigned(lu_tbls_2_lu_config_araddr_o)=> lu_tbl_axi_c_to_w(2).araddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_2_lu_config_arprot_o       => lu_tbl_axi_c_to_w(2).arprot,
      lu_tbls_2_lu_config_rready_o       => lu_tbl_axi_c_to_w(2).rready,
                                         
      lu_tbls_2_lu_config_awready_i      => lu_tbl_axi_w_to_c(2).awready,
      lu_tbls_2_lu_config_wready_i       => lu_tbl_axi_w_to_c(2).wready,
      lu_tbls_2_lu_config_bvalid_i       => lu_tbl_axi_w_to_c(2).bvalid,
      lu_tbls_2_lu_config_bresp_i        => lu_tbl_axi_w_to_c(2).bresp ,
      lu_tbls_2_lu_config_arready_i      => lu_tbl_axi_w_to_c(2).arready,
      lu_tbls_2_lu_config_rvalid_i       => lu_tbl_axi_w_to_c(2).rvalid,
      lu_tbls_2_lu_config_rdata_i        => lu_tbl_axi_w_to_c(2).rdata ,
      lu_tbls_2_lu_config_rresp_i        => lu_tbl_axi_w_to_c(2).rresp ,

      lu_tbls_3_lu_config_awvalid_o      => lu_tbl_axi_c_to_w(3).awvalid,
      unsigned(lu_tbls_3_lu_config_awaddr_o)=> lu_tbl_axi_c_to_w(3).awaddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_3_lu_config_awprot_o       => lu_tbl_axi_c_to_w(3).awprot,
      lu_tbls_3_lu_config_wvalid_o       => lu_tbl_axi_c_to_w(3).wvalid,
      lu_tbls_3_lu_config_wdata_o        => lu_tbl_axi_c_to_w(3).wdata ,
      lu_tbls_3_lu_config_wstrb_o        => lu_tbl_axi_c_to_w(3).wstrb ,
      lu_tbls_3_lu_config_bready_o       => lu_tbl_axi_c_to_w(3).bready,
      lu_tbls_3_lu_config_arvalid_o      => lu_tbl_axi_c_to_w(3).arvalid,
      unsigned(lu_tbls_3_lu_config_araddr_o)=> lu_tbl_axi_c_to_w(3).araddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_3_lu_config_arprot_o       => lu_tbl_axi_c_to_w(3).arprot,
      lu_tbls_3_lu_config_rready_o       => lu_tbl_axi_c_to_w(3).rready,
                                         
      lu_tbls_3_lu_config_awready_i      => lu_tbl_axi_w_to_c(3).awready,
      lu_tbls_3_lu_config_wready_i       => lu_tbl_axi_w_to_c(3).wready,
      lu_tbls_3_lu_config_bvalid_i       => lu_tbl_axi_w_to_c(3).bvalid,
      lu_tbls_3_lu_config_bresp_i        => lu_tbl_axi_w_to_c(3).bresp ,
      lu_tbls_3_lu_config_arready_i      => lu_tbl_axi_w_to_c(3).arready,
      lu_tbls_3_lu_config_rvalid_i       => lu_tbl_axi_w_to_c(3).rvalid,
      lu_tbls_3_lu_config_rdata_i        => lu_tbl_axi_w_to_c(3).rdata ,
      lu_tbls_3_lu_config_rresp_i        => lu_tbl_axi_w_to_c(3).rresp

    );

  gen_ing_ports : for ing_port in g_num_ing_ports-1 downto 0 generate
  begin
    ingress_port : entity siriushdl.ingress_port_1_0
      generic map(
        g_ing_port_id          => ing_port,
        g_num_egr_ports        => g_num_egr_ports,
        g_num_streams_log      => g_num_streams_log,
        g_max_frame_size_bytes => g_max_frame_size_bytes,
        g_min_frame_size_bytes => g_min_frame_size_bytes
      )
      port map(
        -------------------------
        -- AXI Clock/Reset
        -------------------------
        i_axi_clk               => i_axi_clk,
        i_axi_reset             => i_axi_reset,

        -------------------------
        -- LU Table AXI IF (AXI clock domain)
        -------------------------
        i_lu_tbl_axi_c_to_w     => lu_tbl_axi_c_to_w(ing_port),
        o_lu_tbl_axi_w_to_c     => lu_tbl_axi_w_to_c(ing_port),

        -------------------------
        -- Eth Clock/Reset
        -------------------------
        i_eth_clk               => i_src_clk,
        i_eth_rst               => i_src_rst,

        -- Config
        i_lu_mode               => unsigned(ing_port_lu_mode(ing_port)),
      
        -- Source
        i_src_seg_bus_if         => i_src_seg_bus_if(ing_port),
        i_src_pkt_abort          => i_src_pkt_abort(ing_port),
        i_src_pkt_meta_valid     => i_src_pkt_meta_valid(ing_port),
        i_src_pkt_meta_stream_id => i_src_pkt_meta_stream_id(ing_port),

        -- Destination
        o_dest_seg_bus_if        => dist_pipe_seg_bus_input(ing_port),
        o_dest_pkt_attr_valid    => open,
        o_dest_pkt_attr          => open,
      
        -- Stats
        o_src_pad_event          => open,
        o_src_drop_event         => open,
        o_src_drop_cnt           => open,
        o_src_drop_2_sops        => open,
        o_src_drop_2_eops        => open,
        o_src_drop_congestion    => open,
        o_src_drop_short         => open,
        o_src_drop_prev_pad      => open
      
      );
  end generate;
 
  gen_dist_pipe : if g_dist_pipe_len = 0 generate
  begin
    dist_pipe_seg_bus_output <= dist_pipe_seg_bus_input;
  else generate
  begin
    p_dist_pipe : process(i_src_clk)
    begin
      if(i_src_clk'event and i_src_clk='1') then
        dist_pipe_seg_bus_if <= dist_pipe_seg_bus_if(g_dist_pipe_len-2 downto 0) & dist_pipe_seg_bus_input;
      end if;
    end process;

    dist_pipe_seg_bus_output <= dist_pipe_seg_bus_if(g_dist_pipe_len-1);
  end generate;
    
  gen_egr_ports : for egr_port in g_num_egr_ports-1 downto 0 generate
    signal egress_port_seg_bus_inputs : seg_bus_if_record_array(g_num_ing_ports-1 downto 0)(
                                         inframe(c_num_segs-1 downto 0),
                                         data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                         eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                        );
  begin
    gen_egress_port_inputs : for ing_port in g_num_ing_ports-1 downto 0 generate
    begin
      egress_port_seg_bus_inputs(ing_port) <= dist_pipe_seg_bus_output(ing_port)(egr_port);
    end generate;

    egress_port : entity siriushdl.egress_port_1_0
      generic map(
        arst0_srst1          => '1',
        rst_act_lvl          => '1',
        num_srcs             => g_num_ing_ports,
        seg_bus_width        => c_seg_bus_width,
        num_segs             => c_num_segs,
        buffer_depth_bytes   => g_buffer_depth_bytes,
        max_frame_size_bytes => g_max_frame_size_bytes,
        min_frame_size_bytes => g_min_frame_size_bytes,
        async                => g_async
      )
      port map(
        ----------------------
        -- Source Interfaces
        ----------------------
        src_clk                  => i_src_clk,
        src_arst                 => '0',
        src_srst                 => i_src_rst,

        -- Source Segmented Buses
        src_seg_bus_if           => egress_port_seg_bus_inputs,
        src_pkt_abort            => (others=>(others=>'0')), -- for now
      
        -- Source Status
        src_buf_depth_max_clr    => open,
        src_buf_depth_max        => open,
        src_drop_event           => open,
        src_drop_cnt             => open,
        src_drop_2_sops          => open,
        src_drop_2_eops          => open,
        src_drop_congestion      => open,
        src_drop_abort           => open,
        src_sop_err              => open,
        src_eop_err              => open,
        src_req_overflow         => open,
        src_pkt_ram_overflow     => open,
        src_pkt_ram_underflow    => open,
        src_meta_fifo_overflow   => open,
        src_meta_fifo_underflow  => open,
      
        ----------------------
        -- Destination Interface
        ----------------------
        dest_clk                 => i_dest_clk,
        dest_arst                => '0',
        dest_srst                => i_dest_rst,
      
        -- Destination Segmented Bus
        dest_port_ready          => i_dest_port_ready(egr_port),
        dest_seg_bus_if          => o_dest_seg_bus_if(egr_port),
      
        -- Destination Status
        dest_mux_err             => open
      
      );
  end generate;
end architecture;