--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- A test bench template for quickly deploying a unit test.
--
-- Features:
--  - Provides a common framework for sequencing, controlling, and evaluating disparate test bench elements
--  - Clock generation
--  - Reset generation
--  - Reset synchronization
--  - Supports any number of test cases
--  - Supports any number of processes that need to be run in parallel
--
-- In this example template there are 4 processes, 3 of which are managed by the sequencer
--  - Process 0: Sequencer
--  - Process 1: Configurer
--  - Process 2: Generator
--  - Process 3: Analyzer
--  - The indexing on the process_flags_record follows the indexing shown here (i.e. process_flags(1) --> configurer)
--					
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library vunit_lib;
  context vunit_lib.vunit_context;

library ieee;
  use ieee.std_logic_1164.all;

library siriushdl;
  -- Fill in libraries as needed
  use siriushdl.common_tb_package.all;


entity tb_template is
  generic(
    runner_cfg : string -- Required by VUnit
  );
end entity;

architecture tb of tb_template is
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant tb_name : string := "tb_template.vhd";

  constant num_processes : natural := 4;
  --constant p_0_sequencer : natural := 0;
  constant p_1_config    : natural := 1;
  constant p_2_gen       : natural := 2;
  constant p_3_ana       : natural := 3;

  constant num_tests     : natural := 1;

  constant run_test : run_test_array(num_tests-1 downto 0) := (
    0 => true
  );

  constant num_clks : natural := 1;
  constant clk_config : clk_config_array(num_clks-1 downto 0) := (
    0 => (period_ns      => 2.56 ns, -- 390.625 MHz
          duty_cycle_pct => 0.50)    -- 50% duty cycle
  );

  constant rst_config : rst_config_record := (
    active_lvl          => '1',
    pre_rst_duration_ns => 10.0 ns,
    rst_duration_ns     => 100.0 ns
  );

  --------------------------------------------
  --------------------------------------------
  -- Signals
  --------------------------------------------
  --------------------------------------------
  signal clk_slv       : std_logic_vector(num_clks-1 downto 0);
  signal arst          : std_logic := rst_config.active_lvl;
  signal clk_arst      : std_logic_vector(num_clks-1 downto 0) := (others=>rst_config.active_lvl); -- @suppress "Signal clk_arst is never read"
  signal clk_srst      : std_logic_vector(num_clks-1 downto 0) := (others=>rst_config.active_lvl); -- @suppress "Signal clk_srst is never read"
  signal process_flags : process_flags_array(num_processes-1 downto 0) := (others=>process_flags_z);
  signal test_flags    : test_flags_array(num_tests-1 downto 0) := (others=>test_flags_z);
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
  -- Sequencer
  -----------------------------
  p_test_sequencer : process
  begin
    test_runner_setup(runner, runner_cfg); -- Required by VUnit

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
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_1_config, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the configurer when to start
        wait_for_process_start(p_1_config, process_flags);

        -- Configurer stimulus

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
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_2_gen, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the generator when to start
        wait_for_process_start(p_2_gen, process_flags);

        -- Generator stimulus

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
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_3_ana, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_3_ana, process_flags);

        -- Analyzer stimulus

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

end architecture;