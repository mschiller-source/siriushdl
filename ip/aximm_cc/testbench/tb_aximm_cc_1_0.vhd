--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--
--------------------------------------------------------------------------------
--
-- Unit name:  tb_aximm_cc_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: VUnit testbench for aximm_cc_1_0, the AXI4 memory mapped clock
--   crossing (a wrapper of the Verilog wb2axip axixclk: mixed language simulators only).
--   Three instances are tested, one for each value of g_ports_to_use:
--     0 : write and read channels
--     1 : write channels only
--     2 : read channels only
--   Worker side (i_worker_*): one process per AXI channel in this file, fed from
--   queues by the main process, so that several bursts are in flight at a time and
--   every channel has idle cycles and back-pressure of its own.
--   Controller side (o_ctrl_*): the VUnit axi_write_slave and axi_read_slave on a
--   memory model, with stalls on every channel and a random response latency. A
--   monitor compares every field of the address channels with what was sent.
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

entity tb_aximm_cc_1_0 is
  generic (runner_cfg : string);
end entity tb_aximm_cc_1_0;

architecture tb_aximm_cc_1_0_arch of tb_aximm_cc_1_0 is
constant c_addr_width   : integer := 32;
constant c_id_width     : integer := 4;
constant c_data_width   : integer := 64;
constant c_data_bytes   : integer := c_data_width/8;
constant c_axsize       : integer := 3; -- 8 bytes in a beat
constant c_num_uuts     : integer := 3; -- index = g_ports_to_use
constant c_both         : integer := 0;
constant c_write_only   : integer := 1;
constant c_read_only    : integer := 2;
constant c_memory_bytes : integer := 2**18;
constant c_read_base    : integer := c_memory_bytes/2; -- bursts are written below, read above this address

subtype t_c_to_w_array is t_array_axi_mm_full_c_to_w(0 to c_num_uuts-1)(awaddr(c_addr_width-1 downto 0), awid(c_id_width-1 downto 0), wdata(c_data_width-1 downto 0), wstrb(c_data_bytes-1 downto 0), araddr(c_addr_width-1 downto 0), arid(c_id_width-1 downto 0));
subtype t_w_to_c_array is t_array_axi_mm_full_w_to_c(0 to c_num_uuts-1)(bid(c_id_width-1 downto 0), rdata(c_data_width-1 downto 0), rid(c_id_width-1 downto 0));
type t_count_array is array (0 to c_num_uuts-1) of natural;
type t_queue_array is array (0 to c_num_uuts-1) of queue_t;
type t_memory_array is array (0 to c_num_uuts-1) of memory_t;
type t_axi_slave_array is array (0 to c_num_uuts-1) of axi_slave_t;

impure function f_new_queues return t_queue_array is
  variable queues : t_queue_array;
begin
  for idx in queues'range loop
    queues(idx) := new_queue;
  end loop;
  return queues;
end function f_new_queues;

impure function f_new_memories return t_memory_array is
  variable memories : t_memory_array;
begin
  for idx in memories'range loop
    memories(idx) := new_memory;
  end loop;
  return memories;
end function f_new_memories;
constant memories : t_memory_array := f_new_memories;

-- The slaves stall the address, data and write response channels, and answer after 0 to 60 ns
impure function f_new_slaves return t_axi_slave_array is
  variable slaves : t_axi_slave_array;
begin
  for idx in slaves'range loop
    slaves(idx) := new_axi_slave(memory => memories(idx), address_fifo_depth => 8, write_response_fifo_depth => 8,
                                 address_stall_probability => 0.3, data_stall_probability => 0.3, write_response_stall_probability => 0.3,
                                 min_response_latency => 0 ns, max_response_latency => 60 ns);
  end loop;
  return slaves;
end function f_new_slaves;
constant write_slaves : t_axi_slave_array := f_new_slaves;
constant read_slaves  : t_axi_slave_array := f_new_slaves;

-- What the worker side processes send, and what is expected back and on the controller side
constant aw_queue        : t_queue_array := f_new_queues; -- write address channel beats to send
constant w_queue         : t_queue_array := f_new_queues; -- write data beats to send
constant b_queue         : t_queue_array := f_new_queues; -- expected write responses
constant ar_queue        : t_queue_array := f_new_queues; -- read address channel beats to send
constant r_queue         : t_queue_array := f_new_queues; -- expected read data beats
constant ctrl_aw_queue   : t_queue_array := f_new_queues; -- expected write address beats on the controller side
constant ctrl_ar_queue   : t_queue_array := f_new_queues; -- expected read address beats on the controller side

signal test_done        : std_logic := '0';
signal worker_clk       : std_logic := '0';
signal worker_reset     : std_logic := '1';
signal ctrl_clk         : std_logic := '0';
signal ctrl_half_period : time := 3.7 ns;
signal ctrl_reset       : std_logic_vector(0 to c_num_uuts-1);
signal worker_c_to_w    : t_c_to_w_array;
signal worker_w_to_c    : t_w_to_c_array;
signal ctrl_c_to_w      : t_c_to_w_array;
signal ctrl_w_to_c      : t_w_to_c_array;

signal ready_percent    : natural := 70;                  -- how often the worker side offers BREADY and RREADY
signal resp_override    : std_logic_vector(1 downto 0) := "00"; -- OR'ed into the responses of the slaves
signal b_done           : t_count_array := (others => 0); -- write responses checked on the worker side
signal r_done           : t_count_array := (others => 0); -- read data beats checked on the worker side
-- Cycles in which a channel was held back by the clock crossing (worker side) or by the worker
-- side through the clock crossing (controller side): shows that its FIFO was full
signal aw_stalled       : t_count_array := (others => 0);
signal w_stalled        : t_count_array := (others => 0);
signal ar_stalled       : t_count_array := (others => 0);
signal b_stalled        : t_count_array := (others => 0);
signal r_stalled        : t_count_array := (others => 0);
-- Activity on channels that must be dead in the write only and read only instances
signal read_activity    : std_logic_vector(0 to c_num_uuts-1) := (others => '0');
signal write_activity   : std_logic_vector(0 to c_num_uuts-1) := (others => '0');
signal ctrl_read_valid  : std_logic_vector(0 to c_num_uuts-1) := (others => '0');
signal ctrl_write_valid : std_logic_vector(0 to c_num_uuts-1) := (others => '0');

begin

  test_runner_watchdog(runner, 20 ms);

  worker_clk_gen : process
  begin
    worker_clk <= '0';
    wait for 5 ns;
    worker_clk <= '1';
    wait for 5 ns;
    if test_done='1' then
      wait;
    end if;
  end process worker_clk_gen;

  -- The controller clock has no relation to the worker clock; a test picks its period
  ctrl_clk_gen : process
  begin
    ctrl_clk <= '0';
    wait for ctrl_half_period;
    ctrl_clk <= '1';
    wait for ctrl_half_period;
    if test_done='1' then
      wait;
    end if;
  end process ctrl_clk_gen;

  main : process
    variable rnd          : RandomPType;
    variable buf          : buffer_t;
    variable write_addr   : natural := 0;
    variable read_addr    : natural := c_read_base;
    variable b_expected   : t_count_array := (others => 0);
    variable r_expected   : t_count_array := (others => 0);
    variable seen         : boolean;

    -- A burst may not cross a 4 KiB boundary: move on to the next page if this one would
    procedure place_burst(variable address : inout natural; beats : positive; variable burst_addr : out natural) is
    begin
      if (address mod 4096) + beats*c_data_bytes > 4096 then
        address := address + 4096 - (address mod 4096);
      end if;
      burst_addr := address;
      address    := address + beats*c_data_bytes;
    end procedure place_burst;

    -- Queue the address beat for the worker side, and what the controller side must show for it
    procedure push_address(queue : queue_t; ctrl_queue : queue_t; id : natural; address : natural; beats : positive) is
      variable burst : natural := 1; -- INCR
      variable lock  : natural := rnd.RandInt(0, 1);
      variable cache : natural := rnd.RandInt(0, 15);
      variable prot  : natural := rnd.RandInt(0, 7);
      variable qos   : natural := rnd.RandInt(0, 15);
    begin
      if beats=1 and rnd.RandInt(0, 1)=1 then
        burst := 0; -- FIXED, the same thing as INCR for a single beat
      end if;
      for copy in 0 to 1 loop
        if copy=0 then
          push(queue, id); push(queue, address); push(queue, beats-1); push(queue, burst);
          push(queue, lock); push(queue, cache); push(queue, prot); push(queue, qos);
        else
          push(ctrl_queue, id); push(ctrl_queue, address); push(ctrl_queue, beats-1); push(ctrl_queue, burst);
          push(ctrl_queue, lock); push(ctrl_queue, cache); push(ctrl_queue, prot); push(ctrl_queue, qos);
        end if;
      end loop;
    end procedure push_address;

    -- Start a write burst of random data with random strobes. The memory model behind the
    -- controller side checks every byte it is given against what is expected here.
    procedure write_burst(uut : natural; beats : positive; resp : std_logic_vector(1 downto 0) := "00") is
      constant id      : natural := rnd.RandInt(0, 2**c_id_width-1);
      variable address : natural;
      variable data    : std_logic_vector(c_data_width-1 downto 0);
      variable strobe  : std_logic_vector(c_data_bytes-1 downto 0);
    begin
      place_burst(write_addr, beats, address);
      push_address(aw_queue(uut), ctrl_aw_queue(uut), id, address, beats);
      for beat in 0 to beats-1 loop
        data   := rnd.RandSlv(c_data_width);
        strobe := rnd.RandSlv(c_data_bytes);
        for byte in 0 to c_data_bytes-1 loop
          if strobe(byte)='1' then
            set_expected_byte(memories(uut), address + beat*c_data_bytes + byte, to_integer(unsigned(data(8*byte+7 downto 8*byte))));
          end if;
        end loop;
        push_std_ulogic_vector(w_queue(uut), data);
        push_std_ulogic_vector(w_queue(uut), strobe);
        push(w_queue(uut), beat=beats-1);
      end loop;
      push(b_queue(uut), id);
      push_std_ulogic_vector(b_queue(uut), resp);
      b_expected(uut) := b_expected(uut) + 1;
    end procedure write_burst;

    -- Start a read burst from a part of the memory that is filled with random data here
    procedure read_burst(uut : natural; beats : positive; resp : std_logic_vector(1 downto 0) := "00") is
      constant id      : natural := rnd.RandInt(0, 2**c_id_width-1);
      variable address : natural;
      variable data    : std_logic_vector(c_data_width-1 downto 0);
    begin
      place_burst(read_addr, beats, address);
      push_address(ar_queue(uut), ctrl_ar_queue(uut), id, address, beats);
      for beat in 0 to beats-1 loop
        data := rnd.RandSlv(c_data_width);
        write_word(memories(uut), address + beat*c_data_bytes, data);
        push(r_queue(uut), id);
        push_std_ulogic_vector(r_queue(uut), data);
        push_std_ulogic_vector(r_queue(uut), resp);
        push(r_queue(uut), beat=beats-1);
      end loop;
      r_expected(uut) := r_expected(uut) + beats;
    end procedure read_burst;

    -- Wait until the worker side has every response, then check that nothing is left over
    procedure wait_all_done(uut : natural) is
    begin
      wait until rising_edge(worker_clk) and b_done(uut)=b_expected(uut) and r_done(uut)=r_expected(uut);
      wait for 1 us;
      check_equal(b_done(uut), b_expected(uut), "write responses");
      check_equal(r_done(uut), r_expected(uut), "read data beats");
      check(is_empty(ctrl_aw_queue(uut)), "every write address beat must reach the controller side");
      check(is_empty(ctrl_ar_queue(uut)), "every read address beat must reach the controller side");
      check(is_empty(w_queue(uut)), "every write data beat must be sent");
      check_expected_was_written(memories(uut));
    end procedure wait_all_done;

    -- A mix of write and read bursts of 1 to max_beats beats, many of them in flight at a time
    procedure random_traffic(uut : natural; bursts : positive; max_beats : positive) is
    begin
      for burst in 1 to bursts loop
        if uut/=c_read_only and (uut=c_write_only or rnd.RandInt(0, 1)=0) then
          write_burst(uut, rnd.RandInt(1, max_beats));
        else
          read_burst(uut, rnd.RandInt(1, max_beats));
        end if;
        if burst mod 8=0 then
          -- let some of it through: keeps the queues short
          wait until rising_edge(worker_clk) and b_done(uut)+4>=b_expected(uut) and r_done(uut)+64>=r_expected(uut);
        end if;
      end loop;
    end procedure random_traffic;

    procedure apply_reset is
    begin
      worker_reset <= '1';
      for cycle in 1 to 10 loop
        wait until rising_edge(worker_clk);
      end loop;
      worker_reset <= '0';
      -- the controller side leaves reset a few of its own clock cycles later
      wait until rising_edge(ctrl_clk) and ctrl_reset="000";
      for cycle in 1 to 10 loop
        wait until rising_edge(worker_clk);
      end loop;
    end procedure apply_reset;
  begin
    test_runner_setup(runner, runner_cfg);
    -- Random data, burst lengths, IDs and address channel attributes follow the seed of the test
    rnd.InitSeed(get_string_seed(runner_cfg));
    for idx in 0 to c_num_uuts-1 loop
      buf := allocate(memories(idx), c_memory_bytes);
    end loop;

    while test_suite loop
      if run("bursts_to_faster_clock") then
        -- 100 MHz to 135 MHz: all five channels cross with data, IDs and attributes intact
        ctrl_half_period <= 3.7 ns;
        apply_reset;
        random_traffic(c_both, 60, 40);
        wait_all_done(c_both);

      elsif run("bursts_to_slower_clock") then
        -- 100 MHz to 17 MHz. The slow side cannot keep up: the FIFOs of the address and write
        -- data channels fill and must hold the worker side back without losing a beat.
        ctrl_half_period <= 29.3 ns;
        apply_reset;
        random_traffic(c_both, 24, 64);
        for burst in 1 to 60 loop
          write_burst(c_both, 1);
          read_burst(c_both, 1);
        end loop;
        wait_all_done(c_both);
        check(aw_stalled(c_both) > 0, "the write address channel was never held back: its FIFO never filled");
        check(w_stalled(c_both) > 0, "the write data channel was never held back: its FIFO never filled");
        check(ar_stalled(c_both) > 0, "the read address channel was never held back: its FIFO never filled");

      elsif run("response_back_pressure") then
        -- The worker side takes responses only now and then: the FIFOs of the write response
        -- and read data channels fill and must hold the controller side back without loss.
        ctrl_half_period <= 3.7 ns;
        ready_percent    <= 3;
        apply_reset;
        for burst in 1 to 60 loop
          write_burst(c_both, 1);
        end loop;
        for burst in 1 to 4 loop
          read_burst(c_both, 64);
        end loop;
        wait_all_done(c_both);
        check(b_stalled(c_both) > 0, "the write response channel was never held back: its FIFO never filled");
        check(r_stalled(c_both) > 0, "the read data channel was never held back: its FIFO never filled");

      elsif run("error_responses") then
        -- BRESP and RRESP of the controller side come back to the worker side: SLVERR, then DECERR
        ctrl_half_period <= 6.1 ns;
        apply_reset;
        resp_override <= "10";
        for burst in 1 to 6 loop
          write_burst(c_both, rnd.RandInt(1, 8), "10");
          read_burst(c_both, rnd.RandInt(1, 8), "10");
        end loop;
        wait_all_done(c_both);
        resp_override <= "11";
        for burst in 1 to 6 loop
          write_burst(c_both, rnd.RandInt(1, 8), "11");
          read_burst(c_both, rnd.RandInt(1, 8), "11");
        end loop;
        wait_all_done(c_both);

      elsif run("write_only_mode") then
        -- g_ports_to_use = 1: writes cross as usual, the read channels are dead: a read request
        -- is never accepted, never answered and never shows up on the controller side.
        ctrl_half_period <= 3.7 ns;
        apply_reset;
        random_traffic(c_write_only, 30, 32);
        wait_all_done(c_write_only);
        push_address(ar_queue(c_write_only), ctrl_ar_queue(c_write_only), 5, c_read_base, 1);
        seen := false;
        for cycle in 1 to 300 loop
          wait until rising_edge(worker_clk);
          seen := seen or worker_c_to_w(c_write_only).arvalid='1';
        end loop;
        check(seen, "the testbench must have tried a read");
        check_equal(worker_c_to_w(c_write_only).arvalid, '1', "the read request is still waiting");
        check_equal(read_activity(c_write_only), '0', "ARREADY or RVALID on the worker side of the write only instance");
        check_equal(ctrl_read_valid(c_write_only), '0', "ARVALID on the controller side of the write only instance");
        check_equal(ctrl_write_valid(c_write_only), '1', "the writes of this test were seen on the controller side");

      elsif run("read_only_mode") then
        -- g_ports_to_use = 2: reads cross as usual, the write channels are dead
        ctrl_half_period <= 3.7 ns;
        apply_reset;
        random_traffic(c_read_only, 30, 32);
        wait_all_done(c_read_only);
        push_address(aw_queue(c_read_only), ctrl_aw_queue(c_read_only), 5, 0, 1);
        push_std_ulogic_vector(w_queue(c_read_only), std_logic_vector'(x"0123456789ABCDEF"));
        push_std_ulogic_vector(w_queue(c_read_only), std_logic_vector'(x"FF"));
        push(w_queue(c_read_only), true);
        seen := false;
        for cycle in 1 to 300 loop
          wait until rising_edge(worker_clk);
          seen := seen or (worker_c_to_w(c_read_only).awvalid='1' and worker_c_to_w(c_read_only).wvalid='1');
        end loop;
        check(seen, "the testbench must have tried a write");
        check_equal(worker_c_to_w(c_read_only).awvalid, '1', "the write address is still waiting");
        check_equal(worker_c_to_w(c_read_only).wvalid, '1', "the write data is still waiting");
        check_equal(write_activity(c_read_only), '0', "AWREADY, WREADY or BVALID on the worker side of the read only instance");
        check_equal(ctrl_write_valid(c_read_only), '0', "AWVALID or WVALID on the controller side of the read only instance");
        check_equal(ctrl_read_valid(c_read_only), '1', "the reads of this test were seen on the controller side");

      elsif run("controller_reset_output") then
        -- o_ctrl_reset is the worker reset brought over to the controller clock: high while the
        -- worker side is in reset, low a few controller clock cycles after it is released, and
        -- the crossing works again after a reset in the middle of operation.
        ctrl_half_period <= 8.9 ns;
        worker_reset <= '1';
        for cycle in 1 to 20 loop
          wait until rising_edge(ctrl_clk);
        end loop;
        check_equal(ctrl_reset, std_logic_vector'("111"), "o_ctrl_reset while the worker side is in reset");
        apply_reset;
        check_equal(ctrl_reset, std_logic_vector'("000"), "o_ctrl_reset after the worker reset is released");
        random_traffic(c_both, 10, 16);
        wait_all_done(c_both);
        worker_reset <= '1';
        for cycle in 1 to 20 loop
          wait until rising_edge(ctrl_clk);
        end loop;
        check_equal(ctrl_reset, std_logic_vector'("111"), "o_ctrl_reset during the second reset");
        apply_reset;
        check_equal(ctrl_reset, std_logic_vector'("000"), "o_ctrl_reset after the second reset");
        random_traffic(c_both, 10, 16);
        wait_all_done(c_both);
      end if;
    end loop;

    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  uut_gen : for idx in 0 to c_num_uuts-1 generate
    signal slave_bresp : std_logic_vector(1 downto 0);
    signal slave_rresp : std_logic_vector(1 downto 0);
    signal slave_bid   : std_logic_vector(c_id_width-1 downto 0);
    signal slave_rid   : std_logic_vector(c_id_width-1 downto 0);
    signal awid_slv   : std_logic_vector(ctrl_c_to_w(idx).awid'range);
    signal awaddr_slv : std_logic_vector(ctrl_c_to_w(idx).awaddr'range);
    signal awlen_slv  : std_logic_vector(ctrl_c_to_w(idx).awlen'range);
    signal awsize_slv : std_logic_vector(ctrl_c_to_w(idx).awsize'range);
    signal arid_slv   : std_logic_vector(ctrl_c_to_w(idx).arid'range);
    signal araddr_slv : std_logic_vector(ctrl_c_to_w(idx).araddr'range);
    signal arlen_slv  : std_logic_vector(ctrl_c_to_w(idx).arlen'range);
    signal arsize_slv : std_logic_vector(ctrl_c_to_w(idx).arsize'range);
  begin
    -- The memory models have unconstrained ports, which cannot take a type conversion
    -- in the port map, so the record fields go through these signals
    awid_slv   <= std_logic_vector(ctrl_c_to_w(idx).awid);
    awaddr_slv <= std_logic_vector(ctrl_c_to_w(idx).awaddr);
    awlen_slv  <= std_logic_vector(ctrl_c_to_w(idx).awlen);
    awsize_slv <= std_logic_vector(ctrl_c_to_w(idx).awsize);
    arid_slv   <= std_logic_vector(ctrl_c_to_w(idx).arid);
    araddr_slv <= std_logic_vector(ctrl_c_to_w(idx).araddr);
    arlen_slv  <= std_logic_vector(ctrl_c_to_w(idx).arlen);
    arsize_slv <= std_logic_vector(ctrl_c_to_w(idx).arsize);


    ----------------------------------------------------------------------------
    -- Worker side: a process for each channel
    ----------------------------------------------------------------------------
    aw_channel : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(runner_cfg, "aw" & to_string(idx)));
      worker_c_to_w(idx).awvalid <= '0';
      loop
        wait until rising_edge(worker_clk);
        if worker_reset='0' and not is_empty(aw_queue(idx)) and rnd.RandInt(0, 3)/=0 then
          worker_c_to_w(idx).awid    <= to_unsigned(pop_integer(aw_queue(idx)), c_id_width);
          worker_c_to_w(idx).awaddr  <= to_unsigned(pop_integer(aw_queue(idx)), c_addr_width);
          worker_c_to_w(idx).awlen   <= to_unsigned(pop_integer(aw_queue(idx)), 8);
          worker_c_to_w(idx).awburst <= std_logic_vector(to_unsigned(pop_integer(aw_queue(idx)), 2));
          worker_c_to_w(idx).awlock  <= '1' when pop_integer(aw_queue(idx))=1 else '0';
          worker_c_to_w(idx).awcache <= std_logic_vector(to_unsigned(pop_integer(aw_queue(idx)), 4));
          worker_c_to_w(idx).awprot  <= std_logic_vector(to_unsigned(pop_integer(aw_queue(idx)), 3));
          worker_c_to_w(idx).awqos   <= std_logic_vector(to_unsigned(pop_integer(aw_queue(idx)), 4));
          worker_c_to_w(idx).awsize  <= to_unsigned(c_axsize, 3);
          worker_c_to_w(idx).awvalid <= '1';
          wait until rising_edge(worker_clk) and worker_w_to_c(idx).awready='1';
          worker_c_to_w(idx).awvalid <= '0';
        end if;
      end loop;
    end process aw_channel;

    w_channel : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(runner_cfg, "w" & to_string(idx)));
      worker_c_to_w(idx).wvalid <= '0';
      loop
        wait until rising_edge(worker_clk);
        if worker_reset='0' and not is_empty(w_queue(idx)) and rnd.RandInt(0, 7)/=0 then
          worker_c_to_w(idx).wdata  <= pop_std_ulogic_vector(w_queue(idx));
          worker_c_to_w(idx).wstrb  <= pop_std_ulogic_vector(w_queue(idx));
          worker_c_to_w(idx).wlast  <= '1' when pop_boolean(w_queue(idx)) else '0';
          worker_c_to_w(idx).wvalid <= '1';
          wait until rising_edge(worker_clk) and worker_w_to_c(idx).wready='1';
          worker_c_to_w(idx).wvalid <= '0';
        end if;
      end loop;
    end process w_channel;

    b_channel : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(runner_cfg, "b" & to_string(idx)));
      worker_c_to_w(idx).bready <= '0';
      loop
        wait until rising_edge(worker_clk);
        if worker_w_to_c(idx).bvalid='1' and worker_c_to_w(idx).bready='1' then
          if is_empty(b_queue(idx)) then
            check_failed("write response without a write, instance " & to_string(idx));
          else
            check_equal(worker_w_to_c(idx).bid, pop_integer(b_queue(idx)), "BID, instance " & to_string(idx));
            check_equal(worker_w_to_c(idx).bresp, pop_std_ulogic_vector(b_queue(idx)), "BRESP, instance " & to_string(idx));
            b_done(idx) <= b_done(idx) + 1;
          end if;
        end if;
        worker_c_to_w(idx).bready <= '1' when rnd.RandInt(0, 99) < ready_percent else '0';
      end loop;
    end process b_channel;

    ar_channel : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(runner_cfg, "ar" & to_string(idx)));
      worker_c_to_w(idx).arvalid <= '0';
      loop
        wait until rising_edge(worker_clk);
        if worker_reset='0' and not is_empty(ar_queue(idx)) and rnd.RandInt(0, 3)/=0 then
          worker_c_to_w(idx).arid    <= to_unsigned(pop_integer(ar_queue(idx)), c_id_width);
          worker_c_to_w(idx).araddr  <= to_unsigned(pop_integer(ar_queue(idx)), c_addr_width);
          worker_c_to_w(idx).arlen   <= to_unsigned(pop_integer(ar_queue(idx)), 8);
          worker_c_to_w(idx).arburst <= std_logic_vector(to_unsigned(pop_integer(ar_queue(idx)), 2));
          worker_c_to_w(idx).arlock  <= '1' when pop_integer(ar_queue(idx))=1 else '0';
          worker_c_to_w(idx).arcache <= std_logic_vector(to_unsigned(pop_integer(ar_queue(idx)), 4));
          worker_c_to_w(idx).arprot  <= std_logic_vector(to_unsigned(pop_integer(ar_queue(idx)), 3));
          worker_c_to_w(idx).arqos   <= std_logic_vector(to_unsigned(pop_integer(ar_queue(idx)), 4));
          worker_c_to_w(idx).arsize  <= to_unsigned(c_axsize, 3);
          worker_c_to_w(idx).arvalid <= '1';
          wait until rising_edge(worker_clk) and worker_w_to_c(idx).arready='1';
          worker_c_to_w(idx).arvalid <= '0';
        end if;
      end loop;
    end process ar_channel;

    r_channel : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(runner_cfg, "r" & to_string(idx)));
      worker_c_to_w(idx).rready <= '0';
      loop
        wait until rising_edge(worker_clk);
        if worker_w_to_c(idx).rvalid='1' and worker_c_to_w(idx).rready='1' then
          if is_empty(r_queue(idx)) then
            check_failed("read data without a read, instance " & to_string(idx));
          else
            check_equal(worker_w_to_c(idx).rid, pop_integer(r_queue(idx)), "RID, instance " & to_string(idx));
            check_equal(worker_w_to_c(idx).rdata, pop_std_ulogic_vector(r_queue(idx)), "RDATA, instance " & to_string(idx));
            check_equal(worker_w_to_c(idx).rresp, pop_std_ulogic_vector(r_queue(idx)), "RRESP, instance " & to_string(idx));
            check_equal(worker_w_to_c(idx).rlast='1', pop_boolean(r_queue(idx)), "RLAST, instance " & to_string(idx));
            r_done(idx) <= r_done(idx) + 1;
          end if;
        end if;
        worker_c_to_w(idx).rready <= '1' when rnd.RandInt(0, 99) < ready_percent else '0';
      end loop;
    end process r_channel;

    -- Count the cycles in which the clock crossing held a channel of the worker side back, and
    -- note any activity on the read and the write channels
    worker_monitor : process (worker_clk)
    begin
      if rising_edge(worker_clk) then
        if worker_reset='0' then
          if worker_c_to_w(idx).awvalid='1' and worker_w_to_c(idx).awready='0' then
            aw_stalled(idx) <= aw_stalled(idx) + 1;
          end if;
          if worker_c_to_w(idx).wvalid='1' and worker_w_to_c(idx).wready='0' then
            w_stalled(idx) <= w_stalled(idx) + 1;
          end if;
          if worker_c_to_w(idx).arvalid='1' and worker_w_to_c(idx).arready='0' then
            ar_stalled(idx) <= ar_stalled(idx) + 1;
          end if;
          if worker_w_to_c(idx).arready='1' or worker_w_to_c(idx).rvalid='1' then
            read_activity(idx) <= '1';
          end if;
          if worker_w_to_c(idx).awready='1' or worker_w_to_c(idx).wready='1' or worker_w_to_c(idx).bvalid='1' then
            write_activity(idx) <= '1';
          end if;
        end if;
      end if;
    end process worker_monitor;

    ----------------------------------------------------------------------------
    -- The clock crossing
    ----------------------------------------------------------------------------
    uut : entity siriushdl.aximm_cc_1_0
      generic map (
        g_ports_to_use        => idx)
      port map (
        i_worker_clk          => worker_clk,
        i_worker_reset        => worker_reset,
        i_worker_aximm_c_to_w => worker_c_to_w(idx),
        o_worker_aximm_w_to_c => worker_w_to_c(idx),
        i_ctrl_clk            => ctrl_clk,
        o_ctrl_reset          => ctrl_reset(idx),
        o_ctrl_aximm_c_to_w   => ctrl_c_to_w(idx),
        i_ctrl_aximm_w_to_c   => ctrl_w_to_c(idx));

    ----------------------------------------------------------------------------
    -- Controller side: VUnit AXI slaves on a memory model
    ----------------------------------------------------------------------------
    write_slave_inst : entity vunit_lib.axi_write_slave
      generic map (axi_slave => write_slaves(idx))
      port map (
        aclk          => ctrl_clk,
        awvalid       => ctrl_c_to_w(idx).awvalid,
        awready       => ctrl_w_to_c(idx).awready,
        awid          => awid_slv,
        awaddr        => awaddr_slv,
        awlen         => awlen_slv,
        awsize        => awsize_slv,
        awburst       => ctrl_c_to_w(idx).awburst,
        wvalid        => ctrl_c_to_w(idx).wvalid,
        wready        => ctrl_w_to_c(idx).wready,
        wdata         => ctrl_c_to_w(idx).wdata,
        wstrb         => ctrl_c_to_w(idx).wstrb,
        wlast         => ctrl_c_to_w(idx).wlast,
        bvalid        => ctrl_w_to_c(idx).bvalid,
        bready        => ctrl_c_to_w(idx).bready,
        bid           => slave_bid,
        bresp         => slave_bresp);

    read_slave_inst : entity vunit_lib.axi_read_slave
      generic map (axi_slave => read_slaves(idx))
      port map (
        aclk          => ctrl_clk,
        arvalid       => ctrl_c_to_w(idx).arvalid,
        arready       => ctrl_w_to_c(idx).arready,
        arid          => arid_slv,
        araddr        => araddr_slv,
        arlen         => arlen_slv,
        arsize        => arsize_slv,
        arburst       => ctrl_c_to_w(idx).arburst,
        rvalid        => ctrl_w_to_c(idx).rvalid,
        rready        => ctrl_c_to_w(idx).rready,
        rid           => slave_rid,
        rdata         => ctrl_w_to_c(idx).rdata,
        rresp         => slave_rresp,
        rlast         => ctrl_w_to_c(idx).rlast);

    -- The VUnit slaves always answer OKAY: a test turns that into an error response here
    ctrl_w_to_c(idx).bid   <= unsigned(slave_bid);
    ctrl_w_to_c(idx).rid   <= unsigned(slave_rid);
    ctrl_w_to_c(idx).bresp <= slave_bresp or resp_override;
    ctrl_w_to_c(idx).rresp <= slave_rresp or resp_override;

    -- Every field of an address beat on the controller side against what the worker side sent,
    -- and the cycles in which the clock crossing held a response channel back
    ctrl_monitor : process (ctrl_clk)
    begin
      if rising_edge(ctrl_clk) then
        if ctrl_c_to_w(idx).awvalid='1' and ctrl_w_to_c(idx).awready='1' then
          if is_empty(ctrl_aw_queue(idx)) then
            check_failed("write address beat on the controller side that was not sent, instance " & to_string(idx));
          else
            check_equal(ctrl_c_to_w(idx).awid, pop_integer(ctrl_aw_queue(idx)), "AWID, instance " & to_string(idx));
            check_equal(ctrl_c_to_w(idx).awaddr, pop_integer(ctrl_aw_queue(idx)), "AWADDR, instance " & to_string(idx));
            check_equal(ctrl_c_to_w(idx).awlen, pop_integer(ctrl_aw_queue(idx)), "AWLEN, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w(idx).awburst), pop_integer(ctrl_aw_queue(idx)), "AWBURST, instance " & to_string(idx));
            check_equal(ctrl_c_to_w(idx).awlock, pop_integer(ctrl_aw_queue(idx))=1, "AWLOCK, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w(idx).awcache), pop_integer(ctrl_aw_queue(idx)), "AWCACHE, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w(idx).awprot), pop_integer(ctrl_aw_queue(idx)), "AWPROT, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w(idx).awqos), pop_integer(ctrl_aw_queue(idx)), "AWQOS, instance " & to_string(idx));
            check_equal(ctrl_c_to_w(idx).awsize, c_axsize, "AWSIZE, instance " & to_string(idx));
          end if;
        end if;
        if ctrl_c_to_w(idx).arvalid='1' and ctrl_w_to_c(idx).arready='1' then
          if is_empty(ctrl_ar_queue(idx)) then
            check_failed("read address beat on the controller side that was not sent, instance " & to_string(idx));
          else
            check_equal(ctrl_c_to_w(idx).arid, pop_integer(ctrl_ar_queue(idx)), "ARID, instance " & to_string(idx));
            check_equal(ctrl_c_to_w(idx).araddr, pop_integer(ctrl_ar_queue(idx)), "ARADDR, instance " & to_string(idx));
            check_equal(ctrl_c_to_w(idx).arlen, pop_integer(ctrl_ar_queue(idx)), "ARLEN, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w(idx).arburst), pop_integer(ctrl_ar_queue(idx)), "ARBURST, instance " & to_string(idx));
            check_equal(ctrl_c_to_w(idx).arlock, pop_integer(ctrl_ar_queue(idx))=1, "ARLOCK, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w(idx).arcache), pop_integer(ctrl_ar_queue(idx)), "ARCACHE, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w(idx).arprot), pop_integer(ctrl_ar_queue(idx)), "ARPROT, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w(idx).arqos), pop_integer(ctrl_ar_queue(idx)), "ARQOS, instance " & to_string(idx));
            check_equal(ctrl_c_to_w(idx).arsize, c_axsize, "ARSIZE, instance " & to_string(idx));
          end if;
        end if;
        if ctrl_c_to_w(idx).arvalid='1' then
          ctrl_read_valid(idx) <= '1';
        end if;
        if ctrl_c_to_w(idx).awvalid='1' or ctrl_c_to_w(idx).wvalid='1' then
          ctrl_write_valid(idx) <= '1';
        end if;
        if ctrl_w_to_c(idx).bvalid='1' and ctrl_c_to_w(idx).bready='0' and ctrl_reset(idx)='0' then
          b_stalled(idx) <= b_stalled(idx) + 1;
        end if;
        if ctrl_w_to_c(idx).rvalid='1' and ctrl_c_to_w(idx).rready='0' and ctrl_reset(idx)='0' then
          r_stalled(idx) <= r_stalled(idx) + 1;
        end if;
      end if;
    end process ctrl_monitor;

  end generate uut_gen;

end architecture tb_aximm_cc_1_0_arch;
