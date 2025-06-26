--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- In this testbench there are 4 processes, 3 of which are managed by the sequencer
--  - Process 0: Sequencer
--  - Process 1: Configurer
--  - Process 2: Generator
--  - Process 3: Analyzer
--  - The indexing on the process_flags_record follows the indexing shown here (i.e. process_flags(1) --> configurer)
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
  -- Fill in libraries as needed
  use siriushdl.pkg_sirius_def.natural_array;
  use siriushdl.common_tb_package.all;
  use siriushdl.random_tb_package.all;

entity tb_pseudo_random_gen_1_0 is
  generic(
    g_poly           : integer;
    g_poly_degree    : natural;
    g_init_state     : integer;
    g_output_bits    : natural;
    g_test_id        : integer;
    runner_cfg       : string -- Required by VUnit
  );
end entity;

architecture tb of tb_pseudo_random_gen_1_0 is
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type test_case is record
    req_on          : integer;
    req_off         : integer;
    use_init_state  : boolean;
    num_init_states : natural;
  end record;

  type test_case_array is array (natural range <>) of test_case;

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant tb_name : string := "tb_pseudo_random_gen_1_0.vhd";

  constant c_num_processes : natural := 4;
  constant c_p_0_sequencer : natural := 0;
  constant c_p_1_config    : natural := 1;
  constant c_p_2_gen       : natural := 2;
  constant c_p_3_ana       : natural := 3;


  constant c_num_clks : natural := 1;
  constant c_clk_config : clk_config_array(c_num_clks-1 downto 0) := (
    0 => (period_ns      => 2.56 ns, -- 390.625 MHz
          duty_cycle_pct => 0.50)    -- 50% duty cycle
  );

  constant c_rst_config : rst_config_record := (
    active_lvl          => '1',
    pre_rst_duration_ns => 10.0 ns,
    rst_duration_ns     => 100.0 ns
  );

  -- Only test up to 10 states to manage test time
  constant c_max_states        : natural := minimum(g_poly_degree, 10);
  constant c_hist_expected_cnt : natural := 2**(g_poly_degree-g_output_bits);

  constant c_test_cases : test_case_array(3 downto 0) := (
    -- Requests every clock for full LFSR length
    -- Use config IF to load multiple initial states
    0 => (req_on          => 1,
          req_off         => 0,
          use_init_state  => false,
          num_init_states => c_max_states),

    -- Requests every 1 out of 2 clocks for full LFSR length
    -- Use config IF to load multiple initial states
    1 => (req_on          => 1,
          req_off         => 1,
          use_init_state  => false,
          num_init_states => c_max_states),

    -- Random sequences of an/off between 1 and 5 clock cycles each
    -- Use config IF to load multiple initial states
    2 => (req_on          => -1,
          req_off         => -1,
          use_init_state  => false,
          num_init_states => c_max_states),

    -- Random sequences of an/off between 1 and 5 clock cycles each
    -- Use g_init_state ONLY; don't use config IF
    3 => (req_on          => -1,
          req_off         => -1,
          use_init_state  => true,
          num_init_states => 1)
  );

  constant c_num_tests     : natural := c_test_cases'length;

  -- GHDL has trouble with SLV generics
  -- Convert integers to SLVs here for use internally
  constant c_poly       : std_logic_vector(31 downto 0) := std_logic_vector(to_unsigned(g_poly, 32));
  constant c_init_state : std_logic_vector(31 downto 0) := std_logic_vector(to_unsigned(g_init_state, 32));

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure run_test_case(       g_test_id   : in    natural; -- @suppress "Unused declaration"
                          signal test_flags    : inout test_flags_array; -- @suppress "Unused declaration"
                          signal process_flags : inout process_flags_array -- @suppress "Unused declaration"
                         ) is
  begin
  end procedure;

  --------------------------------------------
  --------------------------------------------
  -- Signals
  --------------------------------------------
  --------------------------------------------
  signal clk_slv          : std_logic_vector(c_num_clks-1 downto 0);
  signal arst             : std_logic := c_rst_config.active_lvl;
  signal clk_arst         : std_logic_vector(c_num_clks-1 downto 0) := (others=>c_rst_config.active_lvl); -- @suppress "Signal clk_arst is never read"
  signal clk_srst         : std_logic_vector(c_num_clks-1 downto 0) := (others=>c_rst_config.active_lvl); -- @suppress "Signal clk_srst is never read"
  signal process_flags    : process_flags_array(c_num_processes-1 downto 0) := (others=>process_flags_z);
  signal test_flags       : test_flags_array(c_num_tests-1 downto 0) := (others=>test_flags_z);

  signal lfsr_clk         : std_logic;
  signal lfsr_clk_srst    : std_logic;

  -- Configurer
  signal test_config      : test_case;

  -- Generator
  signal i_load_state     : std_logic;
  signal i_state          : unsigned(g_poly_degree-1 downto 0);
  signal i_rand_req       : std_logic;

  -- Analyzer
  signal o_rand_valid     : std_logic;
  signal o_rand           : std_logic_vector(g_output_bits-1 downto 0);
  signal o_next_state     : std_logic_vector(g_poly_degree-1 downto 0); -- @suppress "Signal o_next_state is never read"
  signal rand_hist        : natural_array(2**g_poly_degree-1 downto 0);

  -- Status Monitor
  signal o_lfsr_state_err : std_logic;

begin
  -----------------------------
  -- Clocks
  -----------------------------
  g_clks : for i in 0 to c_num_clks-1 generate
  begin
      p_clk_gen : process
      begin
        clk_gen(c_clk_config(i), clk_slv(i));
        wait;
      end process;

      p_clk_arst_gen : process(arst, clk_slv(i))
      begin
        if(arst=c_rst_config.active_lvl) then
          clk_arst(i) <= c_rst_config.active_lvl;
        elsif(clk_slv(i)'event and clk_slv(i)='1') then
          clk_arst(i) <= not c_rst_config.active_lvl;
        end if;
      end process;

      p_clk_srst_gen : process(clk_slv(i))
      begin
        if(clk_slv(i)'event and clk_slv(i)='1') then
          clk_srst(i) <= arst;
        end if;
      end process;
  end generate;

  lfsr_clk       <= clk_slv(0);
  lfsr_clk_srst  <= clk_srst(0);

  -----------------------------
  -- Sequencer
  -----------------------------
  p_test_sequencer : process
  begin
    test_runner_setup(runner, runner_cfg); -- Required by VUnit
    disable_stop(default_logger, error); -- Don't stop the simulator for errors

    -- Control flow of tests here
    init_all_test_flags(test_flags);
    init_all_process_sequencer_flags(process_flags);
    
    -- Reset
    async_reset(c_rst_config, arst);
    
    -- Validate the g_test_id generic
    if(g_test_id>=0 and g_test_id<=c_num_tests-1) then
      -- Give user feedback by showing the test is in progress
      test_in_progress(g_test_id, test_flags);
    
      -- Setup config for the test first
      start_process(c_p_1_config, process_flags);
      wait_for_process_to_finish(c_p_1_config, process_flags);

      -- Start the test generator/analyzer
      start_selected_processes((c_p_2_gen, c_p_3_ana), process_flags);

      -- Wait for the test case to complete
      wait_for_process_to_finish(c_p_2_gen, process_flags);
      wait_for_process_to_finish(c_p_3_ana, process_flags);

      -- Check for errors
      check_test_results(g_test_id, process_flags, test_flags);

      -- Finish the test
      test_done(g_test_id, test_flags);

      -- Test Case reporting
      report_on_test(tb_name, g_test_id, test_flags);
    else
      report tb_name & ": Given an invalid g_test_id." severity error;
      process_error(c_p_0_sequencer, process_flags);
    end if;

    -- Summarize the results
    report_test_summary(tb_name, test_flags);

    -- Final wait to end process
    test_runner_cleanup(runner);
    wait;
  end process;

  -----------------------------
  -- Config
  -----------------------------
  p_config : process
  begin
    -- Start setup and control sequence here
    init_process_status_flags(c_p_1_config, process_flags);

    -- Let the sequencer tell the configurer when to start
    wait_for_process_start(c_p_1_config, process_flags);

    -- Configurer stimulus
    -- Very simple config for this block
    test_config <= c_test_cases(g_test_id);

    -- Let the other processes know the configurer has finished
    process_done(c_p_1_config, process_flags);

    -- Now wait for all remaining components of the test to finish
    wait_for_test_to_complete(g_test_id, test_flags);

    -- Clear the process status and wrap up for this test
    init_process_status_flags(c_p_1_config, process_flags);

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Generator
  -----------------------------
  p_gen : process
    variable v_state             : natural;
    variable v_state_cnt         : natural;
    variable v_on                : boolean;
    variable v_on_off_cnt        : natural;
    variable v_rand_seed1        : integer;
    variable v_rand_seed2        : integer;
    variable v_test_case_req_on  : natural;
    variable v_test_case_req_off : natural;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(c_p_2_gen, process_flags);

    -- Let the sequencer tell the generator when to start
    wait_for_process_start(c_p_2_gen, process_flags);

    -- Generator stimulus
    i_load_state <= '0';
    i_state      <= (others=>'0');
    i_rand_req  <= '0';

    -- Pick states for rand_int(...)
    v_rand_seed1 := 1;
    v_rand_seed2 := 2;

    -- Try some initial LFSR states
    for v_state_init in 1 to test_config.num_init_states loop 

      ----------------------
      -- Load the LFSR state
      ----------------------
      if(not test_config.use_init_state) then
        wait until lfsr_clk'event and lfsr_clk='1';
        i_load_state <= '1';
        rand_int(1,2**g_poly_degree-1,v_rand_seed1, v_rand_seed2,v_state);
        i_state <= to_unsigned(v_state,i_state'length);

        wait until lfsr_clk'event and lfsr_clk='1';
        i_load_state <= '0';
      end if;
      
      ----------------------
      -- Init the loop
      ----------------------
      v_state_cnt  := 0;
      v_on         := true;
      v_on_off_cnt := 0;

      if(test_config.req_on=-1) then
        rand_int(1,5,v_rand_seed1,v_rand_seed2,v_test_case_req_on);
      else
        v_test_case_req_on := test_config.req_on;
      end if;

      if(test_config.req_off=-1) then
        rand_int(1,5,v_rand_seed1,v_rand_seed2,v_test_case_req_off);
      else
        v_test_case_req_off := test_config.req_off;
      end if;

      ----------------------
      -- Run the full LFSR sequence
      ----------------------
      while v_state_cnt < 2**g_poly_degree-1 loop 
        wait until lfsr_clk'event and lfsr_clk='1';

        -- Modulate the requests on/off
        if(v_on) then
          -- Make a request
          i_rand_req <= '1';
          v_state_cnt  := v_state_cnt + 1;
          v_on_off_cnt := v_on_off_cnt + 1;

          if (v_on_off_cnt = v_test_case_req_on) then
            if(v_test_case_req_off=0) then
              -- Off cycle disabled so come right back to on
              v_on         := true;
              v_on_off_cnt := 0;
            else
              -- Off cycle > 0 so safe to turn off
              v_on         := false;
              v_on_off_cnt := 0;
            end if;
          end if;

        else
          -- Stop making requests
          i_rand_req <= '0';
          v_on_off_cnt := v_on_off_cnt + 1;

          if (v_on_off_cnt = v_test_case_req_off) then
            -- Now that the on/off cycle has completed
            -- Select new random on/off pairs if applicable
            if(test_config.req_on=-1) then
              rand_int(1,5,v_rand_seed1,v_rand_seed2,v_test_case_req_on);
            else
              v_test_case_req_on := test_config.req_on;
            end if;

            if(test_config.req_off=-1) then
              rand_int(1,5,v_rand_seed1,v_rand_seed2,v_test_case_req_off);
            else
              v_test_case_req_off := test_config.req_off;
            end if;

            if(v_test_case_req_on=0) then
              -- On cycle disabled so come right back to off
              v_on         := false;
              v_on_off_cnt := 0;
            else
              -- On cycle > 0 so safe to turn off
              v_on         := true;
              v_on_off_cnt := 0;
            end if;
          end if;
        end if;
      end loop;

      wait until lfsr_clk'event and lfsr_clk='1';
      i_rand_req <= '0';
    end loop;

    -- Let the other processes know the generator has finished
    process_done(c_p_2_gen, process_flags);

    -- Now wait for all remaining components of the test to finish
    wait_for_test_to_complete(g_test_id, test_flags);

    -- Clear the process status and wrap up for this test
    init_process_status_flags(c_p_2_gen, process_flags);

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Analyzer
  -----------------------------
  p_ana : process
    variable v_state_cnt         : natural;
    variable v_hist_index        : natural;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(c_p_3_ana, process_flags);

    -- Let the sequencer tell the analyzer when to start
    wait_for_process_start(c_p_3_ana, process_flags);

    -- Analyzer stimulus

    -- The Generator tries some initial LFSR states
    for v_state_init in 1 to test_config.num_init_states loop
      -- Init
      v_state_cnt := 0;
      rand_hist   <= (others=>0);

      -- The Generator runs the full LFSR sequence length
      while v_state_cnt < 2**g_poly_degree-1 loop
        wait until lfsr_clk'event and lfsr_clk='1';

        if(o_rand_valid='1') then
          v_state_cnt := v_state_cnt + 1;
          v_hist_index := to_integer(unsigned(o_rand));
          rand_hist(v_hist_index) <= rand_hist(v_hist_index) + 1;
        end if;

        if(o_lfsr_state_err='1') then
          report tb_name & ": LFSR reached an illegal state (all 0's)!" severity error;
          process_error(c_p_3_ana, process_flags);
        end if;
      end loop;

      -- Wait for rand_hist to finish updating
      wait until lfsr_clk'event and lfsr_clk='1';

      for v_hist_index in 0 to 2**g_output_bits-1 loop
        -- The number of requested output bits (see g_output_bits) dictates the expectations of the histogram.
        -- The output 0 is always one less than general case due to an LFSR state of all zeros being illegal.
        -- If g_outputs_bits = g_poly_degree-1, the output is the LFSR state which means an output of 0 should
        -- never be seen; this is accounted for in the logic below.
        if(v_hist_index=0) then
          if(rand_hist(v_hist_index)/=c_hist_expected_cnt-1) then
            report tb_name & ": LFSR state visited more times than expected!" severity error;
            process_error(c_p_3_ana, process_flags);
          end if;
        else
          if(rand_hist(v_hist_index)/=c_hist_expected_cnt) then
            report tb_name & ": LFSR state visited more times than expected!" severity error;
            process_error(c_p_3_ana, process_flags);
          end if;
        end if;
      end loop;
    end loop;

    -- Let the other processes know the analyzer has finished
    process_done(c_p_3_ana, process_flags);

    -- Now wait for all remaining components of the test to finish
    wait_for_test_to_complete(g_test_id, test_flags);

    -- Clear the process status and wrap up for this test
    init_process_status_flags(c_p_3_ana, process_flags);

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- UUT
  -----------------------------
  uut : entity siriushdl.pseudo_random_gen_1_0(rtl)
    generic map (
      g_poly        => c_poly(g_poly_degree downto 0),
      g_init_state  => c_init_state(g_poly_degree-1 downto 0),
      g_output_bits => g_output_bits
    )
    port map (
      -- Clock+Reset
      i_clk            => lfsr_clk,
      i_srst           => lfsr_clk_srst,

      -- Config IF
      i_load_state      => i_load_state,
      i_state           => std_logic_vector(i_state),

      -- Random IF
      i_rand_req       => i_rand_req,
      o_rand_valid     => o_rand_valid,
      o_rand           => o_rand,
      o_next_state     => o_next_state,

      -- Status
      o_lfsr_state_err => o_lfsr_state_err
    );

end architecture;
