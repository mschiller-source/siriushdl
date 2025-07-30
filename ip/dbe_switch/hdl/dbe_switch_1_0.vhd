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
  use siriushdl.pkg_sirius_axi_def.c_t_axi_mm_lite32_w_to_c_init;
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
    g_stats_bits           : natural;
    g_tod_bits             : natural;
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
    i_src_clk               : in  std_logic_vector(g_num_ing_ports-1 downto 0);
    i_src_rst               : in  std_logic_vector(g_num_ing_ports-1 downto 0);

    i_src_seg_bus_if        : in  seg_bus_if_record_array(g_num_ing_ports-1 downto 0);
    i_src_pkt_abort         : in  slv_array(g_num_ing_ports-1 downto 0);
    i_src_pkt_meta_valid    : in  std_logic_vector(g_num_ing_ports-1 downto 0);
    i_src_pkt_meta_stream_id: in  slv_array(g_num_ing_ports-1 downto 0)(c_pkt_attr_record_null.stream_id'range);

    -------------------------
    -- Dest Ethernet Clock/Reset
    -------------------------
    i_dest_clk               : in  std_logic_vector(g_num_egr_ports-1 downto 0);
    i_dest_rst               : in  std_logic_vector(g_num_egr_ports-1 downto 0);

    i_dest_port_ready        : in  std_logic_vector(g_num_egr_ports-1 downto 0);
    o_dest_seg_bus_if        : out seg_bus_if_record_array(g_num_egr_ports-1 downto 0)

  );
end entity dbe_switch_1_0;

architecture rtl of dbe_switch_1_0 is
  ---------------------------------------------------
  -- Functions
  ---------------------------------------------------
  function f_resize_slv(slv : std_logic_vector; size : natural) return std_logic_vector is
  begin
      return std_logic_vector(resize(unsigned(slv),size));
  end function;
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant c_seg_bus_width      : natural := i_src_seg_bus_if(0).data'length * i_src_seg_bus_if(0).data(0)'length;
  constant c_num_segs           : natural := i_src_seg_bus_if(0).data'length;
  constant c_num_segs_log       : natural := f_log2_ceil(c_num_segs);
  constant c_seg_width_bits     : natural := i_src_seg_bus_if(0).data(0)'length;
  constant c_eop_empty_bits     : natural := i_src_seg_bus_if(0).eop_empty(0)'length;
  constant c_max_ing_ports      : natural := 4;
  constant c_max_egr_ports      : natural := 4;

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  -- Ingress Port Cheby Regs
  -- AXI clock domain
  signal ing_port_lu_mode_axi              : slv_array(c_max_ing_ports-1 downto 0)(1 downto 0);
  signal ing_port_eth_stats_req_clear_axi  : std_logic_vector(c_max_ing_ports-1 downto 0);
  signal ing_port_eth_stats_req_sample_axi : std_logic_vector(c_max_ing_ports-1 downto 0);
  signal ing_port_eth_stats_req_done_axi   : std_logic_vector(c_max_ing_ports-1 downto 0);
  signal ing_port_eth_stats_pkts_axi       : slv_array(c_max_ing_ports-1 downto 0)(63 downto 0);
  signal ing_port_eth_stats_bytes_axi      : slv_array(c_max_ing_ports-1 downto 0)(63 downto 0);
  signal ing_port_eth_stats_tod_first_axi  : slv_array(c_max_ing_ports-1 downto 0)(63 downto 0);
  signal ing_port_eth_stats_tod_last_axi   : slv_array(c_max_ing_ports-1 downto 0)(63 downto 0);

  -- Egress Port Cheby Regs
  -- AXI clock domain
  signal egr_port_eth_stats_req_clear_axi  : std_logic_vector(c_max_egr_ports-1 downto 0);
  signal egr_port_eth_stats_req_sample_axi : std_logic_vector(c_max_egr_ports-1 downto 0);
  signal egr_port_eth_stats_req_done_axi   : std_logic_vector(c_max_egr_ports-1 downto 0);
  signal egr_port_eth_stats_pkts_axi       : slv_array(c_max_egr_ports-1 downto 0)(63 downto 0);
  signal egr_port_eth_stats_bytes_axi      : slv_array(c_max_egr_ports-1 downto 0)(63 downto 0);
  signal egr_port_eth_stats_tod_first_axi  : slv_array(c_max_egr_ports-1 downto 0)(63 downto 0);
  signal egr_port_eth_stats_tod_last_axi   : slv_array(c_max_egr_ports-1 downto 0)(63 downto 0);

  -- Ingrss Port LUT AXI
  signal lu_tbl_axi_c_to_w                 : t_array_axi_mm_lite32_c_to_w(3 downto 0);
  signal lu_tbl_axi_w_to_c                 : t_array_axi_mm_lite32_w_to_c(3 downto 0);

  signal tod_dest                          : unsigned(g_tod_bits-1 downto 0);

  -- Distribution Pipeline
  signal dist_pipe_seg_bus_input           : seg_bus_if_record_tensor(g_num_ing_ports-1 downto 0)(g_num_egr_ports-1 downto 0)(
                                              inframe(c_num_segs-1 downto 0),
                                              data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                              eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                             );
  signal dist_pipe_seg_bus_if              : seg_bus_if_record_tensor_pipe(g_num_ing_ports-1 downto 0)(g_dist_pipe_len-1 downto 0)(g_num_egr_ports-1 downto 0)(
                                              inframe(c_num_segs-1 downto 0),
                                              data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                              eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                             );
  signal dist_pipe_seg_bus_output          : seg_bus_if_record_tensor(g_num_ing_ports-1 downto 0)(g_num_egr_ports-1 downto 0)(
                                              inframe(c_num_segs-1 downto 0),
                                              data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                              eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                             );

begin
  axi_regs : entity siriushdl.dbe_switch_cheby_1_0
    port map(
      aclk                                          => i_axi_clk,
      areset_n                                      => not(i_axi_reset),

      awvalid                                       => i_axi_c_to_w.awvalid,
      awaddr                                        => std_logic_vector(i_axi_c_to_w.awaddr(10 downto 2)),
      awprot                                        => i_axi_c_to_w.awprot,
      wvalid                                        => i_axi_c_to_w.wvalid,
      wdata                                         => i_axi_c_to_w.wdata ,
      wstrb                                         => i_axi_c_to_w.wstrb ,
      bready                                        => i_axi_c_to_w.bready,
      arvalid                                       => i_axi_c_to_w.arvalid,
      araddr                                        => std_logic_vector(i_axi_c_to_w.araddr(10 downto 2)),
      arprot                                        => i_axi_c_to_w.arprot,
      rready                                        => i_axi_c_to_w.rready,

      awready                                       => o_axi_w_to_c.awready,
      wready                                        => o_axi_w_to_c.wready,
      bvalid                                        => o_axi_w_to_c.bvalid,
      bresp                                         => o_axi_w_to_c.bresp ,
      arready                                       => o_axi_w_to_c.arready,
      rvalid                                        => o_axi_w_to_c.rvalid,
      rdata                                         => o_axi_w_to_c.rdata ,
      rresp                                         => o_axi_w_to_c.rresp ,

      -- REG class_con
      ing_ports_0_class_con_lu_mode_o               => ing_port_lu_mode_axi(0),

      -- REG eth_stats_ctrl
      ing_ports_0_eth_stats_ctrl_stats_req_clear_o  => ing_port_eth_stats_req_clear_axi(0),
      ing_ports_0_eth_stats_ctrl_stats_req_sample_o => ing_port_eth_stats_req_sample_axi(0),

      -- REG eth_stats_status
      ing_ports_0_eth_stats_status_stats_req_done_i => ing_port_eth_stats_req_done_axi(0),

      -- REG eth_stats_pkts_lo
      ing_ports_0_eth_stats_pkts_lo_i               => ing_port_eth_stats_pkts_axi(0)(31 downto 0),

      -- REG eth_stats_pkts_hi
      ing_ports_0_eth_stats_pkts_hi_i               => ing_port_eth_stats_pkts_axi(0)(63 downto 32),

      -- REG eth_stats_bytes_lo
      ing_ports_0_eth_stats_bytes_lo_i              => ing_port_eth_stats_bytes_axi(0)(31 downto 0),

      -- REG eth_stats_bytes_hi
      ing_ports_0_eth_stats_bytes_hi_i              => ing_port_eth_stats_bytes_axi(0)(63 downto 32),

      -- REG eth_stats_tod_first_lo
      ing_ports_0_eth_stats_tod_first_lo_i          => ing_port_eth_stats_tod_first_axi(0)(31 downto 0),

      -- REG eth_stats_tod_first_hi
      ing_ports_0_eth_stats_tod_first_hi_i          => ing_port_eth_stats_tod_first_axi(0)(63 downto 32),

      -- REG eth_stats_tod_last_lo
      ing_ports_0_eth_stats_tod_last_lo_i           => ing_port_eth_stats_tod_last_axi(0)(31 downto 0),

      -- REG eth_stats_tod_last_hi
      ing_ports_0_eth_stats_tod_last_hi_i           => ing_port_eth_stats_tod_last_axi(0)(63 downto 32),

      -- REG class_con
      ing_ports_1_class_con_lu_mode_o               => ing_port_lu_mode_axi(1),

      -- REG eth_stats_ctrl
      ing_ports_1_eth_stats_ctrl_stats_req_clear_o  => ing_port_eth_stats_req_clear_axi(1),
      ing_ports_1_eth_stats_ctrl_stats_req_sample_o => ing_port_eth_stats_req_sample_axi(1),

      -- REG eth_stats_status
      ing_ports_1_eth_stats_status_stats_req_done_i => ing_port_eth_stats_req_done_axi(1),

      -- REG eth_stats_pkts_lo
      ing_ports_1_eth_stats_pkts_lo_i               => ing_port_eth_stats_pkts_axi(1)(31 downto 0),

      -- REG eth_stats_pkts_hi
      ing_ports_1_eth_stats_pkts_hi_i               => ing_port_eth_stats_pkts_axi(1)(63 downto 32),

      -- REG eth_stats_bytes_lo
      ing_ports_1_eth_stats_bytes_lo_i              => ing_port_eth_stats_bytes_axi(1)(31 downto 0),

      -- REG eth_stats_bytes_hi
      ing_ports_1_eth_stats_bytes_hi_i              => ing_port_eth_stats_bytes_axi(1)(63 downto 32),

      -- REG eth_stats_tod_first_lo
      ing_ports_1_eth_stats_tod_first_lo_i          => ing_port_eth_stats_tod_first_axi(1)(31 downto 0),

      -- REG eth_stats_tod_first_hi
      ing_ports_1_eth_stats_tod_first_hi_i          => ing_port_eth_stats_tod_first_axi(1)(63 downto 32),

      -- REG eth_stats_tod_last_lo
      ing_ports_1_eth_stats_tod_last_lo_i           => ing_port_eth_stats_tod_last_axi(1)(31 downto 0),

      -- REG eth_stats_tod_last_hi
      ing_ports_1_eth_stats_tod_last_hi_i           => ing_port_eth_stats_tod_last_axi(1)(63 downto 32),

      -- REG class_con
      ing_ports_2_class_con_lu_mode_o               => ing_port_lu_mode_axi(2),

      -- REG eth_stats_ctrl
      ing_ports_2_eth_stats_ctrl_stats_req_clear_o  => ing_port_eth_stats_req_clear_axi(2),
      ing_ports_2_eth_stats_ctrl_stats_req_sample_o => ing_port_eth_stats_req_sample_axi(2),

      -- REG eth_stats_status
      ing_ports_2_eth_stats_status_stats_req_done_i => ing_port_eth_stats_req_done_axi(2),

      -- REG eth_stats_pkts_lo
      ing_ports_2_eth_stats_pkts_lo_i               => ing_port_eth_stats_pkts_axi(2)(31 downto 0),

      -- REG eth_stats_pkts_hi
      ing_ports_2_eth_stats_pkts_hi_i               => ing_port_eth_stats_pkts_axi(2)(63 downto 32),

      -- REG eth_stats_bytes_lo
      ing_ports_2_eth_stats_bytes_lo_i              => ing_port_eth_stats_bytes_axi(2)(31 downto 0),

      -- REG eth_stats_bytes_hi
      ing_ports_2_eth_stats_bytes_hi_i              => ing_port_eth_stats_bytes_axi(2)(63 downto 32),

      -- REG eth_stats_tod_first_lo
      ing_ports_2_eth_stats_tod_first_lo_i          => ing_port_eth_stats_tod_first_axi(2)(31 downto 0),

      -- REG eth_stats_tod_first_hi
      ing_ports_2_eth_stats_tod_first_hi_i          => ing_port_eth_stats_tod_first_axi(2)(63 downto 32),

      -- REG eth_stats_tod_last_lo
      ing_ports_2_eth_stats_tod_last_lo_i           => ing_port_eth_stats_tod_last_axi(2)(31 downto 0),

      -- REG eth_stats_tod_last_hi
      ing_ports_2_eth_stats_tod_last_hi_i           => ing_port_eth_stats_tod_last_axi(2)(63 downto 32),

      -- REG class_con
      ing_ports_3_class_con_lu_mode_o               => ing_port_lu_mode_axi(3),

      -- REG eth_stats_ctrl
      ing_ports_3_eth_stats_ctrl_stats_req_clear_o  => ing_port_eth_stats_req_clear_axi(3),
      ing_ports_3_eth_stats_ctrl_stats_req_sample_o => ing_port_eth_stats_req_sample_axi(3),

      -- REG eth_stats_status
      ing_ports_3_eth_stats_status_stats_req_done_i => ing_port_eth_stats_req_done_axi(3),

      -- REG eth_stats_pkts_lo
      ing_ports_3_eth_stats_pkts_lo_i               => ing_port_eth_stats_pkts_axi(3)(31 downto 0),

      -- REG eth_stats_pkts_hi
      ing_ports_3_eth_stats_pkts_hi_i               => ing_port_eth_stats_pkts_axi(3)(63 downto 32),

      -- REG eth_stats_bytes_lo
      ing_ports_3_eth_stats_bytes_lo_i              => ing_port_eth_stats_bytes_axi(3)(31 downto 0),

      -- REG eth_stats_bytes_hi
      ing_ports_3_eth_stats_bytes_hi_i              => ing_port_eth_stats_bytes_axi(3)(63 downto 32),

      -- REG eth_stats_tod_first_lo
      ing_ports_3_eth_stats_tod_first_lo_i          => ing_port_eth_stats_tod_first_axi(3)(31 downto 0),

      -- REG eth_stats_tod_first_hi
      ing_ports_3_eth_stats_tod_first_hi_i          => ing_port_eth_stats_tod_first_axi(3)(63 downto 32),

      -- REG eth_stats_tod_last_lo
      ing_ports_3_eth_stats_tod_last_lo_i           => ing_port_eth_stats_tod_last_axi(3)(31 downto 0),

      -- REG eth_stats_tod_last_hi
      ing_ports_3_eth_stats_tod_last_hi_i           => ing_port_eth_stats_tod_last_axi(3)(63 downto 32),

      -- REG eth_stats_ctrl
      egr_ports_0_eth_stats_ctrl_stats_req_clear_o  => egr_port_eth_stats_req_clear_axi(0),
      egr_ports_0_eth_stats_ctrl_stats_req_sample_o => egr_port_eth_stats_req_sample_axi(0),

      -- REG eth_stats_status
      egr_ports_0_eth_stats_status_stats_req_done_i => egr_port_eth_stats_req_done_axi(0),

      -- REG eth_stats_pkts_lo
      egr_ports_0_eth_stats_pkts_lo_i               => egr_port_eth_stats_pkts_axi(0)(31 downto 0),

      -- REG eth_stats_pkts_hi
      egr_ports_0_eth_stats_pkts_hi_i               => egr_port_eth_stats_pkts_axi(0)(63 downto 32),

      -- REG eth_stats_bytes_lo
      egr_ports_0_eth_stats_bytes_lo_i              => egr_port_eth_stats_bytes_axi(0)(31 downto 0),

      -- REG eth_stats_bytes_hi
      egr_ports_0_eth_stats_bytes_hi_i              => egr_port_eth_stats_bytes_axi(0)(63 downto 32),

      -- REG eth_stats_tod_first_lo
      egr_ports_0_eth_stats_tod_first_lo_i          => egr_port_eth_stats_tod_first_axi(0)(31 downto 0),

      -- REG eth_stats_tod_first_hi
      egr_ports_0_eth_stats_tod_first_hi_i          => egr_port_eth_stats_tod_first_axi(0)(63 downto 32),

      -- REG eth_stats_tod_last_lo
      egr_ports_0_eth_stats_tod_last_lo_i           => egr_port_eth_stats_tod_last_axi(0)(31 downto 0),

      -- REG eth_stats_tod_last_hi
      egr_ports_0_eth_stats_tod_last_hi_i           => egr_port_eth_stats_tod_last_axi(0)(63 downto 32),

      -- REG eth_stats_ctrl
      egr_ports_1_eth_stats_ctrl_stats_req_clear_o  => egr_port_eth_stats_req_clear_axi(1),
      egr_ports_1_eth_stats_ctrl_stats_req_sample_o => egr_port_eth_stats_req_sample_axi(1),

      -- REG eth_stats_status
      egr_ports_1_eth_stats_status_stats_req_done_i => egr_port_eth_stats_req_done_axi(1),

      -- REG eth_stats_pkts_lo
      egr_ports_1_eth_stats_pkts_lo_i               => egr_port_eth_stats_pkts_axi(1)(31 downto 0),

      -- REG eth_stats_pkts_hi
      egr_ports_1_eth_stats_pkts_hi_i               => egr_port_eth_stats_pkts_axi(1)(63 downto 32),

      -- REG eth_stats_bytes_lo
      egr_ports_1_eth_stats_bytes_lo_i              => egr_port_eth_stats_bytes_axi(1)(31 downto 0),

      -- REG eth_stats_bytes_hi
      egr_ports_1_eth_stats_bytes_hi_i              => egr_port_eth_stats_bytes_axi(1)(63 downto 32),

      -- REG eth_stats_tod_first_lo
      egr_ports_1_eth_stats_tod_first_lo_i          => egr_port_eth_stats_tod_first_axi(1)(31 downto 0),

      -- REG eth_stats_tod_first_hi
      egr_ports_1_eth_stats_tod_first_hi_i          => egr_port_eth_stats_tod_first_axi(1)(63 downto 32),

      -- REG eth_stats_tod_last_lo
      egr_ports_1_eth_stats_tod_last_lo_i           => egr_port_eth_stats_tod_last_axi(1)(31 downto 0),

      -- REG eth_stats_tod_last_hi
      egr_ports_1_eth_stats_tod_last_hi_i           => egr_port_eth_stats_tod_last_axi(1)(63 downto 32),

      -- REG eth_stats_ctrl
      egr_ports_2_eth_stats_ctrl_stats_req_clear_o  => egr_port_eth_stats_req_clear_axi(2),
      egr_ports_2_eth_stats_ctrl_stats_req_sample_o => egr_port_eth_stats_req_sample_axi(2),

      -- REG eth_stats_status
      egr_ports_2_eth_stats_status_stats_req_done_i => egr_port_eth_stats_req_done_axi(2),

      -- REG eth_stats_pkts_lo
      egr_ports_2_eth_stats_pkts_lo_i               => egr_port_eth_stats_pkts_axi(2)(31 downto 0),

      -- REG eth_stats_pkts_hi
      egr_ports_2_eth_stats_pkts_hi_i               => egr_port_eth_stats_pkts_axi(2)(63 downto 32),

      -- REG eth_stats_bytes_lo
      egr_ports_2_eth_stats_bytes_lo_i              => egr_port_eth_stats_bytes_axi(2)(31 downto 0),

      -- REG eth_stats_bytes_hi
      egr_ports_2_eth_stats_bytes_hi_i              => egr_port_eth_stats_bytes_axi(2)(63 downto 32),

      -- REG eth_stats_tod_first_lo
      egr_ports_2_eth_stats_tod_first_lo_i          => egr_port_eth_stats_tod_first_axi(2)(31 downto 0),

      -- REG eth_stats_tod_first_hi
      egr_ports_2_eth_stats_tod_first_hi_i          => egr_port_eth_stats_tod_first_axi(2)(63 downto 32),

      -- REG eth_stats_tod_last_lo
      egr_ports_2_eth_stats_tod_last_lo_i           => egr_port_eth_stats_tod_last_axi(2)(31 downto 0),

      -- REG eth_stats_tod_last_hi
      egr_ports_2_eth_stats_tod_last_hi_i           => egr_port_eth_stats_tod_last_axi(2)(63 downto 32),

      -- REG eth_stats_ctrl
      egr_ports_3_eth_stats_ctrl_stats_req_clear_o  => egr_port_eth_stats_req_clear_axi(3),
      egr_ports_3_eth_stats_ctrl_stats_req_sample_o => egr_port_eth_stats_req_sample_axi(3),

      -- REG eth_stats_status
      egr_ports_3_eth_stats_status_stats_req_done_i => egr_port_eth_stats_req_done_axi(3),

      -- REG eth_stats_pkts_lo
      egr_ports_3_eth_stats_pkts_lo_i               => egr_port_eth_stats_pkts_axi(3)(31 downto 0),

      -- REG eth_stats_pkts_hi
      egr_ports_3_eth_stats_pkts_hi_i               => egr_port_eth_stats_pkts_axi(3)(63 downto 32),

      -- REG eth_stats_bytes_lo
      egr_ports_3_eth_stats_bytes_lo_i              => egr_port_eth_stats_bytes_axi(3)(31 downto 0),

      -- REG eth_stats_bytes_hi
      egr_ports_3_eth_stats_bytes_hi_i              => egr_port_eth_stats_bytes_axi(3)(63 downto 32),

      -- REG eth_stats_tod_first_lo
      egr_ports_3_eth_stats_tod_first_lo_i          => egr_port_eth_stats_tod_first_axi(3)(31 downto 0),

      -- REG eth_stats_tod_first_hi
      egr_ports_3_eth_stats_tod_first_hi_i          => egr_port_eth_stats_tod_first_axi(3)(63 downto 32),

      -- REG eth_stats_tod_last_lo
      egr_ports_3_eth_stats_tod_last_lo_i           => egr_port_eth_stats_tod_last_axi(3)(31 downto 0),

      -- REG eth_stats_tod_last_hi
      egr_ports_3_eth_stats_tod_last_hi_i           => egr_port_eth_stats_tod_last_axi(3)(63 downto 32),


      -- AXI-4 lite bus lu_config
      lu_tbls_0_lu_config_awvalid_o                 => lu_tbl_axi_c_to_w(0).awvalid,
      unsigned(lu_tbls_0_lu_config_awaddr_o)        => lu_tbl_axi_c_to_w(0).awaddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_0_lu_config_awprot_o                  => lu_tbl_axi_c_to_w(0).awprot,
      lu_tbls_0_lu_config_wvalid_o                  => lu_tbl_axi_c_to_w(0).wvalid,
      lu_tbls_0_lu_config_wdata_o                   => lu_tbl_axi_c_to_w(0).wdata ,
      lu_tbls_0_lu_config_wstrb_o                   => lu_tbl_axi_c_to_w(0).wstrb ,
      lu_tbls_0_lu_config_bready_o                  => lu_tbl_axi_c_to_w(0).bready,
      lu_tbls_0_lu_config_arvalid_o                 => lu_tbl_axi_c_to_w(0).arvalid,
      unsigned(lu_tbls_0_lu_config_araddr_o)        => lu_tbl_axi_c_to_w(0).araddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_0_lu_config_arprot_o                  => lu_tbl_axi_c_to_w(0).arprot,
      lu_tbls_0_lu_config_rready_o                  => lu_tbl_axi_c_to_w(0).rready,

      lu_tbls_0_lu_config_awready_i                 => lu_tbl_axi_w_to_c(0).awready,
      lu_tbls_0_lu_config_wready_i                  => lu_tbl_axi_w_to_c(0).wready,
      lu_tbls_0_lu_config_bvalid_i                  => lu_tbl_axi_w_to_c(0).bvalid,
      lu_tbls_0_lu_config_bresp_i                   => lu_tbl_axi_w_to_c(0).bresp ,
      lu_tbls_0_lu_config_arready_i                 => lu_tbl_axi_w_to_c(0).arready,
      lu_tbls_0_lu_config_rvalid_i                  => lu_tbl_axi_w_to_c(0).rvalid,
      lu_tbls_0_lu_config_rdata_i                   => lu_tbl_axi_w_to_c(0).rdata ,
      lu_tbls_0_lu_config_rresp_i                   => lu_tbl_axi_w_to_c(0).rresp ,

      lu_tbls_1_lu_config_awvalid_o                 => lu_tbl_axi_c_to_w(1).awvalid,
      unsigned(lu_tbls_1_lu_config_awaddr_o)        => lu_tbl_axi_c_to_w(1).awaddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_1_lu_config_awprot_o                  => lu_tbl_axi_c_to_w(1).awprot,
      lu_tbls_1_lu_config_wvalid_o                  => lu_tbl_axi_c_to_w(1).wvalid,
      lu_tbls_1_lu_config_wdata_o                   => lu_tbl_axi_c_to_w(1).wdata ,
      lu_tbls_1_lu_config_wstrb_o                   => lu_tbl_axi_c_to_w(1).wstrb ,
      lu_tbls_1_lu_config_bready_o                  => lu_tbl_axi_c_to_w(1).bready,
      lu_tbls_1_lu_config_arvalid_o                 => lu_tbl_axi_c_to_w(1).arvalid,
      unsigned(lu_tbls_1_lu_config_araddr_o)        => lu_tbl_axi_c_to_w(1).araddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_1_lu_config_arprot_o                  => lu_tbl_axi_c_to_w(1).arprot,
      lu_tbls_1_lu_config_rready_o                  => lu_tbl_axi_c_to_w(1).rready,

      lu_tbls_1_lu_config_awready_i                 => lu_tbl_axi_w_to_c(1).awready,
      lu_tbls_1_lu_config_wready_i                  => lu_tbl_axi_w_to_c(1).wready,
      lu_tbls_1_lu_config_bvalid_i                  => lu_tbl_axi_w_to_c(1).bvalid,
      lu_tbls_1_lu_config_bresp_i                   => lu_tbl_axi_w_to_c(1).bresp ,
      lu_tbls_1_lu_config_arready_i                 => lu_tbl_axi_w_to_c(1).arready,
      lu_tbls_1_lu_config_rvalid_i                  => lu_tbl_axi_w_to_c(1).rvalid,
      lu_tbls_1_lu_config_rdata_i                   => lu_tbl_axi_w_to_c(1).rdata ,
      lu_tbls_1_lu_config_rresp_i                   => lu_tbl_axi_w_to_c(1).rresp ,

      lu_tbls_2_lu_config_awvalid_o                 => lu_tbl_axi_c_to_w(2).awvalid,
      unsigned(lu_tbls_2_lu_config_awaddr_o)        => lu_tbl_axi_c_to_w(2).awaddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_2_lu_config_awprot_o                  => lu_tbl_axi_c_to_w(2).awprot,
      lu_tbls_2_lu_config_wvalid_o                  => lu_tbl_axi_c_to_w(2).wvalid,
      lu_tbls_2_lu_config_wdata_o                   => lu_tbl_axi_c_to_w(2).wdata ,
      lu_tbls_2_lu_config_wstrb_o                   => lu_tbl_axi_c_to_w(2).wstrb ,
      lu_tbls_2_lu_config_bready_o                  => lu_tbl_axi_c_to_w(2).bready,
      lu_tbls_2_lu_config_arvalid_o                 => lu_tbl_axi_c_to_w(2).arvalid,
      unsigned(lu_tbls_2_lu_config_araddr_o)        => lu_tbl_axi_c_to_w(2).araddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_2_lu_config_arprot_o                  => lu_tbl_axi_c_to_w(2).arprot,
      lu_tbls_2_lu_config_rready_o                  => lu_tbl_axi_c_to_w(2).rready,

      lu_tbls_2_lu_config_awready_i                 => lu_tbl_axi_w_to_c(2).awready,
      lu_tbls_2_lu_config_wready_i                  => lu_tbl_axi_w_to_c(2).wready,
      lu_tbls_2_lu_config_bvalid_i                  => lu_tbl_axi_w_to_c(2).bvalid,
      lu_tbls_2_lu_config_bresp_i                   => lu_tbl_axi_w_to_c(2).bresp ,
      lu_tbls_2_lu_config_arready_i                 => lu_tbl_axi_w_to_c(2).arready,
      lu_tbls_2_lu_config_rvalid_i                  => lu_tbl_axi_w_to_c(2).rvalid,
      lu_tbls_2_lu_config_rdata_i                   => lu_tbl_axi_w_to_c(2).rdata ,
      lu_tbls_2_lu_config_rresp_i                   => lu_tbl_axi_w_to_c(2).rresp ,

      lu_tbls_3_lu_config_awvalid_o                 => lu_tbl_axi_c_to_w(3).awvalid,
      unsigned(lu_tbls_3_lu_config_awaddr_o)        => lu_tbl_axi_c_to_w(3).awaddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_3_lu_config_awprot_o                  => lu_tbl_axi_c_to_w(3).awprot,
      lu_tbls_3_lu_config_wvalid_o                  => lu_tbl_axi_c_to_w(3).wvalid,
      lu_tbls_3_lu_config_wdata_o                   => lu_tbl_axi_c_to_w(3).wdata ,
      lu_tbls_3_lu_config_wstrb_o                   => lu_tbl_axi_c_to_w(3).wstrb ,
      lu_tbls_3_lu_config_bready_o                  => lu_tbl_axi_c_to_w(3).bready,
      lu_tbls_3_lu_config_arvalid_o                 => lu_tbl_axi_c_to_w(3).arvalid,
      unsigned(lu_tbls_3_lu_config_araddr_o)        => lu_tbl_axi_c_to_w(3).araddr(g_num_streams_log+2-1 downto 2),
      lu_tbls_3_lu_config_arprot_o                  => lu_tbl_axi_c_to_w(3).arprot,
      lu_tbls_3_lu_config_rready_o                  => lu_tbl_axi_c_to_w(3).rready,

      lu_tbls_3_lu_config_awready_i                 => lu_tbl_axi_w_to_c(3).awready,
      lu_tbls_3_lu_config_wready_i                  => lu_tbl_axi_w_to_c(3).wready,
      lu_tbls_3_lu_config_bvalid_i                  => lu_tbl_axi_w_to_c(3).bvalid,
      lu_tbls_3_lu_config_bresp_i                   => lu_tbl_axi_w_to_c(3).bresp ,
      lu_tbls_3_lu_config_arready_i                 => lu_tbl_axi_w_to_c(3).arready,
      lu_tbls_3_lu_config_rvalid_i                  => lu_tbl_axi_w_to_c(3).rvalid,
      lu_tbls_3_lu_config_rdata_i                   => lu_tbl_axi_w_to_c(3).rdata ,
      lu_tbls_3_lu_config_rresp_i                   => lu_tbl_axi_w_to_c(3).rresp

    );



  assert (g_num_ing_ports<=c_max_ing_ports) report "dbe_switch_1_0.vhd: Cheby regs only generated for up to 4 ingress ports!" severity failure;

  gen_max_ing_ports : for ing_port in c_max_ing_ports-1 downto 0 generate
  begin
    gen_reqd_ing_ports : if ing_port <= g_num_ing_ports-1 generate
      -- Ingress Port Cheby Regs
      -- AXI to Eth crossing
      signal   ing_port_lu_mode_eth                  : std_logic_vector(1 downto 0);
      signal   ing_port_eth_stats_req_clear_eth      : std_logic;
      signal   ing_port_eth_stats_req_sample_eth     : std_logic;
      constant c_ing_port_lu_mode_lsb                : natural := 0;
      constant c_ing_port_lu_mode_msb                : natural := c_ing_port_lu_mode_lsb + ing_port_lu_mode_eth'length-1;
      constant c_ing_port_eth_stats_req_clear_lsb    : natural := c_ing_port_lu_mode_msb + 1;
      constant c_ing_port_eth_stats_req_clear_msb    : natural := c_ing_port_eth_stats_req_clear_lsb; -- 1 bit
      constant c_ing_port_eth_stats_req_sample_lsb   : natural := c_ing_port_eth_stats_req_clear_msb + 1;
      constant c_ing_port_eth_stats_req_sample_msb   : natural := c_ing_port_eth_stats_req_sample_lsb; -- 1 bit
      constant c_ing_port_regs_cc_axi_to_eth_slv_len : natural := c_ing_port_eth_stats_req_sample_msb + 1;
      signal   ing_port_regs_cc_axi_to_eth_slv_axi   : std_logic_vector(c_ing_port_regs_cc_axi_to_eth_slv_len-1 downto 0);
      signal   ing_port_regs_cc_axi_to_eth_slv_eth   : std_logic_vector(c_ing_port_regs_cc_axi_to_eth_slv_len-1 downto 0);
      signal   axi_to_eth_req                        : std_logic;

      -- Eth to AXI crossing
      signal   ing_port_eth_stats_req_done_eth       : std_logic;
      signal   ing_port_eth_stats_pkts_eth           : unsigned(g_stats_bits-1 downto 0);
      signal   ing_port_eth_stats_bytes_eth          : unsigned(g_stats_bits-1 downto 0);
      signal   ing_port_eth_stats_tod_first_eth      : std_logic_vector(g_tod_bits-1 downto 0);
      signal   ing_port_eth_stats_tod_last_eth       : std_logic_vector(g_tod_bits-1 downto 0);
      constant c_ing_port_eth_stats_req_done_lsb     : natural := 0;
      constant c_ing_port_eth_stats_req_done_msb     : natural := c_ing_port_eth_stats_req_done_lsb; -- 1 bit
      constant c_ing_port_eth_stats_pkts_lsb         : natural := c_ing_port_eth_stats_req_done_msb+1;
      constant c_ing_port_eth_stats_pkts_msb         : natural := c_ing_port_eth_stats_pkts_lsb + ing_port_eth_stats_pkts_eth'length-1;
      constant c_ing_port_eth_stats_bytes_lsb        : natural := c_ing_port_eth_stats_pkts_msb + 1;
      constant c_ing_port_eth_stats_bytes_msb        : natural := c_ing_port_eth_stats_bytes_lsb +ing_port_eth_stats_bytes_eth'length-1;
      constant c_ing_port_eth_stats_tod_first_lsb    : natural := c_ing_port_eth_stats_bytes_msb + 1;
      constant c_ing_port_eth_stats_tod_first_msb    : natural := c_ing_port_eth_stats_tod_first_lsb + ing_port_eth_stats_tod_first_eth'length-1;
      constant c_ing_port_eth_stats_tod_last_lsb     : natural := c_ing_port_eth_stats_tod_first_msb + 1;
      constant c_ing_port_eth_stats_tod_last_msb     : natural := c_ing_port_eth_stats_tod_last_lsb + ing_port_eth_stats_tod_last_eth'length-1;
      constant c_ing_port_regs_cc_eth_to_axi_slv_len : natural := c_ing_port_eth_stats_tod_last_msb + 1;
      signal   ing_port_regs_cc_eth_to_axi_slv_axi   : std_logic_vector(c_ing_port_regs_cc_eth_to_axi_slv_len-1 downto 0);
      signal   ing_port_regs_cc_eth_to_axi_slv_eth   : std_logic_vector(c_ing_port_regs_cc_eth_to_axi_slv_len-1 downto 0);
      signal   eth_to_axi_req                        : std_logic;

      -- TOD
      signal tod_src                                 : unsigned(g_tod_bits-1 downto 0);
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
          i_eth_clk               => i_src_clk(ing_port),
          i_eth_rst               => i_src_rst(ing_port),

          -- Config
          i_lu_mode               => unsigned(ing_port_lu_mode_eth),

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

      -- Process Description:
      --  - Free-running counter based on the source eth clock to provide rudimentary TOD
      p_tod_src : process(i_src_clk(ing_port))
        procedure reset is
        begin
          tod_src <= (others=>'0');
        end procedure;
      begin
        if(i_src_clk(ing_port)'event and i_src_clk(ing_port)='1') then
          if(i_src_rst(ing_port)='1') then
            reset;
          else
            tod_src <= tod_src + 1;
          end if;
        end if;
      end process;

      ing_port_stats : entity siriushdl.eth_stats_1_0
        generic map(
          g_include_pkts  => true,
          g_include_bytes => true,
          g_include_tod   => true,
          g_stats_bits    => g_stats_bits,
          g_tod_bits      => g_tod_bits
        )
        port map(
          i_clk                    => i_src_clk(ing_port),
          i_rst                    => i_src_rst(ing_port),

          -- Control
          i_stats_req_clear        => ing_port_eth_stats_req_clear_eth,
          i_stats_req_sample       => ing_port_eth_stats_req_sample_eth,
          o_stats_req_done         => ing_port_eth_stats_req_done_eth,

          -- Source
          i_src_seg_bus_if         => i_src_seg_bus_if(ing_port),

          -- TOD
          i_tod                    => std_logic_vector(tod_src),

          -- Stats
          o_stats_pkts             => ing_port_eth_stats_pkts_eth,
          o_stats_bytes            => ing_port_eth_stats_bytes_eth,
          o_stats_tod_first        => ing_port_eth_stats_tod_first_eth,
          o_stats_tod_last         => ing_port_eth_stats_tod_last_eth

        );

      -- AXI to Ethernet
      ing_port_regs_cc_axi_to_eth_slv_axi(c_ing_port_lu_mode_msb downto c_ing_port_lu_mode_lsb) <= ing_port_lu_mode_axi(ing_port);
      ing_port_regs_cc_axi_to_eth_slv_axi(c_ing_port_eth_stats_req_clear_lsb)  <= ing_port_eth_stats_req_clear_axi(ing_port);
      ing_port_regs_cc_axi_to_eth_slv_axi(c_ing_port_eth_stats_req_sample_lsb) <= ing_port_eth_stats_req_sample_axi(ing_port);

      axi_to_eth_cc : entity siriushdl.cc_bus_ack_sync_1_0
        generic map(
          g_delay_valid_clkb_cycles     => 3,
          g_extra_pipe_regs             => 0,
          g_data_width                  => c_ing_port_regs_cc_axi_to_eth_slv_len
        )
        port map(
          i_clkA                        => i_axi_clk,
          i_reset_clkA                  => i_axi_reset,
          i_data_clkA                   => ing_port_regs_cc_axi_to_eth_slv_axi,
          i_data_valid_clkA             => axi_to_eth_req,
          o_data_ready_clkA             => axi_to_eth_req,
          o_data_ack_clkA               => open,

          i_clkB                        => i_src_clk(ing_port),
          i_reset_clkB                  => i_src_rst(ing_port),
          o_data                        => ing_port_regs_cc_axi_to_eth_slv_eth,
          o_data_valid                  => open
        );

      ing_port_lu_mode_eth              <= ing_port_regs_cc_axi_to_eth_slv_eth(c_ing_port_lu_mode_msb downto c_ing_port_lu_mode_lsb);
      ing_port_eth_stats_req_clear_eth  <= ing_port_regs_cc_axi_to_eth_slv_eth(c_ing_port_eth_stats_req_clear_lsb);
      ing_port_eth_stats_req_sample_eth <= ing_port_regs_cc_axi_to_eth_slv_eth(c_ing_port_eth_stats_req_sample_lsb);

      -- Ethernet to AXI
      ing_port_regs_cc_eth_to_axi_slv_eth(c_ing_port_eth_stats_req_done_lsb) <= ing_port_eth_stats_req_done_eth;
      ing_port_regs_cc_eth_to_axi_slv_eth(c_ing_port_eth_stats_pkts_msb downto c_ing_port_eth_stats_pkts_lsb)           <= std_logic_vector(ing_port_eth_stats_pkts_eth);
      ing_port_regs_cc_eth_to_axi_slv_eth(c_ing_port_eth_stats_bytes_msb downto c_ing_port_eth_stats_bytes_lsb)         <= std_logic_vector(ing_port_eth_stats_bytes_eth);
      ing_port_regs_cc_eth_to_axi_slv_eth(c_ing_port_eth_stats_tod_first_msb downto c_ing_port_eth_stats_tod_first_lsb) <= ing_port_eth_stats_tod_first_eth;
      ing_port_regs_cc_eth_to_axi_slv_eth(c_ing_port_eth_stats_tod_last_msb downto c_ing_port_eth_stats_tod_last_lsb)   <= ing_port_eth_stats_tod_last_eth;

      eth_to_axi_cc : entity siriushdl.cc_bus_ack_sync_1_0
        generic map(
          g_delay_valid_clkb_cycles     => 3,
          g_extra_pipe_regs             => 0,
          g_data_width                  => c_ing_port_regs_cc_eth_to_axi_slv_len
        )
        port map(
          i_clkA                        => i_src_clk(ing_port),
          i_reset_clkA                  => i_src_rst(ing_port),
          i_data_clkA                   => ing_port_regs_cc_eth_to_axi_slv_eth,
          i_data_valid_clkA             => eth_to_axi_req,
          o_data_ready_clkA             => eth_to_axi_req,
          o_data_ack_clkA               => open,

          i_clkB                        => i_axi_clk,
          i_reset_clkB                  => i_axi_reset,
          o_data                        => ing_port_regs_cc_eth_to_axi_slv_axi,
          o_data_valid                  => open
        );

      ing_port_eth_stats_req_done_axi(ing_port)  <= ing_port_regs_cc_eth_to_axi_slv_axi(c_ing_port_eth_stats_req_done_lsb);
      ing_port_eth_stats_pkts_axi(ing_port)      <= f_resize_slv(ing_port_regs_cc_eth_to_axi_slv_axi(c_ing_port_eth_stats_pkts_msb downto c_ing_port_eth_stats_pkts_lsb),ing_port_eth_stats_pkts_axi(ing_port)'length);
      ing_port_eth_stats_bytes_axi(ing_port)     <= f_resize_slv(ing_port_regs_cc_eth_to_axi_slv_axi(c_ing_port_eth_stats_bytes_msb downto c_ing_port_eth_stats_bytes_lsb),ing_port_eth_stats_bytes_axi(ing_port)'length);
      ing_port_eth_stats_tod_first_axi(ing_port) <= f_resize_slv(ing_port_regs_cc_eth_to_axi_slv_axi(c_ing_port_eth_stats_tod_first_msb downto c_ing_port_eth_stats_tod_first_lsb),ing_port_eth_stats_tod_first_axi(ing_port)'length);
      ing_port_eth_stats_tod_last_axi(ing_port)  <= f_resize_slv(ing_port_regs_cc_eth_to_axi_slv_axi(c_ing_port_eth_stats_tod_last_msb downto c_ing_port_eth_stats_tod_last_lsb),ing_port_eth_stats_tod_last_axi(ing_port)'length);

      gen_dist_pipe : if g_dist_pipe_len = 0 generate
      begin
        dist_pipe_seg_bus_output(ing_port) <= dist_pipe_seg_bus_input(ing_port);
      else generate
      begin
        p_dist_pipe : process(i_src_clk(ing_port))
        begin
          if(i_src_clk(ing_port)'event and i_src_clk(ing_port)='1') then
            dist_pipe_seg_bus_if(ing_port) <= dist_pipe_seg_bus_if(ing_port)(g_dist_pipe_len-2 downto 0) & dist_pipe_seg_bus_input(ing_port);
          end if;
        end process;

        dist_pipe_seg_bus_output(ing_port) <= dist_pipe_seg_bus_if(ing_port)(g_dist_pipe_len-1);
      end generate;
    else generate
      -- Assign ouptuts for AXI ports of unused ing_ports as these confuse the top-level cheby regs if undriven
      lu_tbl_axi_w_to_c(ing_port) <= c_t_axi_mm_lite32_w_to_c_init;
      ing_port_eth_stats_req_done_axi(ing_port)  <= '0';
      ing_port_eth_stats_pkts_axi(ing_port)      <= (others=>'0');
      ing_port_eth_stats_bytes_axi(ing_port)     <= (others=>'0');
      ing_port_eth_stats_tod_first_axi(ing_port) <= (others=>'0');
      ing_port_eth_stats_tod_last_axi(ing_port)  <= (others=>'0');
    end generate;

  end generate;


  assert (g_num_egr_ports<=c_max_egr_ports) report "dbe_switch_1_0.vhd: Cheby regs only generated for up to 4 egress ports!" severity failure;

  gen_max_egr_ports : for egr_port in c_max_egr_ports-1 downto 0 generate
  begin
    gen_reqd_egr_ports : if egr_port <= g_num_egr_ports-1 generate
      signal egress_port_src_clk_inputs : std_logic_vector(g_num_ing_ports-1 downto 0);
      signal egress_port_src_rst_inputs : std_logic_vector(g_num_ing_ports-1 downto 0);
      signal egress_port_seg_bus_inputs : seg_bus_if_record_array(g_num_ing_ports-1 downto 0)(
                                           inframe(c_num_segs-1 downto 0),
                                           data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                           eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                          );
      -- Egress Port Cheby Regs
      -- AXI to Eth crossegr
      signal   egr_port_lu_mode_eth                  : std_logic_vector(1 downto 0);
      signal   egr_port_eth_stats_req_clear_eth      : std_logic;
      signal   egr_port_eth_stats_req_sample_eth     : std_logic;
      constant c_egr_port_eth_stats_req_clear_lsb    : natural := 0;
      constant c_egr_port_eth_stats_req_clear_msb    : natural := c_egr_port_eth_stats_req_clear_lsb; -- 1 bit
      constant c_egr_port_eth_stats_req_sample_lsb   : natural := c_egr_port_eth_stats_req_clear_msb + 1;
      constant c_egr_port_eth_stats_req_sample_msb   : natural := c_egr_port_eth_stats_req_sample_lsb; -- 1 bit
      constant c_egr_port_regs_cc_axi_to_eth_slv_len : natural := c_egr_port_eth_stats_req_sample_msb + 1;
      signal   egr_port_regs_cc_axi_to_eth_slv_axi   : std_logic_vector(c_egr_port_regs_cc_axi_to_eth_slv_len-1 downto 0);
      signal   egr_port_regs_cc_axi_to_eth_slv_eth   : std_logic_vector(c_egr_port_regs_cc_axi_to_eth_slv_len-1 downto 0);
      signal   axi_to_eth_req                        : std_logic;

      -- Eth to AXI crossegr
      signal   egr_port_eth_stats_req_done_eth       : std_logic;
      signal   egr_port_eth_stats_pkts_eth           : unsigned(g_stats_bits-1 downto 0);
      signal   egr_port_eth_stats_bytes_eth          : unsigned(g_stats_bits-1 downto 0);
      signal   egr_port_eth_stats_tod_first_eth      : std_logic_vector(g_tod_bits-1 downto 0);
      signal   egr_port_eth_stats_tod_last_eth       : std_logic_vector(g_tod_bits-1 downto 0);
      constant c_egr_port_eth_stats_req_done_lsb     : natural := 0;
      constant c_egr_port_eth_stats_req_done_msb     : natural := c_egr_port_eth_stats_req_done_lsb; -- 1 bit
      constant c_egr_port_eth_stats_pkts_lsb         : natural := c_egr_port_eth_stats_req_done_msb + 1;
      constant c_egr_port_eth_stats_pkts_msb         : natural := c_egr_port_eth_stats_pkts_lsb + egr_port_eth_stats_pkts_eth'length-1;
      constant c_egr_port_eth_stats_bytes_lsb        : natural := c_egr_port_eth_stats_pkts_msb + 1;
      constant c_egr_port_eth_stats_bytes_msb        : natural := c_egr_port_eth_stats_bytes_lsb +egr_port_eth_stats_bytes_eth'length-1;
      constant c_egr_port_eth_stats_tod_first_lsb    : natural := c_egr_port_eth_stats_bytes_msb + 1;
      constant c_egr_port_eth_stats_tod_first_msb    : natural := c_egr_port_eth_stats_tod_first_lsb + egr_port_eth_stats_tod_first_eth'length-1;
      constant c_egr_port_eth_stats_tod_last_lsb     : natural := c_egr_port_eth_stats_tod_first_msb + 1;
      constant c_egr_port_eth_stats_tod_last_msb     : natural := c_egr_port_eth_stats_tod_last_lsb + egr_port_eth_stats_tod_last_eth'length-1;
      constant c_egr_port_regs_cc_eth_to_axi_slv_len : natural := c_egr_port_eth_stats_tod_last_msb + 1;
      signal   egr_port_regs_cc_eth_to_axi_slv_axi   : std_logic_vector(c_egr_port_regs_cc_eth_to_axi_slv_len-1 downto 0);
      signal   egr_port_regs_cc_eth_to_axi_slv_eth   : std_logic_vector(c_egr_port_regs_cc_eth_to_axi_slv_len-1 downto 0);
      signal   eth_to_axi_req                        : std_logic;

      -- Output
      signal egr_port_seg_bus_output                 : seg_bus_if_record(
                                                        inframe(c_num_segs-1 downto 0),
                                                        data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                                        eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                                       );
      -- TOD
      signal tod_dest                                : unsigned(g_tod_bits-1 downto 0);
    begin
      gen_egress_port_inputs : for ing_port in g_num_ing_ports-1 downto 0 generate
      begin
        egress_port_src_clk_inputs(ing_port) <= i_src_clk(ing_port);
        egress_port_src_rst_inputs(ing_port) <= i_src_rst(ing_port);
        egress_port_seg_bus_inputs(ing_port) <= dist_pipe_seg_bus_output(ing_port)(egr_port);
      end generate;

      egress_port : entity siriushdl.egress_port_1_0
        generic map(
          g_arst0_srst1          => '1',
          g_rst_act_lvl          => '1',
          g_num_srcs             => g_num_ing_ports,
          g_seg_bus_width        => c_seg_bus_width,
          g_num_segs             => c_num_segs,
          g_buffer_depth_bytes   => g_buffer_depth_bytes,
          g_max_frame_size_bytes => g_max_frame_size_bytes,
          g_min_frame_size_bytes => g_min_frame_size_bytes,
          g_async                => g_async
        )
        port map(
          ----------------------
          -- Source Interfaces
          ----------------------
          i_src_clk                  => egress_port_src_clk_inputs,
          i_src_arst                 => (others=>'0'),
          i_src_srst                 => egress_port_src_rst_inputs, 

          -- Source Segmented Buses
          i_src_seg_bus_if           => egress_port_seg_bus_inputs,
          i_src_pkt_abort            => (others=>(others=>'0')), -- for now

          -- Source Status
          i_src_buf_depth_max_clr    => (others=>'0'),
          o_src_buf_depth_max        => open,
          o_src_drop_event           => open,
          o_src_drop_cnt             => open,
          o_src_drop_2_sops          => open,
          o_src_drop_2_eops          => open,
          o_src_drop_congestion      => open,
          o_src_drop_abort           => open,
          o_src_sop_err              => open,
          o_src_eop_err              => open,
          o_src_req_overflow         => open,
          o_src_pkt_ram_overflow     => open,
          o_src_pkt_ram_underflow    => open,
          o_src_meta_fifo_overflow   => open,
          o_src_meta_fifo_underflow  => open,

          ----------------------
          -- Destination Interface
          ----------------------
          i_dest_clk                 => i_dest_clk(egr_port),
          i_dest_arst                => '0',
          i_dest_srst                => i_dest_rst(egr_port),

          -- Destination Segmented Bus
          i_dest_port_ready          => i_dest_port_ready(egr_port),
          o_dest_seg_bus_if          => egr_port_seg_bus_output,

          -- Destination Status
          o_dest_mux_err             => open

        );

      o_dest_seg_bus_if(egr_port) <= egr_port_seg_bus_output;

      -- Process Description:
      --  - Free-running counter based on the destination eth clock to provide rudimentary TOD
      p_tod_dest : process(i_dest_clk(egr_port))
        procedure reset is
        begin
          tod_dest <= (others=>'0');
        end procedure;
      begin
        if(i_dest_clk(egr_port)'event and i_dest_clk(egr_port)='1') then
          if(i_dest_rst(egr_port)='1') then
            reset;
          else
            tod_dest <= tod_dest + 1;
          end if;
        end if;
      end process;

      egr_port_stats : entity siriushdl.eth_stats_1_0
        generic map(
          g_include_pkts  => true,
          g_include_bytes => true,
          g_include_tod   => true,
          g_stats_bits    => g_stats_bits,
          g_tod_bits      => g_tod_bits
        )
        port map(
          i_clk                    => i_dest_clk(egr_port),
          i_rst                    => i_dest_rst(egr_port),

          -- Control
          i_stats_req_clear        => egr_port_eth_stats_req_clear_eth,
          i_stats_req_sample       => egr_port_eth_stats_req_sample_eth,
          o_stats_req_done         => egr_port_eth_stats_req_done_eth,

          -- Source
          i_src_seg_bus_if         => egr_port_seg_bus_output,

          -- TOD
          i_tod                    => std_logic_vector(tod_dest),

          -- Stats
          o_stats_pkts             => egr_port_eth_stats_pkts_eth,
          o_stats_bytes            => egr_port_eth_stats_bytes_eth,
          o_stats_tod_first        => egr_port_eth_stats_tod_first_eth,
          o_stats_tod_last         => egr_port_eth_stats_tod_last_eth

        );

      -- AXI to Ethernet
      egr_port_regs_cc_axi_to_eth_slv_axi(c_egr_port_eth_stats_req_clear_lsb)   <= egr_port_eth_stats_req_clear_axi(egr_port);
      egr_port_regs_cc_axi_to_eth_slv_axi(c_egr_port_eth_stats_req_sample_lsb) <= egr_port_eth_stats_req_sample_axi(egr_port);

      axi_to_eth_cc : entity siriushdl.cc_bus_ack_sync_1_0
        generic map(
          g_delay_valid_clkb_cycles     => 3,
          g_extra_pipe_regs             => 0,
          g_data_width                  => c_egr_port_regs_cc_axi_to_eth_slv_len
        )
        port map(
          i_clkA                        => i_axi_clk,
          i_reset_clkA                  => i_axi_reset,
          i_data_clkA                   => egr_port_regs_cc_axi_to_eth_slv_axi,
          i_data_valid_clkA             => axi_to_eth_req,
          o_data_ready_clkA             => axi_to_eth_req,
          o_data_ack_clkA               => open,

          i_clkB                        => i_dest_clk(egr_port),
          i_reset_clkB                  => i_dest_rst(egr_port),
          o_data                        => egr_port_regs_cc_axi_to_eth_slv_eth,
          o_data_valid                  => open
        );

      egr_port_eth_stats_req_clear_eth  <= egr_port_regs_cc_axi_to_eth_slv_eth(c_egr_port_eth_stats_req_clear_lsb);
      egr_port_eth_stats_req_sample_eth <= egr_port_regs_cc_axi_to_eth_slv_eth(c_egr_port_eth_stats_req_sample_lsb);

      -- Ethernet to AXI
      egr_port_regs_cc_eth_to_axi_slv_eth(c_egr_port_eth_stats_req_done_lsb) <= egr_port_eth_stats_req_done_eth;
      egr_port_regs_cc_eth_to_axi_slv_eth(c_egr_port_eth_stats_pkts_msb downto c_egr_port_eth_stats_pkts_lsb)           <= std_logic_vector(egr_port_eth_stats_pkts_eth);
      egr_port_regs_cc_eth_to_axi_slv_eth(c_egr_port_eth_stats_bytes_msb downto c_egr_port_eth_stats_bytes_lsb)         <= std_logic_vector(egr_port_eth_stats_bytes_eth);
      egr_port_regs_cc_eth_to_axi_slv_eth(c_egr_port_eth_stats_tod_first_msb downto c_egr_port_eth_stats_tod_first_lsb) <= egr_port_eth_stats_tod_first_eth;
      egr_port_regs_cc_eth_to_axi_slv_eth(c_egr_port_eth_stats_tod_last_msb downto c_egr_port_eth_stats_tod_last_lsb)   <= egr_port_eth_stats_tod_last_eth;

      eth_to_axi_cc : entity siriushdl.cc_bus_ack_sync_1_0
        generic map(
          g_delay_valid_clkb_cycles     => 3,
          g_extra_pipe_regs             => 0,
          g_data_width                  => c_egr_port_regs_cc_eth_to_axi_slv_len
        )
        port map(
          i_clkA                        => i_dest_clk(egr_port),
          i_reset_clkA                  => i_dest_rst(egr_port),
          i_data_clkA                   => egr_port_regs_cc_eth_to_axi_slv_eth,
          i_data_valid_clkA             => eth_to_axi_req,
          o_data_ready_clkA             => eth_to_axi_req,
          o_data_ack_clkA               => open,

          i_clkB                        => i_axi_clk,
          i_reset_clkB                  => i_axi_reset,
          o_data                        => egr_port_regs_cc_eth_to_axi_slv_axi,
          o_data_valid                  => open
        );

      egr_port_eth_stats_req_done_axi(egr_port)  <= egr_port_regs_cc_eth_to_axi_slv_axi(c_egr_port_eth_stats_req_done_lsb);
      egr_port_eth_stats_pkts_axi(egr_port)      <= f_resize_slv(egr_port_regs_cc_eth_to_axi_slv_axi(c_egr_port_eth_stats_pkts_msb downto c_egr_port_eth_stats_pkts_lsb),egr_port_eth_stats_pkts_axi(egr_port)'length);
      egr_port_eth_stats_bytes_axi(egr_port)     <= f_resize_slv(egr_port_regs_cc_eth_to_axi_slv_axi(c_egr_port_eth_stats_bytes_msb downto c_egr_port_eth_stats_bytes_lsb),egr_port_eth_stats_bytes_axi(egr_port)'length);
      egr_port_eth_stats_tod_first_axi(egr_port) <= f_resize_slv(egr_port_regs_cc_eth_to_axi_slv_axi(c_egr_port_eth_stats_tod_first_msb downto c_egr_port_eth_stats_tod_first_lsb),egr_port_eth_stats_tod_first_axi(egr_port)'length);
      egr_port_eth_stats_tod_last_axi(egr_port)  <= f_resize_slv(egr_port_regs_cc_eth_to_axi_slv_axi(c_egr_port_eth_stats_tod_last_msb downto c_egr_port_eth_stats_tod_last_lsb),egr_port_eth_stats_tod_last_axi(egr_port)'length);
    else generate
      -- Assign ouptuts for stats of unused egr_ports as these confuse the top-level cheby regs if undriven
      egr_port_eth_stats_pkts_axi(egr_port)      <= (others=>'0');
      egr_port_eth_stats_bytes_axi(egr_port)     <= (others=>'0');
      egr_port_eth_stats_tod_first_axi(egr_port) <= (others=>'0');
      egr_port_eth_stats_tod_last_axi(egr_port)  <= (others=>'0');
    end generate;
  end generate;
end architecture;