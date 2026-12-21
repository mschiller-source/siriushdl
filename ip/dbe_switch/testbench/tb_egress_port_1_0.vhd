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
--  - Test cases iterate over all combinations of:
--
--    - Backpressure Mode:
--      - None
--      - Random
--
--    - Tx Rate
--      - Full bus capacity
--      - 1/2 bus capacity
--
--    - SOP Segment Mode:
--      - Optimal
--      - Random
--
--    - Abort requests:
--      - None
--      - Random
--
--  Expectations:
--	  - If no packets are dropped (due to backpressure mode) expecting:
--      - Correct accounting of all packets (RX + drop = TX)
--      - Correct number of bytes per packet, min/max packet size distribution
--      - Recieved traffic within +/- specified tolerate of the specified tx_rate
--
--	  - If packets are dropped (due to backpressure mode) expecting:
--      - Correct accounting of all packets (RX + drop = TX)
--      - Still checks for:
--          - Min/max packet size distribution
--          - Recieved traffic within +/- specified tolerate of the specified tx_rate
--        but any errors are demoted to warnings.
--
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library vunit_lib;
  context vunit_lib.vunit_context;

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
  use siriushdl.pkg_sirius_axi_def.c_t_axi_mm_lite32_c_to_w_init;

entity tb_egress_port_1_0 is
  generic (
    runner_cfg        : string; -- Required by VUnit
    num_srcs          : natural range 2 to 4 := 2; -- The generator is source 0, the others are idle (the scheduler does not support 1 source)
    seg_bus_width     : natural range 64 to 1024 := 1024;
    num_segs          : natural range 1 to 16 := 16;
    async             : boolean := false;
    wr_faster_than_rd : boolean := false;
    rx_rate_tolerance : real := 0.01;
    num_tx_pkts_g     : natural := 20000;
    test_select_g     : natural -- Which of the test cases to run; VUnit runs them one by one, see tb_dbe_switch_1_0.py
  );
end entity;

architecture tb of tb_egress_port_1_0 is
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type test_case is record
    bp_mode           : natural;
    sop_seg_mode      : natural;
    tx_rate_gbps      : real;
    err_inject_mode   : natural;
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

  function generate_test_cases(test_params_sop_seg_mode      : natural_array;
                               test_params_tx_rate_gbps      : real_array;
                               test_params_bp_mode           : natural_array;
                               test_params_err_inject_mode   : natural_array) return test_case_array is
    constant num_test_cases : natural := test_params_sop_seg_mode'length *
                                         test_params_tx_rate_gbps'length *
                                         test_params_bp_mode'length *
                                         test_params_err_inject_mode'length;
    variable test_case_index : natural;
    variable test_cases : test_case_array(num_test_cases-1 downto 0);
  begin
    for tx_rate_gbps_index in test_params_tx_rate_gbps'range loop
      for bp_mode_index in test_params_bp_mode'range loop
        for sop_seg_mode_index in test_params_sop_seg_mode'range loop
          for err_inject_mode_index in test_params_err_inject_mode'range loop
            test_cases(test_case_index).sop_seg_mode    := test_params_sop_seg_mode(sop_seg_mode_index);
            test_cases(test_case_index).tx_rate_gbps    := test_params_tx_rate_gbps(tx_rate_gbps_index);
            test_cases(test_case_index).bp_mode         := test_params_bp_mode(bp_mode_index);
            test_cases(test_case_index).err_inject_mode := test_params_err_inject_mode(err_inject_mode_index);
            test_case_index := test_case_index + 1;
          end loop;
        end loop;
      end loop;
    end loop;
    return test_cases;
  end function;

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant tb_name : string := "tb_egress_port.vhd";

  constant seg_width_bits  : natural := seg_bus_width/num_segs;
  constant seg_width_bytes : natural := seg_width_bits/8;
  -- +1 to make sure there are enough bits to actually represent the number
  -- E.g. Representing 8 takes 4 bits but f_log2_ceil(8) = 3
  constant eop_empty_bits  : natural := f_log2_ceil((seg_width_bytes-1)+1);

  constant num_processes      : natural := 5;
  --constant p_0_sequencer      : natural := 0;
  constant p_1_config         : natural := 1;
  constant p_2_gen            : natural := 2;
  constant p_3_ana            : natural := 3;
  constant p_4_src_stats_mon  : natural := 4;

  constant num_clks : natural := 2;

  constant mac_pll_clk_mhz       : real := 415.078125;
  constant mac_pll_clk_period_ns : time := (1.0/(mac_pll_clk_mhz/1.0E3)) * 1.0 ns;

  constant eth_mac_tx_clk_mhz           : real := 390.625;
  constant eth_mac_tx_clk_mhz_period_ns : time := (1.0/(eth_mac_tx_clk_mhz/1.0E3)) * 1.0 ns;

  constant clk_config : clk_config_array(num_clks-1 downto 0) := (
    -- Ethernet MAC IP PLL Clock
    0 => (period_ns      => mac_pll_clk_period_ns, -- 415.078125 MHz
          duty_cycle_pct => 0.50),                 -- 50% duty cycle

    -- Ethernet MAC IP TX Clk
    1 => (period_ns      => eth_mac_tx_clk_mhz_period_ns, -- 390.625 MHz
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

  constant test_params_sop_seg_mode : natural_array(1 downto 0) := (
    0 => 0,  -- Optimal
    1 => 1  -- Random
  );

  constant test_params_tx_rate_gbps : real_array(1 downto 0) := (
    0 => -1.0,                                                     -- Full bus capacity w/ optimal packing
    1 => (real(seg_bus_width) * eth_mac_tx_clk_mhz)/1.0E3*3.0/4.0  -- 3/4 bus capacity
  );

  constant test_params_bp_mode : natural_array(1 downto 0) := (
    0 => 0, -- No backpressure
    1 => 1  -- Random backpressure
  );

  constant test_params_err_inject_mode : natural_array(1 downto 0) := (
    0 => 0, -- No errors
    1 => 2  -- Explicit tx_errors
  );

  constant num_test_cases : natural := test_params_sop_seg_mode'length *
                                       test_params_tx_rate_gbps'length *
                                       test_params_bp_mode'length *
                                       test_params_err_inject_mode'length;
  
  constant test_cases : test_case_array(num_test_cases-1 downto 0) := generate_test_cases(test_params_sop_seg_mode,
                                                                                          test_params_tx_rate_gbps,
                                                                                          test_params_bp_mode,
                                                                                          test_params_err_inject_mode);

  constant num_tests : natural := test_cases'length;
  function select_test(test_select : natural) return run_test_array is
    variable selected : run_test_array(num_tests-1 downto 0) := (others=>false);
  begin
    selected(test_select) := true;
    return selected;
  end function;
  constant run_test : run_test_array(num_tests-1 downto 0) := select_test(test_select_g);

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
  signal seg_bus_tx_if : seg_bus_if_record_array(num_srcs-1 downto 0)(
                           data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                           inframe(num_segs-1 downto 0),
                           eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                         );
  signal tx_error      : slv_array(num_srcs-1 downto 0)(num_segs-1 downto 0);
  signal tx_stats      : tx_stats_record;
  
  -- Clocks/Resets
  signal faster_clk               : std_logic;
  signal faster_clk_arst          : std_logic;
  signal faster_clk_srst          : std_logic;
  signal slower_clk               : std_logic;
  signal slower_clk_arst          : std_logic;
  signal slower_clk_srst          : std_logic;
  signal wr_clk                   : std_logic;
  -- The source clocks of the UUT, assigned next to wr_clk and rd_clk so that all of them change in the same delta
  -- cycle. An aggregate of wr_clk in the port map would add a delta, and the UUT would sample the generator's
  -- data in the cycle in which the generator changes it.
  signal src_clks                 : std_logic_vector(num_srcs-1 downto 0);
  signal wr_clk_arst              : std_logic;
  signal wr_clk_srst              : std_logic;
  signal rd_clk                   : std_logic;
  signal rd_clk_arst              : std_logic;
  signal rd_clk_srst              : std_logic;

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
  signal tx_drop_cnt              : natural_array(num_srcs-1 downto 0);
  signal tx_drop_2_sops_cnt       : natural_array(num_srcs-1 downto 0);
  signal tx_drop_2_eops_cnt       : natural_array(num_srcs-1 downto 0);
  signal tx_drop_congestion_cnt   : natural_array(num_srcs-1 downto 0);
  signal recal_rx_config          : rx_config_record_array(num_srcs-1 downto 0) := (others=>rx_config_null);
  
  -- UUT
  -- Src IF
  signal seg_bus_tx_ready         : std_logic_vector(num_srcs-1 downto 0);
  signal src_drop_event           : std_logic_vector(num_srcs-1 downto 0);
  signal src_drop_cnt             : slv_array(num_srcs-1 downto 0)(2 downto 0);
  signal src_drop_2_sops          : std_logic_vector(num_srcs-1 downto 0);
  signal src_drop_2_eops          : std_logic_vector(num_srcs-1 downto 0);
  signal src_drop_congestion      : std_logic_vector(num_srcs-1 downto 0);
  signal src_sop_err              : std_logic_vector(num_srcs-1 downto 0);
  signal src_eop_err              : std_logic_vector(num_srcs-1 downto 0);
  signal src_pkt_ram_overflow     : std_logic_vector(num_srcs-1 downto 0);
  signal src_meta_fifo_overflow   : std_logic_vector(num_srcs-1 downto 0);

begin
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
  faster_clk      <= clk_slv(0);
  faster_clk_arst <= clk_arst(0);
  faster_clk_srst <= clk_srst(0);

  slower_clk      <= clk_slv(1);
  slower_clk_arst <= clk_arst(1);
  slower_clk_srst <= clk_srst(1);

  g_async_uut : if(async) generate
  begin
    g_wr_faster_than_rd : if(wr_faster_than_rd) generate
      wr_clk      <= faster_clk;
      src_clks    <= (others=>faster_clk);
      wr_clk_arst <= faster_clk_arst;
      wr_clk_srst <= faster_clk_srst;
      rd_clk      <= slower_clk;
      rd_clk_arst <= slower_clk_arst;
      rd_clk_srst <= slower_clk_srst;
    end generate;

    g_rd_faster_than_wr : if(not wr_faster_than_rd) generate
      wr_clk      <= slower_clk;
      src_clks    <= (others=>slower_clk);
      wr_clk_arst <= slower_clk_arst;
      wr_clk_srst <= slower_clk_srst;
      rd_clk      <= faster_clk;
      rd_clk_arst <= faster_clk_arst;
      rd_clk_srst <= faster_clk_srst;
    end generate;
  end generate;

  g_sync_uut : if(not async) generate
  begin
    wr_clk      <= faster_clk;
    src_clks    <= (others=>faster_clk);
    wr_clk_arst <= faster_clk_arst;
    wr_clk_srst <= faster_clk_srst;
    rd_clk      <= faster_clk;
    rd_clk_arst <= faster_clk_arst;
    rd_clk_srst <= faster_clk_srst;
  end generate;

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
    test_runner_setup(runner, runner_cfg); -- Required by VUnit

    -- Control flow of tests here
    init_all_test_flags(test_flags);
    init_all_process_sequencer_flags(process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Give user feedback by showing the test is in progress
        test_in_progress(test_select, test_flags);
      
        -- Setup config for the test first
        start_process(p_1_config, process_flags);
        wait_for_process_to_finish(p_1_config, process_flags);

        -- The configurer changes which clock is being assigned to which port
        -- Reset after the clock changes
        -- Reset
        async_reset(rst_config, arst);

        -- Some components go through an init phase after coming out of reset
        -- Give them time to initialize before starting the test
        wait for 1 us;

        -- Start the Source Stats Monitor first to ensure that there is a valid
        -- recalibrated rx_config before the analyzer attempts to start
        start_process(p_4_src_stats_mon, process_flags);

        -- Start the test generator/analyzer
        start_selected_processes((p_2_gen, p_3_ana), process_flags);

        -- Wait for the test case to complete
        wait_for_process_to_finish(p_2_gen, process_flags);
        wait_for_process_to_finish(p_3_ana, process_flags);
        wait_for_process_to_finish(p_4_src_stats_mon, process_flags);

        -- Check for errors
        check_test_results(test_select, process_flags, test_flags);

        -- Finish the test
        test_done(test_select, test_flags);
      else
        -- This test was skipped
        test_skipped(test_select, test_flags);
      end if;

      -- Final test reporting
      report_on_test(tb_name, test_select, test_flags);
    end loop;

    -- Summarize the results
    report_test_summary(tb_name, test_flags);
    check(test_flags(test_select_g).test_passed='1', tb_name & ": Test " & integer'image(test_select_g) & " failed!"); -- VUnit function
    test_runner_cleanup(runner); -- VUnit function

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Config
  -----------------------------
  p_config : process
    variable test_config_i : test_config_record;
    variable num_tx_pkts   : natural;
    variable frame_len_min : natural;
    variable frame_len_max : natural;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_1_config, process_flags);

    test_config_i := test_config_null;
    test_config <= test_config_i;
    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the configurer when to start
        wait_for_process_start(p_1_config, process_flags);

        -- Configurer stimulus
      
        -- Assign high-level parameters
        -- Random
        num_tx_pkts := num_tx_pkts_g;
        -- Use a small range of packet sizes during random tests to increase coverage of packet scenarios
        -- Not shorter than g_min_frame_size_bytes of the UUT, which relies on the MAC for that
        frame_len_min := 128;
        frame_len_max := 512;

        -- Configure the transmitter
        test_config_i.tx_config                   := tx_config_null; -- DEFAULT
        test_config_i.tx_config.seg_bus_width     := seg_bus_width;
        test_config_i.tx_config.num_segs          := num_segs;
        test_config_i.tx_config.tx_latency        := 1; -- tx_latency is a positive so the range is 0 to ...
        test_config_i.tx_config.num_tx_pkts       := num_tx_pkts;	
        test_config_i.tx_config.tx_rate_gbps      := test_cases(test_select).tx_rate_gbps;
        test_config_i.tx_config.sop_seg_mode      := test_cases(test_select).sop_seg_mode;
        test_config_i.tx_config.frame_len_mode    := 2; -- Incrementing
        test_config_i.tx_config.frame_len_min     := frame_len_min;
        test_config_i.tx_config.frame_len_max     := frame_len_max;
        test_config_i.tx_config.seed1             := 1;
        test_config_i.tx_config.seed2             := 2;
        test_config_i.tx_config.payload_fill_mode := 1; -- 2 = Random
        test_config_i.tx_config.add_fcs           := true;
        test_config_i.tx_config.err_inject_mode   := test_cases(test_select).err_inject_mode;
        test_config_i.tx_config.err_inject_cnt    := 100;

        -- Configure the receiver
        test_config_i.rx_config                   := rx_config_null; -- DEFAULT
        test_config_i.rx_config.seg_bus_width     := seg_bus_width;
        test_config_i.rx_config.num_segs          := num_segs;
        test_config_i.rx_config.num_rx_pkts       := num_tx_pkts;	
        test_config_i.rx_config.seed1             := 1;
        test_config_i.rx_config.seed2             := 2;
        test_config_i.rx_config.bp_config.bp_mode           := test_cases(test_select).bp_mode;
        test_config_i.rx_config.bp_config.bp_min_on         := 0;
        test_config_i.rx_config.bp_config.bp_max_on         := 10;
        test_config_i.rx_config.bp_config.bp_min_off        := 0;
        test_config_i.rx_config.bp_config.bp_max_off        := 20;
        test_config_i.rx_config.check_fcs         := true;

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
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_1_config, process_flags);
      end if;
    end loop;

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

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the generator when to start
        wait_for_process_start(p_2_gen, process_flags);

        -- Generator stimulus
        -- Grab the Ethernet frame from the config process and generate an Ethernet frame wrapper
        protocol_wrapper := get_ethernet_protocol_wrapper(test_config.frame_config);

        seg_bus_if_null(seg_bus_tx_if(0));
        seg_bus_tx(test_config.tx_config,
                   protocol_wrapper,
                   now_ns,
                   wr_clk,
                   seg_bus_tx_ready(0),
                   seg_bus_tx_if(0),
                   tx_error(0),
                   tx_stats);
      
        -- Let the other processes know the generator has finished
        process_done(p_2_gen, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_2_gen, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Packet Receiver
  -----------------------------
  p_ana : process
    variable tolerance_gbps : real;
    variable target_rx_rate_gbps : real;
    variable delta_gbps : real;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_3_ana, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_3_ana, process_flags);

        -- Analyzer stimulus
        -- seg_bus_package.vhd defines a maximum fragment size (64 bits)
        -- As the bus_width test parameter decreases in size, the size of a segment can't be smaller than the fragment
        -- Skip num_segs test parameters that would cause a bus_width to produce segments smaller than a fragment
        seg_bus_rx(recal_rx_config(0),
                   now_ns,
                   rd_clk,
                   seg_bus_rx_ready,
                   seg_bus_rx_if,
                   rx_error,
                   rx_stats);

        -- Wait for the final signal assignments on the rx_stats output to avoid a delta delay issue
        wait for 1 ns;

        -- seg_bus_rx won't finish until it's received all of the required packets
        -- At this point, tx_stats will be valid

        -- Expecting to receive as many packets as transmitted after accounting for drops
        if(rx_stats.rx_pkts+tx_drop_cnt(0)/=test_config.tx_config.num_tx_pkts) then
          assert (false) report "tb_egress_port.vhd: Analyzer received an unexpected number of packets." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        if(tx_drop_cnt(0)=0) then
          -- Expecting to receive as many bytes as transmitted
          if(rx_stats.rx_bytes /= tx_stats.tx_bytes) then
            assert (false) report "tb_egress_port.vhd: Analyzer received an unexpected number of bytes." severity error;
            process_error(p_3_ana, process_flags);
          end if;

          -- Expecting to receive identical distribution of packets so min/max should match
          if(rx_stats.min_rx_frame /= tx_stats.min_tx_frame) then
            assert (false) report "tb_egress_port.vhd: Analyzer received an unexpected min frame size." severity error;
            process_error(p_3_ana, process_flags);
          end if;

          -- Expecting to receive identical distribution of packets so min/max should match
          if(rx_stats.max_rx_frame /= tx_stats.max_tx_frame) then
            assert (false) report "tb_egress_port.vhd: Analyzer received an unexpected max frame size." severity error;
            process_error(p_3_ana, process_flags);
          end if;

          target_rx_rate_gbps := tx_stats.tx_rate_gbps;
          tolerance_gbps :=  target_rx_rate_gbps * rx_rate_tolerance;
          delta_gbps := target_rx_rate_gbps- rx_stats.rx_rate_gbps;
          if(abs(delta_gbps)>tolerance_gbps) then
            assert (false) report "tb_egress_port.vhd: Analyzer receive rate outside of spec." severity error;
            process_error(p_3_ana, process_flags);
          end if;
        else
          -- Expecting some of these to fail so skip
          -- However, give the test a chance to meet all criteria but don't produce an error if it fails
          assert (false) report "tb_egress_port.vhd: Skipping receive bytes check since packets were dropped." severity warning;

          if(rx_stats.min_rx_frame /= tx_stats.min_tx_frame) then
            assert (false) report "tb_egress_port.vhd: Analyzer received an unexpected min frame size but packets were dropped; error downgraded." severity warning;
          end if;

          if(rx_stats.max_rx_frame /= tx_stats.max_tx_frame) then
            assert (false) report "tb_egress_port.vhd: Analyzer received an unexpected max frame size but packets were dropped; error downgraded." severity warning;
          end if;

          target_rx_rate_gbps := tx_stats.tx_rate_gbps;
          tolerance_gbps :=  target_rx_rate_gbps * rx_rate_tolerance;
          delta_gbps := target_rx_rate_gbps- rx_stats.rx_rate_gbps;
          if(abs(delta_gbps)>tolerance_gbps) then
            assert (false) report "tb_egress_port.vhd: Analyzer receive rate outside of spec but packets were dropped; error downgraded." severity warning;
          end if;

          assert (false) report "tb_egress_port.vhd: These do not count as errors since it is not currently possible to validate; however, this could mask an error." severity warning;
        end if;

        -- Update as the test_params_err_inject_mode increases to include new modes
        if(test_config.tx_config.err_inject_mode/=1) then
          if(rx_stats.fcs_errs /= 0) then
            assert (false) report "tb_egress_port.vhd: Analyzer received at least one FCS error." severity error;
            process_error(p_3_ana, process_flags);
          end if;

        elsif(test_config.tx_config.err_inject_mode=1) then
          if(rx_stats.fcs_errs /= test_config.tx_config.err_inject_cnt) then
            assert (false) report "tb_egress_port.vhd: Analyzer received an unexpected number of FCS errors." severity error;
            process_error(p_3_ana, process_flags);
          end if;
        end if;

        -- Let the other processes know the analyzer has finished
        process_done(p_3_ana, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_3_ana, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Stats Monitor
  -----------------------------
  p_src_stats_mon : process
    variable extra_clk_cnt : natural;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_4_src_stats_mon, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the stats monitor when to start
        wait_for_process_start(p_4_src_stats_mon, process_flags);
        recal_rx_config         <= (others=>test_config.rx_config);
        tx_drop_cnt             <= (others=>0);
        tx_drop_2_sops_cnt      <= (others=>0);
        tx_drop_2_eops_cnt      <= (others=>0);
        tx_drop_congestion_cnt  <= (others=>0);

        -- Watch for the generator to finish
        -- After the generator finishes give the UUT several more clock cycles to finish up before proceeding
        -- Note: The egress_port.vhd latency can be high but 1000 clocks gives ample cushion
        extra_clk_cnt := 0;
        while(extra_clk_cnt < 1000) loop
          wait until wr_clk'event and wr_clk='1';
          if(process_flags(p_2_gen).done='1') then
            extra_clk_cnt := extra_clk_cnt + 1;
          end if;

          for src in num_srcs-1 downto 0 loop

            if(src_drop_event(src)='1') then
              tx_drop_cnt(src) <= tx_drop_cnt(src) + to_integer(unsigned(src_drop_cnt(src)));
            end if;

            if(src_drop_2_sops(src)='1') then
              tx_drop_2_sops_cnt(src) <= tx_drop_2_sops_cnt(src) + 1;
            end if;

            if(src_drop_2_eops(src)='1') then
              tx_drop_2_eops_cnt(src) <= tx_drop_2_eops_cnt(src) + 1;
            end if;

            if(src_drop_congestion(src)='1') then
              tx_drop_congestion_cnt(src) <= tx_drop_congestion_cnt(src) + 1;
            end if;

            if(src_sop_err(src)='1') then
              assert (false) report "tb_egress_port.vhd: Source Status Monitor detected an SOP error." severity error;
              process_error(p_4_src_stats_mon, process_flags);
            end if;

            if(src_eop_err(src)='1') then
              assert (false) report "tb_egress_port.vhd: Source Status Monitor detected an EOP error." severity error;
              process_error(p_4_src_stats_mon, process_flags);
            end if;

            if(src_pkt_ram_overflow(src)='1') then
              assert (false) report "tb_egress_port.vhd: Source Status Monitor detected a packet RAM overflow." severity error;
              process_error(p_4_src_stats_mon, process_flags);
            end if;

            if(src_meta_fifo_overflow(src)='1') then
              assert (false) report "tb_egress_port.vhd: Source Status Monitor detected metadata FIFO overflow." severity error;
              process_error(p_4_src_stats_mon, process_flags);
            end if;

          end loop;
        end loop;

        -- Update analyzer expectations based on the number of dropped packets so that it doesn't constantly block waiting to receive all packets
        for src in num_srcs-1 downto 0 loop
          recal_rx_config(src).num_rx_pkts <= test_config.rx_config.num_rx_pkts - tx_drop_cnt(src);
        end loop;

        -- Let the other processes know the stats monitor has finished
        process_done(p_4_src_stats_mon, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_4_src_stats_mon, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- UUT
  -----------------------------
  seg_bus_tx_ready <= (others=>'1');
  rx_error <= (others=>'0');

  g_idle_srcs : for src in 1 to num_srcs-1 generate
    seg_bus_tx_if(src).valid     <= '0';
    seg_bus_tx_if(src).inframe   <= (others=>'0');
    seg_bus_tx_if(src).data      <= (others=>(others=>'0'));
    seg_bus_tx_if(src).eop_empty <= (others=>(others=>'0'));
    tx_error(src)                <= (others=>'0');
  end generate;

  -- The registers are not used: the status comes from inside the port, see below
  uut : entity siriushdl.egress_port_1_0(rtl)
    generic map(
      g_arst0_srst1          => '1',
      g_rst_act_lvl          => rst_config.active_lvl,
      g_port_id              => 0,
      g_allow_ing            => (num_srcs-1 downto 0 => '1'),
      g_allow_hairpin        => '1',
      g_num_srcs             => num_srcs,
      g_seg_bus_width        => seg_bus_width,
      g_num_segs             => num_segs,
      g_buffer_depth_bytes   => 64*1024, -- This is the largest byte depth for 32xM20Ks required by the width alone (M20Ks are 40 x 512)
      g_max_frame_size_bytes => 9600,
      g_min_frame_size_bytes => 128,
      g_stats_bits           => 38,
      g_tod_bits             => 32,
      g_async                => async
    )
    port map(
      ----------------------
      -- AXI
      ----------------------
      i_aximm_clk              => slower_clk,
      i_aximm_reset            => slower_clk_srst,
      i_aximm_c_to_w           => c_t_axi_mm_lite32_c_to_w_init,
      o_aximm_w_to_c           => open,

      ----------------------
      -- Source Interfaces
      ----------------------
      i_src_clk                => src_clks,
      i_src_arst               => (num_srcs-1 downto 0 => wr_clk_arst),
      i_src_srst               => (num_srcs-1 downto 0 => wr_clk_srst),

      -- Source Segmented Buses
      i_src_seg_bus_if         => seg_bus_tx_if,
      i_src_pkt_abort          => tx_error, -- Let the tx_error signal request an abort

      ----------------------
      -- Destination Interface
      ----------------------
      i_dest_clk               => rd_clk,
      i_dest_arst              => rd_clk_arst,
      i_dest_srst              => rd_clk_srst,

      -- Destination Segmented Bus
      i_dest_port_ready        => seg_bus_rx_ready,
      o_dest_seg_bus_if        => seg_bus_rx_if
    );

  -----------------------------
  -- Status of the UUT
  -----------------------------
  -- In the registers of the port these are sticky bits without counts, so take the pulses from inside
  g_status : for src in 0 to num_srcs-1 generate
    alias uut_drop_event         is << signal .tb_egress_port_1_0.uut.gen_max_src(src).gen_reqd_src.src_drop_event         : std_logic >>;
    alias uut_drop_cnt           is << signal .tb_egress_port_1_0.uut.gen_max_src(src).gen_reqd_src.src_drop_cnt           : std_logic_vector(2 downto 0) >>;
    alias uut_drop_2_sops        is << signal .tb_egress_port_1_0.uut.gen_max_src(src).gen_reqd_src.src_drop_2_sops        : std_logic >>;
    alias uut_drop_2_eops        is << signal .tb_egress_port_1_0.uut.gen_max_src(src).gen_reqd_src.src_drop_2_eops        : std_logic >>;
    alias uut_drop_congestion    is << signal .tb_egress_port_1_0.uut.gen_max_src(src).gen_reqd_src.src_drop_congestion    : std_logic >>;
    alias uut_sop_err            is << signal .tb_egress_port_1_0.uut.gen_max_src(src).gen_reqd_src.src_sop_err            : std_logic >>;
    alias uut_eop_err            is << signal .tb_egress_port_1_0.uut.gen_max_src(src).gen_reqd_src.src_eop_err            : std_logic >>;
    alias uut_pkt_ram_overflow   is << signal .tb_egress_port_1_0.uut.gen_max_src(src).gen_reqd_src.src_pkt_ram_overflow   : std_logic >>;
    alias uut_meta_fifo_overflow is << signal .tb_egress_port_1_0.uut.gen_max_src(src).gen_reqd_src.src_meta_fifo_overflow : std_logic >>;
    alias uut_rd_req_err         is << signal .tb_egress_port_1_0.uut.gen_max_src(src).gen_reqd_src.dest_rd_req_err         : std_logic >>;
    alias uut_pkt_ram_underflow  is << signal .tb_egress_port_1_0.uut.gen_max_src(src).gen_reqd_src.dest_pkt_ram_underflow  : std_logic >>;
    alias uut_meta_fifo_underflow is << signal .tb_egress_port_1_0.uut.gen_max_src(src).gen_reqd_src.dest_meta_fifo_underflow : std_logic >>;
  begin
    src_drop_event(src)         <= uut_drop_event;
    src_drop_cnt(src)           <= uut_drop_cnt;
    src_drop_2_sops(src)        <= uut_drop_2_sops;
    src_drop_2_eops(src)        <= uut_drop_2_eops;
    src_drop_congestion(src)    <= uut_drop_congestion;
    src_sop_err(src)            <= uut_sop_err;
    src_eop_err(src)            <= uut_eop_err;
    src_pkt_ram_overflow(src)   <= uut_pkt_ram_overflow;
    src_meta_fifo_overflow(src) <= uut_meta_fifo_overflow;

    -- These are in the clock domain of the destination
    p_dest_errors : process(rd_clk)
    begin
      if(rd_clk'event and rd_clk='1' and rd_clk_srst='0') then
        assert (uut_rd_req_err/='1') report "tb_egress_port.vhd: Read request error in the packet buffer." severity error;
        assert (uut_pkt_ram_underflow/='1') report "tb_egress_port.vhd: Packet RAM underflow in the packet buffer." severity error;
        assert (uut_meta_fifo_underflow/='1') report "tb_egress_port.vhd: Metadata FIFO underflow in the packet buffer." severity error;
      end if;
    end process;
  end generate;

end architecture;
