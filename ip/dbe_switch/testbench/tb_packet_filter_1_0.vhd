--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Egress Port Test Bench:
--
-- In this Test Bench there are 5 processes, 4 of which are managed by the sequencer
--  - Process 0: Sequencer
--  - Process 1: Configurer
--  - Process 2: Generator
--  - Process 3: Analyzer
--  - Process 4: Status Monitor
--  - The indexing on the process_flags_record follows the indexing shown here (i.e. process_flags(1) --> configurer)
--
--  - Unlike some VUnit TBs, this one requires specific coordinate between the test case and the expected results.
--    Instead of exposing test-case parameters to VUnit for full control over testing, the test-case parameters are
--    compiled internally to allow for pre-set cases with well established expected results. Regression is controlled
--    through selection of the desired test_select generic.
--
--  - Test cases cover:
--    - Every packet size (1 SOP/1 EOP) per clock cycle (optimal SOP location and random SOP location)
--      Expect to receive correct number of pkts (all transmitted packets), bytes per packet, min/max packet size distribution, and drop count (0)
--
--    - Combinations of 2 SOPs per clock cycle
--      - Expect to receive correct number of pkts (half of transmitted packets)
--      - Packet size expectations match the size of the packet passed through (the second packet)
--      - Packet size distribution matches the size of the packet passed through (the second packet)
--
--    - Combinations of 2 EOPs per clock cycle
--      - Expect to receive correct number of pkts (half of transmitted packets), bytes per packet, min/max packet size distribution, and drop count (half of transmitted packets)
--      - Packet size expectations match the size of the packet passed through (the first packet)
--      - Packet size distribution matches the size of the packet passed through (the first packet)
--
--    - Random backpressure via port_dest_ready
--      - Correct accounting of all packets (RX + drop = TX)
--      - Expects the requested number of TX errors to be passed through to the RX side
--      - Still checks for:
--          - Min/max packet size distribution
--          - Recieved traffic within +/- specified tolerate of the specified tx_rate
--        but any errors are demoted to warnings.
--
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library vunit_lib;
  context vunit_lib.vunit_context;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.natural_array;
  use siriushdl.pkg_sirius_def.boolean_array;
  use siriushdl.pkg_sirius_def.real_array;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.common_tb_package.all;
  use siriushdl.ethernet_tb_package.all;
  use siriushdl.seg_bus_package_common.all;
  use siriushdl.seg_bus_package.all;
  use siriushdl.seg_bus_tb_package.all;
  use siriushdl.random_tb_package.rand_int;
  use siriushdl.protocol_tb_package.all;

entity tb_packet_filter_1_0 is
  generic(
    g_test_select  : natural range 0 to 46;
    runner_cfg   : string -- Required for VUnit
  );
end entity;

architecture tb of tb_packet_filter_1_0 is
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type test_case is record
    bp_mode           : natural;
    sop_seg_mode      : natural;
    num_tx_pkts       : natural;
    tx_rate_gbps      : real;
    frame_len_mode    : natural;
    frame_len_min     : natural;
    frame_len_max     : natural;
    frame_len_seq     : natural_array(31 downto 0);
  end record;

  type test_case_array is array (natural range <>) of test_case;

  type test_config_record is record
    tx_config    : tx_config_record;
    frame_config : ethernet_frame_def;
    rx_config    : rx_config_record;
  end record;

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant tb_name : string := "tb_packet_filter.vhd";

  -- The test cases are directly built using the assumption of a bus with 16 segments
  -- If these constants change, the test cases need to be reviewed to 
  constant seg_bus_width        : natural := 1024;
  constant num_segs             : natural := 16;

  constant seg_bus_width_bytes  : natural := seg_bus_width/8;
  constant seg_width_bits       : natural := seg_bus_width/num_segs;
  constant seg_width_bytes      : natural := seg_width_bits/8;
  constant min_frame_size_bytes : natural := 2*seg_width_bytes;
  -- +1 to make sure there are enough bits to actually represent the number
  -- E.g. Representing 8 takes 4 bits but f_log2_ceil(8) = 3
  constant eop_empty_bits       : natural := f_log2_ceil((seg_width_bytes-1)+1);

  constant num_processes      : natural := 5;
  --constant p_0_sequencer      : natural := 0;
  constant p_1_config         : natural := 1;
  constant p_2_gen            : natural := 2;
  constant p_3_ana            : natural := 3;
  constant p_4_stats_mon      : natural := 4;

  constant num_clks : natural := 1;

  -- Interface clock
  constant eth_mac_tx_clk_mhz           : real := 415.078125;
  constant eth_mac_tx_clk_mhz_period_ns : time := (1.0/(eth_mac_tx_clk_mhz/1.0E3)) * 1.0 ns;

  -- Effective clock
  constant eth_400g_tx_clk_mhz : real := 390.625;

  constant clk_config : clk_config_array(num_clks-1 downto 0) := (
    -- Ethernet MAC IP TX Clk
    0 => (period_ns      => eth_mac_tx_clk_mhz_period_ns, -- 390.625 MHz
          duty_cycle_pct => 0.50)                         -- 50% duty cycle
  );

  constant rst_config : rst_config_record := (
    active_lvl          => '1',
    pre_rst_duration_ns => 0.0 ns,
    rst_duration_ns     => 200.0 ns
  );

  constant test_config_null : test_config_record := (
    tx_config    => tx_config_null,
    frame_config => ethernet_frame_def_null,
    rx_config    => rx_config_null
  );

  constant test_cases : test_case_array(46 downto 0) := (
    -----------------------------------------------------------------------------------------------------
    -- Every packet size (1 SOP/1 EOP) per clock cycle (optimal SOP location and random SOP location)
    -- Also generates random tx_errors to pass through to the filtered interface
    -----------------------------------------------------------------------------------------------------
    0 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          num_tx_pkts    => 9600-64,
          tx_rate_gbps   => (real(seg_bus_width) * eth_mac_tx_clk_mhz)*0.75/1.0E3,  -- 3/4 bus capacity, 
          frame_len_mode => 1,  -- Incrementing frames
          frame_len_min  => 64, 
          frame_len_max  => 9600,
          frame_len_seq  => (others=>0)), -- Unused in this test

    1 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 1,  -- Random SOP location
          num_tx_pkts    => 9600-64,
          tx_rate_gbps   => (real(seg_bus_width) * eth_mac_tx_clk_mhz)*0.75/1.0E3,  -- 3/4 bus capacity, 
          frame_len_mode => 1,  -- Incrementing frames
          frame_len_min  => 64, 
          frame_len_max  => 9600,
          frame_len_seq  => (others=>0)), -- Unused in this test

    -----------------------------------------------------------------------------------------------------
    -- Combinations of 2 SOPs per clock cycle
    -----------------------------------------------------------------------------------------------------
    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 13
    2 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 12
    3 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+1*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 11
    4 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+2*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 10
    5 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+3*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 9
    6 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+4*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 8
    7 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+5*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 7
    8 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+6*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 6
    9 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+7*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 5
   10 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+8*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 4
   11 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+9*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 3
   12 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+10*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 2
   13 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+11*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 1
   14 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+12*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      SOP1 on segment 15
    --      SOP2 on segment 0
   15 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>min_frame_size_bytes+13*seg_width_bytes,
                             1=>seg_bus_width_bytes+1,
                             others=>0)),

    -----------------------------------------------------------------------------------------------------
    -- Combinations of 2 EOPs per clock cycle
    -----------------------------------------------------------------------------------------------------
    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 15
    --      SOP1 on segment 14
    --      EOP2 on segment 13
   16 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+1*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 14
    --      SOP1 on segment 13
    --      EOP2 on segment 12
   17 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+2*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 13
    --      SOP1 on segment 12
    --      EOP2 on segment 11
   18 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+3*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 12
    --      SOP1 on segment 11
    --      EOP2 on segment 10
   19 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+4*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 11
    --      SOP1 on segment 10
    --      EOP2 on segment 9
   20 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+5*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 10
    --      SOP1 on segment 9
    --      EOP2 on segment 8
   21 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+6*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 9
    --      SOP1 on segment 8
    --      EOP2 on segment 7
   22 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+7*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 8
    --      SOP1 on segment 7
    --      EOP2 on segment 6
   23 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+8*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 7
    --      SOP1 on segment 6
    --      EOP2 on segment 5
   24 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+9*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 6
    --      SOP1 on segment 5
    --      EOP2 on segment 4
   25 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+10*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 5
    --      SOP1 on segment 4
    --      EOP2 on segment 3
   26 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+11*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 4
    --      SOP1 on segment 3
    --      EOP2 on segment 2
   27 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+12*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 3
    --      SOP1 on segment 2
    --      EOP2 on segment 1
   28 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+13*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 2
    --      SOP1 on segment 1
    --      EOP2 on segment 0
   29 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 2,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+14*seg_width_bytes,
                             1=>min_frame_size_bytes,
                             others=>0)),

    -----------------------------------------------------------------------------------------------------
    -- 1 good packet (to set next SOP location) + 1 padded packet (<= seg_bus_width_bytes) + 1 dropped packet (due to previous packet being padded)
    -----------------------------------------------------------------------------------------------------
    -- Part 1 where the packet needing padding is = 1 word
    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 15
    --      SOP1 on segment 14
   30 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+1*seg_width_bytes,
                             1=>seg_bus_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 14
    --      SOP1 on segment 13
   31 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+2*seg_width_bytes,
                             1=>seg_bus_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 13
    --      SOP1 on segment 12
   32 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+3*seg_width_bytes,
                             1=>seg_bus_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 12
    --      SOP1 on segment 11
   33 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+4*seg_width_bytes,
                             1=>seg_bus_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 11
    --      SOP1 on segment 10
   34 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+5*seg_width_bytes,
                             1=>seg_bus_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 10
    --      SOP1 on segment 9
   35 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+6*seg_width_bytes,
                             1=>seg_bus_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 9
    --      SOP1 on segment 8
   36 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+7*seg_width_bytes,
                             1=>seg_bus_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 8
    --      SOP1 on segment 7
   37 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+8*seg_width_bytes,
                             1=>seg_bus_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- Part 2 where the packet needing padding is equal to 1 word
    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 7
    --      SOP1 on segment 6
   38 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+9*seg_width_bytes,
                             1=>seg_bus_width_bytes-seg_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 6
    --      SOP1 on segment 5
   39 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+10*seg_width_bytes,
                             1=>seg_bus_width_bytes-seg_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 5
    --      SOP1 on segment 4
   40 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+11*seg_width_bytes,
                             1=>seg_bus_width_bytes-seg_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 4
    --      SOP1 on segment 3
   41 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+12*seg_width_bytes,
                             1=>seg_bus_width_bytes-seg_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 3
    --      SOP1 on segment 2
   42 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+13*seg_width_bytes,
                             1=>seg_bus_width_bytes-seg_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -- E.g. For 1024-bits w/ 16 segments
    --      EOP1 on segment 2
    --      SOP1 on segment 1
   43 => (bp_mode        => 0,  -- No backpressure
          sop_seg_mode   => 0,  -- Optimal SOP location (most significant segment)
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 3,
          frame_len_mode => 3,  -- Sequence of frames
          frame_len_min  => 0,  -- Unused in this test
          frame_len_max  => 0,  -- Unused in this test
          frame_len_seq  => (0=>seg_bus_width_bytes+14*seg_width_bytes,
                             1=>seg_bus_width_bytes-seg_width_bytes,
                             2=>seg_bus_width_bytes+seg_width_bytes,
                             others=>0)),

    -----------------------------------------------------------------------------------------------------
    -- Conversion from Eth MAC IP to internal Custom IP Mode (no backpressure/errors to get reliable TX/RX counts)
    -----------------------------------------------------------------------------------------------------
   44 => (bp_mode        => 0,  -- Random backpressure
          sop_seg_mode   => 1,  -- Random SOP location
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 100000,
          frame_len_mode => 2,  -- Random frame len
          frame_len_min  => 129,
          frame_len_max  => 512,
          frame_len_seq  => (others=>0)), -- Unused in this test

   45 => (bp_mode        => 0,  -- Random backpressure
          sop_seg_mode   => 1,  -- Random SOP location
          tx_rate_gbps   => 200.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 100000,
          frame_len_mode => 2,  -- Random frame len
          frame_len_min  => 129,
          frame_len_max  => 512,
          frame_len_seq  => (others=>0)), -- Unused in this test

    -----------------------------------------------------------------------------------------------------
    -- Random backpressure via port_dest_ready
    -----------------------------------------------------------------------------------------------------
   46 => (bp_mode        => 1,  -- Random backpressure
          sop_seg_mode   => 1,  -- Random SOP location
          tx_rate_gbps   => -1.0, -- Full bus capacity (back-to-back)
          num_tx_pkts    => 100000,
          frame_len_mode => 2,  -- Random frame len
          frame_len_min  => 128,
          frame_len_max  => 512,
          frame_len_seq  => (others=>0)) -- Unused in this test
    
  );

  constant num_tests : natural := test_cases'length;
  constant run_test : run_test_array(num_tests-1 downto 0) := (others=>true);

  --------------------------------------------
  --------------------------------------------
  -- Signals
  --------------------------------------------
  --------------------------------------------
  -- Generated clocks
  signal clk_slv       : std_logic_vector(num_clks-1 downto 0);

  -- Generated resets
  signal arst          : std_logic;
  signal clk_arst      : std_logic_vector(num_clks-1 downto 0) := (others=>rst_config.active_lvl);
  signal clk_srst      : std_logic_vector(num_clks-1 downto 0) := (others=>rst_config.active_lvl);

  -- Misc. signals
  signal process_flags : process_flags_array(num_processes-1 downto 0) := (others=>process_flags_z);
  signal test_flags    : test_flags_array(num_tests-1 downto 0) := (others=>test_flags_z);
  signal now_ns        : std_logic_vector(31 downto 0);
  
  -- Configurer
  signal test_config              : test_config_record := test_config_null;
  --signal config_wr_faster_than_rd : std_logic;
  
  -- Generator
  signal seg_bus_tx_ready : std_logic;
  signal seg_bus_tx_if : seg_bus_if_record(
                           data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                           inframe(num_segs-1 downto 0),
                           eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                         );
  signal tx_error      : std_logic_vector(num_segs-1 downto 0);
  signal tx_stats      : tx_stats_record;
  
  -- Clocks/Resets
  signal src_clk                  : std_logic;
  signal src_clk_arst             : std_logic;
  signal src_clk_srst             : std_logic;

  -- Receiever
  signal seg_bus_rx_ready         : std_logic;
  signal seg_bus_rx_if            : seg_bus_if_record(
                                      data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                                      inframe(num_segs-1 downto 0),
                                      eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                    );
  signal rx_error                 : std_logic_vector(num_segs-1 downto 0);
  signal rx_stats                 : rx_stats_record;

  -- Wr Stats Monitor
  signal recal_rx_config          : rx_config_record := rx_config_null;
  signal tx_pad_cnt               : natural;
  signal tx_drop_cnt              : natural;
  signal tx_drop_short_cnt        : natural;
  signal tx_drop_2_sops_cnt       : natural;
  signal tx_drop_2_eops_cnt       : natural;
  signal tx_drop_congestion_cnt   : natural;
  signal tx_drop_prev_pad_cnt     : natural;
  
  -- UUT
  --signal src_abort                : std_logic_vector(num_segs-1 downto 0);
  signal src_pad_event            : std_logic;
  signal src_drop_event           : std_logic;
  signal src_drop_cnt             : std_logic_vector(1 downto 0);
  signal src_drop_short           : std_logic;
  signal src_drop_2_sops          : std_logic;
  signal src_drop_2_eops          : std_logic;
  signal src_drop_congestion      : std_logic;
  signal src_drop_prev_pad        : std_logic;
  --signal dest_abort               : std_logic_vector(num_segs-1 downto 0);

begin
  assert (num_segs=16) report "tb_packet_filter.vhd: The test cases for this test bench have been defined assuming a bus with 16 segments" severity failure;
  assert (test_cases'length=47) report "tb_packet_filter: The number of test cases has changed since this testbench was last run. The p_ana and p_stats_mon rely on the test_cases index to set expectations. Please validate indices have been adjusted." severity failure;
  -----------------------------
  -- Clocks
  -----------------------------
  g_clks : for i in 0 to num_clks-1 generate
  begin
      p_clk_gen : process
      begin
        clk_gen(clk_config(i), clk_slv(i));
        wait;
      end process;

      p_clk_arst_gen : process(arst, clk_slv(i))
      begin
        if(arst=rst_config.active_lvl) then
          clk_arst(i) <= rst_config.active_lvl;
        elsif(clk_slv(i)'event and clk_slv(i)='1') then
          clk_arst(i) <= not rst_config.active_lvl;
        end if;
      end process;

      p_clk_srst_gen : process(clk_slv(i))
      begin
        if(clk_slv(i)'event and clk_slv(i)='1') then
          clk_srst(i) <= arst;
        end if;
      end process;
  end generate;

  -----------------------------
  -- Assign clocks/resets for distributation
  -----------------------------
  src_clk      <= clk_slv(0);
  src_clk_arst <= clk_arst(0);
  src_clk_srst <= clk_srst(0);

  -----------------------------
  -- Timestamp
  -----------------------------
  p_timestamp : process
  begin
    run_timestamp(now_ns);
    wait;
  end process;

  -----------------------------
  -- Sequencer
  -----------------------------
  p_test_sequencer : process
  begin
    -- Control flow of tests here
    init_all_test_flags(test_flags);
    init_all_process_sequencer_flags(process_flags);

    if(run_test(g_test_select)) then
      -- Give user feedback by showing the test is in progress
      test_in_progress(g_test_select, test_flags);
    
      -- Setup config for the test first
      start_process(p_1_config, process_flags);
      wait_for_process_to_finish(p_1_config, process_flags);

      -- The configurer changes which clock is being assigned to which port
      -- Reset after the clock changes
      -- Reset
      async_reset(rst_config, arst);

      -- Start the Source Stats Monitor first to ensure that there is a valid
      -- recalibrated rx_config before the analyzer attempts to start
      start_process(p_4_stats_mon, process_flags);

      -- Start the test generator/analyzer
      start_selected_processes((p_2_gen, p_3_ana), process_flags);

      -- Wait for the test case to complete
      wait_for_process_to_finish(p_2_gen, process_flags);
      wait_for_process_to_finish(p_3_ana, process_flags);
      wait_for_process_to_finish(p_4_stats_mon, process_flags);

      -- Check for errors
      check_test_results(g_test_select, process_flags, test_flags);

      -- Finish the test
      test_done(g_test_select, test_flags);
    else
      -- This test was skipped
      test_skipped(g_test_select, test_flags);
    end if;

    -- Final test reporting
    report_on_test(tb_name, g_test_select, test_flags);
    check(test_flags(g_test_select).test_passed='1', tb_name & ": Test " & integer'image(g_test_select) & " failed!"); -- VUnit function

    -- Summarize the results
    report_test_summary(tb_name, test_flags);

    -- Final wait to end process
    test_runner_cleanup(runner); -- VUnit function
    wait;
  end process;

  -----------------------------
  -- Config
  -----------------------------
  p_config : process
    variable test_config_i : test_config_record;
  begin
    test_runner_setup(runner, runner_cfg); -- Required by VUnit
    disable_stop(default_logger, error); -- Don't stop the simulator for errors

    -- Start setup and control sequence here
    init_process_status_flags(p_1_config, process_flags);

    test_config_i := test_config_null;
    test_config <= test_config_i;
    if(run_test(g_test_select)) then
      -- Let the sequencer tell the configurer when to start
      wait_for_process_start(p_1_config, process_flags);

      -- Configurer stimulus
    
      -- Configure the transmitter
      test_config_i.tx_config                                      := tx_config_null; -- DEFAULT
      test_config_i.tx_config.seg_bus_width                        := seg_bus_width;
      test_config_i.tx_config.num_segs                             := num_segs;
      -- packet_filter_1_0.vhd is responsible for supressing extraneous valid signals from the signals presented by the MAC RX IF
      -- To model this, put the generator in valid_mode=1 and the analyzer in valid_mode=0
      test_config_i.tx_config.valid_mode                           := 1; -- Intel Agilex 7 Eth MAC IP Mode
      test_config_i.tx_config.tx_latency                           := 1; -- tx_latency is a positive so the range is 0 to ...
      if(g_test_select>=44 and g_test_select<=46) then
        -- Randomly asserting valid from generator and backpressure from analyzer
        -- to find holes in the packet filter logic. Use internal backpressure
        -- to vary valid from the generator
        test_config_i.tx_config.bp_src                             := 1;
      else
        -- Trying to test specific alignments of SOP/EOP via inframe
        -- so don't yet bother with varying valid
        -- The generator has its seg_bus_ready input port connected to '1'
        test_config_i.tx_config.bp_src                             := 0;
      end if;
      test_config_i.tx_config.bp_config.bp_mode                    := 2; -- Clock-based backpressure to mimic MAC RX
      test_config_i.tx_config.bp_config.actual_seg_bus_clk_mhz     := eth_mac_tx_clk_mhz; -- Interface clock
      test_config_i.tx_config.bp_config.target_avg_seg_bus_clk_mhz := eth_400g_tx_clk_mhz; -- Effective clock
      test_config_i.tx_config.num_tx_pkts                          := test_cases(g_test_select).num_tx_pkts;	
      test_config_i.tx_config.tx_rate_gbps                         := test_cases(g_test_select).tx_rate_gbps;
      test_config_i.tx_config.sop_seg_mode                         := test_cases(g_test_select).sop_seg_mode;
      test_config_i.tx_config.frame_len_mode                       := test_cases(g_test_select).frame_len_mode; 
      test_config_i.tx_config.frame_len_min                        := test_cases(g_test_select).frame_len_min; 
      test_config_i.tx_config.frame_len_max                        := test_cases(g_test_select).frame_len_max; 
      test_config_i.tx_config.frame_len_seq                        := test_cases(g_test_select).frame_len_seq; 
      test_config_i.tx_config.seed1                                := 1;
      test_config_i.tx_config.seed2                                := 2;
      test_config_i.tx_config.payload_fill_mode                    := 2; -- 2 = Random
      if(g_test_select=0 or g_test_select=1 or g_test_select>=30) then
        -- These tests use normal frame sizes so an FCS should be used
        test_config_i.tx_config.add_fcs := true;
      else
        -- Tests 2 - 29 require a very small frame that is not possible if FCS is included
        -- Don't add an FCS to ensure the smallest frame possible is generated
        test_config_i.tx_config.add_fcs := false;
      end if;

      if(g_test_select=0 or g_test_select=1) then
        -- Test for abort signal pass through
        test_config_i.tx_config.err_inject_mode := 2; -- Explicit tx_errors
        test_config_i.tx_config.err_inject_cnt  := 100;
      else
        -- Tests 2+: errored packets make it difficult to know how many abort/rx_error signals to expect
        -- Not testing for abort signal pass through on these tests
        test_config_i.tx_config.err_inject_mode := 0;
        test_config_i.tx_config.err_inject_cnt  := 0;
      end if;

      -- Configure the receiver
      test_config_i.rx_config                      := rx_config_null; -- DEFAULT
      test_config_i.rx_config.seg_bus_width        := seg_bus_width;
      test_config_i.rx_config.num_segs             := num_segs;
      test_config_i.rx_config.num_rx_pkts          := test_cases(g_test_select).num_tx_pkts;	
      -- packet_filter_1_0.vhd is responsible for supressing extraneous valid signals from the signals presented by the MAC RX IF
      -- To model this, put the generator in valid_mode=1 and the analyzer in valid_mode=0
      test_config_i.rx_config.valid_mode           := 0; -- Custom IP Mode
      test_config_i.rx_config.seed1                := 1;
      test_config_i.rx_config.seed2                := 2;
      -- Backpressure generated here mimics a packet buffer filling
      test_config_i.rx_config.bp_config.bp_mode    := test_cases(g_test_select).bp_mode;
      test_config_i.rx_config.bp_config.bp_min_on  := 0;
      test_config_i.rx_config.bp_config.bp_max_on  := 10;
      test_config_i.rx_config.bp_config.bp_min_off := 0;
      test_config_i.rx_config.bp_config.bp_max_off := 20;
      if(g_test_select>=2 and g_test_select<=29) then
        -- These tests require a very small frame that is not possible if FCS is included
        -- An FCS is not added so don't attempt to check it
        test_config_i.rx_config.check_fcs       := false;
      else
        -- These tests use normal frame sizes so an FCS should be used
        test_config_i.rx_config.check_fcs       := true;
      end if;

      -- Format a generic Ethernet frame to set expectations between TX and RX
      test_config_i.frame_config                                       := ethernet_frame_def_null; -- DEFAULT
      test_config_i.frame_config.ethernet_frame_header.mac_da          := x"010203040506";
      test_config_i.frame_config.ethernet_frame_header.mac_sa          := x"0708090A0B0C";
      test_config_i.frame_config.ethernet_frame_header.vlan1_tag_valid := '0';
      test_config_i.frame_config.ethernet_frame_header.vlan2_tag_valid := '0';
      test_config_i.frame_config.ethernet_frame_header.ether_type      := x"86DD"; -- IPv6 (but no header yet)

      test_config <= test_config_i;

      -- Let the other processes know the configurer has finished
      process_done(p_1_config, process_flags);

      -- Now wait for all remaining components of the test to finish
      wait_for_test_to_complete(g_test_select, test_flags);

      -- Clear the process status and wrap up for this test
      init_process_status_flags(p_1_config, process_flags);
    end if;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Packet Transmitter
  -----------------------------
  p_gen : process
    variable protocol_wrapper : protocol_wrapper_record := null_protocol_wrapper;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_2_gen, process_flags);

    if(run_test(g_test_select)) then
      -- Let the sequencer tell the generator when to start
      wait_for_process_start(p_2_gen, process_flags);

      -- Generator stimulus
      -- Grab the Ethernet frame from the config process and generate an Ethernet frame wrapper
      protocol_wrapper := get_ethernet_protocol_wrapper(test_config.frame_config);

      seg_bus_if_null(seg_bus_tx_if);
      seg_bus_tx(test_config.tx_config,
                 protocol_wrapper,
                 now_ns,
                 src_clk,
                 seg_bus_tx_ready,
                 seg_bus_tx_if,
                 tx_error,
                 tx_stats);
    
      -- Let the other processes know the generator has finished
      process_done(p_2_gen, process_flags);

      -- Now wait for all remaining components of the test to finish
      wait_for_test_to_complete(g_test_select, test_flags);

      -- Clear the process status and wrap up for this test
      init_process_status_flags(p_2_gen, process_flags);
    end if;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Packet Receiver
  -----------------------------
  p_ana : process
    variable v_frame_size_blen : natural;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_3_ana, process_flags);

    if(run_test(g_test_select)) then
      -- Let the sequencer tell the analyzer when to start
      wait_for_process_start(p_3_ana, process_flags);

      -- Analyzer stimulus
      -- seg_bus_package.vhd defines a maximum fragment size (64 bits)
      -- As the bus_width test parameter decreases in size, the size of a segment can't be smaller than the fragment
      -- Skip num_segs test parameters that would cause a bus_width to produce segments smaller than a fragment
      seg_bus_rx(recal_rx_config,
                 now_ns,
                 src_clk,
                 seg_bus_rx_ready,
                 seg_bus_rx_if,
                 rx_error,
                 rx_stats);

      -- Wait for the final signal assignments on the rx_stats output to avoid a delta delay issue
      wait for 1 ns;

      -- seg_bus_rx won't finish until it's received all of the required packets
      -- At this point, tx_stats will be valid

      -----------------------------------------------------------------------------------------------------
      -- Every packet size (1 SOP/1 EOP) per clock cycle (optimal SOP location and random SOP location)
      -- Expect to receive correct number of pkts (all transmitted packets - short packets), bytes per packet, min/max packet size distribution, and drop count (short packets)
      -- Expect received packet count + drop packet count = transmitted packet count
      -- Since Test 1 uses a random SOP starting location, the number of dropped short packets is unpredictable
      -----------------------------------------------------------------------------------------------------
      if(g_test_select=0 or g_test_select=1) then
        -- Short packets may be filtered out
        if(rx_stats.rx_pkts /= tx_stats.tx_pkts - tx_drop_cnt) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of packets." severity error;
          process_error(p_3_ana, process_flags);
        end if;

      -----------------------------------------------------------------------------------------------------
      -- Combinations of 2 SOPs per clock cycle
      -- Expect to receive correct number of pkts (half of transmitted packets), bytes per packet, min/max packet size distribution, and drop count (half of transmitted packets)
      -----------------------------------------------------------------------------------------------------
      elsif(g_test_select>=2 and g_test_select<=15) then
        -- Expecting to receive 1 packet even though these test cases transmit 2 packets
        if(rx_stats.rx_pkts /= 1) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of packets." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive the second of the 2 packets which is always min_frame_size_bytes for these test cases
        if(rx_stats.rx_bytes /= seg_bus_width_bytes+1) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of bytes." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive the second of the 2 packets which is always seg_bus_width_bytes+1 for these test cases
        if(rx_stats.min_rx_frame /= seg_bus_width_bytes+1) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected min frame size." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive identical distribution of packets so min/max should match
        if(rx_stats.max_rx_frame /= seg_bus_width_bytes+1) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected max frame size." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive 0 RX errors
        if(rx_stats.rx_errs /= test_config.tx_config.err_inject_cnt) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of RX frames." severity error;
          process_error(p_3_ana, process_flags);
        end if;

      -----------------------------------------------------------------------------------------------------
      -- Combinations of 2 EOPs per clock cycle
      -- Expect to receive correct number of pkts (half of transmitted packets), bytes per packet, min/max packet size distribution, and drop count (half of transmitted packets)
      -----------------------------------------------------------------------------------------------------
      elsif(g_test_select>=16 and g_test_select<=29) then
        -- The size of the first packet depends on which test is being run
        -- This calculation uses the test select number to set expectations on frame size
        v_frame_size_blen := seg_bus_width_bytes + (g_test_select-16+1)*seg_width_bytes;

        -- Expecting to receive 1 packet even though these test cases transmit 2 packets
        if(rx_stats.rx_pkts /= 1) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of packets." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive the first of the 2 packets which has a varying size for these test cases
        if(rx_stats.rx_bytes /= v_frame_size_blen) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of bytes." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive the first of the 2 packets which has a varying size for these test cases
        if(rx_stats.min_rx_frame /= v_frame_size_blen) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected min frame size." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive the first of the 2 packets which has a varying size for these test cases
        if(rx_stats.max_rx_frame /= v_frame_size_blen) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected max frame size." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive 0 RX errors
        if(rx_stats.rx_errs /= test_config.tx_config.err_inject_cnt) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of RX frames." severity error;
          process_error(p_3_ana, process_flags);
        end if;

      -----------------------------------------------------------------------------------------------------
      -- 1 good packet (to set next SOP location) + 1 padded packet (<= seg_bus_width_bytes) + 1 dropped packet (due to previous packet being padded)
      -----------------------------------------------------------------------------------------------------
      elsif(g_test_select>=30 and g_test_select<=43) then
        -- Expecting to receive 2 packet event though these test cases transmit 3 packets
        if(rx_stats.rx_pkts /= 2) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of packets." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- For each padded packet there should be an FCS error
        if(rx_stats.fcs_errs/=tx_pad_cnt) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of FCS errors." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- The number of RX errors should be a multiple of the number of pads since an RX error is produced for each segment on the padded cycle
        if(rx_stats.rx_errs/=num_segs*tx_pad_cnt) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of RX errors." severity error;
          process_error(p_3_ana, process_flags);
        end if;

      -----------------------------------------------------------------------------------------------------
      -- Conversion from Eth MAC IP to internal Custom IP Mode (no backpressure/errors to get reliable TX/RX counts)
      -----------------------------------------------------------------------------------------------------
      elsif(g_test_select>=44 and g_test_select<=45) then
        if(rx_stats.rx_pkts /= tx_stats.tx_pkts) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of packets." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- With random sized packets (including small packets) and random SOP locations, the packet filter may pad packets which results in both FCS errors and RX errors
        -- For each padded packet there should be an FCS error (this could be 0 if no padding occured)
        if(rx_stats.fcs_errs/=0) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received non-zero number of FCS errors." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- The number of RX errors should be a multiple of the number of pads since an RX error is produced for each segment on the padded cycle
        if(rx_stats.rx_errs/=0) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received non-zero number of RX errors." severity error;
          process_error(p_3_ana, process_flags);
        end if;


      -----------------------------------------------------------------------------------------------------
      -- Random backpressure via port_dest_ready
      -- Expect received packet count + drop packet count = transmitted packet count
      -----------------------------------------------------------------------------------------------------
      elsif(g_test_select=46) then
        -- Random backpressure is applied so the drop count is not readily calculatable
        -- Instead, make sure the tx count is the sum of the rx count and the drop count
        if(rx_stats.rx_pkts /= tx_stats.tx_pkts - tx_drop_cnt) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of packets." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- With random sized packets (including small packets) and random SOP locations, the packet filter may pad packets which results in both FCS errors and RX errors
        -- For each padded packet there should be an FCS error (this could be 0 if no padding occured)
        if(rx_stats.fcs_errs/=tx_pad_cnt) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of FCS errors." severity error;
          process_error(p_3_ana, process_flags);
        end if;
        -- The number of RX errors should be a multiple of the number of pads since an RX error is produced for each segment on the padded cycle
        if(rx_stats.rx_errs/=num_segs*tx_pad_cnt) then
          assert (false) report "tb_packet_filter.vhd: Analyzer received an unexpected number of RX errors." severity error;
          process_error(p_3_ana, process_flags);
        end if;

      else
        assert (false) report "tb_packet_filter.vhd: Unexpected number of test cases" severity error;
        process_error(p_3_ana, process_flags);
      end if;

      -- Let the other processes know the analyzer has finished
      process_done(p_3_ana, process_flags);

      -- Now wait for all remaining components of the test to finish
      wait_for_test_to_complete(g_test_select, test_flags);

      -- Clear the process status and wrap up for this test
      init_process_status_flags(p_3_ana, process_flags);
    end if;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Stats Monitor
  -----------------------------
  p_stats_mon : process
    variable extra_clk_cnt : natural;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_4_stats_mon, process_flags);

    if(run_test(g_test_select)) then
      -- Let the sequencer tell the stats monitor when to start
      wait_for_process_start(p_4_stats_mon, process_flags);
      recal_rx_config <= test_config.rx_config;
      tx_pad_cnt <= 0;
      tx_drop_cnt <= 0;
      tx_drop_short_cnt  <= 0;
      tx_drop_2_sops_cnt <= 0;
      tx_drop_2_eops_cnt <= 0;
      tx_drop_congestion_cnt <= 0;
      tx_drop_prev_pad_cnt <= 0;

      -- Watch for the generator to finish
      -- After the generator finishes give the UUT several more clock cycles to finish up before proceeding
      -- Note: The packet_filter.vhd latency is 6 clocks but this gives ample cushion
      extra_clk_cnt := 0;
      while(extra_clk_cnt < 100) loop
        wait until src_clk'event and src_clk='1';
        if(process_flags(p_2_gen).done='1') then
          extra_clk_cnt := extra_clk_cnt + 1;
        end if;

        if(src_pad_event='1') then
          tx_pad_cnt <= tx_pad_cnt + 1;
        end if;

        if(src_drop_event='1') then
          tx_drop_cnt <= tx_drop_cnt + to_integer(unsigned(src_drop_cnt));
        end if;

        if(src_drop_short='1') then
          tx_drop_short_cnt <= tx_drop_short_cnt + 1;
        end if;

        if(src_drop_2_sops='1') then
          tx_drop_2_sops_cnt <= tx_drop_2_sops_cnt + 1;
        end if;

        if(src_drop_2_eops='1') then
          tx_drop_2_eops_cnt <= tx_drop_2_eops_cnt + 1;
        end if;

        if(src_drop_congestion='1') then
          tx_drop_congestion_cnt <= tx_drop_congestion_cnt + 1;
        end if;

        if(src_drop_prev_pad='1') then
          tx_drop_prev_pad_cnt <= tx_drop_prev_pad_cnt + 1;
        end if;

      end loop;

      -- Update analyzer expectations based on the number of dropped packets so that it doesn't constantly block waiting to receive all packets
      recal_rx_config.num_rx_pkts <= test_config.rx_config.num_rx_pkts - tx_drop_cnt;
      
      -----------------------------------------------------------------------------------------------------
      -- Every packet size (1 SOP/1 EOP) per clock cycle (optimal SOP location and random SOP location)
      -- Expect to receive correct number of pkts (all transmitted packets - short packets), bytes per packet, min/max packet size distribution, and drop count (short packets)
      -- Expect received packet count + drop packet count = transmitted packet count (only expecting short drops)
      -- Since Test 1 uses a random SOP starting location, the number of dropped short packets is unpredictable
      -----------------------------------------------------------------------------------------------------
      if(g_test_select=0 or g_test_select=1) then

        if(tx_drop_cnt /= tx_drop_short_cnt) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped short packets." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        if(tx_drop_2_sops_cnt /= 0) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets due to 2 SOPs on a single clock cycle." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

        if(tx_drop_2_eops_cnt /= 0) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets due to 2 EOPs on a single clock cycle." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

        if(tx_drop_congestion_cnt /= 0) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets due to congestion at the destinatino port." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

      -----------------------------------------------------------------------------------------------------
      -- Combinations of 2 SOPs per clock cycle
      -- Expect to receive correct number of pkts (half of transmitted packets), bytes per packet, min/max packet size distribution, and drop count (half of transmitted packets)
      -----------------------------------------------------------------------------------------------------
      elsif(g_test_select>=2 and g_test_select<=15) then
        -- Expecting to drop 1 packet
        if(tx_drop_cnt /= 1) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

        if(tx_drop_2_sops_cnt /= 1) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets due to 2 SOPs on a single clock cycle." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

        if(tx_drop_2_eops_cnt /= 0) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets due to 2 EOPs on a single clock cycle." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

        if(tx_drop_congestion_cnt /= 0) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets due to congestion at the destinatino port." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

      -----------------------------------------------------------------------------------------------------
      -- Combinations of 2 EOPs per clock cycle
      -- Expect to receive correct number of pkts (half of transmitted packets), bytes per packet, min/max packet size distribution, and drop count (half of transmitted packets)
      -----------------------------------------------------------------------------------------------------
      elsif(g_test_select>=16 and g_test_select<=29) then

        -- Expecting to drop 1 packet
        if(tx_drop_cnt /= 1) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

        if(tx_drop_2_sops_cnt /= 0) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets due to 2 SOPs on a single clock cycle." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

        if(tx_drop_2_eops_cnt /= 1) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets due to 2 EOPs on a single clock cycle." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

        if(tx_drop_congestion_cnt /= 0) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets due to congestion at the destination port." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

      -----------------------------------------------------------------------------------------------------
      -- 1 good packet (to set next SOP location) + 1 padded packet (<= seg_bus_width_bytes) + 1 dropped packet (due to previous packet being padded)
      -----------------------------------------------------------------------------------------------------
      elsif(g_test_select>=30 and g_test_select<=43) then
        -- Expecting to pad 1 packet
        if(tx_pad_cnt /= 1) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of padded packets." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

        -- Expecting to drop 1 packet even though these test cases transmit 3 packets
        if(tx_drop_cnt /= 1) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

        -- Expecting to drop 1 packet even though these test cases transmit 3 packets
        if(tx_drop_prev_pad_cnt /= 1) then
          assert (false) report "tb_packet_filter.vhd: Status monitor received an unexpected number of dropped packets due to a previous packet being padded." severity error;
          process_error(p_4_stats_mon, process_flags);
        end if;

      -----------------------------------------------------------------------------------------------------
      -- Conversion from Eth MAC IP to internal Custom IP Mode (no backpressure/errors to get reliable TX/RX counts)
      -----------------------------------------------------------------------------------------------------
      elsif(g_test_select>=44 and g_test_select<=45) then

        if(tx_drop_cnt/=0) then
          assert (false) report "tb_packet_filter.vhd: Status monitor detected non-zero number of packet drops." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        if(tx_pad_cnt/=0) then
          assert (false) report "tb_packet_filter.vhd: Status monitor detected non-zero number of padded packets." severity error;
          process_error(p_3_ana, process_flags);
        end if;

      -----------------------------------------------------------------------------------------------------
      -- Random backpressure via port_dest_ready
      -- Expect received packet count + drop packet count = transmitted packet count
      -- (checks handled in analyzer process)
      -----------------------------------------------------------------------------------------------------
      elsif(g_test_select=46) then
        null;
      else
        assert (false) report "tb_packet_filter.vhd: Unexpected number of test cases" severity error;
        process_error(p_4_stats_mon, process_flags);
      end if;


      -- Let the other processes know the stats monitor has finished
      process_done(p_4_stats_mon, process_flags);

      -- Now wait for all remaining components of the test to finish
      wait_for_test_to_complete(g_test_select, test_flags);

      -- Clear the process status and wrap up for this test
      init_process_status_flags(p_4_stats_mon, process_flags);
    end if;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- UUT
  -----------------------------
  -- Always safe to write to the packet filter
  -- It will squash packets that arrive when the destination port can't accept another packet
  seg_bus_tx_ready <= '1';

  uut : entity siriushdl.packet_filter_1_0(rtl)
    generic map(
      arst0_srst1          => '1',
      rst_act_lvl          => rst_config.active_lvl,
      seg_bus_width        => seg_bus_width,
      num_segs             => num_segs,
      max_frame_size_bytes => max_frame_size_bytes,
      min_frame_size_bytes => min_frame_size_bytes
    )
    port map(
      ----------------------
      -- Source Interface
      ----------------------
      src_clk                   => src_clk,
      src_arst                  => src_clk_arst,
      src_srst                  => src_clk_srst,

      -- Source Segmented Buses
      src_seg_bus_if            => seg_bus_tx_if,
      src_pkt_abort             => tx_error, -- Let the error signal drive requests to abort packets

      -- Source Status
      src_pad_event             => src_pad_event,
      src_drop_event            => src_drop_event,
      src_drop_cnt              => src_drop_cnt,
      src_drop_short            => src_drop_short,
      src_drop_2_sops           => src_drop_2_sops,
      src_drop_2_eops           => src_drop_2_eops,
      src_drop_congestion       => src_drop_congestion,
      src_drop_prev_pad         => src_drop_prev_pad,

      ----------------------
      -- Filtered Interface
      ----------------------
      -- Destination Segmented Bus
      dest_port_ready           => seg_bus_rx_ready,
      dest_seg_bus_if           => seg_bus_rx_if,
      dest_pkt_abort            => rx_error,
      dest_sop                  => open,
      dest_eop                  => open
    );

end architecture;