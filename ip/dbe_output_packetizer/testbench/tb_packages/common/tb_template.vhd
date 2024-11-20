library ieee;
  use ieee.std_logic_1164.all;

library work;
  -- Fill in libraries as needed
  use work.common_tb_package.all;

entity tb_template is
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

  constant num_tests : natural := 1;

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
  signal arst          : std_logic;
  signal clk_arst      : std_logic_vector(num_clks-1 downto 0);
  signal process_flags : process_flags_array(num_tests-1 downto 0) := (others=>process_flags_z);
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
  -- Sequencer
  -----------------------------
  p_test_sequencer : process
  begin
    -- Control flow of tests here
    init_all_sequencer_flags(process_flags);
    
    -- Reset
    async_reset(rst_config, arst);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Give user feedback by showing the test is in progress
        test_in_progress(test_select, process_flags);
      
        -- Setup config for the test first
        start_test_config(test_select, process_flags);
        wait_for_test_config_to_finish(test_select, process_flags);

        -- Start the test generator/analyzer
        start_test_gen(test_select, process_flags);
        start_test_ana(test_select, process_flags);

        -- Wait for the test case to complete
        wait_for_test_gen_to_finish(test_select, process_flags);
        wait_for_test_ana_to_finish(test_select, process_flags);

        -- Check for errors
        check_test_results(test_select, process_flags);

        -- Finish the test
        test_done(test_select, process_flags);
      else
        -- This test was skipped
        test_skipped(test_select, process_flags);
      end if;

      -- Final test reporting
      report_on_test(tb_name, test_select, process_flags);
    end loop;

    -- Summarize the results
    report_test_summary(tb_name, process_flags);

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Config
  -----------------------------
  p_config : process
  begin
    -- Start setup and control sequence here
    init_all_config_flags(process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the configurer when to start
        wait_for_test_config_start(test_select, process_flags);

        -- Configure stimulus

        -- Let the other processes know the configurer has finished
        test_config_done(test_select, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, process_flags);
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
    init_all_gen_flags(process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the generator when to start
        wait_for_test_gen_start(test_select, process_flags);

        -- Generate stimulus

        -- Let the other processes know the generator has finished
        test_gen_done(test_select, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, process_flags);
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
    init_all_ana_flags(process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_test_ana_start(test_select, process_flags);

        -- analyze stimulus

        -- Let the other processes know the analyzer has finished
        test_ana_done(test_select, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- UUT
  -----------------------------

end architecture;