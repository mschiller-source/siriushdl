-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   tb_jesd_ti_jmode30_cocotb_1_0
-- Created by: Matthew Schiller
-- Created on: May 23, 2024
-- Description: Undoes VHDL Records, so that CocoTB can more easily
-- Drive signals (eg AXIlite bus)
-- Generates Clocks for design so less Python switches are necessary
--
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.jesd_ti_jmode30_cheby_1_0_consts_pkg.all;

entity jesd_ti_jmode30_cocotb_1_0 is
  generic (
    --g_lanes                   : integer := 8;
    g_lane_fifo_size          : integer := 1024;
    g_sh_lock_threshold       : integer := 64;
    g_sh_unlock_threshold     : integer := 16
    );
  
  port(
  
    i_phy_clk_reset               : in  std_logic; --from DBE Input Processor

    i_data_from_phy               : in  std_logic_vector(255 downto 0); -- This assumes that the higher level parses the 80 bit inteferace to the actual Intel PHY into the 32 bit interface we plan to require
    i_data_from_phy_valid         : in  std_logic;

    i_sys_ref                     : in std_logic;

    -- note this block will work best if the RxLink and RxFrame clk are the same we don't support seperate clocks for avst and cmd
    -- That should be possible if the JESD core is operating in the mode that has those the same frequency
    

    o_jesd_status                 : out std_logic_vector(31 downto 0); -- status signals to send to DBE on j204rx_clock
    i_jesd_reset                  : in std_logic; -- j204_rx_clock domain reset from DBE Input Processor
    
    o_j204c_rx_avst_data          : out  std_logic_vector(479 downto 0);   -- g_lanes really should be 8 for mode30, but the block may be able to do other modes                  
    -- ADC12SJ5200RF JMODE 30 uses a 240/256 format with "tail bits"
    -- Therefore this is a full 64/66 frame across eight lanes.
    -- 12.375Gbps data x 8 lanes = 99Gbit/sec *64/66 = 96gbit/sec
    -- Note it's assumed that this has the oldest sample in the lowest bits.  eg 11:0 = the oldest sample, so when we parse the data we need to make that happen!
    o_j204c_rx_avst_valid         : out  std_logic;                                          -- valid
    o_j204c_link_ready            : out  std_logic;
    o_j204c_rx_cmd_valid          : out  std_logic;                                          -- valid

    i_aximm_reset                 : in    std_logic; -- positive asserted reset!
    aximm_awvalid                 : in    std_logic;
    aximm_awready                 : out   std_logic;
    aximm_awaddr                  : in    std_logic_vector(31 downto 0);
    aximm_awprot                  : in    std_logic_vector(2 downto 0);
    aximm_wvalid                  : in    std_logic;
    aximm_wready                  : out   std_logic;
    aximm_wdata                   : in    std_logic_vector(31 downto 0);
    aximm_wstrb                   : in    std_logic_vector(3 downto 0);
    aximm_bvalid                  : out   std_logic;
    aximm_bready                  : in    std_logic;
    aximm_bresp                   : out   std_logic_vector(1 downto 0);
    aximm_arvalid                 : in    std_logic;
    aximm_arready                 : out   std_logic;
    aximm_araddr                  : in    std_logic_vector(31 downto 0);
    aximm_arprot                  : in    std_logic_vector(2 downto 0);
    aximm_rvalid                  : out   std_logic;
    aximm_rready                  : in    std_logic;
    aximm_rdata                   : out   std_logic_vector(31 downto 0);
    aximm_rresp                   : out   std_logic_vector(1 downto 0)


    
  );
end entity jesd_ti_jmode30_cocotb_1_0;

architecture jesd_ti_jmode30_cocotb_1_0_arch of jesd_ti_jmode30_cocotb_1_0 is
signal phy_clk        : std_logic;
signal j204_rx_clk    : std_logic;
signal aximm_clk      : std_logic;
signal test_done      : std_logic := '0'; -- this may eventually be written to '1' from CocoTB to end the clock generation. -- @suppress "Signal test_done is never written"

--cocotb doesn't support VHDL packages, so copy the signals we need in Python from the the pacakage so we can get thisl
  signal ctb_JESD_TI_JMODE30_SIZE : Natural := c_JESD_TI_JMODE30_SIZE; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_JESDCONTROL_ADDR : Natural := c_JESD_TI_JMODE30_JESDCONTROL_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_JESDCONTROL_SYSREFDELAY_OFFSET : Natural := c_JESD_TI_JMODE30_JESDCONTROL_SYSREFDELAY_OFFSET; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_JESDCONTROL_JESDENABLE_OFFSET : Natural := c_JESD_TI_JMODE30_JESDCONTROL_JESDENABLE_OFFSET; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANELOCK_ADDR : Natural := c_JESD_TI_JMODE30_LANELOCK_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_FRAMELOCK_ADDR : Natural := c_JESD_TI_JMODE30_FRAMELOCK_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_FRAMECRCERROR_ADDR : Natural := c_JESD_TI_JMODE30_FRAMECRCERROR_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_FRAMEBITERROR_ADDR : Natural := c_JESD_TI_JMODE30_FRAMEBITERROR_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFOOVF_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFOOVF_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFOUF_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFOUF_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_JESDPARSEERRORS_ADDR : Natural := c_JESD_TI_JMODE30_JESDPARSEERRORS_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_JESDPARSEERRORS_LANEALIGNMENT_OFFSET : Natural := c_JESD_TI_JMODE30_JESDPARSEERRORS_LANEALIGNMENT_OFFSET; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_JESDPARSEERRORS_LANEFIFOERR_OFFSET : Natural := c_JESD_TI_JMODE30_JESDPARSEERRORS_LANEFIFOERR_OFFSET; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_SIZE : Natural := c_JESD_TI_JMODE30_LANEFIFO_SIZE; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_0_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_0_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_0_SIZE : Natural := c_JESD_TI_JMODE30_LANEFIFO_0_SIZE; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_0_FIFOCOUNT_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_0_FIFOCOUNT_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_1_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_1_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_1_SIZE : Natural := c_JESD_TI_JMODE30_LANEFIFO_1_SIZE; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_1_FIFOCOUNT_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_1_FIFOCOUNT_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_2_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_2_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_2_SIZE : Natural := c_JESD_TI_JMODE30_LANEFIFO_2_SIZE; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_2_FIFOCOUNT_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_2_FIFOCOUNT_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_3_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_3_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_3_SIZE : Natural := c_JESD_TI_JMODE30_LANEFIFO_3_SIZE; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_3_FIFOCOUNT_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_3_FIFOCOUNT_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_4_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_4_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_4_SIZE : Natural := c_JESD_TI_JMODE30_LANEFIFO_4_SIZE; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_4_FIFOCOUNT_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_4_FIFOCOUNT_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_5_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_5_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_5_SIZE : Natural := c_JESD_TI_JMODE30_LANEFIFO_5_SIZE; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_5_FIFOCOUNT_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_5_FIFOCOUNT_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_6_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_6_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_6_SIZE : Natural := c_JESD_TI_JMODE30_LANEFIFO_6_SIZE; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_6_FIFOCOUNT_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_6_FIFOCOUNT_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_7_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_7_ADDR; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_7_SIZE : Natural := c_JESD_TI_JMODE30_LANEFIFO_7_SIZE; -- @suppress "Unused declaration"
  signal ctb_JESD_TI_JMODE30_LANEFIFO_7_FIFOCOUNT_ADDR : Natural := c_JESD_TI_JMODE30_LANEFIFO_7_FIFOCOUNT_ADDR; -- @suppress "Unused declaration"

signal aximm_clk_delta : std_logic; -- @suppress "Signal aximm_clk_delta is never read"
signal data_from_phy_valid : std_logic_vector(7 downto 0);

begin

  phy_gen : process
  begin
    phy_clk <= '0';
    wait for 40 nS; -- really this should be 412.5MHZ which is 1.2121212121ns , but if we multiply by 33 we get something more represetable in simulation
    phy_clk <= '1';
    wait for 40 nS;
    if test_done='1' then
      wait;
    end if;
  end process phy_gen;

  j204_clk_gen : process
  begin
    j204_rx_clk <= '0';
    wait for 82.5 nS; -- really this should be 200Mhz which is 2.5nS here, but because we multiplied phy clock by 33 we do the same here.
    j204_rx_clk <= '1';
    wait for 82.5 nS;
    if test_done='1' then
      wait;
    end if;
  end process j204_clk_gen;

  axi_clk_gen : process
  begin
    aximm_clk <= '0';
    wait for 165 nS; -- really this should be 100Mhz which is 5nS here, but because we multiplied phy clock by 33 we do the same here.
    aximm_clk <= '1';
    wait for 165 nS;
    if test_done='1' then
      wait;
    end if;
  end process axi_clk_gen;
  


aximm_clk_delta <= aximm_clk after 10 ps;

data_from_phy_valid <= (others => i_data_from_phy_valid);

uut : entity siriushdl.jesd_ti_jmode30_1_0
  generic map(
    g_lane_fifo_size      => g_lane_fifo_size,
    g_lane_fifo_start_margin => 24,
    g_lane_fifo_error_margin => 8,
    g_sh_lock_threshold   => g_sh_lock_threshold,
    g_sh_unlock_threshold => g_sh_unlock_threshold
  )
  port map(
    i_phy_clk             => phy_clk,
    i_phy_clk_reset       => i_phy_clk_reset,
    i_data_from_phy       => i_data_from_phy,
    i_data_from_phy_valid => data_from_phy_valid,
    i_sys_ref             => i_sys_ref,
    i_j204_rx_clk         => j204_rx_clk,
    o_jesd_status         => o_jesd_status,
    i_jesd_reset          => i_jesd_reset,
    o_j204c_rx_avst_data  => o_j204c_rx_avst_data,
    o_j204c_rx_avst_valid => o_j204c_rx_avst_valid,
    o_j204c_link_ready    => o_j204c_link_ready,
    o_j204c_rx_cmd_valid  => o_j204c_rx_cmd_valid,
    i_aximm_clk           => aximm_clk,
    i_aximm_reset         => i_aximm_reset,
    i_aximm_c_to_w.awvalid    => aximm_awvalid,
    i_aximm_c_to_w.awaddr     => unsigned(aximm_awaddr),
    i_aximm_c_to_w.awprot     => aximm_awprot,
    i_aximm_c_to_w.wvalid     => aximm_wvalid,
    i_aximm_c_to_w.wdata      => aximm_wdata,
    i_aximm_c_to_w.wstrb      => aximm_wstrb,
    i_aximm_c_to_w.bready     => aximm_bready,
    i_aximm_c_to_w.arvalid    => aximm_arvalid,
    i_aximm_c_to_w.araddr     => unsigned(aximm_araddr),
    i_aximm_c_to_w.arprot     => aximm_arprot,
    i_aximm_c_to_w.rready     => aximm_rready,
    o_aximm_w_to_c.awready    => aximm_awready,
    o_aximm_w_to_c.wready     => aximm_wready,
    o_aximm_w_to_c.bvalid     => aximm_bvalid,
    o_aximm_w_to_c.bresp      => aximm_bresp,
    o_aximm_w_to_c.arready    => aximm_arready,
    o_aximm_w_to_c.rvalid     => aximm_rvalid,
    o_aximm_w_to_c.rdata      => aximm_rdata,
    o_aximm_w_to_c.rresp      => aximm_rresp
  );



end architecture jesd_ti_jmode30_cocotb_1_0_arch;
