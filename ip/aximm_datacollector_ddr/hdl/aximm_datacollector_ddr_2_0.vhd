--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  aximm_datacollector_ddr_1_0
-- Created by: Matthew Schiller
-- Created on: April 23, 2024
-- Description: Accepts messages generated from the input_processor's dbe_message_resize
-- Splits the I and Q component into seperate messages on their own AXI Streaming busses
-- Converts to AXI streaming 512, and finally transitions to what will be the DDR4 memory clock domain
-- Generates a Memory mapped datacollector into two seperate DDR4 memory banks
-- Provides a windowed (banked/paged) interface from an AXI-Full 32-bit Memory bus into both memory busses


-- Alternatively (controlled by AXI message) accepts a 16wide 18-bit I/Q message from the Subband generator
-- When operating in this mode, messages had headers and trailer words.

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
entity aximm_datacollector_ddr_2_0 is
  generic(
      g_iq_split_buffsize           : integer := 1024;
      g_iq_split_max_packet_size    : integer := 8192;
      g_ddr_address_width           : integer := 33
  );
  port(

      i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 625MHz

      -- inputs are assumed to have tstart! and are on dspclk
      -- and come from the input_processor
      i_jesd_message_axis           : in t_axi_s_c_to_w; 
      o_jesd_message_axis_tready    : out t_axi_s_w_to_c;

      i_subg_message_axis           : in t_axi_s_c_to_w; 
      o_subg_message_axis_tready    : out t_axi_s_w_to_c;      
      
      -- Axi LITE Interface
      i_aximml_clk                  : in    std_logic;
      i_aximml_reset                : in    std_logic; -- positive asserted reset!
      i_aximml_c_to_w               : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
      o_aximml_w_to_c               : out   t_axi_mm_lite32_w_to_c;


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
end entity aximm_datacollector_ddr_2_0;

architecture aximm_datacollector_ddr_2_0_arch of aximm_datacollector_ddr_2_0 is

-- AXI Lite Fan Out Busses
signal reset_aximm_c_to_w               : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal reset_aximm_w_to_c               : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;
signal axis_2_mmI_c_to_w                : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal axis_2_mmQ_c_to_w                : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal axis_2_mmI_w_to_c                : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;
signal axis_2_mmQ_w_to_c                : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;





-- Resets for each clock domain
signal axi_host_reset                   : std_logic;
signal dsp_reset                        : std_logic;
signal ddra_reset                       : std_logic;
signal ddrb_reset                       : std_logic;

-- Errors for each clock Domain
signal error_dsp_clkA                   : std_logic_vector(09 downto 00);
signal error_dsp_clkB                   : std_logic_vector(09 downto 00);
signal error_dsp_clk                    : std_logic_vector(09 downto 00);

signal error_ddra_clock                 : std_logic_vector(01 downto 00);
signal error_ddrb_clock                 : std_logic_vector(01 downto 00);
signal error_ddra_clockA                : std_logic_vector(01 downto 00);
signal error_ddrb_clockA                : std_logic_vector(01 downto 00);
signal error_ddra_clockB                : std_logic_vector(01 downto 00);
signal error_ddrb_clockB                : std_logic_vector(01 downto 00);

signal error_axil                       : std_logic_vector(31 downto 00);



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
signal ddrI_messageA                    : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal ddrQ_messageA                    : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal ddrI_message_treadyA             : t_axi_s_w_to_c;
signal ddrQ_message_treadyA             : t_axi_s_w_to_c;
signal ddrI_messageB                    : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal ddrQ_messageB                    : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal ddrI_message_treadyB             : t_axi_s_w_to_c;
signal ddrQ_message_treadyB             : t_axi_s_w_to_c;
constant c_pipereset_delay              : integer_array(15 downto 0) := (others => 5);


signal ddra_c_to_w                      : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal ddrb_c_to_w                      : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));


signal HostReadData_aximml_clk          : std_logic_vector(511 downto 0);
signal HostWriteData_aximml_clk         : std_logic_vector(511 downto 0);
signal HostBusAddress_aximml_clk        : unsigned(39 downto 0);
signal HostBusRamSelect_aximml_clk      : std_logic;
signal HostBusRW_Flag_aximml_clk        : std_logic;
signal HostBusBusy_aximml_clk           : std_logic;
signal NewHostBus_Cmd_aximml_clk        : std_logic;
--signal host_low_write_aximml_clk        : std_logic;
signal HostBus_Set_Address_aximml_clk   : std_logic;


signal xbarI_worker_c_to_w              : t_array_axi_mm_full_c_to_w(1 downto 0)(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal xbarI_worker_w_to_c              : t_array_axi_mm_full_w_to_c(1 downto 0)(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));
signal xbarQ_worker_c_to_w              : t_array_axi_mm_full_c_to_w(1 downto 0)(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal xbarQ_worker_w_to_c              : t_array_axi_mm_full_w_to_c(1 downto 0)(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));

signal xbarIOUT_c_to_w                  : t_array_axi_mm_full_c_to_w(0 downto 0)(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal xbarIOUT_w_to_c                  : t_array_axi_mm_full_w_to_c(0 downto 0)(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));
signal xbarQOUT_c_to_w                  : t_array_axi_mm_full_c_to_w(0 downto 0)(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal xbarQOUT_w_to_c                  : t_array_axi_mm_full_w_to_c(0 downto 0)(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));
signal axia_enabled                     : std_logic;
signal axib_enabled                     : std_logic;
signal axi_enable                       : std_logic_vector(1 downto 0);
signal axi_enable_dspclk                : std_logic_vector(1 downto 0);
signal axi_enable_dv_dspclk             : std_logic;
signal axi_enable_ddraclk               : std_logic_vector(1 downto 0);
signal axi_enable_ddrbclk               : std_logic_vector(1 downto 0);
signal new_axi_enable                   : std_logic;
signal aximm_write_finished_ddrclkA     : std_logic;
signal aximm_write_finished_ddrclkB     : std_logic;
signal aximm_write_finished_dspclk      : std_logic_vector(1 downto 0);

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


axi_mm_cheby : entity work.aximm_datacollector_ddr_cheby_2_0
  port map(
    aclk                                      => i_aximml_clk,
    areset_n                                  => not(i_aximml_reset),
    awvalid                                   => i_aximml_c_to_w.awvalid,
    awready                                   => o_aximml_w_to_c.awready,
    awaddr                                    => std_logic_vector(i_aximml_c_to_w.awaddr(7 downto 2)),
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
    araddr                                    => std_logic_vector(i_aximml_c_to_w.araddr(7 downto 2)),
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
    HostDataR_0_HostReadData_i                => HostReadData_aximml_clk(031 downto 000),
    HostDataR_1_HostReadData_i                => HostReadData_aximml_clk(063 downto 032),
    HostDataR_2_HostReadData_i                => HostReadData_aximml_clk(095 downto 064),
    HostDataR_3_HostReadData_i                => HostReadData_aximml_clk(127 downto 096),
    HostDataR_4_HostReadData_i                => HostReadData_aximml_clk(159 downto 128),
    HostDataR_5_HostReadData_i                => HostReadData_aximml_clk(191 downto 160),
    HostDataR_6_HostReadData_i                => HostReadData_aximml_clk(223 downto 192),
    HostDataR_7_HostReadData_i                => HostReadData_aximml_clk(255 downto 224),
    HostDataR_8_HostReadData_i                => HostReadData_aximml_clk(287 downto 256),
    HostDataR_9_HostReadData_i                => HostReadData_aximml_clk(319 downto 288),
    HostDataR_10_HostReadData_i               => HostReadData_aximml_clk(351 downto 320),
    HostDataR_11_HostReadData_i               => HostReadData_aximml_clk(383 downto 352),
    HostDataR_12_HostReadData_i               => HostReadData_aximml_clk(415 downto 384),
    HostDataR_13_HostReadData_i               => HostReadData_aximml_clk(447 downto 416),
    HostDataR_14_HostReadData_i               => HostReadData_aximml_clk(479 downto 448),
    HostDataR_15_HostReadData_i               => HostReadData_aximml_clk(511 downto 480),
    HostDataW_0_HostWriteData_o               => HostWriteData_aximml_clk(031 downto 000),
    HostDataW_1_HostWriteData_o               => HostWriteData_aximml_clk(063 downto 032),
    HostDataW_2_HostWriteData_o               => HostWriteData_aximml_clk(095 downto 064),
    HostDataW_3_HostWriteData_o               => HostWriteData_aximml_clk(127 downto 096),
    HostDataW_4_HostWriteData_o               => HostWriteData_aximml_clk(159 downto 128),
    HostDataW_5_HostWriteData_o               => HostWriteData_aximml_clk(191 downto 160),
    HostDataW_6_HostWriteData_o               => HostWriteData_aximml_clk(223 downto 192),
    HostDataW_7_HostWriteData_o               => HostWriteData_aximml_clk(255 downto 224),
    HostDataW_8_HostWriteData_o               => HostWriteData_aximml_clk(287 downto 256),
    HostDataW_9_HostWriteData_o               => HostWriteData_aximml_clk(319 downto 288),
    HostDataW_10_HostWriteData_o              => HostWriteData_aximml_clk(351 downto 320),
    HostDataW_11_HostWriteData_o              => HostWriteData_aximml_clk(383 downto 352),
    HostDataW_12_HostWriteData_o              => HostWriteData_aximml_clk(415 downto 384),
    HostDataW_13_HostWriteData_o              => HostWriteData_aximml_clk(447 downto 416),
    HostDataW_14_HostWriteData_o              => HostWriteData_aximml_clk(479 downto 448),
    HostDataW_15_HostWriteData_o              => HostWriteData_aximml_clk(511 downto 480),
    
    -- Executes a transaction
    -- Low Address Bits in FPGA ram
    unsigned(HostCtrl0_addressL_o)            => HostBusAddress_aximml_clk(31 downto 0),
    HostCtrl0_wr_o                            => open,

    -- Executes a transaction
    -- Address (bits 39 downto 32) in FPGA ram
    unsigned(HostCtrl1_addressH_o)            => HostBusAddress_aximml_clk(39 downto 32),
    HostCtrl1_SetAddress_o                    => HostBus_Set_Address_aximml_clk,
    -- Ram To Control '0' = I, '1'='Q'
    HostCtrl1_RamSelect_o                     => HostBusRamSelect_aximml_clk,
    -- Execute a Read ('0') or Write ('1')
    HostCtrl1_RW_Flag_o                       => HostBusRW_Flag_aximml_clk,
    -- Busy Flag '0'=Idle '1'=Busy
    HostCtrl1_Busy_Flag_i                     => HostBusBusy_aximml_clk,
    HostCtrl1_Busy_Flag_o                     => open,
    HostCtrl1_wr_o                            => NewHostBus_Cmd_aximml_clk,

    HostCtrl1_wire_wr_o                       => open,
    MuxCtrl_AXIEnable_o                       => axi_enable,
    MuxCtrl_wr_o                              => new_axi_enable,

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


-- Create Host Bus access read/write responses
--signal host64w_axi_busI_c_to_w          : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
--signal host64w_axi_busI_w_to_c          : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));
--signal host64w_axi_busQ_c_to_w          : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
--signal host64w_axi_busQ_w_to_c          : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));
--unsigned(HostCtrl0_addressL_o)            => HostBusAddress_aximml_clk(31 downto 0),
--    HostCtrl0_wr_o                            => open,

    -- Executes a transaction
    -- Address (bits 39 downto 32) in FPGA ram
--    unsigned(HostCtrl1_addressH_o)            => HostBusAddress_aximml_clk(39 downto 32),
    -- Ram To Control '0' = I, '1'='Q'
--    HostCtrl1_RamSelect_o                     => HostBusRamSelect_aximml_clk,
    -- Execute a Read ('0') or Write ('1')
--    HostCtrl1_RW_Flag_o                       => HostBusRW_Flag_aximml_clk,
    -- Busy Flag '0'=Idle '1'=Busy
--    HostCtrl1_Busy_Flag_i                     => HostBusBusy_aximml_clk,
 --   HostCtrl1_Busy_Flag_o                     => open,
--    HostCtrl1_wr_o                            => NewHostBus_Cmd_aximml_clk,




hostaccess_proc : process (i_aximml_clk)
begin
  if rising_edge(i_aximml_clk) then
    if NewHostBus_Cmd_aximml_clk='1' then
      if HostBus_Set_Address_aximml_clk='1' then
        host64w_axi_busI_c_to_w.araddr  <= resize(HostBusAddress_aximml_clk(31 downto 0),64);
        host64w_axi_busI_c_to_w.awaddr  <= resize(HostBusAddress_aximml_clk(31 downto 0),64);
        host64w_axi_busQ_c_to_w.araddr  <= resize(HostBusAddress_aximml_clk(31 downto 0),64);
        host64w_axi_busQ_c_to_w.awaddr  <= resize(HostBusAddress_aximml_clk(31 downto 0),64);
      else
        host64w_axi_busI_c_to_w.araddr  <= host64w_axi_busI_c_to_w.araddr + 64;
        host64w_axi_busI_c_to_w.awaddr  <= host64w_axi_busI_c_to_w.awaddr + 64;
        host64w_axi_busQ_c_to_w.araddr  <= host64w_axi_busQ_c_to_w.araddr + 64;
        host64w_axi_busQ_c_to_w.awaddr  <= host64w_axi_busQ_c_to_w.awaddr + 64;
      end if;
    end if;

    host64w_axi_busI_c_to_w.arburst <= "00";
    host64w_axi_busI_c_to_w.arcache <= "0000"; -- We shouldn't care as the memory isn't caches in FPGA DDR
    host64w_axi_busI_c_to_w.arid    <= "0000"; -- the id should be anything, because the xbar should keep track of where the transaction came from
    host64w_axi_busI_c_to_w.arlen   <= (others => '0'); -- Burst length 1
    host64w_axi_busI_c_to_w.arlock  <= '0';
    host64w_axi_busI_c_to_w.arprot  <= "000"; -- unpriv, secure data access 
    host64w_axi_busI_c_to_w.arqos   <= "0000"; -- qos support
    host64w_axi_busI_c_to_w.arsize  <= "110";  -- default to 64byte transfers [512-bits!]
    host64w_axi_busI_c_to_w.awburst <= "00";
    host64w_axi_busI_c_to_w.awcache <= "0000";
    host64w_axi_busI_c_to_w.awid    <= "0000";
    host64w_axi_busI_c_to_w.awlen   <= (others => '0');
    host64w_axi_busI_c_to_w.awlock  <= '0';
    host64w_axi_busI_c_to_w.awprot  <= "000";
    host64w_axi_busI_c_to_w.awqos   <= "0000";
    host64w_axi_busI_c_to_w.awsize  <= "110";
    host64w_axi_busI_c_to_w.wdata   <= HostWriteData_aximml_clk;
    host64w_axi_busI_c_to_w.wlast   <= '1';
    host64w_axi_busI_c_to_w.wstrb   <= (others => '1');
    host64w_axi_busI_c_to_w.bready  <= '1';
    host64w_axi_busI_c_to_w.rready  <= '1';

    --host64w_axi_busQ_c_to_w.araddr  <= resize(HostBusAddress_aximml_clk,64);
    --host64w_axi_busQ_c_to_w.awaddr  <= resize(HostBusAddress_aximml_clk,64);
    host64w_axi_busQ_c_to_w.arburst <= "00";
    host64w_axi_busQ_c_to_w.arcache <= "0000"; -- We shouldn't care as the memory isn't caches in FPGA DDR
    host64w_axi_busQ_c_to_w.arid    <= "0000"; -- the id should be anything, because the xbar should keep track of where the transaction came from
    host64w_axi_busQ_c_to_w.arlen   <= (others => '0'); -- Burst length 1
    host64w_axi_busQ_c_to_w.arlock  <= '0';
    host64w_axi_busQ_c_to_w.arprot  <= "000"; -- unpriv, secure data access 
    host64w_axi_busQ_c_to_w.arqos   <= "0000"; -- qos support
    host64w_axi_busQ_c_to_w.arsize  <= "110";  -- default to 64byte transfers [512-bits!]
    host64w_axi_busQ_c_to_w.awburst <= "00";
    host64w_axi_busQ_c_to_w.awcache <= "0000";
    host64w_axi_busQ_c_to_w.awid    <= "0000";
    host64w_axi_busQ_c_to_w.awlen   <= (others => '0');
    host64w_axi_busQ_c_to_w.awlock  <= '0';
    host64w_axi_busQ_c_to_w.awprot  <= "000";
    host64w_axi_busQ_c_to_w.awqos   <= "0000";
    host64w_axi_busQ_c_to_w.awsize  <= "110";
    host64w_axi_busQ_c_to_w.wdata   <= HostWriteData_aximml_clk;
    host64w_axi_busQ_c_to_w.wlast   <= '1';
    host64w_axi_busQ_c_to_w.wstrb   <= (others => '1');
    host64w_axi_busQ_c_to_w.bready  <= '1';
    host64w_axi_busQ_c_to_w.rready  <= '1';

    if HostBusRamSelect_aximml_clk='0' then
      if host64w_axi_busI_w_to_c.rvalid='1' and HostBusRW_Flag_aximml_clk='0' then
        HostReadData_aximml_clk       <= host64w_axi_busI_w_to_c.rdata;
        HostBusBusy_aximml_clk        <= '0';
      end if;
      if host64w_axi_busI_w_to_c.bvalid='1' and HostBusRW_Flag_aximml_clk='1' then
        HostBusBusy_aximml_clk        <= '0';
      end if;
    else
      if host64w_axi_busQ_w_to_c.rvalid='1' and HostBusRW_Flag_aximml_clk='0' then
        HostReadData_aximml_clk       <= host64w_axi_busQ_w_to_c.rdata;
        HostBusBusy_aximml_clk        <= '0';
      end if;   
      if host64w_axi_busQ_w_to_c.bvalid='1' and HostBusRW_Flag_aximml_clk='1' then
        HostBusBusy_aximml_clk        <= '0';
      end if; 
    end if;
    if host64w_axi_busI_w_to_c.awready='1' then
      host64w_axi_busI_c_to_w.awvalid     <= '0'; -- command accepted;
    end if;
    if host64w_axi_busQ_w_to_c.awready='1' then
      host64w_axi_busQ_c_to_w.awvalid     <= '0'; -- command accepted;
    end if;
    if host64w_axi_busI_w_to_c.wready='1' then
      host64w_axi_busI_c_to_w.wvalid      <= '0';
    end if;
    if host64w_axi_busQ_w_to_c.wready='1' then
      host64w_axi_busQ_c_to_w.wvalid      <= '0';
    end if;    
    if host64w_axi_busI_w_to_c.arready='1' then
      host64w_axi_busI_c_to_w.arvalid     <= '0';
    end if;
    if host64w_axi_busQ_w_to_c.arready='1' then
      host64w_axi_busQ_c_to_w.arvalid     <= '0';
    end if;

    if HostBusRamSelect_aximml_clk='0' then
      if NewHostBus_Cmd_aximml_clk='1' then
        HostBusBusy_aximml_clk              <= '1';
        if HostBusRW_Flag_aximml_clk='1' then
          host64w_axi_busI_c_to_w.awvalid   <= '1';
          host64w_axi_busI_c_to_w.wvalid    <= '1';
        else
          -- it's a read!
          host64w_axi_busI_c_to_w.arvalid   <= '1';
        end if;
      end if;
    else
      if NewHostBus_Cmd_aximml_clk='1' then
        HostBusBusy_aximml_clk              <= '1';
        if HostBusRW_Flag_aximml_clk='1' then
          host64w_axi_busQ_c_to_w.awvalid   <= '1';
          host64w_axi_busQ_c_to_w.wvalid    <= '1';
        else
          -- it's a read!
          host64w_axi_busQ_c_to_w.arvalid   <= '1';
        end if;
      end if;
    end if;

    if axi_host_reset='1' then
      host64w_axi_busI_c_to_w.awvalid <= '0';
      host64w_axi_busI_c_to_w.arvalid <= '0';
      host64w_axi_busI_c_to_w.wvalid  <= '0';
      host64w_axi_busQ_c_to_w.awvalid <= '0';
      host64w_axi_busQ_c_to_w.arvalid <= '0';
      host64w_axi_busQ_c_to_w.wvalid  <= '0';
      HostBusBusy_aximml_clk          <= '0';
    end if;
  end if;
end process hostaccess_proc;     

axi_enable_proc : process(i_dsp_clk)
begin
  if rising_edge(i_dsp_clk) then
    if axi_enable_dv_dspclk='1' then
      if axi_enable_dspclk="01" then
        axia_enabled  <= '1';
      else
        axia_enabled  <= '0';
      end if;
      if axi_enable_dspclk="10" then
        axib_enabled  <= '1';
      else
        axib_enabled  <= '0';
      end if;
    end if;
    -- when the downstream blocks indicate they are done.  disable the input.
    if aximm_write_finished_dspclk/="00" and axib_enabled='1' then
      axib_enabled    <= '0';
    end if;
    if aximm_write_finished_dspclk/="00" and axia_enabled='1' then
      axia_enabled    <= '0';
    end if;
  end if;
end process;

cc_axiwr_finishedA : entity siriushdl.cc_pulse_sync_1_0
  port map(
    i_clkA                 => i_ddra_clock,
    i_clkA_reset           => ddra_reset,
    i_input_pulse_clkA     => aximm_write_finished_ddrclkA,
    o_ready_for_pulse_clkA => open,
    o_pulse_ack_clkA       => open,
    i_clkB                 => i_dsp_clk,
    i_clkB_reset           => dsp_reset,
    o_output_pulse_clkB    => aximm_write_finished_dspclk(0)
  );
cc_axiwr_finishedB : entity siriushdl.cc_pulse_sync_1_0
  port map(
    i_clkA                 => i_ddrb_clock,
    i_clkA_reset           => ddrb_reset,
    i_input_pulse_clkA     => aximm_write_finished_ddrclkB,
    o_ready_for_pulse_clkA => open,
    o_pulse_ack_clkA       => open,
    i_clkB                 => i_dsp_clk,
    i_clkB_reset           => dsp_reset,
    o_output_pulse_clkB    => aximm_write_finished_dspclk(1)
  );

cc_axi_enable_dsp : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 6,
    g_data_width              => 2
  )
  port map(
    i_clkA            => i_aximml_clk,
    i_reset_clkA      => axi_host_reset,
    i_data_clkA       => axi_enable,
    i_data_valid_clkA => new_axi_enable,
    o_data_ready_clkA => open,
    o_data_ack_clkA   => open,
    i_clkB            => i_dsp_clk,
    i_reset_clkB      => dsp_reset,
    o_data            => axi_enable_dspclk,
    o_data_valid      => axi_enable_dv_dspclk
  );

  cc_axi_enable_ddra : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => 2
  )
  port map(
    i_clkA            => i_aximml_clk,
    i_reset_clkA      => axi_host_reset,
    i_data_clkA       => axi_enable,
    i_data_valid_clkA => new_axi_enable,
    o_data_ready_clkA => open,
    o_data_ack_clkA   => open,
    i_clkB            => i_ddra_clock,
    i_reset_clkB      => ddra_reset,
    o_data            => axi_enable_ddraclk,
    o_data_valid      => open
  );
  cc_axi_enable_ddrb : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => 2
  )
  port map(
    i_clkA            => i_aximml_clk,
    i_reset_clkA      => axi_host_reset,
    i_data_clkA       => axi_enable,
    i_data_valid_clkA => new_axi_enable,
    o_data_ready_clkA => open,
    o_data_ack_clkA   => open,
    i_clkB            => i_ddrb_clock,
    i_reset_clkB      => ddrb_reset,
    o_data            => axi_enable_ddrbclk,
    o_data_valid      => open
  );

IQ_Split_instA : entity siriushdl.dbe_iq_split_2_0
  generic map(
    g_out_buffsize                  => g_iq_split_buffsize,
    g_sample_width                  => 12,
    g_samples_wide                  => 16,
    g_reset_dly                     => 4,
    g_max_packet_size               => g_iq_split_max_packet_size
  )
  port map(
    i_dsp_clk                       => i_dsp_clk,
    i_dsp_reset                     => dsp_reset,
    o_width_adapt_error             => error_dsp_clkA(1 downto 0),
    o_wa_out_fifo_ovf               => error_dsp_clkA(3 downto 2),
    o_wa_data_fifo_uf               => error_dsp_clkA(5 downto 4),
    o_wa_data_fifo_ovf              => error_dsp_clkA(7 downto 6),
    o_of_out_fifo_ovf               => error_dsp_clkA(9 downto 8),
    i_inputmessage_axis             => i_jesd_message_axis,
    o_inputmessage_axis_tready      => o_jesd_message_axis_tready,
    i_axi_enabled                   => axia_enabled,
    i_out_clk(0)                    => i_ddra_clock,
    i_out_clk(1)                    => i_ddrb_clock,
    i_out_clk_reset(0)              => ddra_reset,
    i_out_clk_reset(1)              => ddrb_reset,
    o_outputmessage_axis(0)         => ddrI_messageA,
    o_outputmessage_axis(1)         => ddrQ_messageA,
    i_outputmessage_axis_tready(0)  => ddrI_message_treadyA,
    i_outputmessage_axis_tready(1)  => ddrQ_message_treadyA,
    o_of_data_fifo_uf(0)            => error_ddra_clockA(0),
    o_of_data_fifo_uf(1)            => error_ddrb_clockA(0),
    o_of_data_fifo_ovf(0)           => error_ddra_clockA(1),
    o_of_data_fifo_ovf(1)           => error_ddrb_clockA(1)
  );
  error_ddra_clock(0) <= error_ddra_clockA(0) or error_ddra_clockB(0);
  error_ddrb_clock(0) <= error_ddrb_clockA(0) or error_ddrb_clockB(0);
  error_ddra_clock(1) <= error_ddra_clockA(1) or error_ddra_clockB(1);
  error_ddrb_clock(1) <= error_ddrb_clockA(1) or error_ddrb_clockB(1);

  error_dsp_clk <= error_dsp_clkA or error_dsp_clkB;
  IQ_Split_instB : entity siriushdl.dbe_iq_split_2_0
  generic map(
    g_out_buffsize                  => g_iq_split_buffsize,
    g_sample_width                  => 18,
    g_samples_wide                  => 16,
    g_reset_dly                     => 4,
    g_max_packet_size               => g_iq_split_max_packet_size
  )
  port map(
    i_dsp_clk                       => i_dsp_clk,
    i_dsp_reset                     => dsp_reset,
    o_width_adapt_error             => error_dsp_clkB(1 downto 0),
    o_wa_out_fifo_ovf               => error_dsp_clkB(3 downto 2),
    o_wa_data_fifo_uf               => error_dsp_clkB(5 downto 4),
    o_wa_data_fifo_ovf              => error_dsp_clkB(7 downto 6),
    o_of_out_fifo_ovf               => error_dsp_clkB(9 downto 8),
    i_inputmessage_axis             => i_subg_message_axis,
    o_inputmessage_axis_tready      => o_subg_message_axis_tready,
    i_axi_enabled                   => axib_enabled,
    i_out_clk(0)                    => i_ddra_clock,
    i_out_clk(1)                    => i_ddrb_clock,
    i_out_clk_reset(0)              => ddra_reset,
    i_out_clk_reset(1)              => ddrb_reset,
    o_outputmessage_axis(0)         => ddrI_messageB,
    o_outputmessage_axis(1)         => ddrQ_messageB,
    i_outputmessage_axis_tready(0)  => ddrI_message_treadyB,
    i_outputmessage_axis_tready(1)  => ddrQ_message_treadyB,
    o_of_data_fifo_uf(0)            => error_ddra_clockB(0),
    o_of_data_fifo_uf(1)            => error_ddrb_clockB(0),
    o_of_data_fifo_ovf(0)           => error_ddra_clockB(1),
    o_of_data_fifo_ovf(1)           => error_ddrb_clockB(1)
  );

ddrI_message <= ddrI_messageB when axi_enable_ddraclk="10" else
                ddrI_messageA;
ddrQ_message <= ddrQ_messageB when axi_enable_ddrbclk="10" else
                ddrQ_messageA;                
ddrI_message_treadyB.tready <= ddrI_message_tready.tready when axi_enable_ddraclk="10" else
                               '1';
ddrI_message_treadyA.tready <= ddrI_message_tready.tready when axi_enable_ddraclk="01" else
                               '1';              
ddrQ_message_treadyB.tready <= ddrQ_message_tready.tready when axi_enable_ddrbclk="10" else
                                '1';
ddrQ_message_treadyA.tready <= ddrQ_message_tready.tready when axi_enable_ddrbclk="01" else
                                '1';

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
    o_aximm_write_finished          => aximm_write_finished_ddrclkA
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
    o_aximm_write_finished          => aximm_write_finished_ddrclkB
  );


xbarI_worker_c_to_w(0)  <= host64w_axi_busI_c_to_w;
xbarI_worker_c_to_w(1)  <= dc64w_axi_busI_c_to_w;
host64w_axi_busI_w_to_c <= xbarI_worker_w_to_c(0);
dc64w_axi_busI_w_to_c   <= xbarI_worker_w_to_c(1);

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
    i_aximm_c_to_w                      => xbarI_worker_c_to_w,
    o_aximm_w_to_c                      => xbarI_worker_w_to_c,
    i_axixb_clk                         => i_ddra_clock,
    i_axixb_reset                       => ddra_reset,
    i_controller_clk(0)                 => i_ddra_clock,
    i_controller_reset(0)               => ddra_reset,
    o_aximm_c_to_w                      => xbarIOUT_c_to_w,
    i_aximm_w_to_c                      => xbarIOUT_w_to_c
  );
  ddra_c_to_w         <= xbarIOUT_c_to_w(0);
  xbarIOUT_w_to_c(0)  <= i_ddra_w_to_c;
 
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


xbarQ_worker_c_to_w(0)  <= host64w_axi_busQ_c_to_w;
xbarQ_worker_c_to_w(1)  <= dc64w_axi_busQ_c_to_w;
host64w_axi_busQ_w_to_c <= xbarQ_worker_w_to_c(0);
dc64w_axi_busQ_w_to_c   <= xbarQ_worker_w_to_c(1);


ddrQ_xbar_inst : entity siriushdl.aximm_cross_bar_1_0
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
    i_worker_clk(1)                     => i_ddrb_clock,
    i_worker_reset(0)                   => axi_host_reset,
    i_worker_reset(1)                   => ddrb_reset,
    i_aximm_c_to_w                      => xbarQ_worker_c_to_w,
    o_aximm_w_to_c                      => xbarQ_worker_w_to_c,
    i_axixb_clk                         => i_ddrb_clock,
    i_axixb_reset                       => ddrb_reset,
    i_controller_clk(0)                 => i_ddrb_clock,
    i_controller_reset(0)               => ddrb_reset,
    o_aximm_c_to_w                      => xbarQOUT_c_to_w,
    i_aximm_w_to_c                      => xbarQOUT_w_to_c
  );
  ddrb_c_to_w         <= xbarQOUT_c_to_w(0);
  xbarQOUT_w_to_c(0)  <= i_ddrb_w_to_c;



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
end architecture aximm_datacollector_ddr_2_0_arch;