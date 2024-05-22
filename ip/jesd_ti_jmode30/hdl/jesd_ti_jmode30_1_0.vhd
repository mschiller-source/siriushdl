-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   jesd_ti_jmode30_1_0
-- Created by: Matthew Schiller
-- Created on: May 21, 2024
-- Description: Wraps the JESD_mode30_lane align block with the following
-- * Async Registers for Sysref
-- * AXIMM interface for JESD status and control
-- * ADC Sample parsing (exclusion of non-used bits in the frame)
-- * Create the Output Lock signal
-- * Also Instantiates the DBE_Input_Process
--
--------------------------------------------------------------------------------
-- Copyright NRAO 10/24/2023
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity jesd_ti_jmode30_1_0 is
  generic (
    --g_lanes                   : integer := 8;
    g_lane_fifo_size          : integer := 1024;
    g_sh_lock_threshold       : integer := 64;
    g_sh_unlock_threshold     : integer := 16
    );
  
  port(
    i_phy_clk                     : in  std_logic;
    i_phy_clk_reset               : in  std_logic; --from DBE Input Processor

    i_data_from_phy               : in  std_logic_vector(255 downto 0); -- This assumes that the higher level parses the 80 bit inteferace to the actual Intel PHY into the 32 bit interface we plan to require
    i_data_from_phy_valid         : in  std_logic;

    i_sys_ref                     : in std_logic;

    i_j204_rx_clk                 : in  std_logic;             -- 200MHz "Frame" Clock (8GSPS) or 175MHz (7GSPS)            -- 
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

    i_aximm_clk                   : in    std_logic;
    i_aximm_reset                 : in    std_logic; -- positive asserted reset!
    i_jesd_pllreset               : in    std_logic; -- aximm clock reset, from DBE Input Processor
    i_aximm_c_to_w                : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
    o_aximm_w_to_c                : out   t_axi_mm_lite32_w_to_c

    
  );
end entity jesd_ti_jmode30_1_0;

architecture jesd_ti_jmode30_1_0_arch of jesd_ti_jmode30_1_0 is
constant c_lane_count             : integer := 8; -- the parsing logic for JMode30 will break if this is not 8
signal frame_data                 : slv_array(c_lane_count-1 downto 0)(63 downto 0);
signal frame_data_unswapped       : slv_array(c_lane_count-1 downto 0)(63 downto 0);
signal frame_start                : std_logic;
signal frame_end                  : std_logic; -- @suppress "signal frame_end is never read"
signal frame_data_valid           : std_logic;
signal frame_ready                : std_logic;
signal sys_ref_noclk_d1           : std_logic;
signal sys_ref_noclk_d2           : std_logic;
signal sys_ref_noclk_d3           : std_logic;


-- register control sigs
signal enable_jesd_j204clk        : std_logic;
signal sys_ref_delay_j204clk      : unsigned(15 downto 0);
-- register status sigs
signal lane_lock_phyclk           : std_logic_vector(c_lane_count-1 downto 0);
signal frame_lock_phyclk          : std_logic_vector(c_lane_count-1 downto 0);
signal frame_bit_error_phyclk     : std_logic_vector(c_lane_count-1 downto 0);
signal frame_crc_error_phyclk     : std_logic_vector(c_lane_count-1 downto 0);
signal lane_fifo_count_phyclk     : unsigned_array(c_lane_count-1 downto 0)(f_log2_ceil(g_lane_fifo_size) downto 0);
signal lane_fifo_overflow_phyclk  : std_logic_vector(c_lane_count-1 downto 0);

signal error_j204clk              : std_logic_vector(31 downto 0);


begin

-- clock in the signal we'll need to set special timing constraints on
sys_ref: process (i_j204_rx_clk)
begin
  if rising_edge(i_j204_rx_clk) then
    sys_ref_noclk_d1 <= i_sys_ref;
    sys_ref_noclk_d2 <= sys_ref_noclk_d1;
    sys_ref_noclk_d3 <= sys_ref_noclk_d2;
  end if;
end process sys_ref;

-- Since this block has status bits internally (it's own AXI Interface)
-- DOn't use JESD status
o_jesd_status <= (others => '0');

-- Implement the lane align block first to convert to the frame clock and achieve JESD sync


lane_align_inst : entity work.jesd_mode30_lane_align_1_0
  generic map(
    g_lanes               => c_lane_count,
    g_lane_fifo_size      => g_lane_fifo_size,
    g_sh_lock_threshold   => g_sh_lock_threshold,
    g_sh_unlock_threshold => g_sh_unlock_threshold
  )
  port map(
    i_clk                  => i_phy_clk,
    i_reset                => i_phy_clk_reset,
    i_data_from_phy        => i_data_from_phy,
    i_data_from_phy_valid  => i_data_from_phy_valid,
    o_lane_lock_status     => lane_lock_phyclk,
    o_multiframe_lock      => frame_lock_phyclk,
    o_frame_bit_error      => frame_bit_error_phyclk,
    o_frame_crc_error      => frame_crc_error_phyclk,
    o_lane_fifo_count      => lane_fifo_count_phyclk,
    o_lane_fifo_overflow   => lane_fifo_overflow_phyclk,
    i_j204_rx_clk          => i_j204_rx_clk,
    i_j204_rx_clk_reset    => i_jesd_reset,
    o_frame_data           => frame_data,
    o_frame_start          => frame_start,
    o_frame_end            => frame_end,
    o_frame_data_valid     => frame_data_valid,
    o_link_ready           => frame_ready,
    i_enable_jesd          => enable_jesd_j204clk,
    i_sys_ref              => sys_ref_noclk_d3,
    i_sys_ref_delay        => sys_ref_delay_j204clk,
    o_lane_alignment_error => error_j204clk(16),
    o_jesd_fifo_error      => error_j204clk(17),
    o_lane_fifo_underflow  => error_j204clk(c_lane_count-1 downto 0)
  );

  -- Assumptions:
  -- DA0 = L0
  -- ..
  -- DA3 = L3
  -- DB0 = L4
  -- ..
  -- DB3 = L7
  -- 
  -- As per the TI Data sheet
  -- Samples Go arrive in the following fashion
  -- S0 = L0
  -- S2 = L1
  -- S4 = L2 
  -- S6 = L3
  -- S1 = L4
  -- S3 = L5
  -- S5 = L6
  -- S7 = L7
  --
  -- After 5 samples on each lane (60 bits), there will be 4 "garbage bits" (3 downto 0), which will be discarded in the parsing logic.
  frame_data_unswapped(0) <= frame_data(0);
  frame_data_unswapped(1) <= frame_data(4);
  frame_data_unswapped(2) <= frame_data(1);
  frame_data_unswapped(3) <= frame_data(5);
  frame_data_unswapped(4) <= frame_data(2);
  frame_data_unswapped(5) <= frame_data(6);
  frame_data_unswapped(6) <= frame_data(3);
  frame_data_unswapped(7) <= frame_data(7);
  assert c_lane_count = 8 report "Parsing logic only implemented for TI Jmode30, which is 8 lanes"  severity failure;
  sample_generate: for out_gen in 0 to 4 generate
  begin
    lane_generate: for lane_gen in 0 to 7 generate
    begin
      -- this should parse out the data, with the earliest sample in 11:00, then 23:12, etc.
      o_j204c_rx_avst_data(((out_gen*8+lane_gen)*12)+11 downto ((out_gen*8+lane_gen)*12)) <= frame_data_unswapped(lane_gen)(63-(out_gen*12) downto 52-(out_gen*12));
    end generate lane_generate;
  end generate sample_generate;
  o_j204c_rx_avst_valid <= frame_data_valid;
  o_j204c_link_ready    <= frame_ready;
  o_j204c_rx_cmd_valid  <= frame_start; -- we don't include the frame end signal on the output signal

  








end architecture jesd_ti_jmode30_1_0_arch;
