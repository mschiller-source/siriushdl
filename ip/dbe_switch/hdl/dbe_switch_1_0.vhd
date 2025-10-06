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
  use siriushdl.pkg_sirius_def.slv_tensor;
  use siriushdl.pkg_sirius_def.slv_tensor_pipe;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_c_to_w;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_w_to_c;
  use siriushdl.pkg_sirius_axi_def.c_t_axi_mm_lite32_w_to_c_init;
  use siriushdl.pkg_sirius_axi_def.t_array_axi_mm_lite32_c_to_w;
  use siriushdl.pkg_sirius_axi_def.t_array_axi_mm_lite32_w_to_c;

entity dbe_switch_1_0 is
  generic(
    g_num_ports            : natural;
    g_dist_pipe_len        : natural;
    g_allow_ing            : std_logic_vector;
    g_allow_hairpin        : std_logic_vector;
    g_allow_egr            : std_logic_vector;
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
    i_aximm_clk             : in  std_logic;
    i_aximm_reset           : in  std_logic;

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    i_aximm_c_to_w          : in  t_axi_mm_lite32_c_to_w;
    o_aximm_w_to_c          : out t_axi_mm_lite32_w_to_c;

    -------------------------
    -- Source Ethernet Clock/Reset
    -------------------------
    i_src_clk               : in  std_logic_vector(g_num_ports-1 downto 0);
    i_src_rst               : in  std_logic_vector(g_num_ports-1 downto 0);

    i_src_seg_bus_if        : in  seg_bus_if_record_array(g_num_ports-1 downto 0);
    i_src_pkt_abort         : in  slv_array(g_num_ports-1 downto 0);
    i_src_pkt_meta_valid    : in  std_logic_vector(g_num_ports-1 downto 0);
    i_src_pkt_meta_stream_id: in  slv_array(g_num_ports-1 downto 0)(c_pkt_attr_record_null.stream_id'range);

    -------------------------
    -- Dest Ethernet Clock/Reset
    -------------------------
    i_dest_clk               : in  std_logic_vector(g_num_ports-1 downto 0);
    i_dest_rst               : in  std_logic_vector(g_num_ports-1 downto 0);

    i_dest_port_ready        : in  std_logic_vector(g_num_ports-1 downto 0);
    o_dest_seg_bus_if        : out seg_bus_if_record_array(g_num_ports-1 downto 0)

  );
end entity dbe_switch_1_0;

architecture rtl of dbe_switch_1_0 is
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant c_seg_bus_width      : natural := i_src_seg_bus_if(0).data'length * i_src_seg_bus_if(0).data(0)'length;
  constant c_num_segs           : natural := i_src_seg_bus_if(0).data'length;
  constant c_num_segs_log       : natural := f_log2_ceil(c_num_segs); -- @suppress "Unused declaration"
  constant c_seg_width_bits     : natural := i_src_seg_bus_if(0).data(0)'length;
  constant c_eop_empty_bits     : natural := i_src_seg_bus_if(0).eop_empty(0)'length;
  constant c_max_ports          : natural := 4; -- If this changes from 4, the Cheby file must be addressed to add more ports
  constant c_max_ports_log      : natural := f_log2_ceil(c_max_ports);

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------

  -- AXI
  signal ing_ports_aximm_c_to_w   : t_array_axi_mm_lite32_c_to_w(c_max_ports-1 downto 0);
  signal ing_ports_aximm_w_to_c   : t_array_axi_mm_lite32_w_to_c(c_max_ports-1 downto 0);

  signal egr_ports_aximm_c_to_w   : t_array_axi_mm_lite32_c_to_w(c_max_ports-1 downto 0);
  signal egr_ports_aximm_w_to_c   : t_array_axi_mm_lite32_w_to_c(c_max_ports-1 downto 0);

  -- Regs
  signal allow_ing                : std_logic_vector(c_max_ports-1 downto 0);
  signal allow_hairpin            : std_logic_vector(c_max_ports-1 downto 0);
  signal allow_egr                : std_logic_vector(c_max_ports-1 downto 0);

  -- Distribution pipeline inputs
  signal dist_pipe_seg_bus_input                     : seg_bus_if_record_tensor(g_num_ports-1 downto 0)(g_num_ports-1 downto 0)(
                                                        inframe(c_num_segs-1 downto 0),
                                                        data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                                        eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                                       );
  signal dist_pipe_pkt_abort_input                   : slv_tensor(g_num_ports-1 downto 0)(g_num_ports-1 downto 0)(c_num_segs-1 downto 0);

  -- Distribution pipeline
  signal dist_pipe_seg_bus_if                        : seg_bus_if_record_tensor_pipe(g_num_ports-1 downto 0)(g_dist_pipe_len-1 downto 0)(g_num_ports-1 downto 0)(
                                                        inframe(c_num_segs-1 downto 0),
                                                        data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                                        eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                                       );
  signal dist_pipe_pkt_abort                         : slv_tensor_pipe(g_num_ports-1 downto 0)(g_dist_pipe_len-1 downto 0)(g_num_ports-1 downto 0)(c_num_segs-1 downto 0);
  
  -- Distribution pipeline outputs
  signal dist_pipe_seg_bus_output                    : seg_bus_if_record_tensor(c_max_ports-1 downto 0)(g_num_ports-1 downto 0)(
                                                        inframe(c_num_segs-1 downto 0),
                                                        data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                                        eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                                       );
  signal dist_pipe_pkt_abort_output                  : slv_tensor(g_num_ports-1 downto 0)(g_num_ports-1 downto 0)(c_num_segs-1 downto 0);

begin
  axi_regs : entity siriushdl.dbe_switch_cheby_1_0
    port map(
      aclk                                          => i_aximm_clk,
      areset_n                                      => not(i_aximm_reset),

      awvalid                                       => i_aximm_c_to_w.awvalid,
      awaddr                                        => std_logic_vector(i_aximm_c_to_w.awaddr(12 downto 2)),
      awprot                                        => i_aximm_c_to_w.awprot,
      wvalid                                        => i_aximm_c_to_w.wvalid,
      wdata                                         => i_aximm_c_to_w.wdata ,
      wstrb                                         => i_aximm_c_to_w.wstrb ,
      bready                                        => i_aximm_c_to_w.bready,
      arvalid                                       => i_aximm_c_to_w.arvalid,
      araddr                                        => std_logic_vector(i_aximm_c_to_w.araddr(12 downto 2)),
      arprot                                        => i_aximm_c_to_w.arprot,
      rready                                        => i_aximm_c_to_w.rready,

      awready                                       => o_aximm_w_to_c.awready,
      wready                                        => o_aximm_w_to_c.wready,
      bvalid                                        => o_aximm_w_to_c.bvalid,
      bresp                                         => o_aximm_w_to_c.bresp ,
      arready                                       => o_aximm_w_to_c.arready,
      rvalid                                        => o_aximm_w_to_c.rvalid,
      rdata                                         => o_aximm_w_to_c.rdata ,
      rresp                                         => o_aximm_w_to_c.rresp ,

      -- REG switch_config
      switch_config_num_ports_i                     => std_logic_vector(to_unsigned(g_num_ports,c_max_ports_log+1)), -- Sigasi doesn't evaluate functions to resolve a constant value? @suppress "Incorrect array size in assignment: expected (<3>) but was (<c_max_ports_log + 1>)"
      switch_config_ing_allowed_i                   => allow_ing(c_max_ports-1 downto 0),
      switch_config_egr_allowed_i                   => allow_egr(c_max_ports-1 downto 0),
      switch_config_hairpin_allowed_i               => allow_hairpin(c_max_ports-1 downto 0),
      switch_config_num_streams_i                   => std_logic_vector(to_unsigned(2**g_num_streams_log,8)),

      -- AXI-4 lite bus ing_port
      ing_ports_0_ing_port_awvalid_o                => ing_ports_aximm_c_to_w(0).awvalid,
      unsigned(ing_ports_0_ing_port_awaddr_o)       => ing_ports_aximm_c_to_w(0).awaddr(8 downto 2),
      ing_ports_0_ing_port_awprot_o                 => ing_ports_aximm_c_to_w(0).awprot,
      ing_ports_0_ing_port_wvalid_o                 => ing_ports_aximm_c_to_w(0).wvalid,
      ing_ports_0_ing_port_wdata_o                  => ing_ports_aximm_c_to_w(0).wdata ,
      ing_ports_0_ing_port_wstrb_o                  => ing_ports_aximm_c_to_w(0).wstrb ,
      ing_ports_0_ing_port_bready_o                 => ing_ports_aximm_c_to_w(0).bready,
      ing_ports_0_ing_port_arvalid_o                => ing_ports_aximm_c_to_w(0).arvalid,
      unsigned(ing_ports_0_ing_port_araddr_o)       => ing_ports_aximm_c_to_w(0).araddr(8 downto 2),
      ing_ports_0_ing_port_arprot_o                 => ing_ports_aximm_c_to_w(0).arprot,
      ing_ports_0_ing_port_rready_o                 => ing_ports_aximm_c_to_w(0).rready,

      ing_ports_0_ing_port_awready_i                => ing_ports_aximm_w_to_c(0).awready,
      ing_ports_0_ing_port_wready_i                 => ing_ports_aximm_w_to_c(0).wready,
      ing_ports_0_ing_port_bvalid_i                 => ing_ports_aximm_w_to_c(0).bvalid,
      ing_ports_0_ing_port_bresp_i                  => ing_ports_aximm_w_to_c(0).bresp ,
      ing_ports_0_ing_port_arready_i                => ing_ports_aximm_w_to_c(0).arready,
      ing_ports_0_ing_port_rvalid_i                 => ing_ports_aximm_w_to_c(0).rvalid,
      ing_ports_0_ing_port_rdata_i                  => ing_ports_aximm_w_to_c(0).rdata ,
      ing_ports_0_ing_port_rresp_i                  => ing_ports_aximm_w_to_c(0).rresp ,

      -- AXI-4 lite bus ing_port
      ing_ports_1_ing_port_awvalid_o                => ing_ports_aximm_c_to_w(1).awvalid,
      unsigned(ing_ports_1_ing_port_awaddr_o)       => ing_ports_aximm_c_to_w(1).awaddr(8 downto 2),
      ing_ports_1_ing_port_awprot_o                 => ing_ports_aximm_c_to_w(1).awprot,
      ing_ports_1_ing_port_wvalid_o                 => ing_ports_aximm_c_to_w(1).wvalid,
      ing_ports_1_ing_port_wdata_o                  => ing_ports_aximm_c_to_w(1).wdata ,
      ing_ports_1_ing_port_wstrb_o                  => ing_ports_aximm_c_to_w(1).wstrb ,
      ing_ports_1_ing_port_bready_o                 => ing_ports_aximm_c_to_w(1).bready,
      ing_ports_1_ing_port_arvalid_o                => ing_ports_aximm_c_to_w(1).arvalid,
      unsigned(ing_ports_1_ing_port_araddr_o)       => ing_ports_aximm_c_to_w(1).araddr(8 downto 2),
      ing_ports_1_ing_port_arprot_o                 => ing_ports_aximm_c_to_w(1).arprot,
      ing_ports_1_ing_port_rready_o                 => ing_ports_aximm_c_to_w(1).rready,

      ing_ports_1_ing_port_awready_i                => ing_ports_aximm_w_to_c(1).awready,
      ing_ports_1_ing_port_wready_i                 => ing_ports_aximm_w_to_c(1).wready,
      ing_ports_1_ing_port_bvalid_i                 => ing_ports_aximm_w_to_c(1).bvalid,
      ing_ports_1_ing_port_bresp_i                  => ing_ports_aximm_w_to_c(1).bresp ,
      ing_ports_1_ing_port_arready_i                => ing_ports_aximm_w_to_c(1).arready,
      ing_ports_1_ing_port_rvalid_i                 => ing_ports_aximm_w_to_c(1).rvalid,
      ing_ports_1_ing_port_rdata_i                  => ing_ports_aximm_w_to_c(1).rdata ,
      ing_ports_1_ing_port_rresp_i                  => ing_ports_aximm_w_to_c(1).rresp ,

      -- AXI-4 lite bus ing_port
      ing_ports_2_ing_port_awvalid_o                => ing_ports_aximm_c_to_w(2).awvalid,
      unsigned(ing_ports_2_ing_port_awaddr_o)       => ing_ports_aximm_c_to_w(2).awaddr(8 downto 2),
      ing_ports_2_ing_port_awprot_o                 => ing_ports_aximm_c_to_w(2).awprot,
      ing_ports_2_ing_port_wvalid_o                 => ing_ports_aximm_c_to_w(2).wvalid,
      ing_ports_2_ing_port_wdata_o                  => ing_ports_aximm_c_to_w(2).wdata ,
      ing_ports_2_ing_port_wstrb_o                  => ing_ports_aximm_c_to_w(2).wstrb ,
      ing_ports_2_ing_port_bready_o                 => ing_ports_aximm_c_to_w(2).bready,
      ing_ports_2_ing_port_arvalid_o                => ing_ports_aximm_c_to_w(2).arvalid,
      unsigned(ing_ports_2_ing_port_araddr_o)       => ing_ports_aximm_c_to_w(2).araddr(8 downto 2),
      ing_ports_2_ing_port_arprot_o                 => ing_ports_aximm_c_to_w(2).arprot,
      ing_ports_2_ing_port_rready_o                 => ing_ports_aximm_c_to_w(2).rready,

      ing_ports_2_ing_port_awready_i                => ing_ports_aximm_w_to_c(2).awready,
      ing_ports_2_ing_port_wready_i                 => ing_ports_aximm_w_to_c(2).wready,
      ing_ports_2_ing_port_bvalid_i                 => ing_ports_aximm_w_to_c(2).bvalid,
      ing_ports_2_ing_port_bresp_i                  => ing_ports_aximm_w_to_c(2).bresp ,
      ing_ports_2_ing_port_arready_i                => ing_ports_aximm_w_to_c(2).arready,
      ing_ports_2_ing_port_rvalid_i                 => ing_ports_aximm_w_to_c(2).rvalid,
      ing_ports_2_ing_port_rdata_i                  => ing_ports_aximm_w_to_c(2).rdata ,
      ing_ports_2_ing_port_rresp_i                  => ing_ports_aximm_w_to_c(2).rresp ,

      -- AXI-4 lite bus ing_port
      ing_ports_3_ing_port_awvalid_o                => ing_ports_aximm_c_to_w(3).awvalid,
      unsigned(ing_ports_3_ing_port_awaddr_o)       => ing_ports_aximm_c_to_w(3).awaddr(8 downto 2),
      ing_ports_3_ing_port_awprot_o                 => ing_ports_aximm_c_to_w(3).awprot,
      ing_ports_3_ing_port_wvalid_o                 => ing_ports_aximm_c_to_w(3).wvalid,
      ing_ports_3_ing_port_wdata_o                  => ing_ports_aximm_c_to_w(3).wdata ,
      ing_ports_3_ing_port_wstrb_o                  => ing_ports_aximm_c_to_w(3).wstrb ,
      ing_ports_3_ing_port_bready_o                 => ing_ports_aximm_c_to_w(3).bready,
      ing_ports_3_ing_port_arvalid_o                => ing_ports_aximm_c_to_w(3).arvalid,
      unsigned(ing_ports_3_ing_port_araddr_o)       => ing_ports_aximm_c_to_w(3).araddr(8 downto 2),
      ing_ports_3_ing_port_arprot_o                 => ing_ports_aximm_c_to_w(3).arprot,
      ing_ports_3_ing_port_rready_o                 => ing_ports_aximm_c_to_w(3).rready,

      ing_ports_3_ing_port_awready_i                => ing_ports_aximm_w_to_c(3).awready,
      ing_ports_3_ing_port_wready_i                 => ing_ports_aximm_w_to_c(3).wready,
      ing_ports_3_ing_port_bvalid_i                 => ing_ports_aximm_w_to_c(3).bvalid,
      ing_ports_3_ing_port_bresp_i                  => ing_ports_aximm_w_to_c(3).bresp ,
      ing_ports_3_ing_port_arready_i                => ing_ports_aximm_w_to_c(3).arready,
      ing_ports_3_ing_port_rvalid_i                 => ing_ports_aximm_w_to_c(3).rvalid,
      ing_ports_3_ing_port_rdata_i                  => ing_ports_aximm_w_to_c(3).rdata ,
      ing_ports_3_ing_port_rresp_i                  => ing_ports_aximm_w_to_c(3).rresp ,

      -- AXI-4 lite bus egr_port
      egr_ports_0_egr_port_awvalid_o                => egr_ports_aximm_c_to_w(0).awvalid,
      unsigned(egr_ports_0_egr_port_awaddr_o)       => egr_ports_aximm_c_to_w(0).awaddr(6 downto 2),
      egr_ports_0_egr_port_awprot_o                 => egr_ports_aximm_c_to_w(0).awprot,
      egr_ports_0_egr_port_wvalid_o                 => egr_ports_aximm_c_to_w(0).wvalid,
      egr_ports_0_egr_port_wdata_o                  => egr_ports_aximm_c_to_w(0).wdata ,
      egr_ports_0_egr_port_wstrb_o                  => egr_ports_aximm_c_to_w(0).wstrb ,
      egr_ports_0_egr_port_bready_o                 => egr_ports_aximm_c_to_w(0).bready,
      egr_ports_0_egr_port_arvalid_o                => egr_ports_aximm_c_to_w(0).arvalid,
      unsigned(egr_ports_0_egr_port_araddr_o)       => egr_ports_aximm_c_to_w(0).araddr(6 downto 2),
      egr_ports_0_egr_port_arprot_o                 => egr_ports_aximm_c_to_w(0).arprot,
      egr_ports_0_egr_port_rready_o                 => egr_ports_aximm_c_to_w(0).rready,

      egr_ports_0_egr_port_awready_i                => egr_ports_aximm_w_to_c(0).awready,
      egr_ports_0_egr_port_wready_i                 => egr_ports_aximm_w_to_c(0).wready,
      egr_ports_0_egr_port_bvalid_i                 => egr_ports_aximm_w_to_c(0).bvalid,
      egr_ports_0_egr_port_bresp_i                  => egr_ports_aximm_w_to_c(0).bresp ,
      egr_ports_0_egr_port_arready_i                => egr_ports_aximm_w_to_c(0).arready,
      egr_ports_0_egr_port_rvalid_i                 => egr_ports_aximm_w_to_c(0).rvalid,
      egr_ports_0_egr_port_rdata_i                  => egr_ports_aximm_w_to_c(0).rdata ,
      egr_ports_0_egr_port_rresp_i                  => egr_ports_aximm_w_to_c(0).rresp ,

      -- AXI-4 lite bus egr_port
      egr_ports_1_egr_port_awvalid_o                => egr_ports_aximm_c_to_w(1).awvalid,
      unsigned(egr_ports_1_egr_port_awaddr_o)       => egr_ports_aximm_c_to_w(1).awaddr(6 downto 2),
      egr_ports_1_egr_port_awprot_o                 => egr_ports_aximm_c_to_w(1).awprot,
      egr_ports_1_egr_port_wvalid_o                 => egr_ports_aximm_c_to_w(1).wvalid,
      egr_ports_1_egr_port_wdata_o                  => egr_ports_aximm_c_to_w(1).wdata ,
      egr_ports_1_egr_port_wstrb_o                  => egr_ports_aximm_c_to_w(1).wstrb ,
      egr_ports_1_egr_port_bready_o                 => egr_ports_aximm_c_to_w(1).bready,
      egr_ports_1_egr_port_arvalid_o                => egr_ports_aximm_c_to_w(1).arvalid,
      unsigned(egr_ports_1_egr_port_araddr_o)       => egr_ports_aximm_c_to_w(1).araddr(6 downto 2),
      egr_ports_1_egr_port_arprot_o                 => egr_ports_aximm_c_to_w(1).arprot,
      egr_ports_1_egr_port_rready_o                 => egr_ports_aximm_c_to_w(1).rready,

      egr_ports_1_egr_port_awready_i                => egr_ports_aximm_w_to_c(1).awready,
      egr_ports_1_egr_port_wready_i                 => egr_ports_aximm_w_to_c(1).wready,
      egr_ports_1_egr_port_bvalid_i                 => egr_ports_aximm_w_to_c(1).bvalid,
      egr_ports_1_egr_port_bresp_i                  => egr_ports_aximm_w_to_c(1).bresp ,
      egr_ports_1_egr_port_arready_i                => egr_ports_aximm_w_to_c(1).arready,
      egr_ports_1_egr_port_rvalid_i                 => egr_ports_aximm_w_to_c(1).rvalid,
      egr_ports_1_egr_port_rdata_i                  => egr_ports_aximm_w_to_c(1).rdata ,
      egr_ports_1_egr_port_rresp_i                  => egr_ports_aximm_w_to_c(1).rresp ,

      -- AXI-4 lite bus egr_port
      egr_ports_2_egr_port_awvalid_o                => egr_ports_aximm_c_to_w(2).awvalid,
      unsigned(egr_ports_2_egr_port_awaddr_o)       => egr_ports_aximm_c_to_w(2).awaddr(6 downto 2),
      egr_ports_2_egr_port_awprot_o                 => egr_ports_aximm_c_to_w(2).awprot,
      egr_ports_2_egr_port_wvalid_o                 => egr_ports_aximm_c_to_w(2).wvalid,
      egr_ports_2_egr_port_wdata_o                  => egr_ports_aximm_c_to_w(2).wdata ,
      egr_ports_2_egr_port_wstrb_o                  => egr_ports_aximm_c_to_w(2).wstrb ,
      egr_ports_2_egr_port_bready_o                 => egr_ports_aximm_c_to_w(2).bready,
      egr_ports_2_egr_port_arvalid_o                => egr_ports_aximm_c_to_w(2).arvalid,
      unsigned(egr_ports_2_egr_port_araddr_o)       => egr_ports_aximm_c_to_w(2).araddr(6 downto 2),
      egr_ports_2_egr_port_arprot_o                 => egr_ports_aximm_c_to_w(2).arprot,
      egr_ports_2_egr_port_rready_o                 => egr_ports_aximm_c_to_w(2).rready,

      egr_ports_2_egr_port_awready_i                => egr_ports_aximm_w_to_c(2).awready,
      egr_ports_2_egr_port_wready_i                 => egr_ports_aximm_w_to_c(2).wready,
      egr_ports_2_egr_port_bvalid_i                 => egr_ports_aximm_w_to_c(2).bvalid,
      egr_ports_2_egr_port_bresp_i                  => egr_ports_aximm_w_to_c(2).bresp ,
      egr_ports_2_egr_port_arready_i                => egr_ports_aximm_w_to_c(2).arready,
      egr_ports_2_egr_port_rvalid_i                 => egr_ports_aximm_w_to_c(2).rvalid,
      egr_ports_2_egr_port_rdata_i                  => egr_ports_aximm_w_to_c(2).rdata ,
      egr_ports_2_egr_port_rresp_i                  => egr_ports_aximm_w_to_c(2).rresp ,

      -- AXI-4 lite bus egr_port
      egr_ports_3_egr_port_awvalid_o                => egr_ports_aximm_c_to_w(3).awvalid,
      unsigned(egr_ports_3_egr_port_awaddr_o)       => egr_ports_aximm_c_to_w(3).awaddr(6 downto 2),
      egr_ports_3_egr_port_awprot_o                 => egr_ports_aximm_c_to_w(3).awprot,
      egr_ports_3_egr_port_wvalid_o                 => egr_ports_aximm_c_to_w(3).wvalid,
      egr_ports_3_egr_port_wdata_o                  => egr_ports_aximm_c_to_w(3).wdata ,
      egr_ports_3_egr_port_wstrb_o                  => egr_ports_aximm_c_to_w(3).wstrb ,
      egr_ports_3_egr_port_bready_o                 => egr_ports_aximm_c_to_w(3).bready,
      egr_ports_3_egr_port_arvalid_o                => egr_ports_aximm_c_to_w(3).arvalid,
      unsigned(egr_ports_3_egr_port_araddr_o)       => egr_ports_aximm_c_to_w(3).araddr(6 downto 2),
      egr_ports_3_egr_port_arprot_o                 => egr_ports_aximm_c_to_w(3).arprot,
      egr_ports_3_egr_port_rready_o                 => egr_ports_aximm_c_to_w(3).rready,

      egr_ports_3_egr_port_awready_i                => egr_ports_aximm_w_to_c(3).awready,
      egr_ports_3_egr_port_wready_i                 => egr_ports_aximm_w_to_c(3).wready,
      egr_ports_3_egr_port_bvalid_i                 => egr_ports_aximm_w_to_c(3).bvalid,
      egr_ports_3_egr_port_bresp_i                  => egr_ports_aximm_w_to_c(3).bresp ,
      egr_ports_3_egr_port_arready_i                => egr_ports_aximm_w_to_c(3).arready,
      egr_ports_3_egr_port_rvalid_i                 => egr_ports_aximm_w_to_c(3).rvalid,
      egr_ports_3_egr_port_rdata_i                  => egr_ports_aximm_w_to_c(3).rdata ,
      egr_ports_3_egr_port_rresp_i                  => egr_ports_aximm_w_to_c(3).rresp

    );

  assert (g_num_ports<=c_max_ports) report "dbe_switch_1_0.vhd: Cheby regs only generated for up to 4 ingress ports!" severity failure;

  gen_max_ing_ports : for ing_port in c_max_ports-1 downto 0 generate
  begin
    gen_reqd_ing_ports : if (ing_port <= g_num_ports-1 and g_allow_ing(ing_port)='1') generate
    begin

      allow_ing(ing_port) <= g_allow_ing(ing_port);
      allow_hairpin(ing_port) <= g_allow_hairpin(ing_port);

      ingress_port : entity siriushdl.ingress_port_1_0
        generic map(
          g_port_id              => ing_port,
          g_num_egr_ports        => g_num_ports,
          g_allow_hairpin        => g_allow_hairpin(ing_port),
          g_allow_egr            => g_allow_egr,
          g_num_streams_log      => g_num_streams_log,
          g_max_frame_size_bytes => g_max_frame_size_bytes,
          g_min_frame_size_bytes => g_min_frame_size_bytes,
          g_stats_bits           => g_stats_bits,
          g_tod_bits             => g_tod_bits
        )
        port map(
          -------------------------
          -- AXI Clock/Reset
          -------------------------
          i_aximm_clk             => i_aximm_clk,
          i_aximm_reset           => i_aximm_reset,

          -- AXI IF (AXI clock domain)
          i_aximm_c_to_w          => ing_ports_aximm_c_to_w(ing_port),
          o_aximm_w_to_c          => ing_ports_aximm_w_to_c(ing_port),

          -------------------------
          -- Eth Clock/Reset
          -------------------------
          i_eth_clk               => i_src_clk(ing_port),
          i_eth_rst               => i_src_rst(ing_port),

          -- Source
          i_src_seg_bus_if         => i_src_seg_bus_if(ing_port),
          i_src_pkt_abort          => i_src_pkt_abort(ing_port),
          i_src_pkt_meta_valid     => i_src_pkt_meta_valid(ing_port),
          i_src_pkt_meta_stream_id => i_src_pkt_meta_stream_id(ing_port),

          -- Destination
          o_dest_seg_bus_if        => dist_pipe_seg_bus_input(ing_port),
          o_dest_pkt_abort         => dist_pipe_pkt_abort_input(ing_port),
          o_dest_pkt_attr_valid    => open,
          o_dest_pkt_attr          => open

        );

      gen_dist_pipe : if g_dist_pipe_len = 0 generate
      begin
        dist_pipe_seg_bus_output(ing_port) <= dist_pipe_seg_bus_input(ing_port);
        dist_pipe_pkt_abort_output(ing_port) <= dist_pipe_pkt_abort_input(ing_port);
      else generate
      begin
        p_dist_pipe : process(i_src_clk(ing_port))
        begin
          if(i_src_clk(ing_port)'event and i_src_clk(ing_port)='1') then
            dist_pipe_seg_bus_if(ing_port) <= dist_pipe_seg_bus_if(ing_port)(g_dist_pipe_len-2 downto 0) & dist_pipe_seg_bus_input(ing_port);
            dist_pipe_pkt_abort(ing_port) <= dist_pipe_pkt_abort(ing_port)(g_dist_pipe_len-2 downto 0) & dist_pipe_pkt_abort_input(ing_port);
          end if;
        end process;

        dist_pipe_seg_bus_output(ing_port) <= dist_pipe_seg_bus_if(ing_port)(g_dist_pipe_len-1);
        dist_pipe_pkt_abort_output(ing_port) <= dist_pipe_pkt_abort(ing_port)(g_dist_pipe_len-1);
      end generate;
    else generate
      allow_ing(ing_port) <= '0';
      allow_hairpin(ing_port) <= '0';

      -- Assign ouptuts for AXI ports of unused egr_ports as these confuse the top-level cheby regs if undriven
      ing_port_aximm_lb : entity siriushdl.aximm_bypass_1_0
        port map(
          -------------------------
          -- AXI Clock/Reset
          -------------------------
          i_axi_mm_clk              => i_aximm_clk,
          i_axi_mm_reset            => i_aximm_reset,
        
          -------------------------
          -- AXI IF (AXI clock domain)
          -------------------------
          i_axi_mm_c_to_w           => ing_ports_aximm_c_to_w(ing_port),
          o_axi_mm_w_to_c           => ing_ports_aximm_w_to_c(ing_port),
        
          i_axi_mm_fake_rd_data     => x"DEADC0DE"
        );

        gen_dist_pipe : for egr_port in g_num_ports-1 downto 0 generate
        begin
          dist_pipe_seg_bus_output(ing_port)(egr_port).valid     <= '0';
          dist_pipe_seg_bus_output(ing_port)(egr_port).inframe   <= (i_src_seg_bus_if(ing_port).inframe'range=>'0');
          dist_pipe_seg_bus_output(ing_port)(egr_port).data      <= (i_src_seg_bus_if(ing_port).data'range=>(i_src_seg_bus_if(ing_port).data(0)'range=>'0'));
          dist_pipe_seg_bus_output(ing_port)(egr_port).eop_empty <= (i_src_seg_bus_if(ing_port).eop_empty'range=>(i_src_seg_bus_if(ing_port).eop_empty(0)'range=>'0'));
        end generate;
    end generate;

  end generate;


  assert (g_num_ports<=c_max_ports) report "dbe_switch_1_0.vhd: Cheby regs only generated for up to 4 egress ports!" severity failure;

  gen_max_egr_ports : for egr_port in c_max_ports-1 downto 0 generate
  begin
    gen_reqd_egr_ports : if (egr_port <= g_num_ports-1 and g_allow_egr(egr_port)='1') generate
      signal egress_port_src_clk_inputs : std_logic_vector(g_num_ports-1 downto 0);
      signal egress_port_src_rst_inputs : std_logic_vector(g_num_ports-1 downto 0);
      signal egress_port_seg_bus_inputs : seg_bus_if_record_array(g_num_ports-1 downto 0)(
                                           inframe(c_num_segs-1 downto 0),
                                           data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                           eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                          );
      signal egress_port_pkt_abort_inputs : slv_array(g_num_ports-1 downto 0)(c_num_segs-1 downto 0);
      -- Output
      signal egr_port_seg_bus_output    : seg_bus_if_record(
                                           inframe(c_num_segs-1 downto 0),
                                           data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                           eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                          );
    begin
      allow_egr(egr_port) <= g_allow_egr(egr_port);

      gen_egress_port_inputs : for ing_port in g_num_ports-1 downto 0 generate
      begin
        egress_port_src_clk_inputs(ing_port)   <= i_src_clk(ing_port);
        egress_port_src_rst_inputs(ing_port)   <= i_src_rst(ing_port);
        egress_port_seg_bus_inputs(ing_port)   <= dist_pipe_seg_bus_output(ing_port)(egr_port);
        egress_port_pkt_abort_inputs(ing_port) <= dist_pipe_pkt_abort_output(ing_port)(egr_port);
      end generate;

      egress_port : entity siriushdl.egress_port_1_0
        generic map(
          g_arst0_srst1          => '1',
          g_rst_act_lvl          => '1',
          g_port_id              => egr_port,
          g_allow_ing            => g_allow_ing,
          g_allow_hairpin        => g_allow_hairpin(egr_port),
          g_num_srcs             => g_num_ports,
          g_seg_bus_width        => c_seg_bus_width,
          g_num_segs             => c_num_segs,
          g_buffer_depth_bytes   => g_buffer_depth_bytes,
          g_max_frame_size_bytes => g_max_frame_size_bytes,
          g_min_frame_size_bytes => g_min_frame_size_bytes,
          g_stats_bits           => g_stats_bits,
          g_tod_bits             => g_tod_bits,
          g_async                => g_async
        )
        port map(
          -------------------------
          -- AXI Clock/Reset
          -------------------------
          i_aximm_clk             => i_aximm_clk,
          i_aximm_reset           => i_aximm_reset,

          -- AXI IF (AXI clock domain)
          i_aximm_c_to_w          => egr_ports_aximm_c_to_w(egr_port),
          o_aximm_w_to_c          => egr_ports_aximm_w_to_c(egr_port),

          ----------------------
          -- Source Interfaces
          ----------------------
          i_src_clk               => egress_port_src_clk_inputs,
          i_src_arst              => (others=>'0'),
          i_src_srst              => egress_port_src_rst_inputs, 

          -- Source Segmented Buses
          i_src_seg_bus_if        => egress_port_seg_bus_inputs,
          i_src_pkt_abort         => egress_port_pkt_abort_inputs,

          ----------------------
          -- Destination Interface
          ----------------------
          i_dest_clk              => i_dest_clk(egr_port),
          i_dest_arst             => '0',
          i_dest_srst             => i_dest_rst(egr_port),

          -- Destination Segmented Bus
          i_dest_port_ready       => i_dest_port_ready(egr_port),
          o_dest_seg_bus_if       => egr_port_seg_bus_output

        );

      o_dest_seg_bus_if(egr_port) <= egr_port_seg_bus_output;

    else generate
    begin
      allow_egr(egr_port) <= '0';

      -- Assign ouptuts for AXI ports of unused egr_ports as these confuse the top-level cheby regs if undriven
      egr_port_aximm_lb : entity siriushdl.aximm_bypass_1_0
        port map(
          -------------------------
          -- AXI Clock/Reset
          -------------------------
          i_axi_mm_clk              => i_aximm_clk,
          i_axi_mm_reset            => i_aximm_reset,
        
          -------------------------
          -- AXI IF (AXI clock domain)
          -------------------------
          i_axi_mm_c_to_w           => egr_ports_aximm_c_to_w(egr_port),
          o_axi_mm_w_to_c           => egr_ports_aximm_w_to_c(egr_port),
        
          i_axi_mm_fake_rd_data     => x"DEADC0DE"
        );
    end generate;
  end generate;
end architecture;