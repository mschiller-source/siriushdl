--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--
--------------------------------------------------------------------------------
--
-- Unit name:  tb_aximm_adapter_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: VUnit testbench for aximm_adapter_1_0, the AXI4 memory mapped data
--   width adapter (a wrapper of the Verilog verilog-axi axi_adapter: mixed language
--   simulators only). Four instances are tested:
--     0 : 32 bit to  64 bit (the default of g_data_width_out)
--     1 : 64 bit to  32 bit
--     2 : 64 bit to  64 bit
--     3 : 32 bit to 128 bit
--   Worker side (i_worker_*): one process per AXI channel in this file, fed from
--   queues by the main process, with idle cycles and back-pressure on every channel.
--   Controller side (o_ctrl_*): the VUnit axi_write_slave and axi_read_slave on a
--   memory model, with stalls on every channel and a random response latency.
--   Checks:
--     * every byte that reaches the memory against the byte that was sent. Bytes that
--       are not meant to be written are write protected, so a write that lands in
--       the wrong place fails too.
--     * read data, ID, response and RLAST of every beat on the worker side
--     * every address beat on the controller side against a model of the adapter:
--       burst size and length after the conversion, the split of a burst that would
--       be longer than 256 beats, and ID, lock, cache, prot and qos unchanged
--   All bursts are INCR bursts that start at a multiple of their beat size.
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

entity tb_aximm_adapter_1_0 is
  generic (runner_cfg : string);
end entity tb_aximm_adapter_1_0;

architecture tb_aximm_adapter_1_0_arch of tb_aximm_adapter_1_0 is
constant c_addr_width   : integer := 32;
constant c_id_width     : integer := 4;
constant c_num_uuts     : integer := 4;
constant c_32_to_64     : integer := 0;
constant c_64_to_32     : integer := 1;
constant c_64_to_64     : integer := 2;
constant c_32_to_128    : integer := 3;
constant c_memory_bytes : integer := 2**18;
constant c_read_base    : integer := c_memory_bytes/2; -- bursts are written below, read above this address

type t_count_array is array (0 to c_num_uuts-1) of natural;
type t_queue_array is array (0 to c_num_uuts-1) of queue_t;
type t_memory_array is array (0 to c_num_uuts-1) of memory_t;
type t_axi_slave_array is array (0 to c_num_uuts-1) of axi_slave_t;

-- Bytes in a data word of the worker side (input) and the controller side (output) of each instance
constant c_worker_bytes : t_count_array := (4, 8, 8, 4);
constant c_ctrl_bytes   : t_count_array := (8, 4, 8, 16);

function f_log2(value : positive) return natural is
  variable result : natural := 0;
begin
  while 2**result < value loop
    result := result + 1;
  end loop;
  return result;
end function f_log2;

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
    slaves(idx) := new_axi_slave(memory => memories(idx), address_fifo_depth => 4, write_response_fifo_depth => 4,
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
signal clk              : std_logic := '0';
signal reset            : std_logic := '1';

signal ready_percent    : natural := 70;                  -- how often the worker side offers BREADY and RREADY
signal resp_override    : std_logic_vector(1 downto 0) := "00"; -- OR'ed into the responses of the slaves
signal b_done           : t_count_array := (others => 0); -- write responses checked on the worker side
signal r_done           : t_count_array := (others => 0); -- read data beats checked on the worker side
-- Cycles in which the controller side held a channel of the adapter back, or the worker side
-- did not take a response: shows that a test did apply back-pressure
signal ctrl_aw_stalled  : t_count_array := (others => 0);
signal ctrl_w_stalled   : t_count_array := (others => 0);
signal ctrl_ar_stalled  : t_count_array := (others => 0);
signal ctrl_r_stalled   : t_count_array := (others => 0);
signal worker_b_stalled : t_count_array := (others => 0);
signal worker_r_stalled : t_count_array := (others => 0);
-- '1' while an instance has a valid or a ready output high
signal outputs_active   : std_logic_vector(0 to c_num_uuts-1);

begin

  test_runner_watchdog(runner, 20 ms);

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

  main : process
    variable rnd          : RandomPType;
    variable buf          : buffer_t;
    variable write_addr   : t_count_array := (others => 0);
    variable read_addr    : t_count_array := (others => c_read_base);
    variable b_expected   : t_count_array := (others => 0);
    variable r_expected   : t_count_array := (others => 0);

    -- Model of the adapter: queue the address beats that the controller side must show for a
    -- burst of len+1 beats of 2**size bytes at address. attributes = lock, cache, prot, qos.
    procedure push_ctrl_bursts(queue : queue_t; uut : natural; id : natural; address : natural; len : natural; size : natural;
                               lock : natural; cache : natural; prot : natural; qos : natural) is
      constant worker_size : natural := f_log2(c_worker_bytes(uut));
      constant ctrl_bytes  : natural := c_ctrl_bytes(uut);
      constant ctrl_size   : natural := f_log2(ctrl_bytes);
      constant modifiable  : boolean := (cache/2) mod 2=1;
      variable out_addr    : natural := address;
      variable out_beats   : natural := len+1;
      variable out_size    : natural := size;
      variable remaining   : natural := 0;

      procedure push_one is
        variable expected_addr : natural := out_addr;
      begin
        if out_size=ctrl_size then
          -- A beat of the full width starts at the first byte of a data word, whatever the low
          -- bits of the address say: the adapter clears them, the bytes that move are the same
          expected_addr := out_addr - (out_addr mod ctrl_bytes);
        end if;
        push(queue, id); push(queue, expected_addr); push(queue, out_beats-1); push(queue, out_size);
        push(queue, lock); push(queue, cache); push(queue, prot); push(queue, qos);
      end procedure push_one;
    begin
      if ctrl_size > worker_size and modifiable and size=worker_size then
        -- To a wider bus: a modifiable burst of full width beats is packed into full width beats
        out_size  := ctrl_size;
        out_beats := (len + (address mod ctrl_bytes)/c_worker_bytes(uut)) / (ctrl_bytes/c_worker_bytes(uut)) + 1;
        push_one;
      elsif size > ctrl_size then
        -- To a narrower bus: a beat becomes several, and a burst of more than 256 of them is split
        out_size  := ctrl_size;
        remaining := (len+1) * 2**(size-ctrl_size);
        out_beats := minimum(remaining, 256);
        loop
          push_one;
          remaining := remaining - out_beats;
          exit when remaining=0;
          out_addr  := out_addr + out_beats*ctrl_bytes;
          out_beats := minimum(remaining, 256);
        end loop;
      else
        -- Everything else goes through as it is
        push_one;
      end if;
    end procedure push_ctrl_bursts;

    -- True if the burst is narrower than the data bus of the controller side when it leaves
    function narrow_on_ctrl_side(uut : natural; size : natural; modifiable : boolean) return boolean is
      constant worker_size : natural := f_log2(c_worker_bytes(uut));
      constant ctrl_size   : natural := f_log2(c_ctrl_bytes(uut));
    begin
      if ctrl_size > worker_size and modifiable and size=worker_size then
        return false;
      end if;
      return size < ctrl_size;
    end function narrow_on_ctrl_side;

    -- Send a write burst (random data and strobes) or a read burst (of random data that is put
    -- in the memory here) of beats beats of 2**size bytes.
    -- unaligned: start a burst that is narrow on the controller side at an address that is not a
    --            multiple of the data word of the controller side. Otherwise such a burst starts
    --            at a multiple of it.
    procedure send_burst(uut : natural; is_write : boolean; beats : positive; size : natural; modifiable : boolean;
                         unaligned : boolean := false; resp : std_logic_vector(1 downto 0) := "00") is
      constant worker_bytes : natural := c_worker_bytes(uut);
      constant ctrl_bytes   : natural := c_ctrl_bytes(uut);
      constant bytes        : natural := 2**size;
      constant id           : natural := rnd.RandInt(0, 2**c_id_width-1);
      constant lock         : natural := rnd.RandInt(0, 1);
      constant prot         : natural := rnd.RandInt(0, 7);
      constant qos          : natural := rnd.RandInt(0, 15);
      variable cache        : natural := rnd.RandInt(0, 15);
      variable alignment    : natural := bytes;
      variable offset       : natural := 0;
      variable address      : natural;
      variable beat_addr    : natural;
      variable lane         : natural;
      variable data         : std_logic_vector(8*worker_bytes-1 downto 0);
      variable strobe       : std_logic_vector(worker_bytes-1 downto 0);
      variable mask         : std_logic_vector(8*worker_bytes-1 downto 0);
    begin
      -- AxCACHE(1) tells the adapter whether it may change the shape of the burst
      cache := cache - 2*((cache/2) mod 2);
      if modifiable then
        cache := cache + 2;
      end if;
      if narrow_on_ctrl_side(uut, size, modifiable) then
        alignment := maximum(bytes, ctrl_bytes);
        if unaligned then
          check(bytes < ctrl_bytes, "testbench: no unaligned address for this burst");
          offset := bytes * rnd.RandInt(1, ctrl_bytes/bytes-1);
        end if;
      end if;
      -- The next free address, aligned. A burst may not cross a 4 KiB boundary: move on to the
      -- next page if this one would.
      if is_write then
        address := write_addr(uut);
      else
        address := read_addr(uut);
      end if;
      address := address + (alignment-1);
      address := address - (address mod alignment) + offset;
      if (address mod 4096) + beats*bytes > 4096 then
        address := address + 4096 - (address mod 4096) + offset;
      end if;
      if is_write then
        write_addr(uut) := address + beats*bytes;
        check(write_addr(uut) <= c_read_base, "testbench: out of memory for writes");
      else
        read_addr(uut) := address + beats*bytes;
        check(read_addr(uut) <= c_memory_bytes, "testbench: out of memory for reads");
      end if;

      if is_write then
        push(aw_queue(uut), id); push(aw_queue(uut), address); push(aw_queue(uut), beats-1); push(aw_queue(uut), size);
        push(aw_queue(uut), lock); push(aw_queue(uut), cache); push(aw_queue(uut), prot); push(aw_queue(uut), qos);
        push_ctrl_bursts(ctrl_aw_queue(uut), uut, id, address, beats-1, size, lock, cache, prot, qos);
      else
        push(ar_queue(uut), id); push(ar_queue(uut), address); push(ar_queue(uut), beats-1); push(ar_queue(uut), size);
        push(ar_queue(uut), lock); push(ar_queue(uut), cache); push(ar_queue(uut), prot); push(ar_queue(uut), qos);
        push_ctrl_bursts(ctrl_ar_queue(uut), uut, id, address, beats-1, size, lock, cache, prot, qos);
      end if;

      for beat in 0 to beats-1 loop
        beat_addr := address + beat*bytes;
        lane      := beat_addr mod worker_bytes; -- the first byte lane of this beat
        data      := rnd.RandSlv(8*worker_bytes);
        strobe    := (others => '0');
        mask      := (others => '0');
        for byte in 0 to bytes-1 loop
          strobe(lane+byte) := rnd.RandSlv(1)(1);
          mask(8*(lane+byte)+7 downto 8*(lane+byte)) := (others => '1');
          if is_write then
            if strobe(lane+byte)='1' then
              -- this byte, and no other, may be written, with this value
              set_permissions(memories(uut), beat_addr+byte, read_and_write);
              set_expected_byte(memories(uut), beat_addr+byte, to_integer(unsigned(data(8*(lane+byte)+7 downto 8*(lane+byte)))));
            end if;
          else
            write_byte(memories(uut), beat_addr+byte, to_integer(unsigned(data(8*(lane+byte)+7 downto 8*(lane+byte)))));
          end if;
        end loop;
        if is_write then
          push_std_ulogic_vector(w_queue(uut), data);
          push_std_ulogic_vector(w_queue(uut), strobe);
          push(w_queue(uut), beat=beats-1);
        else
          push(r_queue(uut), id);
          push_std_ulogic_vector(r_queue(uut), data);
          push_std_ulogic_vector(r_queue(uut), mask);
          push_std_ulogic_vector(r_queue(uut), resp);
          push(r_queue(uut), beat=beats-1);
        end if;
      end loop;
      if is_write then
        push(b_queue(uut), id);
        push_std_ulogic_vector(b_queue(uut), resp);
        b_expected(uut) := b_expected(uut) + 1;
      else
        r_expected(uut) := r_expected(uut) + beats;
      end if;
    end procedure send_burst;

    -- Wait until the worker side has every response, then check that nothing is left over
    procedure wait_all_done(uut : natural) is
    begin
      wait until rising_edge(clk) and b_done(uut)=b_expected(uut) and r_done(uut)=r_expected(uut);
      wait for 1 us;
      check_equal(b_done(uut), b_expected(uut), "write responses");
      check_equal(r_done(uut), r_expected(uut), "read data beats");
      check(is_empty(ctrl_aw_queue(uut)), "a write address beat is missing on the controller side, instance " & to_string(uut));
      check(is_empty(ctrl_ar_queue(uut)), "a read address beat is missing on the controller side, instance " & to_string(uut));
      check(is_empty(w_queue(uut)), "every write data beat must be sent");
      check_expected_was_written(memories(uut));
    end procedure wait_all_done;

    type t_modifiable is (never, always, sometimes);

    -- Write and read bursts of 1 to max_beats beats of 2**min_size to 2**max_size bytes
    procedure random_traffic(uut : natural; bursts : positive; max_beats : positive; min_size : natural; max_size : natural;
                             modifiable : t_modifiable; unaligned : boolean := false;
                             resp : std_logic_vector(1 downto 0) := "00") is
    begin
      for burst in 1 to bursts loop
        send_burst(uut, rnd.RandInt(0, 1)=0, rnd.RandInt(1, max_beats), rnd.RandInt(min_size, max_size),
                   modifiable=always or (modifiable=sometimes and rnd.RandInt(0, 1)=1), unaligned, resp);
      end loop;
    end procedure random_traffic;

    procedure apply_reset is
    begin
      reset <= '1';
      for cycle in 1 to 10 loop
        wait until rising_edge(clk);
      end loop;
      reset <= '0';
      for cycle in 1 to 4 loop
        wait until rising_edge(clk);
      end loop;
    end procedure apply_reset;
  begin
    test_runner_setup(runner, runner_cfg);
    -- Random data, strobes, burst lengths, IDs and address channel attributes follow the seed of the test
    rnd.InitSeed(get_string_seed(runner_cfg));
    for idx in 0 to c_num_uuts-1 loop
      -- no byte may be written until a write burst of the testbench says so
      buf := allocate(memories(idx), c_memory_bytes, permissions => read_only);
    end loop;
    apply_reset;

    while test_suite loop
      if run("upsize_packs_full_width_bursts") then
        -- 32 to 64 and 32 to 128 bit: modifiable bursts of 32 bit beats leave as bursts of full
        -- width beats, also when they start or end in the middle of a wide data word
        for uut in c_32_to_64 to c_32_to_128 loop
          if uut=c_32_to_64 or uut=c_32_to_128 then
            random_traffic(uut, 40, 24, 2, 2, always);
            send_burst(uut, true, 256, 2, true);
            send_burst(uut, false, 256, 2, true);
          end if;
        end loop;
        wait_all_done(c_32_to_64);
        wait_all_done(c_32_to_128);

      elsif run("upsize_passes_other_bursts_through") then
        -- 32 to 64 and 32 to 128 bit: bursts that may not be modified (AxCACHE(1)=0) and bursts
        -- of 8 and 16 bit beats go through with their size and length, in the right byte lanes
        for uut in c_32_to_64 to c_32_to_128 loop
          if uut=c_32_to_64 or uut=c_32_to_128 then
            random_traffic(uut, 30, 24, 2, 2, never);
            random_traffic(uut, 30, 24, 0, 1, sometimes);
            send_burst(uut, true, 256, 2, false);
            send_burst(uut, false, 256, 2, false);
          end if;
        end loop;
        wait_all_done(c_32_to_64);
        wait_all_done(c_32_to_128);

      elsif run("downsize_splits_wide_beats") then
        -- 64 to 32 bit: a 64 bit beat becomes two 32 bit beats. Bursts of more than 128 beats
        -- leave as two bursts, and the worker side gets a single response.
        random_traffic(c_64_to_32, 40, 24, 3, 3, sometimes);
        send_burst(c_64_to_32, true, 128, 3, true);
        send_burst(c_64_to_32, false, 128, 3, true);
        send_burst(c_64_to_32, true, 129, 3, true);
        send_burst(c_64_to_32, false, 129, 3, false);
        send_burst(c_64_to_32, true, 256, 3, false);
        send_burst(c_64_to_32, false, 256, 3, true);
        wait_all_done(c_64_to_32);

      elsif run("downsize_passes_narrow_bursts_through") then
        -- 64 to 32 bit: bursts of 8, 16 and 32 bit beats fit the narrow bus as they are
        random_traffic(c_64_to_32, 60, 24, 0, 2, sometimes);
        send_burst(c_64_to_32, true, 256, 2, true);
        send_burst(c_64_to_32, false, 256, 2, true);
        wait_all_done(c_64_to_32);

      elsif run("same_width_passes_bursts_through") then
        -- 64 to 64 bit: nothing to convert
        random_traffic(c_64_to_64, 60, 24, 0, 3, sometimes);
        send_burst(c_64_to_64, true, 256, 3, true);
        send_burst(c_64_to_64, false, 256, 3, true);
        wait_all_done(c_64_to_64);

      elsif run("back_pressure") then
        -- The controller side stalls every channel most of the time, and the worker side takes
        -- a response only now and then: no beat may be lost or repeated in any instance
        ready_percent <= 10;
        for uut in 0 to c_num_uuts-1 loop
          set_address_stall_probability(net, write_slaves(uut), 0.8);
          set_data_stall_probability(net, write_slaves(uut), 0.8);
          set_write_response_stall_probability(net, write_slaves(uut), 0.8);
          set_address_stall_probability(net, read_slaves(uut), 0.8);
          set_data_stall_probability(net, read_slaves(uut), 0.8);
        end loop;
        for uut in 0 to c_num_uuts-1 loop
          random_traffic(uut, 24, 12, 0, f_log2(c_worker_bytes(uut)), sometimes);
        end loop;
        for uut in 0 to c_num_uuts-1 loop
          wait_all_done(uut);
          check(ctrl_aw_stalled(uut) > 0, "the write address channel of instance " & to_string(uut) & " was never stalled");
          check(ctrl_w_stalled(uut) > 0, "the write data channel of instance " & to_string(uut) & " was never stalled");
          check(ctrl_ar_stalled(uut) > 0, "the read address channel of instance " & to_string(uut) & " was never stalled");
          check(worker_b_stalled(uut) > 0, "the write response channel of instance " & to_string(uut) & " was never stalled");
          check(worker_r_stalled(uut) > 0, "the read data channel of instance " & to_string(uut) & " was never stalled");
        end loop;

      elsif run("error_responses") then
        -- BRESP and RRESP of the controller side come back to the worker side: SLVERR, then
        -- DECERR, also for a burst that is split in two on the controller side
        for code in 2 to 3 loop
          resp_override <= std_logic_vector(to_unsigned(code, 2));
          for uut in 0 to c_num_uuts-1 loop
            random_traffic(uut, 12, 8, 0, f_log2(c_worker_bytes(uut)), sometimes, false, std_logic_vector(to_unsigned(code, 2)));
          end loop;
          send_burst(c_64_to_32, true, 200, 3, true, false, std_logic_vector(to_unsigned(code, 2)));
          send_burst(c_64_to_32, false, 200, 3, true, false, std_logic_vector(to_unsigned(code, 2)));
          for uut in 0 to c_num_uuts-1 loop
            wait_all_done(uut);
          end loop;
        end loop;

      elsif run("reset_between_bursts") then
        -- i_reset silences every valid and ready output of the adapter, and it works afterwards
        for uut in 0 to c_num_uuts-1 loop
          random_traffic(uut, 8, 8, 0, f_log2(c_worker_bytes(uut)), sometimes);
        end loop;
        for uut in 0 to c_num_uuts-1 loop
          wait_all_done(uut);
        end loop;
        reset <= '1';
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        for cycle in 1 to 20 loop
          wait until rising_edge(clk);
          check_equal(outputs_active, std_logic_vector'("0000"), "valid and ready outputs of the adapters during reset");
        end loop;
        apply_reset;
        for uut in 0 to c_num_uuts-1 loop
          random_traffic(uut, 8, 8, 0, f_log2(c_worker_bytes(uut)), sometimes);
        end loop;
        for uut in 0 to c_num_uuts-1 loop
          wait_all_done(uut);
        end loop;

      elsif run("narrow_bursts_at_unaligned_addresses") then
        -- A burst that is narrower than the data bus of the controller side when it leaves, and
        -- that starts in the middle of a data word of that bus (a burst of 32 bit beats at 0x...4
        -- that may not be modified, to a 64 bit bus). The byte lanes of a narrow beat follow from
        -- the address: it must reach the controller side unchanged, and the data must be written
        -- to and read from the bytes that the worker side addressed.
        random_traffic(c_32_to_64, 10, 8, 2, 2, never, true);
        random_traffic(c_32_to_64, 10, 8, 0, 1, sometimes, true);
        random_traffic(c_64_to_32, 10, 8, 0, 1, sometimes, true);
        random_traffic(c_64_to_64, 10, 8, 0, 2, sometimes, true);
        random_traffic(c_32_to_128, 10, 8, 0, 2, never, true);
        for uut in 0 to c_num_uuts-1 loop
          wait_all_done(uut);
        end loop;
      end if;
    end loop;

    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  uut_gen : for idx in 0 to c_num_uuts-1 generate
    constant c_worker_width : integer := 8*c_worker_bytes(idx);
    constant c_ctrl_width   : integer := 8*c_ctrl_bytes(idx);
    signal worker_c_to_w : t_axi_mm_full_c_to_w(awaddr(c_addr_width-1 downto 0), awid(c_id_width-1 downto 0), wdata(c_worker_width-1 downto 0), wstrb(c_worker_bytes(idx)-1 downto 0), araddr(c_addr_width-1 downto 0), arid(c_id_width-1 downto 0));
    signal worker_w_to_c : t_axi_mm_full_w_to_c(bid(c_id_width-1 downto 0), rdata(c_worker_width-1 downto 0), rid(c_id_width-1 downto 0));
    signal ctrl_c_to_w   : t_axi_mm_full_c_to_w(awaddr(c_addr_width-1 downto 0), awid(c_id_width-1 downto 0), wdata(c_ctrl_width-1 downto 0), wstrb(c_ctrl_bytes(idx)-1 downto 0), araddr(c_addr_width-1 downto 0), arid(c_id_width-1 downto 0));
    signal ctrl_w_to_c   : t_axi_mm_full_w_to_c(bid(c_id_width-1 downto 0), rdata(c_ctrl_width-1 downto 0), rid(c_id_width-1 downto 0));
    signal slave_bresp   : std_logic_vector(1 downto 0);
    signal slave_rresp   : std_logic_vector(1 downto 0);
    signal slave_bid     : std_logic_vector(c_id_width-1 downto 0);
    signal slave_rid     : std_logic_vector(c_id_width-1 downto 0);
    signal awid_slv   : std_logic_vector(ctrl_c_to_w.awid'range);
    signal awaddr_slv : std_logic_vector(ctrl_c_to_w.awaddr'range);
    signal awlen_slv  : std_logic_vector(ctrl_c_to_w.awlen'range);
    signal awsize_slv : std_logic_vector(ctrl_c_to_w.awsize'range);
    signal arid_slv   : std_logic_vector(ctrl_c_to_w.arid'range);
    signal araddr_slv : std_logic_vector(ctrl_c_to_w.araddr'range);
    signal arlen_slv  : std_logic_vector(ctrl_c_to_w.arlen'range);
    signal arsize_slv : std_logic_vector(ctrl_c_to_w.arsize'range);
  begin
    -- The memory models have unconstrained ports, which cannot take a type conversion
    -- in the port map, so the record fields go through these signals
    awid_slv   <= std_logic_vector(ctrl_c_to_w.awid);
    awaddr_slv <= std_logic_vector(ctrl_c_to_w.awaddr);
    awlen_slv  <= std_logic_vector(ctrl_c_to_w.awlen);
    awsize_slv <= std_logic_vector(ctrl_c_to_w.awsize);
    arid_slv   <= std_logic_vector(ctrl_c_to_w.arid);
    araddr_slv <= std_logic_vector(ctrl_c_to_w.araddr);
    arlen_slv  <= std_logic_vector(ctrl_c_to_w.arlen);
    arsize_slv <= std_logic_vector(ctrl_c_to_w.arsize);


    ----------------------------------------------------------------------------
    -- Worker side: a process for each channel
    ----------------------------------------------------------------------------
    aw_channel : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(runner_cfg, "aw" & to_string(idx)));
      worker_c_to_w.awvalid <= '0';
      loop
        wait until rising_edge(clk);
        if reset='0' and not is_empty(aw_queue(idx)) and rnd.RandInt(0, 3)/=0 then
          worker_c_to_w.awid    <= to_unsigned(pop_integer(aw_queue(idx)), c_id_width);
          worker_c_to_w.awaddr  <= to_unsigned(pop_integer(aw_queue(idx)), c_addr_width);
          worker_c_to_w.awlen   <= to_unsigned(pop_integer(aw_queue(idx)), 8);
          worker_c_to_w.awsize  <= to_unsigned(pop_integer(aw_queue(idx)), 3);
          worker_c_to_w.awlock  <= '1' when pop_integer(aw_queue(idx))=1 else '0';
          worker_c_to_w.awcache <= std_logic_vector(to_unsigned(pop_integer(aw_queue(idx)), 4));
          worker_c_to_w.awprot  <= std_logic_vector(to_unsigned(pop_integer(aw_queue(idx)), 3));
          worker_c_to_w.awqos   <= std_logic_vector(to_unsigned(pop_integer(aw_queue(idx)), 4));
          worker_c_to_w.awburst <= "01"; -- INCR
          worker_c_to_w.awvalid <= '1';
          wait until rising_edge(clk) and worker_w_to_c.awready='1';
          worker_c_to_w.awvalid <= '0';
        end if;
      end loop;
    end process aw_channel;

    w_channel : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(runner_cfg, "w" & to_string(idx)));
      worker_c_to_w.wvalid <= '0';
      loop
        wait until rising_edge(clk);
        if reset='0' and not is_empty(w_queue(idx)) and rnd.RandInt(0, 7)/=0 then
          worker_c_to_w.wdata  <= pop_std_ulogic_vector(w_queue(idx));
          worker_c_to_w.wstrb  <= pop_std_ulogic_vector(w_queue(idx));
          worker_c_to_w.wlast  <= '1' when pop_boolean(w_queue(idx)) else '0';
          worker_c_to_w.wvalid <= '1';
          wait until rising_edge(clk) and worker_w_to_c.wready='1';
          worker_c_to_w.wvalid <= '0';
        end if;
      end loop;
    end process w_channel;

    b_channel : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(runner_cfg, "b" & to_string(idx)));
      worker_c_to_w.bready <= '0';
      loop
        wait until rising_edge(clk);
        if worker_w_to_c.bvalid='1' and worker_c_to_w.bready='1' then
          if is_empty(b_queue(idx)) then
            check_failed("write response without a write, instance " & to_string(idx));
          else
            check_equal(worker_w_to_c.bid, pop_integer(b_queue(idx)), "BID, instance " & to_string(idx));
            check_equal(worker_w_to_c.bresp, pop_std_ulogic_vector(b_queue(idx)), "BRESP, instance " & to_string(idx));
            b_done(idx) <= b_done(idx) + 1;
          end if;
        end if;
        worker_c_to_w.bready <= '1' when rnd.RandInt(0, 99) < ready_percent else '0';
      end loop;
    end process b_channel;

    ar_channel : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(runner_cfg, "ar" & to_string(idx)));
      worker_c_to_w.arvalid <= '0';
      loop
        wait until rising_edge(clk);
        if reset='0' and not is_empty(ar_queue(idx)) and rnd.RandInt(0, 3)/=0 then
          worker_c_to_w.arid    <= to_unsigned(pop_integer(ar_queue(idx)), c_id_width);
          worker_c_to_w.araddr  <= to_unsigned(pop_integer(ar_queue(idx)), c_addr_width);
          worker_c_to_w.arlen   <= to_unsigned(pop_integer(ar_queue(idx)), 8);
          worker_c_to_w.arsize  <= to_unsigned(pop_integer(ar_queue(idx)), 3);
          worker_c_to_w.arlock  <= '1' when pop_integer(ar_queue(idx))=1 else '0';
          worker_c_to_w.arcache <= std_logic_vector(to_unsigned(pop_integer(ar_queue(idx)), 4));
          worker_c_to_w.arprot  <= std_logic_vector(to_unsigned(pop_integer(ar_queue(idx)), 3));
          worker_c_to_w.arqos   <= std_logic_vector(to_unsigned(pop_integer(ar_queue(idx)), 4));
          worker_c_to_w.arburst <= "01"; -- INCR
          worker_c_to_w.arvalid <= '1';
          wait until rising_edge(clk) and worker_w_to_c.arready='1';
          worker_c_to_w.arvalid <= '0';
        end if;
      end loop;
    end process ar_channel;

    r_channel : process
      variable rnd  : RandomPType;
      variable data : std_logic_vector(c_worker_width-1 downto 0);
      variable mask : std_logic_vector(c_worker_width-1 downto 0);
    begin
      rnd.InitSeed(get_string_seed(runner_cfg, "r" & to_string(idx)));
      worker_c_to_w.rready <= '0';
      loop
        wait until rising_edge(clk);
        if worker_w_to_c.rvalid='1' and worker_c_to_w.rready='1' then
          if is_empty(r_queue(idx)) then
            check_failed("read data without a read, instance " & to_string(idx));
          else
            check_equal(worker_w_to_c.rid, pop_integer(r_queue(idx)), "RID, instance " & to_string(idx));
            data := pop_std_ulogic_vector(r_queue(idx));
            mask := pop_std_ulogic_vector(r_queue(idx));
            -- only the byte lanes of this beat count
            check_equal(worker_w_to_c.rdata and mask, data and mask, "RDATA, instance " & to_string(idx));
            check_equal(worker_w_to_c.rresp, pop_std_ulogic_vector(r_queue(idx)), "RRESP, instance " & to_string(idx));
            check_equal(worker_w_to_c.rlast='1', pop_boolean(r_queue(idx)), "RLAST, instance " & to_string(idx));
            r_done(idx) <= r_done(idx) + 1;
          end if;
        end if;
        worker_c_to_w.rready <= '1' when rnd.RandInt(0, 99) < ready_percent else '0';
      end loop;
    end process r_channel;

    ----------------------------------------------------------------------------
    -- The width adapter
    ----------------------------------------------------------------------------
    uut : entity siriushdl.aximm_adapter_1_0
      generic map (
        g_data_width_out      => c_ctrl_width)
      port map (
        i_clk                 => clk,
        i_reset               => reset,
        i_worker_aximm_c_to_w => worker_c_to_w,
        o_worker_aximm_w_to_c => worker_w_to_c,
        o_ctrl_aximm_c_to_w   => ctrl_c_to_w,
        i_ctrl_aximm_w_to_c   => ctrl_w_to_c);

    outputs_active(idx) <= worker_w_to_c.awready or worker_w_to_c.wready or worker_w_to_c.bvalid or
                           worker_w_to_c.arready or worker_w_to_c.rvalid or
                           ctrl_c_to_w.awvalid or ctrl_c_to_w.wvalid or ctrl_c_to_w.bready or
                           ctrl_c_to_w.arvalid or ctrl_c_to_w.rready;

    ----------------------------------------------------------------------------
    -- Controller side: VUnit AXI slaves on a memory model
    ----------------------------------------------------------------------------
    write_slave_inst : entity vunit_lib.axi_write_slave
      generic map (axi_slave => write_slaves(idx))
      port map (
        aclk          => clk,
        awvalid       => ctrl_c_to_w.awvalid,
        awready       => ctrl_w_to_c.awready,
        awid          => awid_slv,
        awaddr        => awaddr_slv,
        awlen         => awlen_slv,
        awsize        => awsize_slv,
        awburst       => ctrl_c_to_w.awburst,
        wvalid        => ctrl_c_to_w.wvalid,
        wready        => ctrl_w_to_c.wready,
        wdata         => ctrl_c_to_w.wdata,
        wstrb         => ctrl_c_to_w.wstrb,
        wlast         => ctrl_c_to_w.wlast,
        bvalid        => ctrl_w_to_c.bvalid,
        bready        => ctrl_c_to_w.bready,
        bid           => slave_bid,
        bresp         => slave_bresp);

    read_slave_inst : entity vunit_lib.axi_read_slave
      generic map (axi_slave => read_slaves(idx))
      port map (
        aclk          => clk,
        arvalid       => ctrl_c_to_w.arvalid,
        arready       => ctrl_w_to_c.arready,
        arid          => arid_slv,
        araddr        => araddr_slv,
        arlen         => arlen_slv,
        arsize        => arsize_slv,
        arburst       => ctrl_c_to_w.arburst,
        rvalid        => ctrl_w_to_c.rvalid,
        rready        => ctrl_c_to_w.rready,
        rid           => slave_rid,
        rdata         => ctrl_w_to_c.rdata,
        rresp         => slave_rresp,
        rlast         => ctrl_w_to_c.rlast);

    -- The VUnit slaves always answer OKAY: a test turns that into an error response here
    ctrl_w_to_c.bid   <= unsigned(slave_bid);
    ctrl_w_to_c.rid   <= unsigned(slave_rid);
    ctrl_w_to_c.bresp <= slave_bresp or resp_override;
    ctrl_w_to_c.rresp <= slave_rresp or resp_override;

    -- Every address beat on the controller side against the model of the adapter in the main
    -- process, and the cycles in which a channel was held back
    ctrl_monitor : process (clk)
    begin
      if rising_edge(clk) then
        if ctrl_c_to_w.awvalid='1' and ctrl_w_to_c.awready='1' then
          if is_empty(ctrl_aw_queue(idx)) then
            check_failed("write address beat on the controller side that was not expected, instance " & to_string(idx));
          else
            check_equal(ctrl_c_to_w.awid, pop_integer(ctrl_aw_queue(idx)), "AWID, instance " & to_string(idx));
            check_equal(ctrl_c_to_w.awaddr, pop_integer(ctrl_aw_queue(idx)), "AWADDR, instance " & to_string(idx));
            check_equal(ctrl_c_to_w.awlen, pop_integer(ctrl_aw_queue(idx)), "AWLEN, instance " & to_string(idx));
            check_equal(ctrl_c_to_w.awsize, pop_integer(ctrl_aw_queue(idx)), "AWSIZE, instance " & to_string(idx));
            check_equal(ctrl_c_to_w.awlock, pop_integer(ctrl_aw_queue(idx))=1, "AWLOCK, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w.awcache), pop_integer(ctrl_aw_queue(idx)), "AWCACHE, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w.awprot), pop_integer(ctrl_aw_queue(idx)), "AWPROT, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w.awqos), pop_integer(ctrl_aw_queue(idx)), "AWQOS, instance " & to_string(idx));
            check_equal(ctrl_c_to_w.awburst, std_logic_vector'("01"), "AWBURST, instance " & to_string(idx));
          end if;
        end if;
        if ctrl_c_to_w.arvalid='1' and ctrl_w_to_c.arready='1' then
          if is_empty(ctrl_ar_queue(idx)) then
            check_failed("read address beat on the controller side that was not expected, instance " & to_string(idx));
          else
            check_equal(ctrl_c_to_w.arid, pop_integer(ctrl_ar_queue(idx)), "ARID, instance " & to_string(idx));
            check_equal(ctrl_c_to_w.araddr, pop_integer(ctrl_ar_queue(idx)), "ARADDR, instance " & to_string(idx));
            check_equal(ctrl_c_to_w.arlen, pop_integer(ctrl_ar_queue(idx)), "ARLEN, instance " & to_string(idx));
            check_equal(ctrl_c_to_w.arsize, pop_integer(ctrl_ar_queue(idx)), "ARSIZE, instance " & to_string(idx));
            check_equal(ctrl_c_to_w.arlock, pop_integer(ctrl_ar_queue(idx))=1, "ARLOCK, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w.arcache), pop_integer(ctrl_ar_queue(idx)), "ARCACHE, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w.arprot), pop_integer(ctrl_ar_queue(idx)), "ARPROT, instance " & to_string(idx));
            check_equal(unsigned(ctrl_c_to_w.arqos), pop_integer(ctrl_ar_queue(idx)), "ARQOS, instance " & to_string(idx));
            check_equal(ctrl_c_to_w.arburst, std_logic_vector'("01"), "ARBURST, instance " & to_string(idx));
          end if;
        end if;
        if reset='0' then
          if ctrl_c_to_w.awvalid='1' and ctrl_w_to_c.awready='0' then
            ctrl_aw_stalled(idx) <= ctrl_aw_stalled(idx) + 1;
          end if;
          if ctrl_c_to_w.wvalid='1' and ctrl_w_to_c.wready='0' then
            ctrl_w_stalled(idx) <= ctrl_w_stalled(idx) + 1;
          end if;
          if ctrl_c_to_w.arvalid='1' and ctrl_w_to_c.arready='0' then
            ctrl_ar_stalled(idx) <= ctrl_ar_stalled(idx) + 1;
          end if;
          if ctrl_w_to_c.rvalid='1' and ctrl_c_to_w.rready='0' then
            ctrl_r_stalled(idx) <= ctrl_r_stalled(idx) + 1;
          end if;
          if worker_w_to_c.bvalid='1' and worker_c_to_w.bready='0' then
            worker_b_stalled(idx) <= worker_b_stalled(idx) + 1;
          end if;
          if worker_w_to_c.rvalid='1' and worker_c_to_w.rready='0' then
            worker_r_stalled(idx) <= worker_r_stalled(idx) + 1;
          end if;
        end if;
      end if;
    end process ctrl_monitor;

  end generate uut_gen;

end architecture tb_aximm_adapter_1_0_arch;
