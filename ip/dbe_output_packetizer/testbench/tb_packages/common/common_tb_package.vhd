library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

package common_tb_package is
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type run_test_array is array (natural range <>) of boolean;

  -- clk_config_record.period_ns:      Clock period in nanoseconds
  -- clk_config_record.duty_cycle_pct: Percentage (represented as a real less than 1.0) defining the duration of the '1' phase of the clock cycle.
  --                                   The '0' phase of the clock cycle is implicitly represented as 1.0 - clk_config_record.duty_cycle_pct.
  type clk_config_record is record
    period_ns      : time;
    duty_cycle_pct : real; 
  end record;

  type clk_config_array is array (natural range <>) of clk_config_record;

  -- rst_config_record.active_lvl:          Defines if reset is driven to '0' or '1' to perform the reset
  -- rst_config_record.pre_rst_duration_ns: Defines duration prior to assertion of reset
  -- rst_config_record.rst_duration_ns:     Defines duration of reset at the rst_config_record.active_lvl in nanoseconds
  type rst_config_record is record
    active_lvl          : std_logic;
    pre_rst_duration_ns : time;
    rst_duration_ns     : time;
  end record;

  type rst_config_array is array (natural range <>) of rst_config_record;

  type process_flags_record is record
    -- Sequencer Flags
    test_in_progress   : std_logic;
    test_done          : std_logic;
    test_passed        : std_logic;
    test_skipped       : std_logic;
    config_start       : std_logic;
    gen_start          : std_logic;
    ana_start          : std_logic;
    -- Config Flags
    config_in_progress : std_logic;
    config_done        : std_logic;
    config_error       : std_logic;
    -- Generator Flags
    gen_in_progress    : std_logic;
    gen_done           : std_logic;
    gen_error          : std_logic;
    -- Analyzer Flags
    ana_in_progress    : std_logic;
    ana_done           : std_logic;
    ana_error          : std_logic;
  end record;

  type process_flags_array is array (natural range <>) of process_flags_record;

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant process_flags_z : process_flags_record := (
    -- Sequencer Flags
    test_in_progress   => 'Z',
    test_done          => 'Z',
    test_passed        => 'Z',
    test_skipped       => 'Z',
    config_start       => 'Z',
    gen_start          => 'Z',
    ana_start          => 'Z',
    -- Config Flags
    config_in_progress => 'Z',
    config_done        => 'Z',
    config_error       => 'Z',
    -- Generator Flags
    gen_in_progress    => 'Z',
    gen_done           => 'Z',
    gen_error          => 'Z',
    -- Analyzer Flags
    ana_in_progress    => 'Z',
    ana_done           => 'Z',
    ana_error          => 'Z'
  );

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------

  ----------------------
  -- Utilities
  ----------------------
  -- clk_gen(...) outputs a clk based on the clk_config_record input starting with the '0' phase of the clk
  -- for a duration of  clk_config_record.period_ns*(1.0 - clk_config_record.duty_cycle_pct) nanoseconds
  procedure clk_gen(       clk_config  : in  clk_config_record;
                    signal clk         : out std_logic);

  -- async_reset(...) generates an asynchronously asserted/synchronously deasserted reset based on the provided config
  procedure async_reset(       rst_config  : in    rst_config_record;
                        signal clk         : in    std_logic;
                        signal arst        : inout std_logic);

  -- run_timestamp(...) generates a free-running 32-bit timestamp.
  -- Very useful to help simplify shaping/policing testbench procedures for telecomm applications
  procedure run_timestamp(signal now_ns : out std_logic_vector(31 downto 0));

  ----------------------
  -- Test Init
  ----------------------
  procedure init_all_sequencer_flags(signal process_flags : inout process_flags_array);
  procedure init_all_config_flags(signal process_flags : inout process_flags_array);
  procedure init_all_gen_flags(signal process_flags : inout process_flags_array);
  procedure init_all_ana_flags(signal process_flags : inout process_flags_array);

  ----------------------
  -- Test Sequencer
  ----------------------
  procedure test_in_progress(constant test_select   : in    natural;
                             signal   process_flags : inout process_flags_array);
  procedure start_test_config(constant test_select   : in    natural;
                              signal   process_flags : inout process_flags_array);
  procedure wait_for_test_config_to_finish(constant test_select   : in    natural;
                                           signal   process_flags : inout process_flags_array);
  procedure start_test_gen(constant test_select   : in    natural;
                           signal   process_flags : inout process_flags_array);
  procedure wait_for_test_gen_to_finish(constant test_select   : in    natural;
                                        signal   process_flags : inout process_flags_array);
  procedure start_test_ana(constant test_select   : in    natural;
                           signal   process_flags : inout process_flags_array);
  procedure wait_for_test_ana_to_finish(constant test_select   : in    natural;
                                        signal   process_flags : inout process_flags_array);
  procedure check_test_results(constant test_select   : in    natural;
                               signal   process_flags : inout process_flags_array);
  procedure test_done(constant test_select   : in    natural;
                      signal   process_flags : inout process_flags_array);
  procedure test_skipped(constant test_select   : in    natural;
                         signal   process_flags : inout process_flags_array);
  procedure report_on_test(constant tb_name       : in    string;
                           constant test_select   : in    natural;
                           signal   process_flags : inout process_flags_array);

  ----------------------
  -- Test Config
  ----------------------
  procedure wait_for_test_config_start(constant test_select : in    natural;
                                       signal   process_flags : inout process_flags_array);
  procedure test_config_done(constant test_select : in    natural;
                             signal   process_flags : inout process_flags_array);
  procedure test_config_error(constant test_select : in    natural;
                              signal   process_flags : inout process_flags_array);

  ----------------------
  -- Test Generator
  ----------------------
  procedure wait_for_test_gen_start(constant test_select : in    natural;
                                    signal   process_flags : inout process_flags_array);
  procedure test_gen_done(constant test_select : in    natural;
                         signal   process_flags : inout process_flags_array);

  procedure test_gen_error(constant test_select : in    natural;
                           signal   process_flags : inout process_flags_array);

  ----------------------
  -- Test Analyzer
  ----------------------
  procedure wait_for_test_ana_start(constant test_select : in    natural;
                                    signal   process_flags : inout process_flags_array);
  procedure test_ana_done(constant test_select : in    natural;
                          signal   process_flags : inout process_flags_array);
  procedure test_ana_error(constant test_select : in    natural;
                           signal   process_flags : inout process_flags_array);

  ----------------------
  -- Test Wrap Up
  ----------------------
  procedure wait_for_test_to_complete(constant test_select   : in    natural;
                                      signal   process_flags : inout process_flags_array);

  procedure report_test_summary(constant tb_name       : in    string;
                                signal   process_flags : inout process_flags_array);
                                
end package;

package body common_tb_package is
  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------

  ----------------------
  -- Utilities
  ----------------------
  procedure clk_gen(       clk_config  : in clk_config_record;
                    signal clk         : out std_logic) is
    constant one_phase_duration  : time := (clk_config.period_ns*clk_config.duty_cycle_pct);
    constant zero_phase_duration : time := (clk_config.period_ns*(1.0-clk_config.duty_cycle_pct));
    variable clk_i : std_logic;
  begin 
    clk_i := '0';
    clk <= clk_i;
    while true loop
      wait for zero_phase_duration;
      clk_i := not clk_i;
      clk <= clk_i;

      wait for one_phase_duration;
      clk_i := not clk_i;
      clk <= clk_i;
    end loop;
  end procedure; 

  procedure async_reset(       rst_config  : in    rst_config_record;
                        signal clk         : in    std_logic;
                        signal arst        : inout std_logic) is
  begin
    arst <= not rst_config.active_lvl;
    wait for rst_config.pre_rst_duration_ns;

    arst <= rst_config.active_lvl;
    wait for rst_config.rst_duration_ns;

    arst <= not rst_config.active_lvl;
  end procedure;

  procedure run_timestamp(signal now_ns : out std_logic_vector(31 downto 0)) is
    variable now_ns_i : unsigned(31 downto 0);
  begin
    now_ns_i := (others=>'0');
    now_ns   <= std_logic_vector(now_ns_i);
    while true loop
      wait for 1 ns;
      now_ns_i := now_ns_i + 1;
      now_ns <= std_logic_vector(now_ns_i);
    end loop;
  end procedure;
  

  ----------------------
  -- Test Init
  ----------------------
  procedure init_all_sequencer_flags(signal process_flags : inout process_flags_array) is
  begin
    for test in process_flags'range loop
      process_flags(test).test_in_progress <= '0';
      process_flags(test).test_done        <= '0';
      process_flags(test).test_passed      <= '1';
      process_flags(test).test_skipped     <= '0';
      process_flags(test).config_start     <= '0';
      process_flags(test).gen_start        <= '0';
      process_flags(test).ana_start        <= '0';
    end loop;
    wait for 1 ns;
  end procedure;

  procedure init_all_config_flags(signal process_flags : inout process_flags_array) is
  begin
    for test in process_flags'range loop
      process_flags(test).config_in_progress <= '0';
      process_flags(test).config_done        <= '0';
      process_flags(test).config_error       <= '0';
    end loop;
    wait for 1 ns;
  end procedure;

  procedure init_all_gen_flags(signal process_flags : inout process_flags_array) is
  begin
    for test in process_flags'range loop
      process_flags(test).gen_in_progress <= '0';
      process_flags(test).gen_done        <= '0';
      process_flags(test).gen_error       <= '0';
    end loop;
    wait for 1 ns;
  end procedure;

  procedure init_all_ana_flags(signal process_flags : inout process_flags_array) is
  begin
    for test in process_flags'range loop
      process_flags(test).ana_in_progress <= '0';
      process_flags(test).ana_done        <= '0';
      process_flags(test).ana_error       <= '0';
    end loop;
    wait for 1 ns;
  end procedure;

  ----------------------
  -- Test Sequencer
  ----------------------
  procedure test_in_progress(constant test_select   : in    natural;
                             signal   process_flags : inout process_flags_array) is
  begin
    process_flags(test_select).test_in_progress <= '1';
    process_flags(test_select).test_done        <= '0';
    wait for 1 ns;
  end procedure;

  procedure start_test_config(constant test_select   : in    natural;
                              signal   process_flags : inout process_flags_array) is
  begin
    process_flags(test_select).config_start <= '1';
    -- Wait for the config process to acknowledge start via in_progress
    while(process_flags(test_select).config_in_progress='0') loop
      wait for 1 ns;
    end loop;
    -- Now it is safe to deassert start
    process_flags(test_select).config_start <= '0';
    wait for 1 ns;
  end procedure;

  procedure wait_for_test_config_to_finish(constant test_select   : in    natural;
                                           signal   process_flags : inout process_flags_array) is
  begin
    while(process_flags(test_select).config_done='0') loop
      wait for 1 ns;
    end loop;
  end procedure;

  procedure start_test_gen(constant test_select   : in    natural;
                           signal   process_flags : inout process_flags_array) is
  begin
    process_flags(test_select).gen_start <= '1';
    -- Wait for the gen process to acknowledge start via in_progress
    while(process_flags(test_select).gen_in_progress='0') loop
      wait for 1 ns;
    end loop;
    -- Now it is safe to deassert start
    process_flags(test_select).gen_start <= '0';
    wait for 1 ns;
  end procedure;

  procedure wait_for_test_gen_to_finish(constant test_select   : in    natural;
                                        signal   process_flags : inout process_flags_array) is
  begin
    while(process_flags(test_select).gen_done='0') loop
      wait for 1 ns;
    end loop;
  end procedure;

  procedure start_test_ana(constant test_select   : in    natural;
                           signal   process_flags : inout process_flags_array) is
  begin
    process_flags(test_select).ana_start <= '1';
    -- Wait for the ana process to acknowledge start via in_progress
    while(process_flags(test_select).ana_in_progress='0') loop
      wait for 1 ns;
    end loop;
    -- Now it is safe to deassert start
    process_flags(test_select).ana_start <= '0';
    wait for 1 ns;
  end procedure;

  procedure wait_for_test_ana_to_finish(constant test_select   : in    natural;
                                        signal   process_flags : inout process_flags_array) is
  begin
    while(process_flags(test_select).ana_done='0') loop
      wait for 1 ns;
    end loop;
  end procedure;

  procedure check_test_results(constant test_select   : in    natural;
                               signal   process_flags : inout process_flags_array) is
  begin
    if(process_flags(test_select).config_error='1' or
       process_flags(test_select).gen_error='1' or
       process_flags(test_select).ana_error='1') then
      process_flags(test_select).test_passed <= '0';
    end if;
    wait for 1 ns;
  end procedure;

  procedure test_done(constant test_select   : in    natural;
                      signal   process_flags : inout process_flags_array) is
  begin
    process_flags(test_select).test_in_progress <= '0';
    process_flags(test_select).test_done        <= '1';
    wait for 1 ns;
  end procedure;

  procedure test_skipped(constant test_select   : in    natural;
                         signal   process_flags : inout process_flags_array) is
  begin
    process_flags(test_select).test_in_progress <= '0';
    process_flags(test_select).test_done        <= '1';
    process_flags(test_select).test_passed      <= '0';
    process_flags(test_select).test_skipped     <= '1';
    wait for 1 ns;
  end procedure;

  procedure report_on_test(constant tb_name       : in    string;
                           constant test_select   : in    natural;
                           signal   process_flags : inout process_flags_array) is
  begin
    if(process_flags(test_select).test_skipped='1') then
      assert (false) report tb_name & ": Test " & integer'image(test_select) & " was skipped." severity note;
    elsif(process_flags(test_select).test_in_progress='1') then
      assert (false) report tb_name & ": Test " & integer'image(test_select) & " still in progress." severity note;
    elsif(process_flags(test_select).test_done='1') then
      if(process_flags(test_select).test_passed='0') then
        assert (false) report tb_name & ": Test " & integer'image(test_select) & " failed!" severity error;
      else
        assert (false) report tb_name & ": Test " & integer'image(test_select) & " passed!" severity note;
      end if;
    else
      assert (false) report tb_name & ": Test " & integer'image(test_select) & " unknown error!" severity error;
    end if;
    wait for 1 ns;
  end procedure;

  ----------------------
  -- Test Config
  ----------------------
  procedure wait_for_test_config_start(constant test_select   : in    natural;
                                       signal   process_flags : inout process_flags_array) is
  begin
    -- Wait for the sequencer to start the configurer
    while(process_flags(test_select).config_start='0') loop
      wait for 1 ns;
    end loop;
    process_flags(test_select).config_in_progress <= '1';
    process_flags(test_select).config_done        <= '0';
    -- Wait for the sequencer to acknowledge receipt of in_progress
    while(process_flags(test_select).config_start='1') loop
      wait for 1 ns;
    end loop;
  end procedure;

  procedure test_config_done(constant test_select   : in    natural;
                             signal   process_flags : inout process_flags_array) is
  begin
    process_flags(test_select).config_in_progress <= '0';
    process_flags(test_select).config_done <= '1';
    wait for 1 ns;
  end procedure;

  procedure test_config_error(constant test_select   : in    natural;
                              signal   process_flags : inout process_flags_array) is
  begin
    process_flags(test_select).config_error <= '1';
    wait for 1 ns;
  end procedure;

  ----------------------
  -- Test Generator
  ----------------------
  procedure wait_for_test_gen_start(constant test_select   : in    natural;
                                    signal   process_flags : inout process_flags_array) is
  begin
    -- Wait for the sequencer to start the generator
    while(process_flags(test_select).gen_start='0') loop
      wait for 1 ns;
    end loop;
    process_flags(test_select).gen_in_progress <= '1';
    process_flags(test_select).gen_done        <= '0';
    -- Wait for the sequencer to acknowledge receipt of in_progress
    while(process_flags(test_select).gen_start='1') loop
      wait for 1 ns;
    end loop;
  end procedure;

  procedure test_gen_done(constant test_select   : in    natural;
                          signal   process_flags : inout process_flags_array) is
  begin
    process_flags(test_select).gen_in_progress <= '0';
    process_flags(test_select).gen_done <= '1';
    wait for 1 ns;
  end procedure;

  procedure test_gen_error(constant test_select   : in    natural;
                           signal   process_flags : inout process_flags_array) is
  begin
    process_flags(test_select).gen_error <= '1';
    wait for 1 ns;
  end procedure;

  ----------------------
  -- Test Analyzer
  ----------------------
  procedure wait_for_test_ana_start(constant test_select   : in    natural;
                                    signal   process_flags : inout process_flags_array) is
  begin
    -- Wait for the sequencer to start the analyzer
    while(process_flags(test_select).ana_start='0') loop
      wait for 1 ns;
    end loop;
    process_flags(test_select).ana_in_progress <= '1';
    process_flags(test_select).ana_done        <= '0';
    -- Wait for the sequencer to acknowledge receipt of in_progress
    while(process_flags(test_select).ana_start='1') loop
      wait for 1 ns;
    end loop;
  end procedure;

  procedure test_ana_done(constant test_select   : in    natural;
                          signal   process_flags : inout process_flags_array) is
  begin
    process_flags(test_select).ana_in_progress <= '0';
    process_flags(test_select).ana_done <= '1';
    wait for 1 ns;
  end procedure;

  procedure test_ana_error(constant test_select   : in    natural;
                          signal   process_flags : inout process_flags_array) is
  begin
    process_flags(test_select).ana_error <= '1';
    wait for 1 ns;
  end procedure;

  ----------------------
  -- Test Wrap Up
  ----------------------
  procedure wait_for_test_to_complete(constant test_select   : in    natural;
                                      signal   process_flags : inout process_flags_array) is
  begin
    while(process_flags(test_select).test_done='0') loop
      wait for 1 ns;
    end loop;
  end procedure;

  procedure report_test_summary(constant tb_name       : in    string;
                                signal   process_flags : inout process_flags_array) is
    variable all_tests_ran    : boolean := true;
    variable all_tests_passed : boolean := true;
  begin
    for test in process_flags'range loop
      if(process_flags(test).test_skipped='0') then
        if(process_flags(test).test_passed='0') then
          all_tests_passed := false;
        end if;
      else
        all_tests_ran := false;
      end if;
    end loop;

    if(all_tests_ran) then
      assert (false) report tb_name & ": All tests ran!" severity note;
    else
      assert (false) report tb_name & ": At least one test was skipped!" severity note;
    end if;

    if(all_tests_passed) then
      assert (false) report tb_name & ": All tests that ran passed!" severity note;
    else
      assert (false) report tb_name & ": At least one test that ran failed!" severity error;
    end if;
  end procedure;

end package body;