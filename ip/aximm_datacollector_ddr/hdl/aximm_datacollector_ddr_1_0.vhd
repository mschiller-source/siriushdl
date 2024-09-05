--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  aximm_datacollector_ddr_1_0
-- Created by: Matthew Schiller
-- Created on: June 24, 2024
-- Description: Accepts messages generated from the input_processor's dbe_message_resize
-- Splits the I and Q component into seperate messages on their own AXI Streaming busses
-- Converts to AXI streaming 512, and finally transitions to what will be the DDR4 memory clock domain
-- Generates a Memory mapped datacollector into two seperate DDR4 memory banks
-- Provides a windowed (banked/paged) interface from an AXI-Full 32-bit Memory bus into both memory busses

--------------------------------------------------------------------------------
-- Copyright NRAO 6/18/2024
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
entity aximm_datacollector_ddr_1_0 is
  generic(
      g_iq_split_buffsize           : integer := 1024;
      g_iq_split_max_packet_size    : integer := 8192;
      g_ddr_address_width           : integer := 33
  );
  port(

      i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 625MHz

      -- inputs are assumed to have tstart! and are on dspclk
      -- and come from the input_processor
      i_inputmessage_axis           : in t_axi_s_c_to_w; 
      o_inputmessage_axis_tready    : out t_axi_s_w_to_c;
      
      -- Axi LITE Interface
      i_aximml_clk                  : in    std_logic;
      i_aximml_reset                : in    std_logic; -- positive asserted reset!
      i_aximml_c_to_w               : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
      o_aximml_w_to_c               : out   t_axi_mm_lite32_w_to_c;

      -- Host access port over AXIMM full to ARM processor (on aximml clock!)
      i_aximmf_c_to_w               : in  t_axi_mm_full_c_to_w(awaddr(31 downto 0), awid(3 downto 0), wdata(127 downto 0), wstrb(15 downto 0), araddr(31 downto 0), arid(3 downto 0));
      o_aximmf_w_to_c               : out t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(127 downto 0), rid(3 downto 0));


      -- Controller Ports (to/from downstream Workers)
      i_ddra_clock                  : in  std_logic;
      --DDR Memery Controller ports
      o_ddra_c_to_w                 : out  t_axi_mm_full_c_to_w(awaddr(g_ddr_address_width-1 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(g_ddr_address_width-1 downto 0), arid(3 downto 0));
      i_ddra_w_to_c                 : in t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));
      
      -- Controller Ports (to/from downstream Workers)
      i_ddrb_clock                  : in  std_logic;
      --DDR Memery Controller ports
      o_ddrb_c_to_w                 : out  t_axi_mm_full_c_to_w(awaddr(g_ddr_address_width-1 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(g_ddr_address_width-1 downto 0), arid(3 downto 0));
      i_ddrb_w_to_c                 : in t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0))


  );
end entity aximm_datacollector_ddr_1_0;

architecture aximm_datacollector_ddr_1_0_arch of aximm_datacollector_ddr_1_0 is

-- AXI Lite Fan Out Busses
signal reset_aximm_c_to_w               : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal reset_aximm_w_to_c               : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;
signal axis_2_mmI_c_to_w                : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal axis_2_mmQ_c_to_w                : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal axis_2_mmI_w_to_c                : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;
signal axis_2_mmQ_w_to_c                : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

signal HostBusAddressI                  : std_logic_vector(31 downto 0);
signal HostBusAddressQ                  : std_logic_vector(31 downto 0);



-- Resets for each clock domain
signal axi_host_reset                   : std_logic;
signal dsp_reset                        : std_logic;
signal ddra_reset                       : std_logic;
signal ddrb_reset                       : std_logic;

-- Errors for each clock Domain
signal error_dsp_clk                    : std_logic_vector(09 downto 00);
signal error_ddra_clock                 : std_logic_vector(01 downto 00);
signal error_ddrb_clock                 : std_logic_vector(01 downto 00);
signal error_axil                       : std_logic_vector(31 downto 00);

signal host_axi_busI_c_to_w             : t_axi_mm_full_c_to_w(awaddr(31 downto 0), awid(3 downto 0), wdata(127 downto 0), wstrb(15 downto 0), araddr(31 downto 0), arid(3 downto 0));
signal host_axi_busI_w_to_c             : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(127 downto 0), rid(3 downto 0));

signal host_axi_busQ_c_to_w             : t_axi_mm_full_c_to_w(awaddr(31 downto 0), awid(3 downto 0), wdata(127 downto 0), wstrb(15 downto 0), araddr(31 downto 0), arid(3 downto 0));
signal host_axi_busQ_w_to_c             : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(127 downto 0), rid(3 downto 0));


signal host64_axi_busI_c_to_w           : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(127 downto 0), wstrb(15 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal host64_axi_busI_w_to_c           : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(127 downto 0), rid(3 downto 0));

signal host64_axi_busQ_c_to_w           : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(127 downto 0), wstrb(15 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal host64_axi_busQ_w_to_c           : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(127 downto 0), rid(3 downto 0));


signal host64w_axi_busI_c_to_w          : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal host64w_axi_busI_w_to_c          : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));
signal host64w_axi_busQ_c_to_w          : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal host64w_axi_busQ_w_to_c          : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));


signal dc64w_axi_busI_c_to_w            : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal dc64w_axi_busI_w_to_c            : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));

signal dc64w_axi_busQ_c_to_w            : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal dc64w_axi_busQ_w_to_c            : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));


constant c_jesd_out_dlen                : integer := 512;
constant c_jesd_out_tstrb_len           : integer := integer(ceil(real(c_jesd_out_dlen)/8.0));
signal ddrI_message                     : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal ddrQ_message                     : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal ddrI_message_tready              : t_axi_s_w_to_c;
signal ddrQ_message_tready              : t_axi_s_w_to_c;
constant c_pipereset_delay              : integer_array(15 downto 0) := (others => 2);

signal host_xbar_in_c_to_w              : t_array_axi_mm_full_c_to_w(0 downto 0)(awaddr(31 downto 0), awid(3 downto 0), wdata(127 downto 0), wstrb(15 downto 0), araddr(31 downto 0), arid(3 downto 0));
signal host_xbar_in_w_to_c              : t_array_axi_mm_full_w_to_c(0 downto 0)(bid(3 downto 0), rdata(127 downto 0), rid(3 downto 0));

signal ddra_c_to_w                      : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal ddrb_c_to_w                      : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));

begin

aximm_reset_inst : entity siriushdl.aximm_reset_1_0
  generic map(
    g_pipereset         => c_pipereset_delay,
    g_num_reset_outputs => 4
  )
  port map(
    i_aximm_clk         => i_aximml_clk,
    i_aximm_reset       => i_aximml_reset,
    i_aximm_c_to_w      => reset_aximm_c_to_w,
    o_aximm_w_to_c      => reset_aximm_w_to_c,
    i_reset_clk(0)      => i_aximml_clk,
    i_reset_clk(1)      => i_dsp_clk,
    i_reset_clk(2)      => i_ddra_clock,
    i_reset_clk(3)      => i_ddrb_clock,

    o_reset(0)          => axi_host_reset,
    o_reset(1)          => dsp_reset,
    o_reset(2)          => ddra_reset,
    o_reset(3)          => ddrb_reset 
  );


axi_mm_cheby : entity work.aximm_datacollector_ddr_cheby_1_0
  port map(
    aclk                                      => i_aximml_clk,
    areset_n                                  => not(i_aximml_reset),
    awvalid                                   => i_aximml_c_to_w.awvalid,
    awready                                   => o_aximml_w_to_c.awready,
    awaddr                                    => std_logic_vector(i_aximml_c_to_w.awaddr(6 downto 2)),
    awprot                                    => i_aximml_c_to_w.awprot,
    wvalid                                    => i_aximml_c_to_w.wvalid,
    wready                                    => o_aximml_w_to_c.wready,
    wdata                                     => i_aximml_c_to_w.wdata,
    wstrb                                     => i_aximml_c_to_w.wstrb,
    bvalid                                    => o_aximml_w_to_c.bvalid,
    bready                                    => i_aximml_c_to_w.bready,
    bresp                                     => o_aximml_w_to_c.bresp,
    arvalid                                   => i_aximml_c_to_w.arvalid,
    arready                                   => o_aximml_w_to_c.arready,
    araddr                                    => std_logic_vector(i_aximml_c_to_w.araddr(6 downto 2)),
    arprot                                    => i_aximml_c_to_w.arprot,
    rvalid                                    => o_aximml_w_to_c.rvalid,
    rready                                    => i_aximml_c_to_w.rready,
    rdata                                     => o_aximml_w_to_c.rdata,
    rresp                                     => o_aximml_w_to_c.rresp,
    DataCollector_Reset_awvalid_o             => reset_aximm_c_to_w.awvalid,
    DataCollector_Reset_awready_i             => reset_aximm_w_to_c.awready,
    unsigned(DataCollector_Reset_awaddr_o)    => reset_aximm_c_to_w.awaddr(2 downto 2),
    DataCollector_Reset_awprot_o              => reset_aximm_c_to_w.awprot,
    DataCollector_Reset_wvalid_o              => reset_aximm_c_to_w.wvalid,
    DataCollector_Reset_wready_i              => reset_aximm_w_to_c.wready,
    DataCollector_Reset_wdata_o               => reset_aximm_c_to_w.wdata,
    DataCollector_Reset_wstrb_o               => reset_aximm_c_to_w.wstrb,
    DataCollector_Reset_bvalid_i              => reset_aximm_w_to_c.bvalid,
    DataCollector_Reset_bready_o              => reset_aximm_c_to_w.bready,
    DataCollector_Reset_bresp_i               => reset_aximm_w_to_c.bresp,
    DataCollector_Reset_arvalid_o             => reset_aximm_c_to_w.arvalid,
    DataCollector_Reset_arready_i             => reset_aximm_w_to_c.arready,
    unsigned(DataCollector_Reset_araddr_o)    => reset_aximm_c_to_w.araddr(2 downto 2),
    DataCollector_Reset_arprot_o              => reset_aximm_c_to_w.arprot,
    DataCollector_Reset_rvalid_i              => reset_aximm_w_to_c.rvalid,
    DataCollector_Reset_rready_o              => reset_aximm_c_to_w.rready,
    DataCollector_Reset_rdata_i               => reset_aximm_w_to_c.rdata,
    DataCollector_Reset_rresp_i               => reset_aximm_w_to_c.rresp,
    AXIS_MM_I_awvalid_o                       => axis_2_mmI_c_to_w.awvalid,
    AXIS_MM_I_awready_i                       => axis_2_mmI_w_to_c.awready,
    unsigned(AXIS_MM_I_awaddr_o)              => axis_2_mmI_c_to_w.awaddr(4 downto 2),
    AXIS_MM_I_awprot_o                        => axis_2_mmI_c_to_w.awprot,
    AXIS_MM_I_wvalid_o                        => axis_2_mmI_c_to_w.wvalid,
    AXIS_MM_I_wready_i                        => axis_2_mmI_w_to_c.wready,
    AXIS_MM_I_wdata_o                         => axis_2_mmI_c_to_w.wdata,
    AXIS_MM_I_wstrb_o                         => axis_2_mmI_c_to_w.wstrb,
    AXIS_MM_I_bvalid_i                        => axis_2_mmI_w_to_c.bvalid,
    AXIS_MM_I_bready_o                        => axis_2_mmI_c_to_w.bready,
    AXIS_MM_I_bresp_i                         => axis_2_mmI_w_to_c.bresp,
    AXIS_MM_I_arvalid_o                       => axis_2_mmI_c_to_w.arvalid,
    AXIS_MM_I_arready_i                       => axis_2_mmI_w_to_c.arready,
    unsigned(AXIS_MM_I_araddr_o)              => axis_2_mmI_c_to_w.araddr(4 downto 2),
    AXIS_MM_I_arprot_o                        => axis_2_mmI_c_to_w.arprot,
    AXIS_MM_I_rvalid_i                        => axis_2_mmI_w_to_c.rvalid,
    AXIS_MM_I_rready_o                        => axis_2_mmI_c_to_w.rready,
    AXIS_MM_I_rdata_i                         => axis_2_mmI_w_to_c.rdata,
    AXIS_MM_I_rresp_i                         => axis_2_mmI_w_to_c.rresp,
    AXIS_MM_Q_awvalid_o                       => axis_2_mmQ_c_to_w.awvalid,
    AXIS_MM_Q_awready_i                       => axis_2_mmQ_w_to_c.awready,
    unsigned(AXIS_MM_Q_awaddr_o)              => axis_2_mmQ_c_to_w.awaddr(4 downto 2),
    AXIS_MM_Q_awprot_o                        => axis_2_mmQ_c_to_w.awprot,
    AXIS_MM_Q_wvalid_o                        => axis_2_mmQ_c_to_w.wvalid,
    AXIS_MM_Q_wready_i                        => axis_2_mmQ_w_to_c.wready,
    AXIS_MM_Q_wdata_o                         => axis_2_mmQ_c_to_w.wdata,
    AXIS_MM_Q_wstrb_o                         => axis_2_mmQ_c_to_w.wstrb,
    AXIS_MM_Q_bvalid_i                        => axis_2_mmQ_w_to_c.bvalid,
    AXIS_MM_Q_bready_o                        => axis_2_mmQ_c_to_w.bready,
    AXIS_MM_Q_bresp_i                         => axis_2_mmQ_w_to_c.bresp,
    AXIS_MM_Q_arvalid_o                       => axis_2_mmQ_c_to_w.arvalid,
    AXIS_MM_Q_arready_i                       => axis_2_mmQ_w_to_c.arready,
    unsigned(AXIS_MM_Q_araddr_o)              => axis_2_mmQ_c_to_w.araddr(4 downto 2),
    AXIS_MM_Q_arprot_o                        => axis_2_mmQ_c_to_w.arprot,
    AXIS_MM_Q_rvalid_i                        => axis_2_mmQ_w_to_c.rvalid,
    AXIS_MM_Q_rready_o                        => axis_2_mmQ_c_to_w.rready,
    AXIS_MM_Q_rdata_i                         => axis_2_mmQ_w_to_c.rdata,
    AXIS_MM_Q_rresp_i                         => axis_2_mmQ_w_to_c.rresp,
    HostBusAddressI_o                         => HostBusAddressI,
    HostBusAddressI_wr_o                      => open,
    HostBusAddressQ_o                         => HostBusAddressQ,
    HostBusAddressQ_wr_o                      => open,
    dc_errors_i                               => error_axil
  );

dsp_error_cc_gen : for idx in 0 to error_dsp_clk'length-1 generate
  dsp_error_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_dsp_clk,
      i_clkA_reset           => dsp_reset,
      i_input_pulse_clkA     => error_dsp_clk(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximml_clk,
      i_clkB_reset           => axi_host_reset,
      o_output_pulse_clkB    => error_axil(idx)
    );
end generate dsp_error_cc_gen;

ddra_error_cc_gen : for idx in 0 to error_ddra_clock'length-1 generate
  ddra_error_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_ddra_clock,
      i_clkA_reset           => ddra_reset,
      i_input_pulse_clkA     => error_ddra_clock(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximml_clk,
      i_clkB_reset           => axi_host_reset,
      o_output_pulse_clkB    => error_axil(idx+error_dsp_clk'length)
    );
end generate ddra_error_cc_gen;
ddrb_error_cc_gen : for idx in 0 to error_ddrb_clock'length-1 generate
  ddrb_error_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_ddrb_clock,
      i_clkA_reset           => ddrb_reset,
      i_input_pulse_clkA     => error_ddrb_clock(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximml_clk,
      i_clkB_reset           => axi_host_reset,
      o_output_pulse_clkB    => error_axil(idx+error_dsp_clk'length+error_ddrb_clock'length)
    );
end generate ddrb_error_cc_gen;
host_xbar_in_c_to_w(0) <= i_aximmf_c_to_w;
o_aximmf_w_to_c        <= host_xbar_in_w_to_c(0);
axi_host_xbar : entity siriushdl.aximm_cross_bar_1_0
  generic map(
    g_upstream_controllers             => 1,
    g_upstream_controller_ports_to_use => (0=>0),
    g_downstream_workers               => 2,
    g_downstream_worker_ports_to_use   => (0=>0,1=>0),
    g_axi_addr_width                   => i_aximmf_c_to_w.araddr'length,
    g_axi_data_width                   => i_aximmf_c_to_w.wdata'length,
    g_axi_id_width                     => i_aximmf_c_to_w.awid'length,
    g_linger_cycles                    => 16,
    g_max_burst_log2                   => 3,
    g_worker_address                   => (0=> x"00000000",1=>x"01000000"), -- map 24-bit address to each downstream port, use the top 8-bits as chipselect,  currently only using 2 / 256 chipselects
    g_worker_mask                      => (0=> x"FF000000",1=>x"FF000000"),    
    g_worker_clk_is_async              => "0",
    g_controller_clk_is_async          => "00"
  )
  port map(
    i_worker_clk(0)                   => i_aximml_clk,
    i_worker_reset(0)                 => axi_host_reset,
    i_aximm_c_to_w                    => host_xbar_in_c_to_w,
    o_aximm_w_to_c                    => host_xbar_in_w_to_c,
    i_axixb_clk                       => i_aximml_clk,
    i_axixb_reset                     => axi_host_reset,
    i_controller_clk(0)               => i_aximml_clk,
    i_controller_clk(1)               => i_aximml_clk,
    i_controller_reset(0)             => axi_host_reset,
    i_controller_reset(1)             => axi_host_reset,
    o_aximm_c_to_w(0)                 => host_axi_busI_c_to_w,
    o_aximm_c_to_w(1)                 => host_axi_busQ_c_to_w,

    i_aximm_w_to_c(0)                 => host_axi_busI_w_to_c,
    i_aximm_w_to_c(1)                 => host_axi_busQ_w_to_c
  );

-- Now we need to extend the 24-bit address using the programmed address to implement banking
host64_axi_busI_c_to_w.araddr         <= x"00" & unsigned(HostBusAddressI) & host_axi_busI_c_to_w.araddr(23 downto 4) & "0000";
host64_axi_busI_c_to_w.arburst        <= host_axi_busI_c_to_w.arburst;
host64_axi_busI_c_to_w.arcache        <= host_axi_busI_c_to_w.arcache;
host64_axi_busI_c_to_w.arid           <= host_axi_busI_c_to_w.arid;
host64_axi_busI_c_to_w.arlen          <= host_axi_busI_c_to_w.arlen;
host64_axi_busI_c_to_w.arlock         <= host_axi_busI_c_to_w.arlock;
host64_axi_busI_c_to_w.arprot         <= host_axi_busI_c_to_w.arprot;
host64_axi_busI_c_to_w.arqos          <= host_axi_busI_c_to_w.arqos;
host64_axi_busI_c_to_w.arsize         <= host_axi_busI_c_to_w.arsize;
host64_axi_busI_c_to_w.arvalid        <= host_axi_busI_c_to_w.arvalid;

host64_axi_busI_c_to_w.awaddr         <= x"00" & unsigned(HostBusAddressI) & host_axi_busI_c_to_w.awaddr(23 downto 4) & "0000";
host64_axi_busI_c_to_w.awburst        <= host_axi_busI_c_to_w.awburst;
host64_axi_busI_c_to_w.awcache        <= host_axi_busI_c_to_w.awcache;
host64_axi_busI_c_to_w.awid           <= host_axi_busI_c_to_w.awid;
host64_axi_busI_c_to_w.awlen          <= host_axi_busI_c_to_w.awlen;
host64_axi_busI_c_to_w.awlock         <= host_axi_busI_c_to_w.awlock;
host64_axi_busI_c_to_w.awprot         <= host_axi_busI_c_to_w.awprot;
host64_axi_busI_c_to_w.awqos          <= host_axi_busI_c_to_w.awqos;
host64_axi_busI_c_to_w.awsize         <= host_axi_busI_c_to_w.awsize;
host64_axi_busI_c_to_w.awvalid        <= host_axi_busI_c_to_w.awvalid;

host64_axi_busI_c_to_w.wdata          <= host_axi_busI_c_to_w.wdata;
host64_axi_busI_c_to_w.wvalid         <= host_axi_busI_c_to_w.wvalid;
host64_axi_busI_c_to_w.wstrb          <= host_axi_busI_c_to_w.wstrb;
host64_axi_busI_c_to_w.wlast          <= host_axi_busI_c_to_w.wlast;
host64_axi_busI_c_to_w.bready         <= host_axi_busI_c_to_w.bready;
host64_axi_busI_c_to_w.rready         <= host_axi_busI_c_to_w.rready;

host_axi_busI_w_to_c.awready          <= host64_axi_busI_w_to_c.awready;
host_axi_busI_w_to_c.wready           <= host64_axi_busI_w_to_c.wready;
host_axi_busI_w_to_c.bvalid           <= host64_axi_busI_w_to_c.bvalid;
host_axi_busI_w_to_c.bresp            <= host64_axi_busI_w_to_c.bresp;
host_axi_busI_w_to_c.bid              <= host64_axi_busI_w_to_c.bid;
host_axi_busI_w_to_c.arready          <= host64_axi_busI_w_to_c.arready;
host_axi_busI_w_to_c.rvalid           <= host64_axi_busI_w_to_c.rvalid;
host_axi_busI_w_to_c.rdata            <= host64_axi_busI_w_to_c.rdata;
host_axi_busI_w_to_c.rid              <= host64_axi_busI_w_to_c.rid;
host_axi_busI_w_to_c.rresp            <= host64_axi_busI_w_to_c.rresp;
host_axi_busI_w_to_c.rlast            <= host64_axi_busI_w_to_c.rlast;


host64_axi_busQ_c_to_w.araddr         <= x"00" & unsigned(HostBusAddressQ) & host_axi_busQ_c_to_w.araddr(23 downto 4) & "0000";
host64_axi_busQ_c_to_w.arburst        <= host_axi_busQ_c_to_w.arburst;
host64_axi_busQ_c_to_w.arcache        <= host_axi_busQ_c_to_w.arcache;
host64_axi_busQ_c_to_w.arid           <= host_axi_busQ_c_to_w.arid;
host64_axi_busQ_c_to_w.arlen          <= host_axi_busQ_c_to_w.arlen;
host64_axi_busQ_c_to_w.arlock         <= host_axi_busQ_c_to_w.arlock;
host64_axi_busQ_c_to_w.arprot         <= host_axi_busQ_c_to_w.arprot;
host64_axi_busQ_c_to_w.arqos          <= host_axi_busQ_c_to_w.arqos;
host64_axi_busQ_c_to_w.arsize         <= host_axi_busQ_c_to_w.arsize;
host64_axi_busQ_c_to_w.arvalid        <= host_axi_busQ_c_to_w.arvalid;
host64_axi_busQ_c_to_w.awaddr         <= x"00" & unsigned(HostBusAddressQ) & host_axi_busQ_c_to_w.awaddr(23 downto 4) & "0000";
host64_axi_busQ_c_to_w.awburst        <= host_axi_busQ_c_to_w.awburst;
host64_axi_busQ_c_to_w.awcache        <= host_axi_busQ_c_to_w.awcache;
host64_axi_busQ_c_to_w.awid           <= host_axi_busQ_c_to_w.awid;
host64_axi_busQ_c_to_w.awlen          <= host_axi_busQ_c_to_w.awlen;
host64_axi_busQ_c_to_w.awlock         <= host_axi_busQ_c_to_w.awlock;
host64_axi_busQ_c_to_w.awprot         <= host_axi_busQ_c_to_w.awprot;
host64_axi_busQ_c_to_w.awqos          <= host_axi_busQ_c_to_w.awqos;
host64_axi_busQ_c_to_w.awsize         <= host_axi_busQ_c_to_w.awsize;
host64_axi_busQ_c_to_w.awvalid        <= host_axi_busQ_c_to_w.awvalid;
host64_axi_busQ_c_to_w.wdata          <= host_axi_busQ_c_to_w.wdata;
host64_axi_busQ_c_to_w.wvalid         <= host_axi_busQ_c_to_w.wvalid;
host64_axi_busQ_c_to_w.wstrb          <= host_axi_busQ_c_to_w.wstrb;
host64_axi_busQ_c_to_w.wlast          <= host_axi_busQ_c_to_w.wlast;
host64_axi_busQ_c_to_w.bready         <= host_axi_busQ_c_to_w.bready;
host64_axi_busQ_c_to_w.rready         <= host_axi_busQ_c_to_w.rready;
host_axi_busQ_w_to_c.awready          <= host64_axi_busQ_w_to_c.awready;
host_axi_busQ_w_to_c.wready           <= host64_axi_busQ_w_to_c.wready;
host_axi_busQ_w_to_c.bvalid           <= host64_axi_busQ_w_to_c.bvalid;
host_axi_busQ_w_to_c.bresp            <= host64_axi_busQ_w_to_c.bresp;
host_axi_busQ_w_to_c.bid              <= host64_axi_busQ_w_to_c.bid;
host_axi_busQ_w_to_c.arready          <= host64_axi_busQ_w_to_c.arready;
host_axi_busQ_w_to_c.rvalid           <= host64_axi_busQ_w_to_c.rvalid;
host_axi_busQ_w_to_c.rdata            <= host64_axi_busQ_w_to_c.rdata;
host_axi_busQ_w_to_c.rid              <= host64_axi_busQ_w_to_c.rid;
host_axi_busQ_w_to_c.rresp            <= host64_axi_busQ_w_to_c.rresp;
host_axi_busQ_w_to_c.rlast            <= host64_axi_busQ_w_to_c.rlast;

host128_to_512I_inst : entity siriushdl.aximm_adapter_1_0
  generic map(
    g_data_width_out      => 512
  )
  port map(
    i_clk                 => i_aximml_clk,
    i_reset               => axi_host_reset,
    i_worker_aximm_c_to_w => host64_axi_busI_c_to_w,
    o_worker_aximm_w_to_c => host64_axi_busI_w_to_c,
    o_ctrl_aximm_c_to_w   => host64w_axi_busI_c_to_w,
    i_ctrl_aximm_w_to_c   => host64w_axi_busI_w_to_c
  );
host128_to_512Q_inst : entity siriushdl.aximm_adapter_1_0
  generic map(
    g_data_width_out      => 512
  )
  port map(
    i_clk                 => i_aximml_clk,
    i_reset               => axi_host_reset,
    i_worker_aximm_c_to_w => host64_axi_busQ_c_to_w,
    o_worker_aximm_w_to_c => host64_axi_busQ_w_to_c,
    o_ctrl_aximm_c_to_w   => host64w_axi_busQ_c_to_w,
    i_ctrl_aximm_w_to_c   => host64w_axi_busQ_w_to_c
  );

IQ_Split_inst : entity siriushdl.dbe_iq_split_1_0
  generic map(
    g_out_buffsize                  => g_iq_split_buffsize,
    g_max_packet_size               => g_iq_split_max_packet_size
  )
  port map(
    i_dsp_clk                       => i_dsp_clk,
    i_dsp_reset                     => dsp_reset,
    o_width_adapt_error             => error_dsp_clk(1 downto 0),
    o_wa_out_fifo_ovf               => error_dsp_clk(3 downto 2),
    o_wa_data_fifo_uf               => error_dsp_clk(5 downto 4),
    o_wa_data_fifo_ovf              => error_dsp_clk(7 downto 6),
    o_of_out_fifo_ovf               => error_dsp_clk(9 downto 8),
    i_inputmessage_axis             => i_inputmessage_axis,
    o_inputmessage_axis_tready      => o_inputmessage_axis_tready,
    i_out_clk(0)                    => i_ddra_clock,
    i_out_clk(1)                    => i_ddrb_clock,
    i_out_clk_reset(0)              => ddra_reset,
    i_out_clk_reset(1)              => ddrb_reset,
    o_outputmessage_axis(0)         => ddrI_message,
    o_outputmessage_axis(1)         => ddrQ_message,
    i_outputmessage_axis_tready(0)  => ddrI_message_tready,
    i_outputmessage_axis_tready(1)  => ddrQ_message_tready,
    o_of_data_fifo_uf(0)            => error_ddra_clock(0),
    o_of_data_fifo_uf(1)            => error_ddrb_clock(0),
    o_of_data_fifo_ovf(0)           => error_ddra_clock(1),
    o_of_data_fifo_ovf(1)           => error_ddrb_clock(1)
  );

I_axis_to_aximm : entity siriushdl.axis_to_aximm_1_0
  generic map(
    g_axi_addr_width                => 64,
    g_ddr_addr_width                => g_ddr_address_width,
    g_axi_id_width                  => 4,
    g_axi_id                        => "0000",
    g_max_write_bytes_log2          => 33
  )
  port map(
    i_axil_clk                      => i_aximml_clk,
    i_axil_reset                    => i_aximml_reset,
    i_axil_c_to_w                   => axis_2_mmI_c_to_w,
    o_axil_w_to_c                   => axis_2_mmI_w_to_c,
    i_axi_clk                       => i_ddra_clock,
    i_axi_reset                     => ddra_reset,
    i_axis_c_to_w                   => ddrI_message,
    o_axis_w_to_c                   => ddrI_message_tready,
    o_aximm_c_to_w                  => dc64w_axi_busI_c_to_w,
    i_aximm_w_to_c                  => dc64w_axi_busI_w_to_c,
    o_aximm_write_finished          => open
  );

Q_axis_to_aximm : entity siriushdl.axis_to_aximm_1_0
  generic map(
    g_axi_addr_width                => 64,
    g_ddr_addr_width                => g_ddr_address_width,
    g_axi_id_width                  => 4,
    g_axi_id                        => "0000",
    g_max_write_bytes_log2          => 33
  )
  port map(
    i_axil_clk                      => i_aximml_clk,
    i_axil_reset                    => i_aximml_reset,
    i_axil_c_to_w                   => axis_2_mmQ_c_to_w,
    o_axil_w_to_c                   => axis_2_mmQ_w_to_c,
    i_axi_clk                       => i_ddrb_clock,
    i_axi_reset                     => ddrb_reset,
    i_axis_c_to_w                   => ddrQ_message,
    o_axis_w_to_c                   => ddrQ_message_tready,
    o_aximm_c_to_w                  => dc64w_axi_busQ_c_to_w,
    i_aximm_w_to_c                  => dc64w_axi_busQ_w_to_c,
    o_aximm_write_finished          => open
  );

ddrI_xbar_inst : entity siriushdl.aximm_cross_bar_1_0
  generic map(
    g_upstream_controllers              => 2,
    g_upstream_controller_ports_to_use  => (0=>0,1=>1), -- enable read/write on host port, enable write only on axis_to_aximm port
    g_downstream_workers                => 1,
    g_downstream_worker_ports_to_use    => (0=>0),
    g_axi_addr_width                    => 64,
    g_axi_data_width                    => 512,
    g_axi_id_width                      => 4,
    g_linger_cycles                     => 8,
    g_max_burst_log2                    => 3,
    g_worker_address                    => (0=> x"0000000000000000"),
    g_worker_mask                       => (0=> x"FFFFFFFE00000000"),
    g_worker_clk_is_async               => "01",
    g_controller_clk_is_async           => "0"
  )
  port map(
    i_worker_clk(0)                     => i_aximml_clk,
    i_worker_clk(1)                     => i_ddra_clock,
    i_worker_reset(0)                   => axi_host_reset,
    i_worker_reset(1)                   => ddra_reset,
    i_aximm_c_to_w(0)                   => host64w_axi_busI_c_to_w,
    i_aximm_c_to_w(1)                   => dc64w_axi_busI_c_to_w,
    o_aximm_w_to_c(0)                   => host64w_axi_busI_w_to_c,
    o_aximm_w_to_c(1)                   => dc64w_axi_busI_w_to_c,
    i_axixb_clk                         => i_ddra_clock,
    i_axixb_reset                       => ddra_reset,
    i_controller_clk(0)                 => i_ddra_clock,
    i_controller_reset(0)               => ddra_reset,
    o_aximm_c_to_w(0)                   => ddra_c_to_w,
    i_aximm_w_to_c(0)                   => i_ddra_w_to_c
  );
o_ddra_c_to_w.araddr         <= ddra_c_to_w.araddr(g_ddr_address_width-1 downto 0);
o_ddra_c_to_w.arburst        <= ddra_c_to_w.arburst;
o_ddra_c_to_w.arcache        <= ddra_c_to_w.arcache;
o_ddra_c_to_w.arid           <= ddra_c_to_w.arid;
o_ddra_c_to_w.arlen          <= ddra_c_to_w.arlen;
o_ddra_c_to_w.arlock         <= ddra_c_to_w.arlock;
o_ddra_c_to_w.arprot         <= ddra_c_to_w.arprot;
o_ddra_c_to_w.arqos          <= ddra_c_to_w.arqos;
o_ddra_c_to_w.arsize         <= ddra_c_to_w.arsize;
o_ddra_c_to_w.arvalid        <= ddra_c_to_w.arvalid;
o_ddra_c_to_w.awaddr         <= ddra_c_to_w.awaddr(g_ddr_address_width-1 downto 0);
o_ddra_c_to_w.awburst        <= ddra_c_to_w.awburst;
o_ddra_c_to_w.awcache        <= ddra_c_to_w.awcache;
o_ddra_c_to_w.awid           <= ddra_c_to_w.awid;
o_ddra_c_to_w.awlen          <= ddra_c_to_w.awlen;
o_ddra_c_to_w.awlock         <= ddra_c_to_w.awlock;
o_ddra_c_to_w.awprot         <= ddra_c_to_w.awprot;
o_ddra_c_to_w.awqos          <= ddra_c_to_w.awqos;
o_ddra_c_to_w.awsize         <= ddra_c_to_w.awsize;
o_ddra_c_to_w.awvalid        <= ddra_c_to_w.awvalid;
o_ddra_c_to_w.wdata          <= ddra_c_to_w.wdata;
o_ddra_c_to_w.wvalid         <= ddra_c_to_w.wvalid;
o_ddra_c_to_w.wstrb          <= ddra_c_to_w.wstrb;
o_ddra_c_to_w.wlast          <= ddra_c_to_w.wlast;
o_ddra_c_to_w.bready         <= ddra_c_to_w.bready;
o_ddra_c_to_w.rready         <= ddra_c_to_w.rready;

ddrQ_xbar_inst : entity siriushdl.aximm_cross_bar_1_0
  generic map(
    g_upstream_controllers              => 2,
    g_upstream_controller_ports_to_use  => (0=>0,1=>1), -- enable read/write on host port, enable write only on axis_to_aximm port
    g_downstream_workers                => 1,
    g_downstream_worker_ports_to_use    => (0=>0),
    g_axi_addr_width                    => 64,
    g_axi_data_width                    => 512,
    g_axi_id_width                      => 4,
    g_worker_address                    => (0=> x"0000000000000000"),
    g_worker_mask                       => (0=> x"FFFFFFFE00000000"),
    g_worker_clk_is_async               => "01",
    g_controller_clk_is_async           => "0"
  )
  port map(
    i_worker_clk(0)                     => i_aximml_clk,
    i_worker_clk(1)                     => i_ddrb_clock,
    i_worker_reset(0)                   => axi_host_reset,
    i_worker_reset(1)                   => ddrb_reset,
    i_aximm_c_to_w(0)                   => host64w_axi_busQ_c_to_w,
    i_aximm_c_to_w(1)                   => dc64w_axi_busQ_c_to_w,
    o_aximm_w_to_c(0)                   => host64w_axi_busQ_w_to_c,
    o_aximm_w_to_c(1)                   => dc64w_axi_busQ_w_to_c,
    i_axixb_clk                         => i_ddrb_clock,
    i_axixb_reset                       => ddrb_reset,
    i_controller_clk(0)                 => i_ddrb_clock,
    i_controller_reset(0)               => ddrb_reset,
    o_aximm_c_to_w(0)                   => ddrb_c_to_w,
    i_aximm_w_to_c(0)                   => i_ddrb_w_to_c
  );

o_ddrb_c_to_w.araddr         <= ddrb_c_to_w.araddr(g_ddr_address_width-1 downto 0);
o_ddrb_c_to_w.arburst        <= ddrb_c_to_w.arburst;
o_ddrb_c_to_w.arcache        <= ddrb_c_to_w.arcache;
o_ddrb_c_to_w.arid           <= ddrb_c_to_w.arid;
o_ddrb_c_to_w.arlen          <= ddrb_c_to_w.arlen;
o_ddrb_c_to_w.arlock         <= ddrb_c_to_w.arlock;
o_ddrb_c_to_w.arprot         <= ddrb_c_to_w.arprot;
o_ddrb_c_to_w.arqos          <= ddrb_c_to_w.arqos;
o_ddrb_c_to_w.arsize         <= ddrb_c_to_w.arsize;
o_ddrb_c_to_w.arvalid        <= ddrb_c_to_w.arvalid;
o_ddrb_c_to_w.awaddr         <= ddrb_c_to_w.awaddr(g_ddr_address_width-1 downto 0);
o_ddrb_c_to_w.awburst        <= ddrb_c_to_w.awburst;
o_ddrb_c_to_w.awcache        <= ddrb_c_to_w.awcache;
o_ddrb_c_to_w.awid           <= ddrb_c_to_w.awid;
o_ddrb_c_to_w.awlen          <= ddrb_c_to_w.awlen;
o_ddrb_c_to_w.awlock         <= ddrb_c_to_w.awlock;
o_ddrb_c_to_w.awprot         <= ddrb_c_to_w.awprot;
o_ddrb_c_to_w.awqos          <= ddrb_c_to_w.awqos;
o_ddrb_c_to_w.awsize         <= ddrb_c_to_w.awsize;
o_ddrb_c_to_w.awvalid        <= ddrb_c_to_w.awvalid;
o_ddrb_c_to_w.wdata          <= ddrb_c_to_w.wdata;
o_ddrb_c_to_w.wvalid         <= ddrb_c_to_w.wvalid;
o_ddrb_c_to_w.wstrb          <= ddrb_c_to_w.wstrb;
o_ddrb_c_to_w.wlast          <= ddrb_c_to_w.wlast;
o_ddrb_c_to_w.bready         <= ddrb_c_to_w.bready;
o_ddrb_c_to_w.rready         <= ddrb_c_to_w.rready;
end architecture aximm_datacollector_ddr_1_0_arch;