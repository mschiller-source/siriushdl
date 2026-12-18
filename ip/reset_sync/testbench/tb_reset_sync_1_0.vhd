--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_reset_sync_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: Reset Synchronizer Testbench
-- Several copies of the block, with different rst_act_lvl and pipe_depth, get the same reset
-- input, which changes at random times that have nothing to do with the clock.
--
-- What the block does, and what is checked here (counting rising clock edges from a change of arst):
--   * arst is active high whatever rst_act_lvl is, rst_act_lvl is the level of arst_sync in reset
--   * arst_sync goes into reset on the 4th edge after arst went high (3 synchronizer registers,
--     then the pipeline is loaded). It does NOT go into reset without a clock.
--   * arst_sync leaves reset on edge 3+pipe_depth after arst went low
--     (so arst has to be low for pipe_depth edges in a row before arst_sync leaves reset)
--   * arst_sync only ever changes on a rising clock edge
--------------------------------------------------------------------------------
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib; 
context vunit_lib.vunit_context;

library osvvm;
use osvvm.RandomPkg.all;

entity tb_reset_sync_1_0 is
  generic (runner_cfg : string);
end entity tb_reset_sync_1_0;

architecture tb_reset_sync_1_0_arch of tb_reset_sync_1_0 is
constant c_num_duts         : integer := 5;
type t_integer_array is array(0 to c_num_duts-1) of integer;
constant c_rst_act_lvl      : std_logic_vector(0 to c_num_duts-1) := ('1', '1', '1', '0', '0');
constant c_pipe_depth       : t_integer_array                     := ( 1,   2,   5,   1,   3);
constant c_clk_period_ps    : integer := 10000;
constant c_clk_period       : time := c_clk_period_ps * 1 ps;
-- Edges after arst went high on which arst_sync goes into reset
constant c_assert_edges     : integer := 4;
constant c_num_repeats      : integer := 200;

signal test_done            : std_logic := '0';
signal clk                  : std_logic := '0';
signal arst                 : std_logic := '0';
signal arst_sync            : std_logic_vector(0 to c_num_duts-1);
-- Number of times each output changed, counted by the monitors
signal change_count         : t_integer_array := (others => 0);

begin

  clk_gen : process
  begin
    clk <= '0';
    wait for c_clk_period/2;
    clk <= '1';
    wait for c_clk_period/2;
    if test_done='1' then
      wait;
    end if;
  end process clk_gen;

  main : process
    variable rnd                    : RandomPType;
    variable change_count_at_start  : t_integer_array;

    -- Waits to a random point within a clock cycle that is not on a rising clock edge, so that
    -- arst changes with every possible phase to the clock
    procedure wait_random_phase is
    begin
      wait until rising_edge(clk);
      wait for rnd.RandInt(1,c_clk_period_ps-1) * 1 ps;
    end procedure wait_random_phase;

    -- Looks at the outputs after each of the next 'edges' rising edges. Block 'dut' has to be in
    -- reset after edge n when first_edge_in_reset(dut) <= n < first_edge_out_of_reset(dut)
    procedure check_edges(edges : integer; first_edge_in_reset : t_integer_array; first_edge_out_of_reset : t_integer_array) is
      variable expected : std_logic;
    begin
      for edge in 1 to edges loop
        wait until rising_edge(clk);
        wait until falling_edge(clk);
        for dut in 0 to c_num_duts-1 loop
          if edge>=first_edge_in_reset(dut) and edge<first_edge_out_of_reset(dut) then
            expected := c_rst_act_lvl(dut);
          else
            expected := not c_rst_act_lvl(dut);
          end if;
          check_equal(arst_sync(dut),expected,result("arst_sync after edge " & integer'image(edge) & " of block " & integer'image(dut) &
                      " (rst_act_lvl " & std_logic'image(c_rst_act_lvl(dut)) & ", pipe_depth " & integer'image(c_pipe_depth(dut)) & ")"));
        end loop;
      end loop;
    end procedure check_edges;

    variable edges_in_reset   : t_integer_array;
    variable edges_out_reset  : t_integer_array;
    variable hold_edges       : integer;
  begin
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(get_string_seed(runner_cfg));
    while test_suite loop
      -- With arst low the outputs have to end up out of reset
      arst <= '0';
      wait for 20*c_clk_period;
      check_edges(1,(others => 1),(others => 0));

      if run("assert_and_release") then
        -- A reset of at least 12 clock cycles. Checks on which edge each output goes into reset,
        -- that it stays there for as long as arst is high, and on which edge it comes out again
        for repeat in 1 to c_num_repeats loop
          change_count_at_start := change_count;
          wait_random_phase;
          arst <= '1';
          hold_edges := rnd.RandInt(12,20);
          check_edges(hold_edges,(others => c_assert_edges),(others => integer'high));
          wait_random_phase;
          arst <= '0';
          for dut in 0 to c_num_duts-1 loop
            edges_out_reset(dut) := 3+c_pipe_depth(dut);
          end loop;
          check_edges(12,(others => 0),edges_out_reset);
          -- once into reset and once out of it, without any glitches
          for dut in 0 to c_num_duts-1 loop
            check_equal(change_count(dut)-change_count_at_start(dut),2,result("output changes of block " & integer'image(dut)));
          end loop;
        end loop;

      elsif run("one_cycle_reset_is_stretched") then
        -- A reset that is only seen on one single clock edge still gives a reset of pipe_depth cycles
        for repeat in 1 to c_num_repeats loop
          change_count_at_start := change_count;
          wait_random_phase;
          arst <= '1';
          wait_random_phase;
          arst <= '0';
          -- the wait above went past the 1st edge after arst went high, so counting starts at edge 2
          for dut in 0 to c_num_duts-1 loop
            edges_in_reset(dut)  := c_assert_edges-1;
            edges_out_reset(dut) := c_assert_edges-1+c_pipe_depth(dut);
          end loop;
          check_edges(12,edges_in_reset,edges_out_reset);
          for dut in 0 to c_num_duts-1 loop
            check_equal(change_count(dut)-change_count_at_start(dut),2,result("output changes of block " & integer'image(dut)));
          end loop;
        end loop;

      elsif run("one_cycle_release_is_filtered") then
        -- arst goes low and is high again after being seen low on one single clock edge. The release
        -- has not reached the end of a pipeline of 2 or more registers by then, so those outputs
        -- stay in reset throughout. With pipe_depth 1 the output leaves reset for one clock cycle.
        for repeat in 1 to c_num_repeats loop
          change_count_at_start := change_count;
          wait_random_phase;
          arst <= '1';
          check_edges(12,(others => c_assert_edges),(others => integer'high));
          wait_random_phase;
          arst <= '0';
          wait_random_phase;
          arst <= '1';
          -- the wait above went past the 1st edge after arst went low, so counting starts at edge 2
          for dut in 0 to c_num_duts-1 loop
            if c_pipe_depth(dut)=1 then
              edges_in_reset(dut)  := c_assert_edges;
            else
              edges_in_reset(dut)  := 0;
            end if;
          end loop;
          check_edges(c_assert_edges-2,(others => 0),(others => integer'high));
          check_edges(1,edges_in_reset,(others => integer'high));
          check_edges(12,(others => 0),(others => integer'high));
          wait_random_phase;
          arst <= '0';
          wait for 12*c_clk_period;
          for dut in 0 to c_num_duts-1 loop
            if c_pipe_depth(dut)=1 then
              check_equal(change_count(dut)-change_count_at_start(dut),4,result("output changes of block " & integer'image(dut)));
            else
              check_equal(change_count(dut)-change_count_at_start(dut),2,result("output changes of block " & integer'image(dut)));
            end if;
          end loop;
        end loop;
      end if;
    end loop;
    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  test_runner_watchdog(runner, 50 ms);

  dut_gen : for dut in 0 to c_num_duts-1 generate

    uut : entity work.reset_sync_1_0
      generic map(
        rst_act_lvl => c_rst_act_lvl(dut),
        pipe_depth  => c_pipe_depth(dut)
      )
      port map(
        clk       => clk,
        arst      => arst,
        arst_sync => arst_sync(dut)
      );

    -- The output is synchronous to clk: it may only change on a rising edge of it
    output_monitor : process
    begin
      wait on arst_sync(dut);
      check(clk='1' and clk'last_event=0 ns,"arst_sync changed away from a rising clock edge, block " & integer'image(dut));
      if not is_x(arst_sync(dut)'last_value) then
        change_count(dut) <= change_count(dut) + 1;
      end if;
    end process output_monitor;

  end generate dut_gen;

end architecture tb_reset_sync_1_0_arch;
