--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--
--------------------------------------------------------------------------------
--
-- Unit name:  tb_axis_to_aximm_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: VUnit testbench for axis_to_aximm_1_0, which writes an AXI stream to
--   an AXI4 memory mapped bus under control of AXI4-Lite registers on a clock of their
--   own (a wrapper of axis2mm_1_0 and of axilmm_cc_1_0). Two instances are tested:
--     0 : the default generics, 64 bit stream data, AXI clock faster than the
--         register clock
--     1 : 32 bit addresses of which 24 are used, a 4 bit ID of 9, lengths of up to
--         2**16 bytes, 32 bit stream data, AXI clock slower than the register clock
--   Registers: the VUnit axi_lite_master. Stream: the VUnit axi_stream_master.
--   Memory mapped side: the VUnit axi_write_slave on a memory model, with stalls on
--   every channel and a random response latency. Bytes that are not meant to be
--   written are write protected. Monitors check every address beat (ID, size, burst
--   type, address) and every data beat (data in the order of the stream, strobes).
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
use siriushdl.axis_to_aximm_cheby_1_0_consts_pkg.all;

library osvvm;
use osvvm.RandomPkg.all;

entity tb_axis_to_aximm_1_0 is
  generic (runner_cfg : string);
end entity tb_axis_to_aximm_1_0;

architecture tb_axis_to_aximm_1_0_arch of tb_axis_to_aximm_1_0 is
constant c_num_uuts     : integer := 2;
constant c_tuser_width  : integer := 4;
constant c_memory_bytes : integer := 2**20;
constant c_memory_bits  : integer := 20;   -- address bits that go to the memory model
constant c_lgfifo       : integer := 9;    -- the FIFO of the design holds 2**9 words

type t_count_array is array (0 to c_num_uuts-1) of natural;
type t_time_array is array (0 to c_num_uuts-1) of time;
type t_queue_array is array (0 to c_num_uuts-1) of queue_t;
type t_memory_array is array (0 to c_num_uuts-1) of memory_t;
type t_axi_slave_array is array (0 to c_num_uuts-1) of axi_slave_t;
type t_bus_master_array is array (0 to c_num_uuts-1) of bus_master_t;
type t_stream_master_array is array (0 to c_num_uuts-1) of axi_stream_master_t;
type t_address_array is array (0 to c_num_uuts-1) of unsigned(63 downto 0);

-- The two instances
constant c_data_bytes       : t_count_array := (8, 4);   -- stream and memory mapped data word
constant c_axi_addr_width   : t_count_array := (64, 32); -- g_axi_addr_width
constant c_ddr_addr_width   : t_count_array := (33, 24); -- g_ddr_addr_width
constant c_axi_id_width     : t_count_array := (8, 4);   -- g_axi_id_width
constant c_axi_id           : t_count_array := (0, 9);   -- g_axi_id
constant c_max_bytes_log2   : t_count_array := (33, 16); -- g_max_write_bytes_log2
constant c_axi_half_period  : t_time_array := (3.7 ns, 8.3 ns); -- the register clock is 100 MHz

-- Register addresses and bits of CMD_CONTROL
constant c_control      : natural := C_AXIS_TO_AXIMM_CMD_CONTROL_ADDR;
constant c_addr_lo      : natural := C_AXIS_TO_AXIMM_CMD_ADDR_ADDR;
constant c_addr_hi      : natural := C_AXIS_TO_AXIMM_CMD_ADDR_ADDR + 4;
constant c_len_lo       : natural := C_AXIS_TO_AXIMM_CMD_LEN_ADDR;
constant c_len_hi       : natural := C_AXIS_TO_AXIMM_CMD_LEN_ADDR + 4;
constant c_busy         : natural := C_AXIS_TO_AXIMM_CMD_CONTROL_R_BUSY_OFFSET;
constant c_err          : natural := C_AXIS_TO_AXIMM_CMD_CONTROL_R_ERR_OFFSET;
constant c_complete     : natural := C_AXIS_TO_AXIMM_CMD_CONTROL_R_COMPLETE_OFFSET;
constant c_continuous   : natural := C_AXIS_TO_AXIMM_CMD_CONTROL_R_CONTINUOUS_OFFSET;
constant c_increment_n  : natural := C_AXIS_TO_AXIMM_CMD_CONTROL_R_INCREMENT_N_OFFSET;
constant c_not_syncd    : natural := C_AXIS_TO_AXIMM_CMD_CONTROL_TLAST_SYNCD_N_OFFSET;
constant c_decode_error : natural := C_AXIS_TO_AXIMM_CMD_CONTROL_DECODE_ERROR_OFFSET;
constant c_slave_error  : natural := C_AXIS_TO_AXIMM_CMD_CONTROL_SLAVE_ERROR_OFFSET;
constant c_overflow     : natural := C_AXIS_TO_AXIMM_CMD_CONTROL_OVERFLOW_ERROR_OFFSET;
constant c_aborting     : natural := C_AXIS_TO_AXIMM_CMD_CONTROL_ABORT_IN_PROGRESS_OFFSET;
-- CMD_CONTROL at rest: the read only LGFIFO_SIZE field, everything else 0
constant c_control_idle : std_logic_vector(31 downto 0) := std_logic_vector(to_unsigned(c_lgfifo * 2**C_AXIS_TO_AXIMM_CMD_CONTROL_LGFIFO_SIZE_OFFSET, 32));
constant c_abort_key    : std_logic_vector(31 downto 0) := x"26000000";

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

impure function f_new_buses return t_bus_master_array is
  variable buses : t_bus_master_array;
begin
  for idx in buses'range loop
    buses(idx) := new_bus(data_length => 32, address_length => 32);
  end loop;
  return buses;
end function f_new_buses;
constant axil_bus : t_bus_master_array := f_new_buses;

impure function f_new_stream_masters return t_stream_master_array is
  variable masters : t_stream_master_array;
begin
  for idx in masters'range loop
    masters(idx) := new_axi_stream_master(data_length => 8*c_data_bytes(idx), id_length => 1, dest_length => 1, user_length => c_tuser_width);
  end loop;
  return masters;
end function f_new_stream_masters;
constant stream_master : t_stream_master_array := f_new_stream_masters;

function f_axi_id(idx : natural) return std_logic_vector is
begin
  return std_logic_vector(to_unsigned(c_axi_id(idx), c_axi_id_width(idx)));
end function f_axi_id;

constant w_expected       : t_queue_array := f_new_queues; -- stream words that must show up as write data, in this order

signal test_done          : std_logic := '0';
signal axil_clk           : std_logic := '0';
signal axil_reset         : std_logic := '1';
signal axi_reset          : std_logic_vector(0 to c_num_uuts-1) := (others => '1');
signal write_finished     : std_logic_vector(0 to c_num_uuts-1);
signal resp_override      : std_logic_vector(1 downto 0) := "00"; -- OR'ed into the write responses of the slaves

-- Set by the main process ahead of a transfer: what the address beats must look like
signal expected_base      : t_address_array := (others => (others => '0')); -- address of the first word
signal aw_beats_at_start  : t_count_array := (others => 0);                 -- value of aw_beats when the transfer starts
signal expect_fixed       : std_logic_vector(0 to c_num_uuts-1) := (others => '0'); -- '1': every burst goes to expected_base

-- Counted by the monitors
signal aw_beats           : t_count_array := (others => 0); -- data beats announced by the address beats so far
signal w_beats            : t_count_array := (others => 0); -- data beats with all strobes set
signal w_unwritten        : t_count_array := (others => 0); -- data beats with no strobe set (the rest of an aborted burst)
signal finished_pulses    : t_count_array := (others => 0); -- cycles of o_aximm_write_finished
signal tready_stalled     : t_count_array := (others => 0); -- cycles in which the design held the stream back
signal w_stalled          : t_count_array := (others => 0); -- cycles in which the slave held the write data back

begin

  test_runner_watchdog(runner, 50 ms);

  axil_clk_gen : process
  begin
    axil_clk <= '0';
    wait for 5 ns;
    axil_clk <= '1';
    wait for 5 ns;
    if test_done='1' then
      wait;
    end if;
  end process axil_clk_gen;

  main : process
    variable rnd              : RandomPType;
    variable buf              : buffer_t;
    variable data             : std_logic_vector(31 downto 0); -- the last value that was read from a register
    variable control          : std_logic_vector(31 downto 0);
    variable w_beats_before   : t_count_array;
    variable unwritten_before : t_count_array;
    variable finished_before  : t_count_array;
    -- where the next stored word of the stream must land in the memory model; -1: not known
    variable memory_address   : integer := -1;

    procedure reg_write(uut : natural; address : natural; value : std_logic_vector(31 downto 0); strobe : std_logic_vector(3 downto 0) := "1111") is
    begin
      write_axi_lite(net, axil_bus(uut), std_logic_vector(to_unsigned(address, 32)), value, axi_resp_okay, strobe);
      wait_until_idle(net, axil_bus(uut));
    end procedure reg_write;

    procedure reg_read(uut : natural; address : natural; variable value : out std_logic_vector(31 downto 0)) is
      variable result : std_logic_vector(31 downto 0);
    begin
      read_axi_lite(net, axil_bus(uut), std_logic_vector(to_unsigned(address, 32)), axi_resp_okay, result);
      value := result;
    end procedure reg_read;

    procedure reg_check(uut : natural; address : natural; expected : std_logic_vector(31 downto 0); msg : string) is
    begin
      check_axi_lite(net, axil_bus(uut), std_logic_vector(to_unsigned(address, 32)), axi_resp_okay, expected, msg & ", instance " & to_string(uut));
    end procedure reg_check;

    procedure wait_axi_cycles(uut : natural; cycles : positive) is
    begin
      wait for cycles * 2 * c_axi_half_period(uut);
    end procedure wait_axi_cycles;

    -- Poll CMD_CONTROL until r_busy has the wanted value
    procedure wait_busy(uut : natural; busy : std_logic) is
    begin
      for attempt in 1 to 20000 loop
        reg_read(uut, c_control, data);
        if data(c_busy)=busy then
          return;
        end if;
      end loop;
      check_failed("r_busy of instance " & to_string(uut) & " never became " & to_string(busy));
    end procedure wait_busy;

    -- Set the address and the length of the next transfer, and tell the monitors what to expect
    procedure program(uut : natural; address : unsigned(63 downto 0); words : natural; fixed : boolean := false) is
      constant length : unsigned(63 downto 0) := to_unsigned(words, 61) & "000";
    begin
      reg_write(uut, c_addr_lo, std_logic_vector(address(31 downto 0)));
      reg_write(uut, c_addr_hi, std_logic_vector(address(63 downto 32)));
      if c_data_bytes(uut)=8 then
        reg_write(uut, c_len_lo, std_logic_vector(length(31 downto 0)));
        reg_write(uut, c_len_hi, std_logic_vector(length(63 downto 32)));
      else
        reg_write(uut, c_len_lo, std_logic_vector(length(32 downto 1)));
        reg_write(uut, c_len_hi, std_logic_vector(length(63 downto 32)));
      end if;
      expected_base(uut)     <= address;
      aw_beats_at_start(uut) <= aw_beats(uut);
      expect_fixed(uut)      <= '1' when fixed else '0';
      memory_address         := to_integer(address(c_memory_bits-1 downto 0));
      w_beats_before(uut)    := w_beats(uut);
      unwritten_before(uut)  := w_unwritten(uut);
      finished_before(uut)   := finished_pulses(uut);
      wait until rising_edge(axil_clk);
    end procedure program;

    -- Write CMD_CONTROL to start the transfer, and wait until the design says that it is busy:
    -- stream data that arrives before that is thrown away
    procedure start(uut : natural; control : std_logic_vector(31 downto 0) := x"80000000") is
    begin
      reg_write(uut, c_control, control);
      wait_busy(uut, '1');
    end procedure start;

    -- Let the design write the bytes of these words, without saying what they must be
    procedure allow_writes(uut : natural; address : unsigned(63 downto 0); words : natural) is
    begin
      for byte in 0 to words*c_data_bytes(uut)-1 loop
        set_permissions(memories(uut), to_integer(address(c_memory_bits-1 downto 0)) + byte, read_and_write);
      end loop;
    end procedure allow_writes;

    -- One packet of random words on the stream.
    --   last    : end the packet with TLAST
    --   stored  : the design is expected to write these words to the memory mapped bus
    --   in_memory : ... and they must end up at consecutive addresses in the memory model
    --   gap_percent : how often a word is followed by idle cycles of the stream
    procedure send_packet(uut : natural; words : positive; last : boolean := true; stored : boolean := true;
                          in_memory : boolean := true; gap_percent : natural := 0) is
      constant bytes : natural := c_data_bytes(uut);
      variable word  : std_logic_vector(8*bytes-1 downto 0);
      variable tlast : std_logic;
    begin
      for index in 1 to words loop
        word  := rnd.RandSlv(8*bytes);
        tlast := '1' when last and index=words else '0';
        if stored then
          push_std_ulogic_vector(w_expected(uut), word);
          if in_memory then
            for byte in 0 to bytes-1 loop
              set_permissions(memories(uut), memory_address+byte, read_and_write);
              set_expected_byte(memories(uut), memory_address+byte, to_integer(unsigned(word(8*byte+7 downto 8*byte))));
            end loop;
            memory_address := memory_address + bytes;
          end if;
        end if;
        push_axi_stream(net, stream_master(uut), word, tlast => tlast, tid => "0", tdest => "0", tuser => rnd.RandSlv(c_tuser_width));
        if rnd.RandInt(0, 99) < gap_percent then
          wait_until_idle(net, as_sync(stream_master(uut)));
          wait_axi_cycles(uut, rnd.RandInt(1, 6));
        end if;
      end loop;
      wait_until_idle(net, as_sync(stream_master(uut)));
    end procedure send_packet;

    -- words words, in packets of 1 to max_packet words
    procedure send_words(uut : natural; words : natural; max_packet : positive := 64; in_memory : boolean := true; gap_percent : natural := 0) is
      variable remaining : natural := words;
      variable packet    : natural;
    begin
      while remaining > 0 loop
        packet := minimum(remaining, rnd.RandInt(1, max_packet));
        send_packet(uut, packet, true, true, in_memory, gap_percent);
        remaining := remaining - packet;
      end loop;
    end procedure send_words;

    -- Wait for the end of a transfer that is expected to write words words without an error.
    -- more_to_come: the stream holds words for a later transfer
    procedure wait_transfer_done(uut : natural; words : natural; more_to_come : boolean := false) is
    begin
      wait_busy(uut, '0');
      wait_axi_cycles(uut, 4);
      check_equal(data(c_complete), '1', "r_complete after the transfer, instance " & to_string(uut));
      check_equal(data(c_err), '0', "r_err after the transfer, instance " & to_string(uut));
      check_equal(data(c_decode_error downto c_overflow), std_logic_vector'("000"), "error code after the transfer, instance " & to_string(uut));
      check_equal(aw_beats(uut) - aw_beats_at_start(uut), words, "data beats announced on the write address channel, instance " & to_string(uut));
      check_equal(w_beats(uut) - w_beats_before(uut), words, "write data beats, instance " & to_string(uut));
      check_equal(w_unwritten(uut) - unwritten_before(uut), 0, "write data beats without strobes, instance " & to_string(uut));
      check_equal(finished_pulses(uut) - finished_before(uut), 1, "cycles of o_aximm_write_finished, instance " & to_string(uut));
      if not more_to_come then
        check(is_empty(w_expected(uut)), "every stream word must be written, instance " & to_string(uut));
        check_expected_was_written(memories(uut));
      end if;
    end procedure wait_transfer_done;

    -- A complete transfer in the normal mode, with all the checks
    procedure transfer(uut : natural; address : unsigned(63 downto 0); words : positive; max_packet : positive := 64; gap_percent : natural := 0) is
    begin
      program(uut, address, words);
      start(uut);
      send_words(uut, words, max_packet, true, gap_percent);
      wait_transfer_done(uut, words);
      -- the registers are back at what was programmed
      reg_check(uut, c_addr_lo, std_logic_vector(address(31 downto 0)), "CMD_ADDR low word after the transfer");
      reg_check(uut, c_addr_hi, std_logic_vector(address(63 downto 32)), "CMD_ADDR high word after the transfer");
      reg_check(uut, c_len_lo, std_logic_vector(to_unsigned(words*c_data_bytes(uut), 32)), "CMD_LEN low word after the transfer");
    end procedure transfer;

    constant c_all_ones : std_logic_vector(31 downto 0) := (others => '1');
    variable expected   : unsigned(63 downto 0);
    variable address    : unsigned(63 downto 0);
    variable words      : natural;
  begin
    test_runner_setup(runner, runner_cfg);
    -- Random stream data, packet lengths and gaps follow the seed of the test
    rnd.InitSeed(get_string_seed(runner_cfg));
    for idx in 0 to c_num_uuts-1 loop
      -- no byte may be written until the testbench says so
      buf := allocate(memories(idx), c_memory_bytes, permissions => read_only);
    end loop;
    for cycle in 1 to 20 loop
      wait until rising_edge(axil_clk);
    end loop;
    axil_reset <= '0';
    axi_reset  <= (others => '0');
    for cycle in 1 to 20 loop
      wait until rising_edge(axil_clk);
    end loop;

    while test_suite loop
      if run("registers") then
        -- The register map of the documentation, through the clock crossing
        for uut in 0 to c_num_uuts-1 loop
          reg_check(uut, c_control, c_control_idle, "CMD_CONTROL after reset: only LGFIFO_SIZE");
          reg_check(uut, C_AXIS_TO_AXIMM_RESERVED0_ADDR, x"00000000", "Reserved0");
          reg_check(uut, C_AXIS_TO_AXIMM_RESERVED1_ADDR, x"00000000", "Reserved1");
          reg_check(uut, C_AXIS_TO_AXIMM_RESERVED2_ADDR, x"00000000", "Reserved2");
          reg_check(uut, c_addr_lo, x"00000000", "CMD_ADDR low word after reset");
          reg_check(uut, c_len_lo, x"00000000", "CMD_LEN low word after reset");
          -- All ones: only the bits that the generics leave are kept. An address has
          -- g_ddr_addr_width bits, a length g_max_write_bytes_log2 bits, both in whole data words.
          reg_write(uut, c_addr_lo, c_all_ones);
          reg_write(uut, c_addr_hi, c_all_ones);
          reg_write(uut, c_len_lo, c_all_ones);
          reg_write(uut, c_len_hi, c_all_ones);
          expected := (others => '0');
          expected(c_ddr_addr_width(uut)-1 downto f_log2(c_data_bytes(uut))) := (others => '1');
          reg_check(uut, c_addr_lo, std_logic_vector(expected(31 downto 0)), "CMD_ADDR low word after all ones");
          reg_check(uut, c_addr_hi, std_logic_vector(expected(63 downto 32)), "CMD_ADDR high word after all ones");
          expected := (others => '0');
          expected(c_max_bytes_log2(uut)-1 downto f_log2(c_data_bytes(uut))) := (others => '1');
          reg_check(uut, c_len_lo, std_logic_vector(expected(31 downto 0)), "CMD_LEN low word after all ones");
          reg_check(uut, c_len_hi, std_logic_vector(expected(63 downto 32)), "CMD_LEN high word after all ones");
          -- Byte strobes: only the two low bytes change
          reg_write(uut, c_addr_lo, x"00000000");
          reg_write(uut, c_addr_lo, x"12345678", "0011");
          reg_check(uut, c_addr_lo, x"00005678", "CMD_ADDR low word after a write of two bytes");
          -- The mode bits of CMD_CONTROL
          data := c_control_idle;
          data(c_increment_n) := '1';
          reg_write(uut, c_control, data);
          reg_check(uut, c_control, data, "CMD_CONTROL with r_increment_n");
          data(c_continuous) := '1';
          reg_write(uut, c_control, data);
          reg_check(uut, c_control, data, "CMD_CONTROL with r_increment_n and r_continuous");
          reg_write(uut, c_control, x"00000000");
          reg_check(uut, c_control, c_control_idle, "CMD_CONTROL with the mode bits cleared");
          -- A start with a length of zero does nothing
          reg_write(uut, c_len_lo, x"00000000");
          reg_write(uut, c_len_hi, x"00000000");
          reg_write(uut, c_control, x"80000000");
          reg_check(uut, c_control, c_control_idle, "CMD_CONTROL after a start with CMD_LEN = 0");
          check_equal(aw_beats(uut), 0, "nothing may be written in this test");
          check_equal(finished_pulses(uut), 0, "o_aximm_write_finished in this test");
        end loop;

      elsif run("transfers") then
        -- The stream ends up in the memory, at the programmed address, in whole bursts, with the
        -- ID of the generic. 700 words do not fit one burst, and the address is not at the start
        -- of a 4 KiB page: the bursts must stop at the page boundaries. Bit 32 of the address of
        -- instance 0 shows that the high word of CMD_ADDR is used.
        transfer(0, x"0000000123008F38", 700);
        transfer(1, x"0000000000012F3C", 700);
        -- Again, somewhere else: a transfer leaves the design ready for the next one
        transfer(0, x"00000000AB040000", 1);
        transfer(1, x"0000000000040000", 1);
        transfer(0, x"00000001000207F8", 300, 7);
        transfer(1, x"0000000000020FFC", 300, 7);

      elsif run("back_pressure") then
        -- Instance 0: a slave that stalls most of the time. The FIFO of the design fills and the
        -- stream must be held back, without the loss of a word.
        set_address_stall_probability(net, write_slaves(0), 0.8);
        set_data_stall_probability(net, write_slaves(0), 0.9);
        set_write_response_stall_probability(net, write_slaves(0), 0.8);
        transfer(0, x"0000000000030000", 1500);
        check(tready_stalled(0) > 0, "the stream was never held back: the FIFO never filled");
        check(w_stalled(0) > 0, "the write data channel was never stalled");
        -- Instance 1: a stream with gaps, so that the FIFO runs empty in the middle of bursts
        transfer(1, x"0000000000030000", 600, 64, 30);

      elsif run("transfer_starts_after_tlast") then
        -- Stream data that arrives while the design is idle is thrown away, and CMD_CONTROL
        -- shows that the stream is then in the middle of a packet (tlast_syncd_n). The next
        -- transfer skips the rest of that packet and starts with the first word after TLAST.
        for uut in 0 to c_num_uuts-1 loop
          send_packet(uut, 5, last => false, stored => false);
          wait_axi_cycles(uut, 8);
          data := c_control_idle;
          data(c_not_syncd) := '1';
          reg_check(uut, c_control, data, "CMD_CONTROL in the middle of a packet");
          program(uut, x"0000000000050000", 16);
          start(uut);
          send_packet(uut, 3, last => true, stored => false); -- the end of the packet that began before the start
          send_packet(uut, 16);                               -- this one is written
          wait_transfer_done(uut, 16);
          check_equal(data(c_not_syncd), '0', "tlast_syncd_n after a transfer that ended with TLAST");
        end loop;

      elsif run("fixed_address_mode") then
        -- r_increment_n: every word goes to the same address, in FIXED bursts
        for uut in 0 to c_num_uuts-1 loop
          address := x"0000000000060100";
          program(uut, address, 100, fixed => true);
          allow_writes(uut, address, 1);
          control := x"80000000";
          control(c_increment_n) := '1';
          start(uut, control);
          send_words(uut, 100, 64, in_memory => false);
          wait_transfer_done(uut, 100);
          check_equal(data(c_increment_n), '1', "r_increment_n after the transfer");
        end loop;

      elsif run("continuous_mode") then
        -- r_continuous: the FIFO keeps the stream between transfers, and the next transfer goes
        -- on at the address where the last one stopped. 3 transfers of 200 words, one stream.
        for uut in 0 to c_num_uuts-1 loop
          address := x"0000000000070800";
          words   := 200;
          program(uut, address, words);
          control := x"80000000";
          control(c_continuous) := '1';
          for part in 0 to 2 loop
            start(uut, control);
            if part=0 then
              -- all of the first and half of the second transfer; the rest while it is busy below
              send_words(uut, 300);
            elsif part=1 then
              send_words(uut, 300);
            end if;
            wait_transfer_done(uut, words, more_to_come => part<2);
            check_equal(data(c_continuous), '1', "r_continuous after the transfer");
            expected := address + (part+1)*words*c_data_bytes(uut);
            reg_check(uut, c_addr_lo, std_logic_vector(expected(31 downto 0)), "CMD_ADDR after transfer " & to_string(part));
            -- tell the monitors about the next part
            expected_base(uut)     <= expected;
            aw_beats_at_start(uut) <= aw_beats(uut);
            w_beats_before(uut)    := w_beats(uut);
            finished_before(uut)   := finished_pulses(uut);
            wait until rising_edge(axil_clk);
          end loop;
          reg_write(uut, c_control, x"00000000"); -- leave the continuous mode
        end loop;

      elsif run("abort") then
        -- The abort key in the top byte of CMD_CONTROL ends a transfer early: the bursts that
        -- were started are finished, the design reports completion without an error, and what
        -- was written is the start of the stream. A new transfer works afterwards.
        for uut in 0 to c_num_uuts-1 loop
          address := x"0000000000080000";
          program(uut, address, 4000);
          allow_writes(uut, address, 4000);
          start(uut);
          send_words(uut, 600, 50, in_memory => false);
          wait until w_beats(uut) - w_beats_before(uut) >= 100;
          reg_write(uut, c_control, c_abort_key);
          wait_busy(uut, '0');
          wait_axi_cycles(uut, 4);
          -- Abort_in_Progress clears one clock after r_busy, and the read that saw r_busy = '0'
          -- can fall between the two
          reg_read(uut, c_control, data);
          check_equal(data(c_complete), '1', "r_complete after the abort");
          check_equal(data(c_err), '0', "r_err after the abort");
          check_equal(data(c_aborting), '0', "Abort_in_Progress once the design is idle");
          check(w_beats(uut) - w_beats_before(uut) < 4000, "the transfer must have ended early");
          check_equal(finished_pulses(uut) - finished_before(uut), 1, "cycles of o_aximm_write_finished");
          words := w_beats(uut);
          wait_axi_cycles(uut, 200);
          check_equal(w_beats(uut), words, "write data after the abort");
          flush(w_expected(uut)); -- the words that were not written
          transfer(uut, x"00000000000A0000", 100);
        end loop;

      elsif run("error_responses") then
        -- A SLVERR (instance 0) or DECERR (instance 1) response ends the transfer with r_err
        -- and the matching error code. The design refuses to start until r_err is cleared.
        for uut in 0 to c_num_uuts-1 loop
          address := x"0000000000090000";
          resp_override <= "10" when uut=0 else "11";
          program(uut, address, 600);
          allow_writes(uut, address, 600);
          start(uut);
          send_words(uut, 600, 64, in_memory => false);
          wait_busy(uut, '0');
          wait_axi_cycles(uut, 4);
          flush(w_expected(uut));
          resp_override <= "00";
          check_equal(data(c_complete), '1', "r_complete after the error");
          check_equal(data(c_err), '1', "r_err after the error");
          check_equal(data(c_slave_error), uut=0, "Slave_Error");
          check_equal(data(c_decode_error), uut=1, "Decode_Error");
          check_equal(data(c_overflow), '0', "Overflow_Error");
          check_equal(finished_pulses(uut) - finished_before(uut), 1, "cycles of o_aximm_write_finished");
          -- a start that does not clear r_err is ignored
          program(uut, address, 16);
          reg_write(uut, c_control, x"80000000");
          reg_read(uut, c_control, data);
          check_equal(data(c_busy), '0', "r_busy after a start with r_err set");
          check_equal(data(c_err), '1', "r_err is still set");
          -- writing 1 to r_err clears it and the error code
          reg_write(uut, c_control, x"40000000");
          reg_check(uut, c_control, c_control_idle, "CMD_CONTROL after r_err is cleared");
          transfer(uut, x"00000000000B0000", 100);
        end loop;
      end if;
    end loop;

    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  uut_gen : for idx in 0 to c_num_uuts-1 generate
    constant c_data_width : integer := 8*c_data_bytes(idx);
    constant c_addr_width : integer := c_axi_addr_width(idx);
    constant c_id_width   : integer := c_axi_id_width(idx);
    constant c_all_strobes : std_logic_vector(c_data_bytes(idx)-1 downto 0) := (others => '1');
    constant c_no_strobes  : std_logic_vector(c_data_bytes(idx)-1 downto 0) := (others => '0');
    signal axil_c_to_w  : t_axi_mm_lite32_c_to_w;
    signal axil_w_to_c  : t_axi_mm_lite32_w_to_c;
    signal axis_c_to_w  : t_axi_s_c_to_w(tdata(c_data_width-1 downto 0), tstrb(c_data_bytes(idx)-1 downto 0), tkeep(c_data_bytes(idx)-1 downto 0), tid(0 downto 0), tdest(0 downto 0), tuser(c_tuser_width-1 downto 0));
    signal axis_w_to_c  : t_axi_s_w_to_c;
    signal aximm_c_to_w : t_axi_mm_full_c_to_w(awaddr(c_addr_width-1 downto 0), awid(c_id_width-1 downto 0), wdata(c_data_width-1 downto 0), wstrb(c_data_bytes(idx)-1 downto 0), araddr(c_addr_width-1 downto 0), arid(c_id_width-1 downto 0));
    signal aximm_w_to_c : t_axi_mm_full_w_to_c(bid(c_id_width-1 downto 0), rdata(c_data_width-1 downto 0), rid(c_id_width-1 downto 0));
    signal slave_awaddr : std_logic_vector(c_memory_bits-1 downto 0);
    signal slave_bid    : std_logic_vector(c_id_width-1 downto 0);
    signal slave_bresp  : std_logic_vector(1 downto 0);
    signal axi_clk      : std_logic := '0';
    signal awid_slv   : std_logic_vector(aximm_c_to_w.awid'range);
    signal awlen_slv  : std_logic_vector(aximm_c_to_w.awlen'range);
    signal awsize_slv : std_logic_vector(aximm_c_to_w.awsize'range);
  begin
    -- The memory models have unconstrained ports, which cannot take a type conversion
    -- in the port map, so the record fields go through these signals
    awid_slv   <= std_logic_vector(aximm_c_to_w.awid);
    awlen_slv  <= std_logic_vector(aximm_c_to_w.awlen);
    awsize_slv <= std_logic_vector(aximm_c_to_w.awsize);


    -- The clock of the memory mapped bus and the stream has no relation to the register clock
    axi_clk_gen : process
    begin
      axi_clk <= '0';
      wait for c_axi_half_period(idx);
      axi_clk <= '1';
      wait for c_axi_half_period(idx);
      if test_done='1' then
        wait;
      end if;
    end process axi_clk_gen;

    ----------------------------------------------------------------------------
    -- Registers: VUnit AXI4-Lite master
    ----------------------------------------------------------------------------
    axi_lite_master_inst : entity vunit_lib.axi_lite_master
      generic map ( -- @suppress "Generic map uses default values. Missing optional actuals: drive_invalid, drive_invalid_val"
        bus_handle => axil_bus(idx))
      port map (
        aclk    => axil_clk,
        arready => axil_w_to_c.arready,
        arvalid => axil_c_to_w.arvalid,
        unsigned(araddr)  => axil_c_to_w.araddr,
        rready  => axil_c_to_w.rready,
        rvalid  => axil_w_to_c.rvalid,
        rdata   => axil_w_to_c.rdata,
        rresp   => axil_w_to_c.rresp,
        awready => axil_w_to_c.awready,
        awvalid => axil_c_to_w.awvalid,
        unsigned(awaddr)  => axil_c_to_w.awaddr,
        wready  => axil_w_to_c.wready,
        wvalid  => axil_c_to_w.wvalid,
        wdata   => axil_c_to_w.wdata,
        wstrb   => axil_c_to_w.wstrb,
        bvalid  => axil_w_to_c.bvalid,
        bready  => axil_c_to_w.bready,
        bresp   => axil_w_to_c.bresp);
    axil_c_to_w.awprot <= "000";
    axil_c_to_w.arprot <= "000";

    ----------------------------------------------------------------------------
    -- Stream: VUnit AXI stream master
    ----------------------------------------------------------------------------
    axis_c_to_w.tstart <= '0';
    stream_master_inst : entity vunit_lib.axi_stream_master
      generic map (master => stream_master(idx))
      port map (
        aclk   => axi_clk,
        tvalid => axis_c_to_w.tvalid,
        tready => axis_w_to_c.tready,
        tdata  => axis_c_to_w.tdata,
        tlast  => axis_c_to_w.tlast,
        tkeep  => axis_c_to_w.tkeep,
        tstrb  => axis_c_to_w.tstrb,
        tid    => axis_c_to_w.tid,
        tdest  => axis_c_to_w.tdest,
        tuser  => axis_c_to_w.tuser);

    ----------------------------------------------------------------------------
    -- The design: instance 0 with the default generics
    ----------------------------------------------------------------------------
    default_gen : if idx=0 generate
      uut : entity siriushdl.axis_to_aximm_1_0
        port map (
          i_axil_clk             => axil_clk,
          i_axil_reset           => axil_reset,
          i_axil_c_to_w          => axil_c_to_w,
          o_axil_w_to_c          => axil_w_to_c,
          i_axi_clk              => axi_clk,
          i_axi_reset            => axi_reset(idx),
          i_axis_c_to_w          => axis_c_to_w,
          o_axis_w_to_c          => axis_w_to_c,
          o_aximm_c_to_w         => aximm_c_to_w,
          i_aximm_w_to_c         => aximm_w_to_c,
          o_aximm_write_finished => write_finished(idx));
    end generate default_gen;

    other_gen : if idx/=0 generate
      uut : entity siriushdl.axis_to_aximm_1_0
        generic map (
          g_axi_addr_width       => c_axi_addr_width(idx),
          g_ddr_addr_width       => c_ddr_addr_width(idx),
          g_axi_id_width         => c_axi_id_width(idx),
          g_axi_id               => f_axi_id(idx),
          g_max_write_bytes_log2 => c_max_bytes_log2(idx))
        port map (
          i_axil_clk             => axil_clk,
          i_axil_reset           => axil_reset,
          i_axil_c_to_w          => axil_c_to_w,
          o_axil_w_to_c          => axil_w_to_c,
          i_axi_clk              => axi_clk,
          i_axi_reset            => axi_reset(idx),
          i_axis_c_to_w          => axis_c_to_w,
          o_axis_w_to_c          => axis_w_to_c,
          o_aximm_c_to_w         => aximm_c_to_w,
          i_aximm_w_to_c         => aximm_w_to_c,
          o_aximm_write_finished => write_finished(idx));
    end generate other_gen;

    ----------------------------------------------------------------------------
    -- Memory mapped side: VUnit AXI write slave on a memory model
    ----------------------------------------------------------------------------
    -- The memory model takes the low address bits; the monitor below checks all of them
    slave_awaddr <= std_logic_vector(aximm_c_to_w.awaddr(c_memory_bits-1 downto 0));
    write_slave_inst : entity vunit_lib.axi_write_slave
      generic map (axi_slave => write_slaves(idx))
      port map (
        aclk          => axi_clk,
        awvalid       => aximm_c_to_w.awvalid,
        awready       => aximm_w_to_c.awready,
        awid          => awid_slv,
        awaddr        => slave_awaddr,
        awlen         => awlen_slv,
        awsize        => awsize_slv,
        awburst       => aximm_c_to_w.awburst,
        wvalid        => aximm_c_to_w.wvalid,
        wready        => aximm_w_to_c.wready,
        wdata         => aximm_c_to_w.wdata,
        wstrb         => aximm_c_to_w.wstrb,
        wlast         => aximm_c_to_w.wlast,
        bvalid        => aximm_w_to_c.bvalid,
        bready        => aximm_c_to_w.bready,
        bid           => slave_bid,
        bresp         => slave_bresp);

    -- The VUnit slave always answers OKAY: a test turns that into an error response here
    aximm_w_to_c.bid     <= unsigned(slave_bid);
    aximm_w_to_c.bresp   <= slave_bresp or resp_override;
    -- The design never reads
    aximm_w_to_c.arready <= '1';
    aximm_w_to_c.rvalid  <= '0';
    aximm_w_to_c.rlast   <= '0';
    aximm_w_to_c.rresp   <= "00";
    aximm_w_to_c.rid     <= (others => '0');
    aximm_w_to_c.rdata   <= (others => '0');

    monitor : process (axi_clk)
      variable expected_address : unsigned(63 downto 0);
    begin
      if rising_edge(axi_clk) then
        check(aximm_c_to_w.arvalid/='1', "ARVALID: the design never reads, instance " & to_string(idx));

        -- Address beats: the ID of the generic, whole data words, and the bursts follow one
        -- another without a gap from the programmed address on (or all go to that address)
        if aximm_c_to_w.awvalid='1' and aximm_w_to_c.awready='1' then
          check_equal(aximm_c_to_w.awid, c_axi_id(idx), "AWID, instance " & to_string(idx));
          check_equal(aximm_c_to_w.awsize, f_log2(c_data_bytes(idx)), "AWSIZE, instance " & to_string(idx));
          expected_address := expected_base(idx);
          if expect_fixed(idx)='1' then
            check_equal(aximm_c_to_w.awburst, std_logic_vector'("00"), "AWBURST (FIXED), instance " & to_string(idx));
          else
            check_equal(aximm_c_to_w.awburst, std_logic_vector'("01"), "AWBURST (INCR), instance " & to_string(idx));
            expected_address := expected_address + (aw_beats(idx) - aw_beats_at_start(idx))*c_data_bytes(idx);
          end if;
          check_equal(aximm_c_to_w.awaddr, expected_address(c_addr_width-1 downto 0), "AWADDR, instance " & to_string(idx));
          aw_beats(idx) <= aw_beats(idx) + to_integer(aximm_c_to_w.awlen) + 1;
        end if;

        -- Data beats: all strobes and the next word of the stream, or no strobe at all (the
        -- rest of a burst after an abort or an error; the tests count those)
        if aximm_c_to_w.wvalid='1' and aximm_w_to_c.wready='1' then
          if aximm_c_to_w.wstrb=c_all_strobes then
            if is_empty(w_expected(idx)) then
              check_failed("write data beat without a stream word, instance " & to_string(idx));
            else
              check_equal(aximm_c_to_w.wdata, pop_std_ulogic_vector(w_expected(idx)), "WDATA, instance " & to_string(idx));
            end if;
            w_beats(idx) <= w_beats(idx) + 1;
          elsif aximm_c_to_w.wstrb=c_no_strobes then
            w_unwritten(idx) <= w_unwritten(idx) + 1;
          else
            check_failed("WSTRB must be all ones or all zeros, instance " & to_string(idx) & ": " & to_string(aximm_c_to_w.wstrb));
          end if;
        end if;

        if write_finished(idx)='1' then
          finished_pulses(idx) <= finished_pulses(idx) + 1;
        end if;
        if axi_reset(idx)='0' then
          if axis_c_to_w.tvalid='1' and axis_w_to_c.tready='0' then
            tready_stalled(idx) <= tready_stalled(idx) + 1;
          end if;
          if aximm_c_to_w.wvalid='1' and aximm_w_to_c.wready='0' then
            w_stalled(idx) <= w_stalled(idx) + 1;
          end if;
        end if;
      end if;
    end process monitor;

  end generate uut_gen;

end architecture tb_axis_to_aximm_1_0_arch;
