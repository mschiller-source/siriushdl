--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--
--------------------------------------------------------------------------------
--
-- Unit name:  tb_axis_broadcast_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: VUnit testbench for axis_broadcast_1_0.
--   One AXI stream is broadcast to N output streams, each on a clock of its own.
--   Two instances are tested:
--     uut_a : 3 outputs on unrelated clocks, enables latched at the start of a
--             packet (g_change_encont_on_tstart = true), TID/TDEST/TUSER buffered
--     uut_b : 2 outputs, enables applied directly (g_change_encont_on_tstart =
--             false), TID/TDEST/TUSER dropped
--   Stimulus and checking use the VUnit AXI stream verification components. The
--   expected words are queued in the stream slaves, so every word of every
--   output is compared against what was sent. TDATA, TLAST, TKEEP and TSTRB are
--   checked in every test; TID/TDEST/TUSER and the TSTART marker of the outputs
--   have tests of their own.
--------------------------------------------------------------------------------
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA.
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib;
context vunit_lib.vunit_context;
context vunit_lib.vc_context;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

library osvvm;
use osvvm.RandomPkg.all;

entity tb_axis_broadcast_1_0 is
  generic (runner_cfg : string);
end entity tb_axis_broadcast_1_0;

architecture tb_axis_broadcast_1_0_arch of tb_axis_broadcast_1_0 is
constant c_data_length  : integer := 32;
constant c_keep_length  : integer := c_data_length/8;
constant c_tid_length   : integer := 4;
constant c_tdest_length : integer := 4;
constant c_tuser_length : integer := 8;
constant c_ports_a      : integer := 3;
constant c_ports_b      : integer := 2;

subtype t_axis is t_axi_s_c_to_w(tdata(c_data_length-1 downto 0),tuser(c_tuser_length-1 downto 0),tid(c_tid_length-1 downto 0),tdest(c_tdest_length-1 downto 0),tstrb(c_keep_length-1 downto 0),tkeep(c_keep_length-1 downto 0));
type t_count_array is array (natural range <>) of natural;
type t_slave_array is array (natural range <>) of axi_stream_slave_t;
type t_time_array is array (natural range <>) of time;

signal test_done        : std_logic := '0';
signal clk              : std_logic := '0';
signal reset            : std_logic := '1';

-- The source inserts idle cycles, every output stalls with a pattern of its own
constant source_a : axi_stream_master_t := new_axi_stream_master(data_length => c_data_length, id_length => c_tid_length, dest_length => c_tdest_length,
                                                                 user_length => c_tuser_length, stall_config => new_stall_config(0.2, 1, 4));
constant source_b : axi_stream_master_t := new_axi_stream_master(data_length => c_data_length, id_length => c_tid_length, dest_length => c_tdest_length,
                                                                 user_length => c_tuser_length, stall_config => new_stall_config(0.2, 1, 4));
constant sinks_a  : t_slave_array(c_ports_a-1 downto 0) := (
  0 => new_axi_stream_slave(data_length => c_data_length, id_length => c_tid_length, dest_length => c_tdest_length, user_length => c_tuser_length, stall_config => new_stall_config(0.1, 1, 3)),
  1 => new_axi_stream_slave(data_length => c_data_length, id_length => c_tid_length, dest_length => c_tdest_length, user_length => c_tuser_length, stall_config => new_stall_config(0.5, 1, 6)),
  2 => new_axi_stream_slave(data_length => c_data_length, id_length => c_tid_length, dest_length => c_tdest_length, user_length => c_tuser_length, stall_config => new_stall_config(0.3, 1, 10)));
constant sinks_b  : t_slave_array(c_ports_b-1 downto 0) := (
  0 => new_axi_stream_slave(data_length => c_data_length, id_length => c_tid_length, dest_length => c_tdest_length, user_length => c_tuser_length, stall_config => new_stall_config(0.4, 1, 5)),
  1 => new_axi_stream_slave(data_length => c_data_length, id_length => c_tid_length, dest_length => c_tdest_length, user_length => c_tuser_length, stall_config => new_stall_config(0.2, 1, 8)));

-- Output clocks: faster than, slower than and the same rate (other phase) as the 100 MHz input clock
constant c_half_period_a : t_time_array(c_ports_a-1 downto 0) := (0 => 3.5 ns, 1 => 11.5 ns, 2 => 5 ns);
constant c_half_period_b : t_time_array(c_ports_b-1 downto 0) := (0 => 5 ns, 1 => 8.3 ns);

-- uut_a
signal a_in             : t_axis;
signal a_in_ready       : t_axi_s_w_to_c;
signal a_enable         : std_logic_vector(c_ports_a-1 downto 0) := (others => '1');
signal a_clk            : std_logic_vector(c_ports_a-1 downto 0) := (others => '0');
signal a_reset          : std_logic_vector(c_ports_a-1 downto 0) := (others => '1');
signal a_out            : t_array_axi_s_c_to_w(c_ports_a-1 downto 0)(tdata(c_data_length-1 downto 0),tuser(c_tuser_length-1 downto 0),tid(c_tid_length-1 downto 0),tdest(c_tdest_length-1 downto 0),tstrb(c_keep_length-1 downto 0),tkeep(c_keep_length-1 downto 0));
signal a_out_ready      : t_array_axi_s_w_to_c(c_ports_a-1 downto 0);
signal a_sink_valid     : std_logic_vector(c_ports_a-1 downto 0);
signal a_sink_ready     : std_logic_vector(c_ports_a-1 downto 0);
signal a_block          : std_logic_vector(c_ports_a-1 downto 0) := (others => '0'); -- hold TREADY of an output low
signal a_errors         : std_logic_vector(5*c_ports_a-1 downto 0);
signal a_accepted       : natural := 0;                                      -- words taken at the input
signal a_received       : t_count_array(c_ports_a-1 downto 0) := (others => 0); -- words taken by each output
signal a_valid_seen     : std_logic_vector(c_ports_a-1 downto 0) := (others => '0');
signal a_tstart_errors  : t_count_array(c_ports_a-1 downto 0) := (others => 0); -- words with a wrong TSTART on each output

-- uut_b
signal b_in             : t_axis;
signal b_in_ready       : t_axi_s_w_to_c;
signal b_enable         : std_logic_vector(c_ports_b-1 downto 0) := (others => '1');
signal b_clk            : std_logic_vector(c_ports_b-1 downto 0) := (others => '0');
signal b_reset          : std_logic_vector(c_ports_b-1 downto 0) := (others => '1');
signal b_out            : t_array_axi_s_c_to_w(c_ports_b-1 downto 0)(tdata(c_data_length-1 downto 0),tuser(c_tuser_length-1 downto 0),tid(c_tid_length-1 downto 0),tdest(c_tdest_length-1 downto 0),tstrb(c_keep_length-1 downto 0),tkeep(c_keep_length-1 downto 0));
signal b_out_ready      : t_array_axi_s_w_to_c(c_ports_b-1 downto 0);
signal b_errors         : std_logic_vector(5*c_ports_b-1 downto 0);
signal b_received       : t_count_array(c_ports_b-1 downto 0) := (others => 0);
signal b_tstart_errors  : t_count_array(c_ports_b-1 downto 0) := (others => 0);

begin

  test_runner_watchdog(runner, 5 ms);

  clk_gen : process
  begin
    clk <= '0';
    wait for 5 ns;
    clk <= '1';
    wait for 5 ns;
    if test_done='1' then
      wait;
    end if;
  end process clk_gen;

  a_clk_gen : for idx in 0 to c_ports_a-1 generate
    process
    begin
      wait for idx * 1.3 ns; -- no fixed phase relation between the clocks
      while test_done/='1' loop
        a_clk(idx) <= '1';
        wait for c_half_period_a(idx);
        a_clk(idx) <= '0';
        wait for c_half_period_a(idx);
      end loop;
      wait;
    end process;
  end generate a_clk_gen;

  b_clk_gen : for idx in 0 to c_ports_b-1 generate
    process
    begin
      wait for idx * 2.1 ns;
      while test_done/='1' loop
        b_clk(idx) <= '1';
        wait for c_half_period_b(idx);
        b_clk(idx) <= '0';
        wait for c_half_period_b(idx);
      end loop;
      wait;
    end process;
  end generate b_clk_gen;

  main : process
    variable rnd      : RandomPType;
    variable accepted : natural;

    -- Send one packet of random words to uut_a. The packet is expected, complete and unchanged,
    -- on every output with its bit set in expect_on. TID, TDEST and TUSER are compared only with
    -- check_sideband.
    procedure send_packet_a(length : positive; expect_on : std_logic_vector(c_ports_a-1 downto 0); check_sideband : boolean := false; wait_sent : boolean := true) is
      variable tdata : std_logic_vector(c_data_length-1 downto 0);
      variable tkeep : std_logic_vector(c_keep_length-1 downto 0);
      variable tstrb : std_logic_vector(c_keep_length-1 downto 0);
      variable tlast : std_logic;
      -- TID, TDEST and TUSER are meta data of a packet: constant for all its words
      constant tid   : std_logic_vector(c_tid_length-1 downto 0)   := rnd.RandSlv(c_tid_length);
      constant tdest : std_logic_vector(c_tdest_length-1 downto 0) := rnd.RandSlv(c_tdest_length);
      constant tuser : std_logic_vector(c_tuser_length-1 downto 0) := rnd.RandSlv(c_tuser_length);
    begin
      for word in 1 to length loop
        tdata := rnd.RandSlv(c_data_length);
        tkeep := rnd.RandSlv(c_keep_length);
        tstrb := rnd.RandSlv(c_keep_length);
        tlast := '1' when word=length else '0';
        push_axi_stream(net, source_a, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
        for idx in 0 to c_ports_a-1 loop
          if expect_on(idx)='1' and check_sideband then
            check_axi_stream(net, sinks_a(idx), expected => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser,
                             msg => "uut_a output " & to_string(idx), blocking => false);
          elsif expect_on(idx)='1' then
            check_axi_stream(net, sinks_a(idx), expected => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb,
                             msg => "uut_a output " & to_string(idx), blocking => false);
          end if;
        end loop;
      end loop;
      -- Hand over packet by packet: keeps the message queues of the verification components short
      if wait_sent then
        wait_until_idle(net, as_sync(source_a));
      end if;
    end procedure send_packet_a;

    -- The same for uut_b, which drops TID, TDEST and TUSER: they are expected as 0 on the outputs
    procedure send_packet_b(length : positive; expect_on : std_logic_vector(c_ports_b-1 downto 0)) is
      variable tdata : std_logic_vector(c_data_length-1 downto 0);
      variable tkeep : std_logic_vector(c_keep_length-1 downto 0);
      variable tstrb : std_logic_vector(c_keep_length-1 downto 0);
      variable tlast : std_logic;
      constant tid   : std_logic_vector(c_tid_length-1 downto 0)   := rnd.RandSlv(c_tid_length);
      constant tdest : std_logic_vector(c_tdest_length-1 downto 0) := rnd.RandSlv(c_tdest_length);
      constant tuser : std_logic_vector(c_tuser_length-1 downto 0) := rnd.RandSlv(c_tuser_length);
    begin
      for word in 1 to length loop
        tdata := rnd.RandSlv(c_data_length);
        tkeep := rnd.RandSlv(c_keep_length);
        tstrb := rnd.RandSlv(c_keep_length);
        tlast := '1' when word=length else '0';
        push_axi_stream(net, source_b, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
        for idx in 0 to c_ports_b-1 loop
          if expect_on(idx)='1' then
            check_axi_stream(net, sinks_b(idx), expected => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb,
                             tid => (c_tid_length-1 downto 0 => '0'), tdest => (c_tdest_length-1 downto 0 => '0'), tuser => (c_tuser_length-1 downto 0 => '0'),
                             msg => "uut_b output " & to_string(idx), blocking => false);
          end if;
        end loop;
      end loop;
      wait_until_idle(net, as_sync(source_b));
    end procedure send_packet_b;

    -- Wait until the source has sent everything and the outputs have checked every expected word
    procedure wait_all_checked_a(ports : std_logic_vector(c_ports_a-1 downto 0)) is
    begin
      wait_until_idle(net, as_sync(source_a));
      for idx in 0 to c_ports_a-1 loop
        if ports(idx)='1' then
          wait_until_idle(net, as_sync(sinks_a(idx)));
        end if;
      end loop;
      wait for 2 us; -- anything that should not have been sent would show up by now
    end procedure wait_all_checked_a;

    variable total : natural;
    variable phase1 : natural;
    variable len   : positive;
  begin
    test_runner_setup(runner, runner_cfg);
    -- Random data, packet lengths and side band signals follow the seed VUnit gives this test
    rnd.InitSeed(get_string_seed(runner_cfg));
    while test_suite loop
      reset   <= '1';
      a_reset <= (others => '1');
      b_reset <= (others => '1');
      wait for 200 ns;
      wait until rising_edge(clk);
      reset   <= '0';
      a_reset <= (others => '0');
      b_reset <= (others => '0');
      wait for 200 ns;
      wait until rising_edge(clk);

      if run("broadcast_all_ports") then
        -- Every output gets every packet, whatever its clock and its own back-pressure pattern
        total := 0;
        for pkt in 1 to 40 loop
          len   := rnd.RandInt(1, 48);
          total := total + len;
          send_packet_a(len, "111");
        end loop;
        wait_all_checked_a("111");
        check_equal(a_accepted, total, "words accepted at the input");
        for idx in 0 to c_ports_a-1 loop
          check_equal(a_received(idx), total, "words received on output " & to_string(idx));
        end loop;

      elsif run("blocked_output_stalls_input_without_loss") then
        -- An output that never takes data must stop the input once its buffer fills (the outputs
        -- are fed in lock step), and nothing may be lost or repeated when it takes data again.
        a_block <= "010";
        total := 0;
        for pkt in 1 to 12 loop
          len   := rnd.RandInt(16, 40);
          total := total + len;
          send_packet_a(len, "111", wait_sent => false);
        end loop;
        wait for 40 us; -- long enough to send everything if nothing held the input back
        wait until rising_edge(clk);
        accepted := a_accepted;
        check(accepted > 0 and accepted < total, "the input must stall while output 1 is blocked, " & to_string(accepted) & " of " & to_string(total) & " words accepted");
        check(a_in_ready.tready='0', "input TREADY must be low while output 1 is blocked");
        wait for 5 us;
        check_equal(a_accepted, accepted, "input still stalled");
        -- The other outputs have their own back-pressure: they deliver everything that was accepted
        check_equal(a_received(0), accepted, "output 0 delivers what the input accepted");
        check_equal(a_received(2), accepted, "output 2 delivers what the input accepted");
        check_equal(a_received(1), 0, "blocked output 1");
        a_block <= "000";
        wait_all_checked_a("111");
        for idx in 0 to c_ports_a-1 loop
          check_equal(a_received(idx), total, "words received on output " & to_string(idx));
        end loop;

      elsif run("disabled_output_gets_nothing_and_does_not_stall") then
        -- A disabled output gets no data, and even when it never takes data it does not hold the others back
        a_enable <= "101";
        a_block  <= "010";
        wait until rising_edge(clk);
        total := 0;
        for pkt in 1 to 30 loop
          len   := rnd.RandInt(1, 48);
          total := total + len;
          send_packet_a(len, "101");
        end loop;
        wait_all_checked_a("101");
        check_equal(a_accepted, total, "words accepted at the input");
        check_equal(a_received(0), total, "words received on output 0");
        check_equal(a_received(2), total, "words received on output 2");
        check_equal(a_valid_seen(1), '0', "disabled output 1 must never show TVALID");

      elsif run("enable_change_applies_from_next_packet") then
        -- With g_change_encont_on_tstart the enables are sampled on the first word of a packet:
        -- a change in the middle of a packet does not cut that packet short on an output that is
        -- being disabled, and does not give an output that is being enabled the tail of a packet.
        send_packet_a(200, "111", wait_sent => false);     -- A: all outputs
        wait until rising_edge(clk) and a_accepted >= 60;  -- in the middle of A
        a_enable <= "011";
        send_packet_a(200, "011", wait_sent => false);     -- B: output 2 is off
        wait until rising_edge(clk) and a_accepted >= 260; -- in the middle of B
        a_enable <= "111";
        send_packet_a(200, "111", wait_sent => false);     -- C: all outputs again
        wait_all_checked_a("111");
        check_equal(a_accepted, 600, "words accepted at the input");
        check_equal(a_received(0), 600, "words received on output 0");
        check_equal(a_received(1), 600, "words received on output 1");
        check_equal(a_received(2), 400, "words received on output 2 (packets A and C only)");

      elsif run("sideband_signals_without_backpressure") then
        -- TID, TDEST and TUSER of a packet come out with that packet on every output. Here every
        -- packet has left the design before the next one is sent, so the buffers never fill.
        for pkt in 1 to 20 loop
          send_packet_a(rnd.RandInt(1, 24), "111", check_sideband => true);
          wait_all_checked_a("111");
        end loop;

      elsif run("sideband_signals_under_backpressure") then
        -- The same with packets sent back to back, so the slower outputs hold the input back
        for pkt in 1 to 40 loop
          send_packet_a(rnd.RandInt(1, 48), "111", check_sideband => true);
        end loop;
        wait_all_checked_a("111");

      elsif run("tstart_marks_first_word_of_each_packet") then
        -- The outputs carry a TSTART marker: it must be high on the first word of a packet and
        -- only there, also when the outputs hold the input back.
        for pkt in 1 to 40 loop
          send_packet_a(rnd.RandInt(1, 48), "111");
        end loop;
        wait_all_checked_a("111");
        for idx in 0 to c_ports_a-1 loop
          check_equal(a_tstart_errors(idx), 0, "words with a wrong TSTART on uut_a output " & to_string(idx));
        end loop;
        -- uut_b gets no TSTART at its input (g_change_encont_on_tstart = false): its buffers make their own
        for pkt in 1 to 20 loop
          send_packet_b(rnd.RandInt(1, 48), "11");
        end loop;
        wait_until_idle(net, as_sync(sinks_b(0)));
        wait_until_idle(net, as_sync(sinks_b(1)));
        for idx in 0 to c_ports_b-1 loop
          check_equal(b_tstart_errors(idx), 0, "words with a wrong TSTART on uut_b output " & to_string(idx));
        end loop;

      elsif run("direct_enable_mode") then
        -- uut_b, g_change_encont_on_tstart = false and no side band buffering: both outputs get the
        -- data with TID/TDEST/TUSER forced to 0, then output 1 is disabled between packets.
        total := 0;
        for pkt in 1 to 20 loop
          len   := rnd.RandInt(1, 48);
          total := total + len;
          send_packet_b(len, "11");
        end loop;
        wait_until_idle(net, as_sync(sinks_b(0)));
        wait_until_idle(net, as_sync(sinks_b(1)));
        check_equal(b_received(0), total, "words received on output 0");
        check_equal(b_received(1), total, "words received on output 1");
        phase1 := total;
        wait until rising_edge(clk);
        b_enable <= "01";
        wait until rising_edge(clk);
        for pkt in 1 to 10 loop
          len := rnd.RandInt(1, 48);
          send_packet_b(len, "01");
          total := total + len;
        end loop;
        wait_until_idle(net, as_sync(sinks_b(0)));
        wait for 2 us;
        check_equal(b_received(0), total, "words received on output 0");
        check_equal(b_received(1), phase1, "disabled output 1 must not get the packets sent after it was disabled");
        check_equal(b_out(1).tvalid, '0', "disabled output 1 has nothing left to send");
      end if;
    end loop;

    -- No FIFO of either instance may have over- or underflowed
    check_equal(a_errors, std_logic_vector'(a_errors'range => '0'), "uut_a FIFO over/underflow flags");
    check_equal(b_errors, std_logic_vector'(b_errors'range => '0'), "uut_b FIFO over/underflow flags");
    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  -- Count the words taken at the input of uut_a
  count_in : process (clk)
  begin
    if rising_edge(clk) then
      if a_in.tvalid='1' and a_in_ready.tready='1' then
        a_accepted <= a_accepted + 1;
      end if;
    end if;
  end process count_in;

  -- A FIFO error flag is a failure whenever it shows up, not only at the end of a test
  error_monitor : process
  begin
    wait until reset='0';
    wait for 100 ns;
    loop
      wait on a_errors, b_errors;
      for idx in a_errors'range loop
        check(a_errors(idx)/='1', "uut_a FIFO over/underflow flag " & to_string(idx) & " is set");
      end loop;
      for idx in b_errors'range loop
        check(b_errors(idx)/='1', "uut_b FIFO over/underflow flag " & to_string(idx) & " is set");
      end loop;
    end loop;
  end process error_monitor;

  ------------------------------------------------------------------------------
  -- uut_a: 3 outputs, enables latched at the start of a packet
  ------------------------------------------------------------------------------
  a_in.tstart <= '0'; -- generated in the design
  source_a_inst : entity vunit_lib.axi_stream_master
    generic map (master => source_a)
    port map (
      aclk   => clk,
      tvalid => a_in.tvalid,
      tready => a_in_ready.tready,
      tdata  => a_in.tdata,
      tlast  => a_in.tlast,
      tkeep  => a_in.tkeep,
      tstrb  => a_in.tstrb,
      tid    => a_in.tid,
      tdest  => a_in.tdest,
      tuser  => a_in.tuser);

  uut_a : entity siriushdl.axis_broadcast_1_0
    generic map (
      g_data_buffersize         => (0 => 64, 1 => 64, 2 => 128),
      g_meta_buffersize         => (0 => 32, 1 => 32, 2 => 32),
      g_num_ctrl_ports          => c_ports_a,
      g_change_encont_on_tstart => true,
      g_max_packet_size         => 8192,
      g_use_tid                 => true,
      g_use_tuser               => true,
      g_use_tdest               => true)
    port map (
      i_clk                => clk,
      i_reset              => reset,
      i_worker_axis_c_to_w => a_in,
      o_worker_axis_w_to_c => a_in_ready,
      i_enable_controller  => a_enable,
      i_ctrl_clk           => a_clk,
      i_ctrl_reset         => a_reset,
      o_ctrl_axis_c_to_w   => a_out,
      i_ctrl_axis_w_to_c   => a_out_ready,
      o_meta_fifo_ovf      => a_errors(1*c_ports_a-1 downto 0*c_ports_a),
      o_data_fifo_ovf      => a_errors(2*c_ports_a-1 downto 1*c_ports_a),
      o_out_fifo_ovf       => a_errors(3*c_ports_a-1 downto 2*c_ports_a),
      o_data_fifo_uf       => a_errors(4*c_ports_a-1 downto 3*c_ports_a),
      o_meta_fifo_uf       => a_errors(5*c_ports_a-1 downto 4*c_ports_a));

  a_sinks : for idx in 0 to c_ports_a-1 generate
    -- a_block takes the stream slave off the output: TREADY low, nothing seen by the slave
    a_sink_valid(idx)       <= a_out(idx).tvalid and not a_block(idx);
    a_out_ready(idx).tready <= a_sink_ready(idx) and not a_block(idx);

    sink_inst : entity vunit_lib.axi_stream_slave
      generic map (slave => sinks_a(idx))
      port map (
        aclk   => a_clk(idx),
        tvalid => a_sink_valid(idx),
        tready => a_sink_ready(idx),
        tdata  => a_out(idx).tdata,
        tlast  => a_out(idx).tlast,
        tkeep  => a_out(idx).tkeep,
        tstrb  => a_out(idx).tstrb,
        tid    => a_out(idx).tid,
        tdest  => a_out(idx).tdest,
        tuser  => a_out(idx).tuser);

    -- Count the words of the output, and the words whose TSTART is not what the position of the
    -- word in its packet calls for
    count_out : process (a_clk(idx))
      variable first_word : std_logic := '1';
    begin
      if rising_edge(a_clk(idx)) then
        if a_reset(idx)='0' and a_out(idx).tvalid='1' then
          a_valid_seen(idx) <= '1';
          if a_out_ready(idx).tready='1' then
            a_received(idx) <= a_received(idx) + 1;
            if a_out(idx).tstart/=first_word then
              a_tstart_errors(idx) <= a_tstart_errors(idx) + 1;
            end if;
            first_word := a_out(idx).tlast;
          end if;
        end if;
      end if;
    end process count_out;
  end generate a_sinks;

  ------------------------------------------------------------------------------
  -- uut_b: 2 outputs, enables applied directly, side band signals dropped
  ------------------------------------------------------------------------------
  b_in.tstart <= '0';
  source_b_inst : entity vunit_lib.axi_stream_master
    generic map (master => source_b)
    port map (
      aclk   => clk,
      tvalid => b_in.tvalid,
      tready => b_in_ready.tready,
      tdata  => b_in.tdata,
      tlast  => b_in.tlast,
      tkeep  => b_in.tkeep,
      tstrb  => b_in.tstrb,
      tid    => b_in.tid,
      tdest  => b_in.tdest,
      tuser  => b_in.tuser);

  uut_b : entity siriushdl.axis_broadcast_1_0
    generic map (
      g_data_buffersize         => (0 => 64, 1 => 64),
      g_meta_buffersize         => (0 => 32, 1 => 32),
      g_num_ctrl_ports          => c_ports_b,
      g_change_encont_on_tstart => false,
      g_max_packet_size         => 8192,
      g_use_tid                 => false,
      g_use_tuser               => false,
      g_use_tdest               => false)
    port map (
      i_clk                => clk,
      i_reset              => reset,
      i_worker_axis_c_to_w => b_in,
      o_worker_axis_w_to_c => b_in_ready,
      i_enable_controller  => b_enable,
      i_ctrl_clk           => b_clk,
      i_ctrl_reset         => b_reset,
      o_ctrl_axis_c_to_w   => b_out,
      i_ctrl_axis_w_to_c   => b_out_ready,
      o_meta_fifo_ovf      => b_errors(1*c_ports_b-1 downto 0*c_ports_b),
      o_data_fifo_ovf      => b_errors(2*c_ports_b-1 downto 1*c_ports_b),
      o_out_fifo_ovf       => b_errors(3*c_ports_b-1 downto 2*c_ports_b),
      o_data_fifo_uf       => b_errors(4*c_ports_b-1 downto 3*c_ports_b),
      o_meta_fifo_uf       => b_errors(5*c_ports_b-1 downto 4*c_ports_b));

  b_sinks : for idx in 0 to c_ports_b-1 generate
    sink_inst : entity vunit_lib.axi_stream_slave
      generic map (slave => sinks_b(idx))
      port map (
        aclk   => b_clk(idx),
        tvalid => b_out(idx).tvalid,
        tready => b_out_ready(idx).tready,
        tdata  => b_out(idx).tdata,
        tlast  => b_out(idx).tlast,
        tkeep  => b_out(idx).tkeep,
        tstrb  => b_out(idx).tstrb,
        tid    => b_out(idx).tid,
        tdest  => b_out(idx).tdest,
        tuser  => b_out(idx).tuser);

    count_out : process (b_clk(idx))
      variable first_word : std_logic := '1';
    begin
      if rising_edge(b_clk(idx)) then
        if b_reset(idx)='0' and b_out(idx).tvalid='1' and b_out_ready(idx).tready='1' then
          b_received(idx) <= b_received(idx) + 1;
          if b_out(idx).tstart/=first_word then
            b_tstart_errors(idx) <= b_tstart_errors(idx) + 1;
          end if;
          first_word := b_out(idx).tlast;
        end if;
      end if;
    end process count_out;
  end generate b_sinks;

end architecture tb_axis_broadcast_1_0_arch;
