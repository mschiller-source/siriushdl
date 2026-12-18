--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_cc_pulse_sync_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: Clock Crossing Pulse Synchronizer Testbench
-- Three copies of the block are tested, each with a different pair of unrelated clocks:
--   0 : fast clkA to slow clkB
--   1 : slow clkA to fast clkB
--   2 : two clocks of almost the same frequency, so their phase slides slowly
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

entity tb_cc_pulse_sync_1_0 is
  generic (runner_cfg : string);
end entity tb_cc_pulse_sync_1_0;

architecture tb_cc_pulse_sync_1_0_arch of tb_cc_pulse_sync_1_0 is
constant c_num_duts         : integer := 3;
constant c_fast_to_slow     : integer := 0;
constant c_slow_to_fast     : integer := 1;
constant c_similar_clocks   : integer := 2;
constant c_clkA_period      : time_vector(0 to c_num_duts-1) := (7 ns, 31 ns, 10 ns);
constant c_clkB_period      : time_vector(0 to c_num_duts-1) := (31 ns, 7 ns, 10.3 ns);
-- Longer than any transfer or reset recovery takes on any of the clock pairs
constant c_settle_time      : time := 2 us;
constant c_num_pulses       : integer := 300;

type t_count_array is array(0 to c_num_duts-1) of integer;

signal test_done            : std_logic := '0';
signal clkA                 : std_logic_vector(0 to c_num_duts-1) := (others => '0');
signal clkB                 : std_logic_vector(0 to c_num_duts-1) := (others => '0');
signal reset_clkA           : std_logic_vector(0 to c_num_duts-1) := (others => '1');
signal reset_clkB           : std_logic_vector(0 to c_num_duts-1) := (others => '1');
signal input_pulse          : std_logic_vector(0 to c_num_duts-1) := (others => '0');
signal ready_for_pulse      : std_logic_vector(0 to c_num_duts-1);
signal pulse_ack            : std_logic_vector(0 to c_num_duts-1);
signal output_pulse         : std_logic_vector(0 to c_num_duts-1);
-- Number of clock cycles the outputs were seen high, counted by the monitors of each block
signal output_pulse_count   : t_count_array := (others => 0);
signal pulse_ack_count      : t_count_array := (others => 0);

-- clkA of the block that the main process is working with
signal dut_sel              : integer range 0 to c_num_duts-1 := 0;
signal clkA_sel             : std_logic;

begin

  clkA_sel <= clkA(dut_sel);

  main : process
    variable rnd              : RandomPType;
    variable output_count_at_start : t_count_array;
    variable ack_count_at_start    : t_count_array;

    -- The procedures below wait on clkA_sel, the clkA of the block chosen here
    procedure select_dut(dut : integer) is
    begin
      dut_sel <= dut;
      wait for 1 ns;
    end procedure select_dut;

    procedure wait_clkA(dut : integer; cycles : integer) is
    begin
      for cycle in 1 to cycles loop
        wait until rising_edge(clkA_sel);
      end loop;
    end procedure wait_clkA;

    -- Put every block in reset, check the outputs are held low, and release the resets again
    procedure reset_all is
    begin
      input_pulse   <= (others => '0');
      reset_clkA    <= (others => '1');
      reset_clkB    <= (others => '1');
      wait for 500 ns;
      for dut in 0 to c_num_duts-1 loop
        check_equal(ready_for_pulse(dut),'0',result("ready during reset, block " & integer'image(dut)));
        check_equal(pulse_ack(dut),'0',result("ack during reset, block " & integer'image(dut)));
        check_equal(output_pulse(dut),'0',result("output pulse during reset, block " & integer'image(dut)));
      end loop;
      reset_clkA    <= (others => '0');
      reset_clkB    <= (others => '0');
      wait for c_settle_time;
      for dut in 0 to c_num_duts-1 loop
        check_equal(ready_for_pulse(dut),'1',result("ready after reset, block " & integer'image(dut)));
      end loop;
      output_count_at_start := output_pulse_count;
      ack_count_at_start    := pulse_ack_count;
    end procedure reset_all;

    -- A single clkA cycle wide pulse
    procedure send_pulse(dut : integer) is
    begin
      input_pulse(dut) <= '1';
      wait until rising_edge(clkA_sel);
      input_pulse(dut) <= '0';
    end procedure send_pulse;

    procedure wait_for_ack(dut : integer) is
      variable start_time : time;
    begin
      start_time := now;
      loop
        wait until rising_edge(clkA_sel);
        exit when pulse_ack(dut)='1';
        check(now-start_time < c_settle_time,"No ack for a pulse, block " & integer'image(dut));
      end loop;
    end procedure wait_for_ack;

    procedure check_counts(dut : integer; expected : integer) is
    begin
      check_equal(output_pulse_count(dut)-output_count_at_start(dut),expected,
                  result("number of output pulses, block " & integer'image(dut)));
      check_equal(pulse_ack_count(dut)-ack_count_at_start(dut),expected,
                  result("number of acks, block " & integer'image(dut)));
    end procedure check_counts;

    -- Sends c_num_pulses pulses, each one after the ack of the one before plus a random number of
    -- idle cycles (often none, so that pulses are as close together as the handshake allows).
    -- Every pulse has to come out exactly once, and has to be out by the time it is acked.
    procedure test_handshake(dut : integer) is
    begin
      select_dut(dut);
      wait until rising_edge(clkA_sel);
      for pulse in 1 to c_num_pulses loop
        if rnd.RandInt(0,1)=1 then
          wait_clkA(dut,rnd.RandInt(1,20));
        end if;
        check_equal(ready_for_pulse(dut),'1',result("ready before pulse " & integer'image(pulse)));
        send_pulse(dut);
        wait_for_ack(dut);
        check_equal(output_pulse_count(dut)-output_count_at_start(dut),pulse,
                    result("output pulses at ack " & integer'image(pulse)));
      end loop;
      wait for c_settle_time;
      check_counts(dut,c_num_pulses);
    end procedure test_handshake;

  begin
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(get_string_seed(runner_cfg));
    while test_suite loop
      reset_all;

      if run("reset_and_idle") then
        -- reset_all has checked the outputs in and after reset
        -- Without input pulses, no output pulse may ever appear
        wait for 10*c_settle_time;
        for dut in 0 to c_num_duts-1 loop
          check_counts(dut,0);
        end loop;

      elsif run("fast_to_slow") then
        test_handshake(c_fast_to_slow);

      elsif run("slow_to_fast") then
        test_handshake(c_slow_to_fast);

      elsif run("similar_clocks") then
        test_handshake(c_similar_clocks);

      elsif run("pulse_while_not_ready_is_ignored") then
        -- A pulse sent while the block says it is not ready must not come out, and must not upset
        -- the transfer that is in progress. Done fast to slow, where a transfer takes many clkA cycles
        select_dut(c_fast_to_slow);
        wait until rising_edge(clkA_sel);
        send_pulse(c_fast_to_slow);
        wait until rising_edge(clkA_sel) and ready_for_pulse(c_fast_to_slow)='0';
        send_pulse(c_fast_to_slow);
        check_equal(ready_for_pulse(c_fast_to_slow),'0',result("still not ready after the second pulse"));
        wait for c_settle_time;
        check_counts(c_fast_to_slow,1);
        -- and the block still works afterwards
        send_pulse(c_fast_to_slow);
        wait for c_settle_time;
        check_counts(c_fast_to_slow,2);

      elsif run("pulse_while_ready_is_transferred") then
        -- o_ready_for_pulse_clkA='1' is documented as "ready to transfer a pulse", so a pulse sent
        -- in any cycle where it is '1' has to come out, also when it closely follows another pulse
        for dut in 0 to c_num_duts-1 loop
          select_dut(dut);
          for gap in 1 to 6 loop
            wait until rising_edge(clkA_sel);
            output_count_at_start := output_pulse_count;
            send_pulse(dut);
            wait_clkA(dut,gap);
            if ready_for_pulse(dut)='1' then
              send_pulse(dut);
              wait for c_settle_time;
              check_equal(output_pulse_count(dut)-output_count_at_start(dut),2,
                          result("output pulses for two pulses sent while ready, the second " & integer'image(gap+1) &
                                 " clkA cycles after the first, block " & integer'image(dut)));
            else
              wait for c_settle_time;
            end if;
          end loop;
        end loop;

      elsif run("reset_during_transfer") then
        -- A reset in the middle of a transfer must leave the block usable: afterwards every pulse
        -- still comes out exactly once. Repeated with the reset at a different point in the transfer
        for dut in 0 to c_num_duts-1 loop
          select_dut(dut);
          for repeat in 1 to 20 loop
            wait until rising_edge(clkA_sel);
            send_pulse(dut);
            wait for rnd.RandInt(0,200) * 1 ns;
            reset_all;
            select_dut(dut);
            wait until rising_edge(clkA_sel);
            send_pulse(dut);
            wait_for_ack(dut);
            wait_clkA(dut,1);
            send_pulse(dut);
            wait_for_ack(dut);
            wait for c_settle_time;
            check_counts(dut,2);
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

    clkA_gen : process
    begin
      clkA(dut) <= '0';
      wait for c_clkA_period(dut)/2;
      clkA(dut) <= '1';
      wait for c_clkA_period(dut)/2;
      if test_done='1' then
        wait;
      end if;
    end process clkA_gen;

    clkB_gen : process
    begin
      clkB(dut) <= '0';
      wait for c_clkB_period(dut)/2;
      clkB(dut) <= '1';
      wait for c_clkB_period(dut)/2;
      if test_done='1' then
        wait;
      end if;
    end process clkB_gen;

    uut : entity work.cc_pulse_sync_1_0
      port map(
        i_clkA                  => clkA(dut),
        i_clkA_reset            => reset_clkA(dut),
        i_input_pulse_clkA      => input_pulse(dut),
        o_ready_for_pulse_clkA  => ready_for_pulse(dut),
        o_pulse_ack_clkA        => pulse_ack(dut),
        i_clkB                  => clkB(dut),
        i_clkB_reset            => reset_clkB(dut),
        o_output_pulse_clkB     => output_pulse(dut)
      );

    -- Counts the output pulses. An output pulse is one clkB cycle wide, so the output may never be
    -- high in two cycles in a row (that would be seen as two pulses by whatever uses it)
    output_monitor : process
      variable last_output : std_logic := '0';
    begin
      wait until rising_edge(clkB(dut));
      if reset_clkB(dut)='0' then
        check(not is_x(output_pulse(dut)),"output pulse is unknown, block " & integer'image(dut));
      end if;
      if output_pulse(dut)='1' then
        check_equal(last_output,'0',result("output pulse is one clkB cycle wide, block " & integer'image(dut)));
        output_pulse_count(dut) <= output_pulse_count(dut) + 1;
      end if;
      last_output := output_pulse(dut);
    end process output_monitor;

    ack_monitor : process
    begin
      wait until rising_edge(clkA(dut));
      if pulse_ack(dut)='1' then
        pulse_ack_count(dut) <= pulse_ack_count(dut) + 1;
      end if;
    end process ack_monitor;

  end generate dut_gen;

end architecture tb_cc_pulse_sync_1_0_arch;
