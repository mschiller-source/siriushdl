---------------------------------------------------------------------------------
-- NRAO ngVLA
---------------------------------------------------------------------------------
-- In this Test Bench there are 4 processes, 3 of which are managed by the sequencer
--  - Process 0: Sequencer
--  - Process 1: Configurer
--  - Process 2: Generator
--  - Process 3: Analyzer
--  - The indexing on the process_flags_record follows the indexing shown here (i.e. process_flags(1) --> configurer)
--					
-- Segmented Bus BFM Test Bench:
--  Test 0:
--	  - Test bus widths {256, 512, 1024}
--		- Tests {1, 2, 4, 8, 16} segments per bus-width
--		- Transmit every valid packet size in 1-byte increments
--		- Expect to receive correct number of pkts and bytes per packet

---------------------------------------------------------------------------------
-- Copyright NRAO 11/12/2024
---------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;

library work;
  -- Fill in libraries as needed
  use work.common_types.natural_array;
  use work.common_tb_package.all;
  use work.ethernet_package.all;
  use work.seg_bus_package.all;

entity tb_seg_bus_bfm is
end entity;

architecture tb of tb_seg_bus_bfm is
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type test_case is record
    seg_bus_width  : natural;
    num_segs       : natural;
    frame_len_mode : natural;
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
  function generate_test_cases(test_params_seg_bus_width, test_params_num_segs, test_params_frame_len_mode : natural_array) return test_case_array is
    constant num_test_cases : natural := test_params_seg_bus_width'length * test_params_num_segs'length * test_params_frame_len_mode'length;
    variable test_case_index : natural;
    variable test_cases : test_case_array(num_test_cases-1 downto 0);
  begin
    for seg_bus_width_index in test_params_seg_bus_width'range loop
      for num_segs_index in test_params_num_segs'range loop
        for frame_len_mode_index in test_params_frame_len_mode'range loop
          test_cases(test_case_index).seg_bus_width  := test_params_seg_bus_width(seg_bus_width_index);
          test_cases(test_case_index).num_segs       := test_params_num_segs(num_segs_index);
          test_cases(test_case_index).frame_len_mode := test_params_frame_len_mode(frame_len_mode_index);
          test_case_index := test_case_index + 1;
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
  constant tb_name : string := "tb_seg_bus_bfm.vhd";

  constant test_params_seg_bus_width : natural_array(1 downto 0) := (
    0 => 256, -- 100G --> 256-bits @ 390.625 MHz
    1 => 1024 -- 400G --> 1024-bits @ 390.625 MHz
  );

  -- Test relevant number of segments
  constant test_params_num_segs : natural_array(4 downto 0) := (
    0 => 1,
    1 => 2,
    2 => 4,
    3 => 8,
    4 => 16
  );

  -- Test with different packet size arrival patterns
  constant test_params_frame_len_mode : natural_array(1 downto 0) := (
    0 => 1, -- Incrementing packet size
    1 => 2  -- Random packet sizes
  );

  constant num_test_cases : natural := test_params_seg_bus_width'length * test_params_num_segs'length * test_params_frame_len_mode'length;
  
  constant test_cases : test_case_array(num_test_cases-1 downto 0) := generate_test_cases(test_params_seg_bus_width,
                                                                                          test_params_num_segs,
                                                                                          test_params_frame_len_mode);

  constant num_processes : natural := 4;
  constant p_0_sequencer : natural := 0;
  constant p_1_config    : natural := 1;
  constant p_2_gen       : natural := 2;
  constant p_3_ana       : natural := 3;

  constant num_tests : natural := test_cases'length;
  constant run_test : run_test_array(num_tests-1 downto 0) := (others=>true);

  constant num_clks : natural := 1;

  constant mac_tx_clk_mhz       : real := 415.078125;
  constant mac_tx_clk_period_ns : time := (1.0/(mac_tx_clk_mhz/1.0E3)) * 1.0 ns;

  constant eth_400g_tx_clk_mhz : real := 390.625;

  constant clk_config : clk_config_array(num_clks-1 downto 0) := (
    0 => (period_ns      => mac_tx_clk_period_ns, -- 415.078125 MHz
          duty_cycle_pct => 0.50)    -- 50% duty cycle
  );

  constant rst_config : rst_config_record := (
    active_lvl          => '1',
    pre_rst_duration_ns => 10.0 ns,
    rst_duration_ns     => 100.0 ns
  );

  constant test_config_null : test_config_record := (
    tx_config    => tx_config_null,
    frame_config => ethernet_frame_def_null,
    rx_config    => rx_config_null
  );


  --------------------------------------------
  --------------------------------------------
  -- Signals
  --------------------------------------------
  --------------------------------------------
  signal clk_slv        : std_logic_vector(num_clks-1 downto 0);
  signal arst           : std_logic;
  signal clk_arst       : std_logic_vector(num_clks-1 downto 0);
  signal process_flags  : process_flags_array(num_processes-1 downto 0) := (others=>process_flags_z);
  signal test_flags     : test_flags_array(num_tests-1 downto 0) := (others=>test_flags_z);
  signal now_ns         : std_logic_vector(31 downto 0);
  
  -- Configurer
  signal test_config    : test_config_record := test_config_null;
  
  -- Generator
  signal seg_bus_tx_if  : seg_bus_if_record;
  signal tx_stats       : tx_stats_record;
  
  -- Receiever
  signal seg_bus_ready  : std_logic;
  signal seg_bus_rx_if  : seg_bus_if_record;
  signal rx_frame_valid : std_logic;
  signal rx_frame_raw   : ethernet_frame_raw;
  signal rx_stats       : rx_stats_record;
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
    -- Control flow of tests here
    init_all_test_flags(test_flags);
    init_all_process_sequencer_flags(process_flags);
    
    -- Reset
    async_reset(rst_config, arst);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Give user feedback by showing the test is in progress
        test_in_progress(test_select, test_flags);
      
        -- Setup config for the test first
        start_process(p_1_config, process_flags);
        wait_for_process_to_finish(p_1_config, process_flags);

        -- Start the test generator/analyzer
        start_selected_processes((p_2_gen, p_3_ana), process_flags);

        -- Wait for the test case to complete
        wait_for_process_to_finish(p_2_gen, process_flags);
        wait_for_process_to_finish(p_3_ana, process_flags);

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
        if(test_cases(test_select).frame_len_mode=1) then
          -- Incrementing
          -- Test all packet sizes
          num_tx_pkts := max_frame_bytes - min_frame_bytes;
          frame_len_min := min_frame_bytes;
          frame_len_max := max_frame_bytes;
        else
          -- Random
          num_tx_pkts := 1000;
          -- Use a small range of packet sizes during random tests to increase coverage of packet scenarios
          frame_len_min := 128;
          frame_len_max := 512;
        end if;

        -- Configure the transmitter
        test_config_i.tx_config                   := tx_config_null; -- DEFAULT
        test_config_i.tx_config.seg_bus_width     := test_cases(test_select).seg_bus_width;
        test_config_i.tx_config.num_segs          := test_cases(test_select).num_segs;
        test_config_i.tx_config.tx_latency        := test_select+1; -- tx_latency is a positive so the range is 0 to ...
        test_config_i.tx_config.num_tx_pkts       := num_tx_pkts;	
        test_config_i.tx_config.tx_rate_gbps      := -1.0; -- Negative indicates to transmit as quickly as the bus allows
        test_config_i.tx_config.frame_len_mode    := test_cases(test_select).frame_len_mode;
        test_config_i.tx_config.frame_len_min     := min_frame_bytes;
        test_config_i.tx_config.frame_len_max     := max_frame_bytes;
        test_config_i.tx_config.seed1             := 1;
        test_config_i.tx_config.seed2             := 2;
        test_config_i.tx_config.payload_fill_mode := 1; -- 1 = incrementing

        -- Configure the receiver
        test_config_i.rx_config                            := rx_config_null; -- DEFAULT
        test_config_i.rx_config.seg_bus_width              := test_cases(test_select).seg_bus_width;
        test_config_i.rx_config.num_segs                   := test_cases(test_select).num_segs;
        test_config_i.rx_config.actual_seg_bus_clk_mhz     := mac_tx_clk_mhz;
        test_config_i.rx_config.target_avg_seg_bus_clk_mhz := eth_400g_tx_clk_mhz;
        test_config_i.rx_config.num_rx_pkts                := num_tx_pkts;	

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
  -- Generator
  -----------------------------
  p_gen : process
    variable frame_wrapper     : ethernet_frame_wrapper := ethernet_frame_wrapper_null;
    variable segment_size_bits : natural;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_2_gen, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the generator when to start
        wait_for_process_start(p_2_gen, process_flags);

        -- Generator stimulus
        -- Grab the Ethernet frame from the config process and generate an Ethernet frame wrapper
        frame_wrapper := get_ethernet_frame(test_config.frame_config);

          -- seg_bus_package.vhd defines a maximum fragment size (64 bits)
          -- As the bus_width test parameter decreases in size, the size of a segment can't be smaller than the fragment
          -- Skip num_segs test parameters that would cause a bus_width to produce segments smaller than a fragment
        segment_size_bits := test_cases(test_select).seg_bus_width/test_cases(test_select).num_segs;
        if(segment_size_bits >= 64) then
          seg_bus_tx_if <= seg_bus_if_null;
          seg_bus_tx(test_config.tx_config,
                     frame_wrapper,
                     now_ns,
                     clk_slv(0),
                     seg_bus_ready,
                     seg_bus_tx_if,
                     tx_stats);
        end if;
      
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
  -- Analyzer
  -----------------------------
  p_ana : process
    variable segment_size_bits : natural;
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
        segment_size_bits := test_cases(test_select).seg_bus_width/test_cases(test_select).num_segs;

        if(segment_size_bits >= 64) then
          seg_bus_rx(test_config.rx_config,
                     now_ns,
                     clk_slv(0),
                     seg_bus_ready,
                     seg_bus_rx_if,
                     rx_frame_valid,
                     rx_frame_raw,
                     rx_stats);

          -- Wait for the final signal assignments on the rx_stats output to avoid a delta delay issue
          wait for 1 ns;

          -- seg_bus_rx won't finish until it's received all of the required packets
          -- At this point, tx_stats will be valid

          -- Expecting to receive as many packets as transmitted
          if(rx_stats.rx_pkts/=test_config.tx_config.num_tx_pkts) then
            assert (false) report "tb_seg_bus_bfm.vhd: Analyzer received an unexpected number of packets." severity error;
            process_error(p_3_ana, process_flags);
          end if;

          -- Expecting to receive as many bytes as transmitted
          if(rx_stats.rx_bytes /= tx_stats.tx_bytes) then
            assert (false) report "tb_seg_bus_bfm.vhd: Analyzer received an unexpected number of bytes." severity error;
            process_error(p_3_ana, process_flags);
          end if;

          -- Expecting to receive identical distribution of packets so min/max should match
          if(rx_stats.min_rx_frame /= tx_stats.min_tx_frame) then
            assert (false) report "tb_seg_bus_bfm.vhd: Analyzer received an unexpected min frame size." severity error;
            process_error(p_3_ana, process_flags);
          end if;

          -- Expecting to receive identical distribution of packets so min/max should match
          if(rx_stats.max_rx_frame /= tx_stats.max_tx_frame) then
            assert (false) report "tb_seg_bus_bfm.vhd: Analyzer received an unexpected max frame size." severity error;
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
  -- UUT
  -----------------------------
  -- (just connect the generator and analyzer procedures together)
  seg_bus_rx_if <= seg_bus_tx_if;
end architecture;