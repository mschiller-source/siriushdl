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

entity jesd_ti_jmode30_1_0 is
  generic (
    --g_lanes                   : integer := 8;
    g_lane_fifo_size              : integer := 1024;
    g_lane_fifo_start_margin      : integer := 16;
    g_lane_fifo_error_margin      : integer := 4;
    g_sh_lock_threshold           : integer := 64;
    g_sh_unlock_threshold         : integer := 16
    );
  
  port(
    i_phy_clk                     : in  std_logic;
    i_phy_clk_reset               : in  std_logic; --from DBE Input Processor

    i_data_from_phy               : in  std_logic_vector(255 downto 0); -- This assumes that the higher level parses the 80 bit inteferace to the actual Intel PHY into the 32 bit interface we plan to require
    i_data_from_phy_valid         : in  std_logic_vector(7 downto 0);

    i_sys_ref                     : in std_logic;

    i_j204_rx_clk                 : in  std_logic;             -- 200MHz "Frame" Clock (8GSPS) or 175MHz (7GSPS)            -- 
    -- note this block will work best if the RxLink and RxFrame clk are the same we don't support seperate clocks for avst and cmd
    -- That should be possible if the JESD core is operating in the mode that has those the same frequency
    

    o_jesd_status                 : out std_logic_vector(31 downto 0); -- status signals to send to DBE on j204rx_clock
    i_jesd_reset                  : in std_logic; -- j204_rx_clock domain reset from DBE Input Processor
    
    o_j204c_rx_avst_data          : out std_logic_vector(479 downto 0);   -- g_lanes really should be 8 for mode30, but the block may be able to do other modes                  
    -- ADC12SJ5200RF JMODE 30 uses a 240/256 format with "tail bits"
    -- Therefore this is a full 64/66 frame across eight lanes.
    -- 12.375Gbps data x 8 lanes = 99Gbit/sec *64/66 = 96gbit/sec
    -- Note it's assumed that this has the oldest sample in the lowest bits.  eg 11:0 = the oldest sample, so when we parse the data we need to make that happen!
    o_j204c_rx_avst_valid         : out  std_logic;                                          -- valid
    o_j204c_link_ready            : out  std_logic;
    o_j204c_rx_cmd_valid          : out  std_logic;                                          -- valid

    i_aximm_clk                   : in    std_logic;
    i_aximm_reset                 : in    std_logic; -- positive asserted reset!
    --i_jesd_pllreset               : in    std_logic; -- aximm clock reset, from DBE Input Processor
    i_aximm_c_to_w                : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
    o_aximm_w_to_c                : out   t_axi_mm_lite32_w_to_c

    
  );
end entity jesd_ti_jmode30_1_0;

architecture jesd_ti_jmode30_1_0_arch of jesd_ti_jmode30_1_0 is
constant c_lane_count             : integer := 8; -- the parsing logic for JMode30 will break if this is not 8
signal frame_data                 : slv_array(c_lane_count-1 downto 0)(63 downto 0);
signal frame_data_unswapped       : slv_array(c_lane_count-1 downto 0)(63 downto 0);
signal frame_start                : std_logic;
signal frame_end                  : std_logic; -- @suppress "Signal frame_end is never read"
signal frame_data_valid           : std_logic;
signal frame_ready                : std_logic;
signal sys_ref_noclk_d1           : std_logic;
signal sys_ref_noclk_d2           : std_logic;
signal sys_ref_noclk_d3           : std_logic;


-- register control sigs
signal enable_jesd_j204clk        : std_logic;
signal bit_rev_ctl_j204clk        : std_logic;
signal sys_ref_delay_j204clk      : unsigned(15 downto 0);
signal jesd_control_j204clk       : std_logic_vector(31 downto 0);
signal jesd_control_phyclk        : std_logic_vector(31 downto 0);
-- register status sigs
signal lane_lock_phyclk           : std_logic_vector(c_lane_count-1 downto 0);
signal frame_lock_phyclk          : std_logic_vector(c_lane_count-1 downto 0);
signal frame_bit_error_phyclk     : std_logic_vector(c_lane_count-1 downto 0);
signal frame_crc_error_phyclk     : std_logic_vector(c_lane_count-1 downto 0);
signal lane_fifo_count_phyclk     : unsigned_array(c_lane_count-1 downto 0)(f_log2_ceil(g_lane_fifo_size) downto 0);
signal lane_fifo_overflow_phyclk  : std_logic_vector(c_lane_count-1 downto 0);
signal lane_fifo_underflow_j204clk: std_logic_vector(c_lane_count-1 downto 0);
signal error_j204clk              : std_logic_vector(1 downto 0);
signal lane_cc_ready              : std_logic;
signal frame_cc_ready             : std_logic;


signal lane_lock_axiclk           : std_logic_vector(31 downto 0) := (others => '0');
signal frame_lock_axiclk          : std_logic_vector(31 downto 0) := (others => '0');
signal frame_bit_error_axiclk     : std_logic_vector(31 downto 0);
signal frame_crc_error_axiclk     : std_logic_vector(31 downto 0);
signal lane_fifo_count_axiclk     : slv_array(7 downto 0)(31 downto 0) := (others => (others => '0'));
signal lane_fifo_overflow_axiclk  : std_logic_vector(31 downto 0);
signal lane_fifo_underflow_axi4clk: std_logic_vector(31 downto 0);
signal error_axiclk               : std_logic_vector(31 downto 0);

signal jesd_control_axiclk        : std_logic_Vector(31 downto 0);
signal new_jesd_control_axiclk    : std_logic;
signal jesd_control_cc_complete   : std_logic;
signal jesd_err_reset             : std_logic;
signal bit_rev_crc_j204clk        : std_logic;

signal data_from_phy_valid_d      : slv_array(15 downto 0)(7 downto 0);
signal data_from_phy_d            : slv_array(15 downto 0)(255 downto 0);
signal data_from_phy              : std_logic_vector(255 downto 0);
signal data_from_phy_valid        : std_logic_vector(7 downto 0);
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


data_delay_mux : process (i_phy_clk)
begin
  if rising_edge(i_phy_clk) then
    data_from_phy_d(0)                  <= i_data_from_phy;
    data_from_phy_d(15 downto 1)        <= data_From_phy_d(14 downto 0);
    data_from_phy_valid_d(0)            <= i_data_from_phy_valid;
    data_from_phy_valid_d(15 downto 1)  <= data_from_phy_valid_d(14 downto 0);
    if jesd_control_phyclk(c_JESD_TI_JMODE30_JESDCONTROL_DATADELAYFLAG_OFFSET)='0' then
      data_from_phy                     <= i_data_from_phy;
      data_from_phy_valid               <= i_data_from_phy_valid;
    else
      data_from_phy                     <= data_from_phy_d(15);
      data_from_phy_valid               <= data_from_phy_valid_d(15);
    end if;
  end if;
end process data_delay_mux;


lane_align_inst : entity siriushdl.jesd_mode30_lane_align_1_0
  generic map(
    g_lanes               => c_lane_count,
    g_lane_fifo_size      => g_lane_fifo_size,
    g_start_margin        => g_lane_fifo_start_margin,
    g_error_margin        => g_lane_fifo_error_margin,
    g_sh_lock_threshold   => g_sh_lock_threshold,
    g_sh_unlock_threshold => g_sh_unlock_threshold
  )
  port map(
    i_clk                  => i_phy_clk,
    i_reset                => i_phy_clk_reset,
    i_data_from_phy        => data_from_phy,
    i_data_from_phy_valid  => data_from_phy_valid,
    i_reset_err_reset_phy  => jesd_err_reset,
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
    i_bit_rev_ctl          => bit_rev_ctl_j204clk,
    i_bit_rev_crc          => bit_rev_crc_j204clk,
    i_sys_ref              => sys_ref_noclk_d3,
    i_sys_ref_delay        => sys_ref_delay_j204clk,
    o_lane_alignment_error => error_j204clk(0),
    o_jesd_fifo_error      => error_j204clk(1),
    o_lane_fifo_underflow  => lane_fifo_underflow_j204clk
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

  



axi_reg_inst : entity siriushdl.jesd_ti_jmode30_cheby_1_0
  port map(
    aclk                                => i_aximm_clk,
    areset_n                            => not(i_aximm_reset),
    awvalid                             => i_aximm_c_to_w.awvalid,
    awready                             => o_aximm_w_to_c.awready,
    awaddr                              => std_logic_vector(i_aximm_c_to_w.awaddr(5 downto 2)),
    awprot                              => i_aximm_c_to_w.awprot,
    wvalid                              => i_aximm_c_to_w.wvalid,
    wready                              => o_aximm_w_to_c.wready,
    wdata                               => i_aximm_c_to_w.wdata,
    wstrb                               => i_aximm_c_to_w.wstrb,
    bvalid                              => o_aximm_w_to_c.bvalid,
    bready                              => i_aximm_c_to_w.bready,
    bresp                               => o_aximm_w_to_c.bresp,
    arvalid                             => i_aximm_c_to_w.arvalid,
    arready                             => o_aximm_w_to_c.arready,
    araddr                              => std_logic_vector(i_aximm_c_to_w.araddr(5 downto 2)),
    arprot                              => i_aximm_c_to_w.arprot,
    rvalid                              => o_aximm_w_to_c.rvalid,
    rready                              => i_aximm_c_to_w.rready,
    rdata                               => o_aximm_w_to_c.rdata,
    rresp                               => o_aximm_w_to_c.rresp,
    JesdControl_o                       => jesd_control_axiclk,
    JesdControl_wr_o                    => new_jesd_control_axiclk,
    JesdControl_wack_i                  => jesd_control_cc_complete,
    LaneLock_i                          => lane_lock_axiclk,
    FrameLock_i                         => frame_lock_axiclk,
    FrameCRCError_i                     => frame_crc_error_axiclk,
    FrameBitError_i                     => frame_bit_error_axiclk,
    LaneFifoOVF_i                       => lane_fifo_overflow_axiclk,
    LaneFifoUF_i                        => lane_fifo_underflow_axi4clk,
    JESDParseErrors_i                   => error_axiclk,
    LaneFifo_0_FifoCount_i              => lane_fifo_count_axiclk(0),
    LaneFifo_1_FifoCount_i              => lane_fifo_count_axiclk(1),
    LaneFifo_2_FifoCount_i              => lane_fifo_count_axiclk(2),
    LaneFifo_3_FifoCount_i              => lane_fifo_count_axiclk(3),
    LaneFifo_4_FifoCount_i              => lane_fifo_count_axiclk(4),
    LaneFifo_5_FifoCount_i              => lane_fifo_count_axiclk(5),
    LaneFifo_6_FifoCount_i              => lane_fifo_count_axiclk(6),
    LaneFifo_7_FifoCount_i              => lane_fifo_count_axiclk(7)
  );


  lanelock_cc_inst : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => lane_lock_phyclk'length
  )
  port map(
    i_clkA                    => i_phy_clk,
    i_reset_clkA              => i_phy_clk_reset,
    i_data_clkA               => lane_lock_phyclk,
    i_data_valid_clkA         => lane_cc_ready,
    o_data_ready_clkA         => lane_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => lane_lock_axiclk(lane_lock_phyclk'length-1 downto 0),
    o_data_valid              => open
  );
  framelock_cc_inst : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => frame_lock_phyclk'length
  )
  port map(
    i_clkA                    => i_phy_clk,
    i_reset_clkA              => i_phy_clk_reset,
    i_data_clkA               => frame_lock_phyclk,
    i_data_valid_clkA         => frame_cc_ready,
    o_data_ready_clkA         => frame_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => frame_lock_axiclk(frame_lock_phyclk'length-1 downto 0),
    o_data_valid              => open
  );

lanegen : for lanenum in 0 to c_lane_count-1 generate
signal cc_ready : std_logic;
begin
  fifocount_cc_inst : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => (f_log2_ceil(g_lane_fifo_size)+1)
  )
  port map(
    i_clkA                    => i_phy_clk,
    i_reset_clkA              => i_phy_clk_reset,
    i_data_clkA               => std_logic_vector(lane_fifo_count_phyclk(lanenum)),
    i_data_valid_clkA         => cc_ready,
    o_data_ready_clkA         => cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => lane_fifo_count_axiclk(lanenum)(f_log2_ceil(g_lane_fifo_size) downto 0),
    o_data_valid              => open
  );
end generate lanegen;

framebit_error_gen : for idx in 0 to frame_bit_error_phyclk'length-1 generate
signal fbit_err : std_logic;
signal fbit_rdy : std_logic;

begin
  fbit_err                   <= frame_bit_error_phyclk(idx) and fbit_rdy;
  framebit_error_cc : entity siriushdl.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_phy_clk,
      i_clkA_reset           => i_phy_clk_reset,
      i_input_pulse_clkA     => fbit_err,
      o_ready_for_pulse_clkA => fbit_rdy,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => frame_bit_error_axiclk(idx)
    );
end generate framebit_error_gen;

crcbit_error_gen : for idx in 0 to frame_crc_error_phyclk'length-1 generate
  signal cc_frame_error_in : std_logic;
  signal cc_frame_err_rdy  : std_logic;
begin
  cc_frame_error_in <= frame_crc_error_phyclk(idx) and cc_frame_err_rdy;
  crc_error_cc : entity siriushdl.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_phy_clk,
      i_clkA_reset           => i_phy_clk_reset,
      i_input_pulse_clkA     => cc_frame_error_in,
      o_ready_for_pulse_clkA => cc_frame_err_rdy,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => frame_crc_error_axiclk(idx)
    );
end generate crcbit_error_gen;

ovf_error_gen : for idx in 0 to lane_fifo_overflow_phyclk'length-1 generate
signal lf_ovf_rdy : std_logic;
signal lf_ovf_in  : std_logic;
begin
  lf_ovf_in <= lane_fifo_overflow_phyclk(idx) and lf_ovf_rdy;
  
  ovf_error_cc : entity siriushdl.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_phy_clk,
      i_clkA_reset           => i_phy_clk_reset,
      i_input_pulse_clkA     => lf_ovf_in,
      o_ready_for_pulse_clkA => lf_ovf_rdy,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => lane_fifo_overflow_axiclk(idx)
    );
end generate ovf_error_gen;

uf_error_gen : for idx in 0 to lane_fifo_overflow_phyclk'length-1 generate
signal uf_err : std_logic;
signal uf_rdy : std_logic;
begin
  uf_err  <= lane_fifo_underflow_j204clk(idx) and uf_rdy;
  uf_error_cc : entity siriushdl.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_j204_rx_clk,
      i_clkA_reset           => i_jesd_reset,
      i_input_pulse_clkA     => uf_err,
      o_ready_for_pulse_clkA => uf_rdy,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => lane_fifo_underflow_axi4clk(idx)
    );
end generate uf_error_gen;
jesd_error_gen : for idx in 0 to error_j204clk'length-1 generate
  signal err_j204 : std_logic;
  signal err_rdy  : std_logic;
begin
  err_j204  <= error_j204clk(idx) and err_rdy; 
  jesd_error_cc : entity siriushdl.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_j204_rx_clk,
      i_clkA_reset           => i_jesd_reset,
      i_input_pulse_clkA     => err_j204,
      o_ready_for_pulse_clkA => err_rdy,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => error_axiclk(idx)
    );
end generate jesd_error_gen;
jesdcontrol_ccphy_inst : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => jesd_control_axiclk'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => jesd_control_axiclk,
    i_data_valid_clkA         => new_jesd_control_axiclk,
    o_data_ready_clkA         => open,
    o_data_ack_clkA           => open,
    i_clkB                    => i_phy_clk,
    i_reset_clkB              => jesd_err_reset,
    o_data                    => jesd_control_phyclk,
    o_data_valid              => open
  );

jesdcontrol_cc_inst : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => jesd_control_axiclk'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => jesd_control_axiclk,
    i_data_valid_clkA         => new_jesd_control_axiclk,
    o_data_ready_clkA         => open,
    o_data_ack_clkA           => jesd_control_cc_complete,
    i_clkB                    => i_j204_rx_clk,
    i_reset_clkB              => i_jesd_reset,
    o_data                    => jesd_control_j204clk,
    o_data_valid              => open
  );
enable_jesd_j204clk   <= jesd_control_j204clk(c_JESD_TI_JMODE30_JESDCONTROL_JESDENABLE_OFFSET);
bit_rev_ctl_j204clk   <= jesd_control_j204clk(c_JESD_TI_JMODE30_JESDCONTROL_BITREVCTRL_OFFSET);
bit_rev_crc_j204clk   <= jesd_control_j204clk(c_JESD_TI_JMODE30_JESDCONTROL_BITREVCRC_OFFSET);

sys_ref_delay_j204clk <= unsigned(jesd_control_j204clk(c_JESD_TI_JMODE30_JESDCONTROL_SYSREFDELAY_OFFSET+15 downto c_JESD_TI_JMODE30_JESDCONTROL_SYSREFDELAY_OFFSET));
  jesd_err_reset_cc : entity siriushdl.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_aximm_clk,
      i_clkA_reset           => i_aximm_reset,
      i_input_pulse_clkA     => jesd_control_axiclk(c_JESD_TI_JMODE30_JESDCONTROL_JESDERRORCNTRESET_OFFSET) and new_jesd_control_axiclk,
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_phy_clk,
      i_clkB_reset           => i_phy_clk_reset,
      o_output_pulse_clkB    => jesd_err_reset
    );




end architecture jesd_ti_jmode30_1_0_arch;
