--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--
--------------------------------------------------------------------------------
--
-- Unit name:  tb_aximm_cross_bar_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: VUnit testbench for aximm_cross_bar_1_0, the AXI4 memory mapped
--   crossbar. The crossbar connects a number of controllers (the upstream side,
--   i_aximm_c_to_w) to a number of workers (the downstream side, o_aximm_c_to_w).
--   The address of a burst picks the worker: worker k gets the bursts for which
--   (address and g_worker_mask(k)) = g_worker_address(k). An address of no worker
--   is answered by the crossbar itself with the response "11". Any port can have
--   a clock of its own, and any port can be made write only or read only.
--
--   This file holds three design units:
--     tb_aximm_cross_bar_1_0_pkg      the list of tests
--     aximm_cross_bar_1_0_harness     one crossbar with everything around it, and
--                                     the tests themselves (process stimulus)
--     tb_aximm_cross_bar_1_0          the VUnit testbench: six harnesses side by
--                                     side, and which test runs on which of them
--
--   The six crossbars (a test runs on several of them at a time):
--     plain         : 3 controllers, 3 workers, 32 bit addresses, 32 bit data, 8 bit
--                     IDs (the default generics), one clock, address map with holes
--     datacollector : as in aximm_datacollector_ddr_1_0 and _2_0. 2 controllers, 1
--                     worker, 64 bit addresses, 512 bit data, 4 bit IDs. Controller 0
--                     has a clock of its own, controller 1 is set to write only
--     demo          : as in dbe_proto_top_intel_demo_1_0. As the one before, but one
--                     clock and no write only port
--     crossings     : 4 controllers, 4 workers, 40 bit addresses, 64 bit data, 5 bit
--                     IDs, g_linger_cycles 0, g_max_burst_log2 2. Ports 0, 1 and 2 of
--                     both sides have clocks of their own; port 1 is write only and
--                     port 2 is read only, on both sides. Port 3 is on the crossbar clock
--     single        : 1 controller, 2 workers, 16 bit addresses, 16 bit data, 2 bit IDs
--     one_clock     : 3 controllers, 3 workers. Port 1 is write only and port 2 is read
--                     only, on both sides, as in "crossings" but all on one clock
--
--   Around each crossbar:
--     * Controller side: one process per AXI channel, fed from queues by the process
--       stimulus, with idle cycles and back-pressure on every channel. Every write
--       response and every read data beat is compared with what is expected, in the
--       order in which the controller issued the bursts.
--     * Worker side: a model of an AXI worker on a VUnit memory model, with
--       back-pressure on every channel. It checks that every address beat that
--       arrives belongs to this worker, and compares each of its fields with what
--       the controller sent. A part of the memory of each worker is set aside for
--       each controller, so the address tells which controller a burst came from.
--       The memory model checks every byte written against the byte that was sent,
--       and bytes that are not meant to be written are write protected.
--     * On both sides: a beat that is waiting must not change or go away.
--
--   Tests:
--     every_controller_reaches_every_worker   : each controller in turn writes to each
--       worker and reads the same data back, and reads data that was placed in the
--       memory. The number of bursts each worker saw from each controller is checked.
--     two_controllers_share_a_worker          : all controllers use the same worker at
--       the same time. All finish, nothing is lost or mixed up.
--     one_controller_alternates_between_workers : one controller issues bursts to one
--       worker after the other, without waiting for the answers.
--     random_traffic                          : all controllers, random workers, with
--       addresses of no worker mixed in.
--     random_traffic_other_clock_ratios       : the same with the fast clocks slow and
--       the slow clocks fast.
--     unmapped_address_gets_an_error          : writes and reads of addresses of no
--       worker are answered with "11" and reach no worker.
--     unmapped_writes_back_to_back_keep_their_ids : several writes to addresses of no
--       worker, the address beat of one before the data of the one before it is through.
--       (The Verilog axixbar answered the first write with the ID of the second.)
--     worker_error_responses_reach_their_controller : workers answer some bursts with
--       an error, also while another controller gets OKAY from the same worker.
--     back_pressure_on_every_channel          : slow workers, slow controllers. Every
--       channel is seen to be held back on both sides of the crossbar.
--     write_only_controller_takes_no_reads, read_only_controller_takes_no_writes,
--     write_only_worker_gets_no_reads, read_only_worker_gets_no_writes : the dead
--       channels of the write only and read only ports of "crossings".
--     one_clock_...                           : the same four checks on "one_clock".
--     datacollector_write_only_controller_takes_no_reads : the same check for the
--       write only controller of the data collector.
--     reset_in_the_middle_of_traffic          : reset with bursts in flight, three
--       times; all outputs are idle afterwards and traffic passes again.
--------------------------------------------------------------------------------
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA.
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
package tb_aximm_cross_bar_1_0_pkg is
  type t_test is (
    t_every_pair,       -- every controller writes to and reads from every worker
    t_shared_worker,    -- all controllers use one worker at the same time
    t_alternate,        -- one controller alternates between the workers
    t_random,           -- random traffic
    t_unmapped,         -- addresses of no worker
    t_unmapped_back_to_back, -- writes to addresses of no worker, one right after the other
    t_worker_errors,    -- error responses from the workers
    t_back_pressure,    -- back-pressure on every channel
    t_wo_controller,    -- a write only controller tries to read
    t_ro_controller,    -- a read only controller tries to write
    t_wo_worker,        -- a read of a write only worker
    t_ro_worker,        -- a write to a read only worker
    t_reset);           -- reset in the middle of traffic
end package tb_aximm_cross_bar_1_0_pkg;

--------------------------------------------------------------------------------
-- One crossbar with its controllers, its workers and its tests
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

use work.tb_aximm_cross_bar_1_0_pkg.all;

entity aximm_cross_bar_1_0_harness is
  generic (
    g_name                   : string;                                           -- shows in every message
    g_seed                   : string;                                           -- runner_cfg of the testbench
    g_controllers            : positive;
    g_controller_ports       : integer_array(g_controllers-1 downto 0);          -- 0 = write and read, 1 = write only, 2 = read only
    g_controller_async       : std_logic_vector(g_controllers-1 downto 0);       -- '1' = the controller has a clock of its own
    g_controller_half_period : time_vector(0 to g_controllers-1);                -- of that clock
    g_workers                : positive;
    g_worker_ports           : integer_array(g_workers-1 downto 0);
    g_worker_async           : std_logic_vector(g_workers-1 downto 0);
    g_worker_half_period     : time_vector(0 to g_workers-1);
    g_addr_width             : positive;
    g_data_width             : positive;
    g_id_width               : positive;
    g_linger_cycles          : natural;
    g_max_burst_log2         : positive;
    g_worker_address         : unsigned_array(g_workers-1 downto 0)(g_addr_width-1 downto 0);
    g_worker_mask            : unsigned_array(g_workers-1 downto 0)(g_addr_width-1 downto 0);
    g_memory_bits            : positive;                                         -- each worker has 2**g_memory_bits bytes of memory
    g_max_beats              : positive;                                         -- longest burst of the random traffic
    g_xbar_half_period       : time := 5 ns);
  port (
    i_test         : in  t_test;
    i_run          : in  std_logic;        -- '1' starts the test; the clocks stand still before
    i_other_clocks : in  boolean;          -- turns the ratio of each asynchronous clock to the crossbar clock around
    o_done         : out std_logic := '0';
    o_bursts       : out natural := 0);    -- bursts that were answered and checked in the test
end entity aximm_cross_bar_1_0_harness;

architecture aximm_cross_bar_1_0_harness_arch of aximm_cross_bar_1_0_harness is

function f_log2(value : positive) return natural is
  variable result : natural := 0;
begin
  while 2**result < value loop
    result := result + 1;
  end loop;
  return result;
end function f_log2;

constant c_bytes        : integer := g_data_width/8;
constant c_axsize       : integer := f_log2(c_bytes);
-- The memory of a worker is split between the controllers, and the part of a controller
-- is split in a lower half that it writes and an upper half that it reads
constant c_ctrl_bits    : integer := f_log2(g_controllers);
constant c_ctrl_span    : integer := 2**(g_memory_bits - c_ctrl_bits);
constant c_region       : integer := c_ctrl_span/2;
constant c_pairs        : integer := g_controllers*g_workers; -- index = controller*g_workers + worker

subtype t_c_to_w is t_axi_mm_full_c_to_w(awaddr(g_addr_width-1 downto 0), awid(g_id_width-1 downto 0), wdata(g_data_width-1 downto 0), wstrb(c_bytes-1 downto 0), araddr(g_addr_width-1 downto 0), arid(g_id_width-1 downto 0));
subtype t_w_to_c is t_axi_mm_full_w_to_c(bid(g_id_width-1 downto 0), rdata(g_data_width-1 downto 0), rid(g_id_width-1 downto 0));
subtype t_ctrl_c_to_w_array is t_array_axi_mm_full_c_to_w(g_controllers-1 downto 0)(awaddr(g_addr_width-1 downto 0), awid(g_id_width-1 downto 0), wdata(g_data_width-1 downto 0), wstrb(c_bytes-1 downto 0), araddr(g_addr_width-1 downto 0), arid(g_id_width-1 downto 0));
subtype t_ctrl_w_to_c_array is t_array_axi_mm_full_w_to_c(g_controllers-1 downto 0)(bid(g_id_width-1 downto 0), rdata(g_data_width-1 downto 0), rid(g_id_width-1 downto 0));
subtype t_wrk_c_to_w_array is t_array_axi_mm_full_c_to_w(g_workers-1 downto 0)(awaddr(g_addr_width-1 downto 0), awid(g_id_width-1 downto 0), wdata(g_data_width-1 downto 0), wstrb(c_bytes-1 downto 0), araddr(g_addr_width-1 downto 0), arid(g_id_width-1 downto 0));
subtype t_wrk_w_to_c_array is t_array_axi_mm_full_w_to_c(g_workers-1 downto 0)(bid(g_id_width-1 downto 0), rdata(g_data_width-1 downto 0), rid(g_id_width-1 downto 0));

type t_queue_array is array (natural range <>) of queue_t;
type t_memory_array is array (natural range <>) of memory_t;
subtype t_ctrl_counts is integer_array(0 to g_controllers-1);
subtype t_wrk_counts is integer_array(0 to g_workers-1);
type t_count_matrix is array (0 to g_workers-1) of t_ctrl_counts; -- (worker)(controller)

impure function f_new_queues(count : positive) return t_queue_array is
  variable queues : t_queue_array(0 to count-1);
begin
  for idx in queues'range loop
    queues(idx) := new_queue;
  end loop;
  return queues;
end function f_new_queues;

impure function f_new_memories return t_memory_array is
  variable memories : t_memory_array(0 to g_workers-1);
begin
  for idx in memories'range loop
    memories(idx) := new_memory;
  end loop;
  return memories;
end function f_new_memories;

-- The worker models use the memories through these, which check the access permissions
impure function f_checked(memories : t_memory_array) return t_memory_array is
  variable checked : t_memory_array(memories'range);
begin
  for idx in memories'range loop
    checked(idx) := to_vc_interface(memories(idx));
  end loop;
  return checked;
end function f_checked;

function f_sum(counts : integer_array) return integer is
  variable result : integer := 0;
begin
  for idx in counts'range loop
    result := result + counts(idx);
  end loop;
  return result;
end function f_sum;

function tag(message : string) return string is
begin
  return g_name & ": " & message;
end function tag;

function f_is_mapped(address : unsigned(g_addr_width-1 downto 0)) return boolean is
begin
  for w in 0 to g_workers-1 loop
    if (address and g_worker_mask(w)) = g_worker_address(w) then
      return true;
    end if;
  end loop;
  return false;
end function f_is_mapped;

-- What the ports are meant to be used for
function f_can_write(c : natural; w : natural) return boolean is
begin
  return g_controller_ports(c)/=2 and g_worker_ports(w)/=2;
end function f_can_write;

function f_can_read(c : natural; w : natural) return boolean is
begin
  return g_controller_ports(c)/=1 and g_worker_ports(w)/=1;
end function f_can_read;

constant memories         : t_memory_array(0 to g_workers-1) := f_new_memories;
constant checked_memories : t_memory_array(0 to g_workers-1) := f_checked(memories);

-- What the controller side processes send, and what is expected back
constant aw_queue      : t_queue_array(0 to g_controllers-1) := f_new_queues(g_controllers); -- write address beats to send
constant w_queue       : t_queue_array(0 to g_controllers-1) := f_new_queues(g_controllers); -- write data beats to send
constant b_queue       : t_queue_array(0 to g_controllers-1) := f_new_queues(g_controllers); -- expected write responses
constant ar_queue      : t_queue_array(0 to g_controllers-1) := f_new_queues(g_controllers); -- read address beats to send
constant r_queue       : t_queue_array(0 to g_controllers-1) := f_new_queues(g_controllers); -- expected read data beats
-- What a worker must see from a controller, in the order the controller sent it
constant worker_aw_queue : t_queue_array(0 to c_pairs-1) := f_new_queues(c_pairs);
constant worker_ar_queue : t_queue_array(0 to c_pairs-1) := f_new_queues(c_pairs);
-- Inside the worker models
constant wr_burst_queue : t_queue_array(0 to g_workers-1) := f_new_queues(g_workers); -- write bursts that wait for data
constant wr_data_queue  : t_queue_array(0 to g_workers-1) := f_new_queues(g_workers); -- write data beats that were taken
constant wr_resp_queue  : t_queue_array(0 to g_workers-1) := f_new_queues(g_workers); -- write responses to send
constant rd_burst_queue : t_queue_array(0 to g_workers-1) := f_new_queues(g_workers); -- read bursts to answer

signal reset        : std_logic := '1';
signal xbar_clk     : std_logic := '0';
signal ctrl_clk     : std_logic_vector(g_controllers-1 downto 0) := (others => '0');
signal wrk_clk      : std_logic_vector(g_workers-1 downto 0) := (others => '0');
signal ctrl_resets  : std_logic_vector(g_controllers-1 downto 0);
signal wrk_resets   : std_logic_vector(g_workers-1 downto 0);
signal ctrl_c_to_w  : t_ctrl_c_to_w_array;
signal ctrl_w_to_c  : t_ctrl_w_to_c_array;
signal wrk_c_to_w   : t_wrk_c_to_w_array;
signal wrk_w_to_c   : t_wrk_w_to_c_array;

-- How busy the two sides are, in percent of the clock cycles
signal ctrl_valid_percent : natural := 75; -- a controller starts a waiting AW, W or AR beat
signal ctrl_ready_percent : natural := 70; -- a controller offers BREADY and RREADY
signal wrk_ready_percent  : natural := 70; -- a worker offers AWREADY, WREADY and ARREADY
signal wrk_valid_percent  : natural := 70; -- a worker starts a waiting B or R beat
-- The workers answer with this response when the top bit of the ID of a burst is set
signal error_resp         : std_logic_vector(1 downto 0) := "00";

-- Controller side counts
signal b_done      : t_ctrl_counts := (others => 0); -- write responses checked
signal r_done      : t_ctrl_counts := (others => 0); -- read data beats checked
signal r_bursts    : t_ctrl_counts := (others => 0); -- of these, the last beats of a burst
signal c_aw_taken  : t_ctrl_counts := (others => 0); -- beats that the crossbar accepted
signal c_w_taken   : t_ctrl_counts := (others => 0);
signal c_ar_taken  : t_ctrl_counts := (others => 0);
signal c_aw_stall  : t_ctrl_counts := (others => 0); -- cycles in which a channel was held back
signal c_w_stall   : t_ctrl_counts := (others => 0);
signal c_ar_stall  : t_ctrl_counts := (others => 0);
signal c_b_stall   : t_ctrl_counts := (others => 0);
signal c_r_stall   : t_ctrl_counts := (others => 0);
-- Worker side counts
signal aw_count    : t_count_matrix := (others => (others => 0)); -- write address beats at a worker, from each controller
signal ar_count    : t_count_matrix := (others => (others => 0));
signal aw_switches : t_wrk_counts := (others => 0); -- times the write address beat came from another controller than the one before
signal ar_switches : t_wrk_counts := (others => 0);
signal w_count     : t_wrk_counts := (others => 0); -- write data beats at a worker
signal w_aw_valid  : t_wrk_counts := (others => 0); -- cycles with AWVALID, WVALID, ARVALID at a worker
signal w_w_valid   : t_wrk_counts := (others => 0);
signal w_ar_valid  : t_wrk_counts := (others => 0);
signal w_aw_stall  : t_wrk_counts := (others => 0); -- cycles in which a channel was held back
signal w_w_stall   : t_wrk_counts := (others => 0);
signal w_ar_stall  : t_wrk_counts := (others => 0);
signal w_b_stall   : t_wrk_counts := (others => 0);
signal w_r_stall   : t_wrk_counts := (others => 0);
-- Cycles of the crossbar clock in which two or more controllers had a request waiting
signal contended   : natural := 0;

-- Half the period of the clock of a port
impure function f_half_period(is_async : std_logic; nominal : time) return time is
begin
  if is_async/='1' then
    return g_xbar_half_period;
  elsif i_other_clocks then
    return g_xbar_half_period * (real(g_xbar_half_period / 1 ps) / real(nominal / 1 ps));
  else
    return nominal;
  end if;
end function f_half_period;

-- An address beat as it travels through the queues
procedure push_address_beat(queue : queue_t; id : natural; address : unsigned; beats : positive;
                            burst : natural; lock : natural; cache : natural; prot : natural; qos : natural) is
begin
  push(queue, id);
  push_std_ulogic_vector(queue, std_logic_vector(address));
  push(queue, beats-1);
  push(queue, burst);
  push(queue, lock);
  push(queue, cache);
  push(queue, prot);
  push(queue, qos);
end procedure push_address_beat;

-- An address beat that arrived at worker w: is it for this worker, which controller is it
-- from, and is it what that controller sent? controller is -1 if it cannot be told.
procedure check_at_worker(w : natural; is_write : boolean;
                          id : unsigned; address : unsigned; len : unsigned; size : unsigned;
                          burst : std_logic_vector; lock : std_logic; cache : std_logic_vector;
                          prot : std_logic_vector; qos : std_logic_vector;
                          variable controller : out integer; variable local_address : out natural) is
  constant name      : string := tag("worker " & to_string(w));
  variable queue     : queue_t;
  variable c         : natural := 0;
  variable local     : natural;
  variable expected  : std_logic_vector(g_addr_width-1 downto 0);
begin
  controller    := -1;
  local_address := 0;
  if is_x(std_logic_vector(address)) then
    check_failed(name & " got an address beat with an unknown address");
    return;
  end if;
  check(std_logic_vector(address and g_worker_mask(w)) = std_logic_vector(g_worker_address(w)),
        name & " got a burst for address " & to_hstring(address) & ", which is not one of its own");
  local := to_integer(address(g_memory_bits-1 downto 0));
  if c_ctrl_bits > 0 then
    c := to_integer(address(g_memory_bits-1 downto g_memory_bits-c_ctrl_bits));
  end if;
  if c >= g_controllers then
    check_failed(name & " got a burst for address " & to_hstring(address) & ", which no controller uses");
    return;
  end if;
  if is_write then
    check((local mod c_ctrl_span) < c_region, name & ": a write to address " & to_hstring(address) & ", in the half that is only read");
  end if;
  if is_write then
    queue := worker_aw_queue(c*g_workers + w);
  else
    queue := worker_ar_queue(c*g_workers + w);
  end if;
  if is_empty(queue) then
    check_failed(name & " got a burst for address " & to_hstring(address) & " that controller " & to_string(c) & " did not send to it");
    return;
  end if;
  check_equal(id, pop_integer(queue), name & " ID");
  expected := pop_std_ulogic_vector(queue);
  check_equal(std_logic_vector(address), expected, name & " address");
  check_equal(len, pop_integer(queue), name & " burst length");
  check_equal(unsigned(burst), pop_integer(queue), name & " burst type");
  check_equal(lock, pop_integer(queue)=1, name & " lock");
  check_equal(unsigned(cache), pop_integer(queue), name & " cache");
  check_equal(unsigned(prot), pop_integer(queue), name & " prot");
  check_equal(unsigned(qos), pop_integer(queue), name & " qos");
  check_equal(size, c_axsize, name & " burst size");
  controller    := c;
  local_address := local;
end procedure check_at_worker;

begin

  assert c_region >= 4096 and c_region mod 4096 = 0 report "g_memory_bits is too small for the number of controllers" severity failure;
  assert 2**c_axsize = c_bytes report "g_data_width must be 8 times a power of two" severity failure;

  ------------------------------------------------------------------------------
  -- Clocks. All of them start in the same simulation cycle, so the clock of a port
  -- that is not asynchronous is the crossbar clock, edge for edge.
  ------------------------------------------------------------------------------
  xbar_clk_gen : process
  begin
    wait until i_run='1';
    loop
      xbar_clk <= '0';
      wait for g_xbar_half_period;
      xbar_clk <= '1';
      wait for g_xbar_half_period;
    end loop;
  end process xbar_clk_gen;

  ctrl_resets <= (others => reset);
  wrk_resets  <= (others => reset);

  contention_monitor : process (xbar_clk)
    variable waiting : natural;
  begin
    if rising_edge(xbar_clk) then
      waiting := 0;
      for c in 0 to g_controllers-1 loop
        if ctrl_c_to_w(c).awvalid='1' or ctrl_c_to_w(c).arvalid='1' then
          waiting := waiting + 1;
        end if;
      end loop;
      if reset='0' and waiting >= 2 then
        contended <= contended + 1;
      end if;
    end if;
  end process contention_monitor;

  ------------------------------------------------------------------------------
  -- The tests
  ------------------------------------------------------------------------------
  stimulus : process
    variable rnd          : RandomPType;
    variable buf          : buffer_t;
    variable b_expected   : t_ctrl_counts := (others => 0);
    variable r_expected   : t_ctrl_counts := (others => 0);
    variable sent_aw      : integer_array(0 to c_pairs-1) := (others => 0); -- bursts sent from a controller to a worker
    variable sent_ar      : integer_array(0 to c_pairs-1) := (others => 0);
    variable write_ptr    : integer_array(0 to c_pairs-1) := (others => 0); -- next free byte of the half that is written
    variable read_ptr     : integer_array(0 to c_pairs-1) := (others => 0); -- next free byte of the half that is read
    variable error_mode   : boolean := false;                               -- the top bit of the ID asks the worker for an error
    variable error_value  : std_logic_vector(1 downto 0) := "00";
    variable errors_sent  : natural := 0;
    variable unmapped     : natural := 0;                                   -- bursts sent to addresses of no worker
    -- the last burst of write_burst, for read_back
    variable last_data    : std_logic_vector(256*g_data_width-1 downto 0);
    variable last_offset  : natural;
    variable last_beats   : natural;
    variable c_pick       : integer;
    variable w_pick       : integer;
    variable w_other      : integer;
    variable count        : integer;
    variable before       : integer;
    variable beats        : integer;

    -- Wait until every controller has all its responses, then check that nothing is left
    -- over and that each worker saw the bursts that were sent to it, and no others
    procedure wait_all_done is
      constant deadline : time := now + 40 ms;
      variable done     : boolean;
    begin
      loop
        wait until rising_edge(xbar_clk);
        done := true;
        for c in 0 to g_controllers-1 loop
          if b_done(c)/=b_expected(c) or r_done(c)/=r_expected(c) then
            done := false;
          end if;
        end loop;
        exit when done or now > deadline;
      end loop;
      wait for 1 us;
      for c in 0 to g_controllers-1 loop
        check_equal(b_done(c), b_expected(c), tag("write responses at controller " & to_string(c)));
        check_equal(r_done(c), r_expected(c), tag("read data beats at controller " & to_string(c)));
        check(is_empty(aw_queue(c)), tag("controller " & to_string(c) & " must have sent every write address beat"));
        check(is_empty(w_queue(c)), tag("controller " & to_string(c) & " must have sent every write data beat"));
        check(is_empty(ar_queue(c)), tag("controller " & to_string(c) & " must have sent every read address beat"));
        for w in 0 to g_workers-1 loop
          check_equal(aw_count(w)(c), sent_aw(c*g_workers + w), tag("write bursts at worker " & to_string(w) & " from controller " & to_string(c)));
          check_equal(ar_count(w)(c), sent_ar(c*g_workers + w), tag("read bursts at worker " & to_string(w) & " from controller " & to_string(c)));
        end loop;
      end loop;
      for w in 0 to g_workers-1 loop
        check_expected_was_written(memories(w));
        check(is_empty(wr_burst_queue(w)) and is_empty(wr_data_queue(w)) and is_empty(wr_resp_queue(w)) and is_empty(rd_burst_queue(w)),
              tag("worker " & to_string(w) & " must have nothing left to do"));
      end loop;
    end procedure wait_all_done;

    -- Find room for a burst in the half of the memory that pointer belongs to. A burst may
    -- not cross a 4 KiB boundary. When the half is full it is used again from the start,
    -- after everything that is under way has finished.
    procedure place_burst(variable pointer : inout integer; beats : positive; variable offset : out natural) is
    begin
      if (pointer mod 4096) + beats*c_bytes > 4096 then
        pointer := pointer + 4096 - (pointer mod 4096);
      end if;
      if pointer + beats*c_bytes > c_region then
        wait_all_done;
        pointer := 0;
      end if;
      offset  := pointer;
      pointer := pointer + beats*c_bytes;
    end procedure place_burst;

    -- The full address of a byte of the memory of worker w: the bits that the crossbar
    -- looks at are those of the worker, the bits between are random
    procedure worker_address(w : natural; local : natural; variable address : out unsigned) is
      variable result : unsigned(g_addr_width-1 downto 0);
    begin
      result := unsigned(rnd.RandSlv(g_addr_width));
      result := (result and not g_worker_mask(w)) or g_worker_address(w);
      result(g_memory_bits-1 downto 0) := to_unsigned(local, g_memory_bits);
      address := result;
    end procedure worker_address;

    -- An address that belongs to no worker: a random one, or one that differs from an
    -- address of a worker in a single bit
    procedure unmapped_address(variable address : out unsigned) is
      variable result : unsigned(g_addr_width-1 downto 0);
      variable w      : natural;
      variable flip   : natural;
    begin
      loop
        result := unsigned(rnd.RandSlv(g_addr_width));
        if rnd.RandInt(0, 1)=1 then
          w      := rnd.RandInt(0, g_workers-1);
          result := (result and not g_worker_mask(w)) or g_worker_address(w);
          loop
            flip := rnd.RandInt(0, g_addr_width-1);
            exit when g_worker_mask(w)(flip)='1';
          end loop;
          result(flip) := not result(flip);
        end if;
        exit when not f_is_mapped(result);
      end loop;
      result(11 downto 0) := (others => '0');
      address := result;
    end procedure unmapped_address;

    procedure pick_id(err : boolean; variable id : out natural) is
      variable result : natural;
    begin
      result := rnd.RandInt(0, 2**g_id_width-1);
      if error_mode then
        result := result mod 2**(g_id_width-1);
        if err then
          result := result + 2**(g_id_width-1);
        end if;
      end if;
      id := result;
    end procedure pick_id;

    -- Queue the address beat of a burst for controller c. to_worker is where it must show up.
    procedure push_address(c : natural; is_write : boolean; to_worker : integer; id : natural; address : unsigned; beats : positive) is
      variable burst : natural := 1; -- INCR
      variable lock  : natural := rnd.RandInt(0, 1);
      variable cache : natural := rnd.RandInt(0, 15);
      variable prot  : natural := rnd.RandInt(0, 7);
      variable qos   : natural := rnd.RandInt(0, 15);
    begin
      if beats=1 and rnd.RandInt(0, 1)=1 then
        burst := 0; -- FIXED, the same thing as INCR for a single beat
      end if;
      if is_write then
        push_address_beat(aw_queue(c), id, address, beats, burst, lock, cache, prot, qos);
        if to_worker >= 0 then
          push_address_beat(worker_aw_queue(c*g_workers + to_worker), id, address, beats, burst, lock, cache, prot, qos);
          sent_aw(c*g_workers + to_worker) := sent_aw(c*g_workers + to_worker) + 1;
        end if;
      else
        push_address_beat(ar_queue(c), id, address, beats, burst, lock, cache, prot, qos);
        if to_worker >= 0 then
          push_address_beat(worker_ar_queue(c*g_workers + to_worker), id, address, beats, burst, lock, cache, prot, qos);
          sent_ar(c*g_workers + to_worker) := sent_ar(c*g_workers + to_worker) + 1;
        end if;
      end if;
    end procedure push_address;

    -- Controller c starts a write burst of random data to worker w. The memory of the
    -- worker checks every byte it is given against what is expected here.
    procedure write_burst(c : natural; w : natural; beats : positive; err : boolean := false; all_bytes : boolean := false) is
      variable id      : natural;
      variable offset  : natural;
      variable local   : natural;
      variable address : unsigned(g_addr_width-1 downto 0);
      variable data    : std_logic_vector(g_data_width-1 downto 0);
      variable strobe  : std_logic_vector(c_bytes-1 downto 0);
    begin
      pick_id(err, id);
      place_burst(write_ptr(c*g_workers + w), beats, offset);
      local := c*c_ctrl_span + offset;
      worker_address(w, local, address);
      push_address(c, true, w, id, address, beats);
      for beat in 0 to beats-1 loop
        data   := rnd.RandSlv(g_data_width);
        strobe := rnd.RandSlv(c_bytes);
        if all_bytes then
          strobe := (others => '1');
        end if;
        for byte in 0 to c_bytes-1 loop
          if strobe(byte)='1' then
            -- this byte may be written, with this value
            set_permissions(memories(w), local + beat*c_bytes + byte, read_and_write);
            set_expected_byte(memories(w), local + beat*c_bytes + byte, to_integer(unsigned(data(8*byte+7 downto 8*byte))));
          end if;
        end loop;
        push_std_ulogic_vector(w_queue(c), data);
        push_std_ulogic_vector(w_queue(c), strobe);
        push(w_queue(c), beat=beats-1);
        last_data((beat+1)*g_data_width-1 downto beat*g_data_width) := data;
      end loop;
      last_offset := offset;
      last_beats  := beats;
      push(b_queue(c), id);
      if err then
        push_std_ulogic_vector(b_queue(c), error_value);
        errors_sent := errors_sent + 1;
      else
        push_std_ulogic_vector(b_queue(c), std_logic_vector'("00"));
      end if;
      b_expected(c) := b_expected(c) + 1;
    end procedure write_burst;

    -- Queue a read burst of controller c and the data beats that must come back
    procedure push_read(c : natural; to_worker : integer; id : natural; address : unsigned; beats : positive;
                        data : std_logic_vector; resp : std_logic_vector(1 downto 0)) is
    begin
      push_address(c, false, to_worker, id, address, beats);
      for beat in 0 to beats-1 loop
        push(r_queue(c), id);
        push_std_ulogic_vector(r_queue(c), data((beat+1)*g_data_width-1 downto beat*g_data_width));
        push_std_ulogic_vector(r_queue(c), resp);
        push(r_queue(c), beat=beats-1);
      end loop;
      r_expected(c) := r_expected(c) + beats;
    end procedure push_read;

    -- Controller c reads a part of the memory of worker w that is filled with random data here
    procedure read_burst(c : natural; w : natural; beats : positive; err : boolean := false) is
      variable id      : natural;
      variable offset  : natural;
      variable local   : natural;
      variable address : unsigned(g_addr_width-1 downto 0);
      variable data    : std_logic_vector(beats*g_data_width-1 downto 0);
    begin
      pick_id(err, id);
      place_burst(read_ptr(c*g_workers + w), beats, offset);
      local := c*c_ctrl_span + c_region + offset;
      worker_address(w, local, address);
      for beat in 0 to beats-1 loop
        data((beat+1)*g_data_width-1 downto beat*g_data_width) := rnd.RandSlv(g_data_width);
        write_word(memories(w), local + beat*c_bytes, data((beat+1)*g_data_width-1 downto beat*g_data_width));
      end loop;
      if err then
        push_read(c, w, id, address, beats, data, error_value);
        errors_sent := errors_sent + 1;
      else
        push_read(c, w, id, address, beats, data, "00");
      end if;
    end procedure read_burst;

    -- Controller c reads back what its last write_burst (with all_bytes) wrote to worker w.
    -- The write must have finished.
    procedure read_back(c : natural; w : natural) is
      variable id      : natural;
      variable address : unsigned(g_addr_width-1 downto 0);
    begin
      pick_id(false, id);
      worker_address(w, c*c_ctrl_span + last_offset, address);
      push_address(c, false, w, id, address, last_beats);
      for beat in 0 to last_beats-1 loop
        push(r_queue(c), id);
        push_std_ulogic_vector(r_queue(c), last_data((beat+1)*g_data_width-1 downto beat*g_data_width));
        push_std_ulogic_vector(r_queue(c), std_logic_vector'("00"));
        push(r_queue(c), beat=last_beats-1);
      end loop;
      r_expected(c) := r_expected(c) + last_beats;
    end procedure read_back;

    -- Controller c writes to an address of no worker: the crossbar takes the data and answers "11".
    procedure write_unmapped(c : natural; beats : positive) is
      variable id      : natural;
      variable address : unsigned(g_addr_width-1 downto 0);
    begin
      pick_id(false, id);
      unmapped_address(address);
      push_address(c, true, -1, id, address, beats);
      for beat in 0 to beats-1 loop
        push_std_ulogic_vector(w_queue(c), rnd.RandSlv(g_data_width));
        push_std_ulogic_vector(w_queue(c), rnd.RandSlv(c_bytes));
        push(w_queue(c), beat=beats-1);
      end loop;
      push(b_queue(c), id);
      push_std_ulogic_vector(b_queue(c), std_logic_vector'("11"));
      b_expected(c) := b_expected(c) + 1;
      unmapped      := unmapped + 1;
    end procedure write_unmapped;

    -- Controller c reads an address of no worker: the crossbar answers every beat with "11" and data 0
    procedure read_unmapped(c : natural; beats : positive) is
      variable id      : natural;
      variable address : unsigned(g_addr_width-1 downto 0);
      constant zeros   : std_logic_vector(beats*g_data_width-1 downto 0) := (others => '0');
    begin
      pick_id(false, id);
      unmapped_address(address);
      push_read(c, -1, id, address, beats, zeros, "11");
      unmapped := unmapped + 1;
    end procedure read_unmapped;

    -- A burst from every controller, bursts times, to random workers. Everything is queued
    -- at once, so all controllers are busy at the same time.
    procedure random_traffic(bursts : positive; unmapped_percent : natural) is
      variable w        : natural;
      variable is_write : boolean;
    begin
      for burst in 1 to bursts loop
        for c in 0 to g_controllers-1 loop
          w        := rnd.RandInt(0, g_workers-1);
          is_write := rnd.RandInt(0, 1)=0;
          beats    := rnd.RandInt(1, g_max_beats);
          if rnd.RandInt(0, 99) < unmapped_percent then
            if is_write and g_controller_ports(c)/=2 then
              write_unmapped(c, beats);
            elsif (not is_write) and g_controller_ports(c)/=1 then
              read_unmapped(c, beats);
            end if;
          elsif is_write and f_can_write(c, w) then
            write_burst(c, w, beats);
          elsif (not is_write) and f_can_read(c, w) then
            read_burst(c, w, beats);
          end if;
        end loop;
      end loop;
    end procedure random_traffic;

    -- Every controller in turn, every worker in turn: write and read back, and read
    procedure every_pair(rounds : positive) is
    begin
      for c in 0 to g_controllers-1 loop
        for w in 0 to g_workers-1 loop
          for round in 1 to rounds loop
            if f_can_write(c, w) then
              write_burst(c, w, rnd.RandInt(1, g_max_beats), all_bytes => true);
              wait_all_done;
              if f_can_read(c, w) then
                read_back(c, w);
              end if;
            end if;
            if f_can_read(c, w) then
              read_burst(c, w, rnd.RandInt(1, g_max_beats));
            end if;
            wait_all_done;
          end loop;
        end loop;
      end loop;
    end procedure every_pair;

    -- Reset everything, and forget everything that was under way
    procedure apply_reset is
    begin
      reset <= '1';
      wait for 1 us;
      for c in 0 to g_controllers-1 loop
        flush(aw_queue(c));
        flush(w_queue(c));
        flush(b_queue(c));
        flush(ar_queue(c));
        flush(r_queue(c));
      end loop;
      for pair in 0 to c_pairs-1 loop
        flush(worker_aw_queue(pair));
        flush(worker_ar_queue(pair));
      end loop;
      for w in 0 to g_workers-1 loop
        clear(memories(w));
        -- nothing may be written, until a write burst says which bytes
        buf := allocate(memories(w), 2**g_memory_bits, permissions => read_only);
      end loop;
      b_expected := (others => 0);
      r_expected := (others => 0);
      sent_aw    := (others => 0);
      sent_ar    := (others => 0);
      write_ptr  := (others => 0);
      read_ptr   := (others => 0);
      wait for 1 us;
      wait until rising_edge(xbar_clk);
      reset <= '0';
      -- the clock crossings leave reset a few cycles of their clocks later
      wait for 2 us;
    end procedure apply_reset;

    -- The first controller, or worker, with this setting of its ports; -1 if there is none
    impure function first_port(ports : integer_array; setting : integer) return integer is
    begin
      for idx in ports'low to ports'high loop
        if ports(idx)=setting then
          return idx;
        end if;
      end loop;
      check_failed(tag("this crossbar has no port with setting " & to_string(setting)));
      return -1;
    end function first_port;

    -- Controller c tries one read burst of one beat, of worker w
    procedure try_dead_read(c : natural; w : natural) is
      variable address : unsigned(g_addr_width-1 downto 0);
    begin
      worker_address(w, c*c_ctrl_span + c_region, address);
      push_address(c, false, -1, 1, address, 1);
    end procedure try_dead_read;

    -- Controller c tries one write burst of one beat, to worker w
    procedure try_dead_write(c : natural; w : natural) is
      variable address : unsigned(g_addr_width-1 downto 0);
    begin
      worker_address(w, c*c_ctrl_span, address);
      push_address(c, true, -1, 1, address, 1);
      push_std_ulogic_vector(w_queue(c), rnd.RandSlv(g_data_width));
      push_std_ulogic_vector(w_queue(c), rnd.RandSlv(c_bytes));
      push(w_queue(c), true);
    end procedure try_dead_write;

  begin
    rnd.InitSeed(get_string_seed(g_seed, g_name));
    wait until i_run='1';
    apply_reset;

    case i_test is
      when t_every_pair =>
        every_pair(3);
        -- the longest burst there is, if it fits below a 4 KiB boundary
        if 256*c_bytes <= 4096 then
          for c in 0 to g_controllers-1 loop
            w_pick := c mod g_workers;
            if f_can_write(c, w_pick) then
              write_burst(c, w_pick, 256, all_bytes => true);
              wait_all_done;
              if f_can_read(c, w_pick) then
                read_back(c, w_pick);
              end if;
            end if;
            if f_can_read(c, w_pick) then
              read_burst(c, w_pick, 256);
            end if;
            wait_all_done;
          end loop;
        end if;
        -- each worker saw something from each controller that may use it
        for c in 0 to g_controllers-1 loop
          for w in 0 to g_workers-1 loop
            check_equal(aw_count(w)(c) > 0, f_can_write(c, w), tag("worker " & to_string(w) & " saw writes of controller " & to_string(c)));
            check_equal(ar_count(w)(c) > 0, f_can_read(c, w), tag("worker " & to_string(w) & " saw reads of controller " & to_string(c)));
          end loop;
        end loop;

      when t_shared_worker =>
        for w in 0 to g_workers-1 loop
          before := contended;
          for burst in 1 to 12 loop
            for c in 0 to g_controllers-1 loop
              if f_can_write(c, w) then
                write_burst(c, w, rnd.RandInt(1, g_max_beats));
              end if;
              if f_can_read(c, w) then
                read_burst(c, w, rnd.RandInt(1, g_max_beats));
              end if;
            end loop;
          end loop;
          wait_all_done;
          check(contended > before, tag("two controllers must have had requests for worker " & to_string(w) & " at the same time"));
          info(tag("worker " & to_string(w) & ": " & to_string(contended - before) & " cycles with two or more controllers waiting, the worker changed controller "
                   & to_string(aw_switches(w)) & " times for writes and " & to_string(ar_switches(w)) & " times for reads"));
          count := 0;
          for c in 0 to g_controllers-1 loop
            if aw_count(w)(c) > 0 or ar_count(w)(c) > 0 then
              count := count + 1;
            end if;
          end loop;
          check(count >= 2, tag("two or more controllers must have used worker " & to_string(w)));
          check(aw_switches(w) + ar_switches(w) >= 1, tag("worker " & to_string(w) & " must have changed controller"));
        end loop;

      when t_alternate =>
        check(g_workers >= 2, tag("this test needs two workers"));
        for c in 0 to g_controllers-1 loop
          for round in 1 to 8 loop
            for w in 0 to g_workers-1 loop
              if f_can_write(c, w) then
                write_burst(c, w, rnd.RandInt(1, g_max_beats));
              end if;
              -- the reads go round the other way
              w_other := g_workers-1-w;
              if f_can_read(c, w_other) then
                read_burst(c, w_other, rnd.RandInt(1, g_max_beats));
              end if;
            end loop;
          end loop;
          wait_all_done;
          count := 0;
          for w in 0 to g_workers-1 loop
            if aw_count(w)(c) > 0 or ar_count(w)(c) > 0 then
              count := count + 1;
            end if;
          end loop;
          check(count >= 2, tag("controller " & to_string(c) & " must have used two or more workers"));
        end loop;

      when t_random =>
        for round in 1 to 4 loop
          random_traffic(20, 10);
          wait_all_done;
        end loop;
        check(unmapped > 0, tag("some bursts must have gone to addresses of no worker"));

      when t_unmapped =>
        for c in 0 to g_controllers-1 loop
          for round in 1 to 6 loop
            beats := rnd.RandInt(1, g_max_beats);
            -- between bursts that do reach a worker
            w_pick := rnd.RandInt(0, g_workers-1);
            if f_can_write(c, w_pick) then
              write_burst(c, w_pick, beats);
            end if;
            if g_controller_ports(c)/=2 then
              write_unmapped(c, beats);
              write_unmapped(c, 1);
            end if;
            if f_can_read(c, w_pick) then
              read_burst(c, w_pick, beats);
            end if;
            if g_controller_ports(c)/=1 then
              read_unmapped(c, beats);
              read_unmapped(c, 1);
            end if;
          end loop;
          if g_controller_ports(c)/=1 then
            read_unmapped(c, 256);
          end if;
          if g_controller_ports(c)/=2 then
            write_unmapped(c, 256);
          end if;
          wait_all_done; -- also checks that the workers saw the bursts meant for them, and no more
        end loop;
        -- all controllers at once
        for round in 1 to 6 loop
          for c in 0 to g_controllers-1 loop
            if g_controller_ports(c)/=2 then
              write_unmapped(c, rnd.RandInt(1, g_max_beats));
            end if;
            if g_controller_ports(c)/=1 then
              read_unmapped(c, rnd.RandInt(1, g_max_beats));
            end if;
          end loop;
        end loop;
        wait_all_done;
        check(unmapped >= 12*g_controllers, tag("bursts to addresses of no worker"));

      when t_unmapped_back_to_back =>
        -- The address beat of the second write is there before the data of the first is
        -- through. Each write must get its own ID back.
        for c in 0 to g_controllers-1 loop
          if g_controller_ports(c)/=2 then
            for burst in 1 to 20 loop
              write_unmapped(c, rnd.RandInt(2, g_max_beats));
            end loop;
          end if;
        end loop;
        wait_all_done;
        check(f_sum(b_done) >= 20, tag("writes to addresses of no worker"));

      when t_worker_errors =>
        error_mode := true;
        for code in 1 to 3 loop
          error_value := std_logic_vector(to_unsigned(code, 2));
          error_resp  <= error_value;
          wait for 100 ns;
          for round in 1 to 8 loop
            -- all controllers use the same worker; some get errors and others OKAY
            w_pick := round mod g_workers;
            for c in 0 to g_controllers-1 loop
              if f_can_write(c, w_pick) then
                write_burst(c, w_pick, rnd.RandInt(1, g_max_beats), err => (c + round) mod 2 = 0);
              end if;
              if f_can_read(c, w_pick) then
                read_burst(c, w_pick, rnd.RandInt(1, g_max_beats), err => (c + round) mod 2 = 1);
              end if;
            end loop;
          end loop;
          wait_all_done;
        end loop;
        check(errors_sent >= 12, tag("bursts that a worker answers with an error"));

      when t_back_pressure =>
        -- everything slow
        ctrl_valid_percent <= 100;
        ctrl_ready_percent <= 8;
        wrk_ready_percent  <= 8;
        wrk_valid_percent  <= 100;
        random_traffic(12, 10);
        wait_all_done;
        -- slow controllers: the responses pile up all the way back to the workers
        ctrl_ready_percent <= 3;
        wrk_ready_percent  <= 100;
        for c in 0 to g_controllers-1 loop
          for burst in 1 to 100 loop
            w_pick := burst mod g_workers;
            if burst mod 16 = 0 then
              if f_can_read(c, w_pick) then
                read_burst(c, w_pick, g_max_beats);
              end if;
            elsif f_can_write(c, w_pick) then
              write_burst(c, w_pick, 1);
            end if;
          end loop;
        end loop;
        wait_all_done;
        -- slow workers: the requests pile up all the way back to the controllers
        ctrl_ready_percent <= 100;
        wrk_ready_percent  <= 3;
        for c in 0 to g_controllers-1 loop
          for burst in 1 to 60 loop
            w_pick := burst mod g_workers;
            if burst mod 8 = 0 then
              if f_can_write(c, w_pick) then
                write_burst(c, w_pick, g_max_beats);
              end if;
            elsif f_can_read(c, w_pick) then
              read_burst(c, w_pick, 1);
            end if;
          end loop;
        end loop;
        wait_all_done;
        check(f_sum(c_aw_stall) > 0, tag("the write address channel of a controller was never held back"));
        check(f_sum(c_w_stall) > 0, tag("the write data channel of a controller was never held back"));
        check(f_sum(c_ar_stall) > 0, tag("the read address channel of a controller was never held back"));
        check(f_sum(c_b_stall) > 0, tag("the write response channel to a controller was never held back"));
        check(f_sum(c_r_stall) > 0, tag("the read data channel to a controller was never held back"));
        check(f_sum(w_aw_stall) > 0, tag("the write address channel to a worker was never held back"));
        check(f_sum(w_w_stall) > 0, tag("the write data channel to a worker was never held back"));
        check(f_sum(w_ar_stall) > 0, tag("the read address channel to a worker was never held back"));
        check(f_sum(w_b_stall) > 0, tag("the write response channel of a worker was never held back"));
        check(f_sum(w_r_stall) > 0, tag("the read data channel of a worker was never held back"));

      when t_wo_controller =>
        -- Writes pass as usual. A read request is never accepted, never answered and never
        -- reaches a worker; the writes go on.
        c_pick := first_port(g_controller_ports, 1);
        w_pick := first_port(g_worker_ports, 0);
        for burst in 1 to 6 loop
          write_burst(c_pick, w_pick, rnd.RandInt(1, g_max_beats));
        end loop;
        wait_all_done;
        try_dead_read(c_pick, w_pick);
        wait for 30 us;
        check_equal(ctrl_c_to_w(c_pick).arvalid, '1', tag("the read request of the write only controller is still waiting"));
        check_equal(c_ar_taken(c_pick), 0, tag("read requests accepted from the write only controller"));
        check_equal(r_done(c_pick), 0, tag("read data beats at the write only controller"));
        for w in 0 to g_workers-1 loop
          check_equal(ar_count(w)(c_pick), 0, tag("read bursts of the write only controller at worker " & to_string(w)));
        end loop;
        check_equal(f_sum(w_ar_valid), 0, tag("cycles with ARVALID at a worker"));
        for burst in 1 to 6 loop
          write_burst(c_pick, w_pick, rnd.RandInt(1, g_max_beats));
        end loop;
        wait_all_done;
        check_equal(b_done(c_pick), 12, tag("write bursts of the write only controller"));

      when t_ro_controller =>
        c_pick := first_port(g_controller_ports, 2);
        w_pick := first_port(g_worker_ports, 0);
        for burst in 1 to 6 loop
          read_burst(c_pick, w_pick, rnd.RandInt(1, g_max_beats));
        end loop;
        wait_all_done;
        try_dead_write(c_pick, w_pick);
        wait for 30 us;
        check_equal(ctrl_c_to_w(c_pick).awvalid, '1', tag("the write address of the read only controller is still waiting"));
        check_equal(ctrl_c_to_w(c_pick).wvalid, '1', tag("the write data of the read only controller is still waiting"));
        check_equal(c_aw_taken(c_pick), 0, tag("write address beats accepted from the read only controller"));
        check_equal(c_w_taken(c_pick), 0, tag("write data beats accepted from the read only controller"));
        check_equal(b_done(c_pick), 0, tag("write responses at the read only controller"));
        check_equal(f_sum(w_aw_valid), 0, tag("cycles with AWVALID at a worker"));
        check_equal(f_sum(w_w_valid), 0, tag("cycles with WVALID at a worker"));
        for burst in 1 to 6 loop
          read_burst(c_pick, w_pick, rnd.RandInt(1, g_max_beats));
        end loop;
        wait_all_done;
        check_equal(r_bursts(c_pick), 12, tag("read bursts of the read only controller"));

      when t_wo_worker =>
        -- A read of a write only worker goes nowhere: it never reaches the worker and is
        -- never answered. The worker can still be written, also by the controller that tried.
        c_pick := first_port(g_controller_ports, 0);
        w_pick := first_port(g_worker_ports, 1);
        for burst in 1 to 6 loop
          write_burst(c_pick, w_pick, rnd.RandInt(1, g_max_beats));
        end loop;
        wait_all_done;
        try_dead_read(c_pick, w_pick);
        wait for 30 us;
        check_equal(w_ar_valid(w_pick), 0, tag("cycles with ARVALID at the write only worker"));
        check_equal(r_done(c_pick), 0, tag("read data beats at the controller that read the write only worker"));
        for c in 0 to g_controllers-1 loop
          if f_can_write(c, w_pick) then
            write_burst(c, w_pick, rnd.RandInt(1, g_max_beats));
          end if;
        end loop;
        wait_all_done;
        check_equal(w_ar_valid(w_pick), 0, tag("cycles with ARVALID at the write only worker, at the end"));
        check_equal(b_done(c_pick), 7, tag("write bursts to the write only worker"));

      when t_ro_worker =>
        c_pick := first_port(g_controller_ports, 0);
        w_pick := first_port(g_worker_ports, 2);
        for burst in 1 to 6 loop
          read_burst(c_pick, w_pick, rnd.RandInt(1, g_max_beats));
        end loop;
        wait_all_done;
        try_dead_write(c_pick, w_pick);
        wait for 30 us;
        check_equal(w_aw_valid(w_pick), 0, tag("cycles with AWVALID at the read only worker"));
        check_equal(w_w_valid(w_pick), 0, tag("cycles with WVALID at the read only worker"));
        check_equal(b_done(c_pick), 0, tag("write responses at the controller that wrote to the read only worker"));
        for c in 0 to g_controllers-1 loop
          if f_can_read(c, w_pick) then
            read_burst(c, w_pick, rnd.RandInt(1, g_max_beats));
          end if;
        end loop;
        wait_all_done;
        check_equal(w_aw_valid(w_pick), 0, tag("cycles with AWVALID at the read only worker, at the end"));
        check_equal(r_bursts(c_pick), 7, tag("read bursts of the read only worker"));

      when t_reset =>
        for round in 1 to 3 loop
          if round=2 then
            -- slow workers and controllers: more is stuck inside the crossbar
            ctrl_ready_percent <= 15;
            wrk_ready_percent  <= 15;
          end if;
          random_traffic(30, 10);
          -- wait until some bursts are through
          loop
            wait until rising_edge(xbar_clk);
            exit when f_sum(b_done) + f_sum(r_bursts) >= 2*g_controllers;
          end loop;
          check(f_sum(b_done) < f_sum(b_expected) or f_sum(r_done) < f_sum(r_expected), tag("the reset must come in the middle of traffic"));
          check(f_sum(b_done) + f_sum(r_done) > 0, tag("some traffic must have passed before the reset"));
          apply_reset;
          ctrl_ready_percent <= 70;
          wrk_ready_percent  <= 70;
          -- nothing was asked for since the reset: no output may be active
          for cycle in 1 to 200 loop
            wait until rising_edge(xbar_clk);
            for w in 0 to g_workers-1 loop
              check(wrk_c_to_w(w).awvalid='0' and wrk_c_to_w(w).wvalid='0' and wrk_c_to_w(w).arvalid='0',
                    tag("a request at worker " & to_string(w) & " after the reset, that no controller made"));
            end loop;
            for c in 0 to g_controllers-1 loop
              check(ctrl_w_to_c(c).bvalid='0' and ctrl_w_to_c(c).rvalid='0',
                    tag("a response at controller " & to_string(c) & " after the reset, that it did not ask for"));
            end loop;
          end loop;
          check_equal(f_sum(b_done) + f_sum(r_done), 0, tag("responses after the reset"));
          -- and everything works again
          every_pair(1);
          random_traffic(10, 10);
          wait_all_done;
          check(f_sum(b_done) + f_sum(r_bursts) >= 2*g_controllers, tag("bursts after the reset"));
        end loop;
    end case;

    o_bursts <= f_sum(b_done) + f_sum(r_bursts);
    wait until rising_edge(xbar_clk);
    o_done <= '1';
    wait;
  end process stimulus;

  ------------------------------------------------------------------------------
  -- Controller side: a process for each channel
  ------------------------------------------------------------------------------
  controller_gen : for c in 0 to g_controllers-1 generate
  begin

    clk_gen : process
    begin
      wait until i_run='1';
      loop
        ctrl_clk(c) <= '0';
        wait for f_half_period(g_controller_async(c), g_controller_half_period(c));
        ctrl_clk(c) <= '1';
        wait for f_half_period(g_controller_async(c), g_controller_half_period(c));
      end loop;
    end process clk_gen;

    aw_channel : process
      variable rnd  : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(g_seed, g_name & "aw" & to_string(c)));
      ctrl_c_to_w(c).awvalid <= '0';
      ctrl_c_to_w(c).awid    <= (others => '0');
      ctrl_c_to_w(c).awaddr  <= (others => '0');
      ctrl_c_to_w(c).awlen   <= (others => '0');
      ctrl_c_to_w(c).awsize  <= to_unsigned(c_axsize, 3);
      ctrl_c_to_w(c).awburst <= "01";
      ctrl_c_to_w(c).awlock  <= '0';
      ctrl_c_to_w(c).awcache <= (others => '0');
      ctrl_c_to_w(c).awprot  <= (others => '0');
      ctrl_c_to_w(c).awqos   <= (others => '0');
      loop
        wait until rising_edge(ctrl_clk(c));
        if reset='0' and not is_empty(aw_queue(c)) and rnd.RandInt(0, 99) < ctrl_valid_percent then
          ctrl_c_to_w(c).awid    <= to_unsigned(pop_integer(aw_queue(c)), g_id_width);
          ctrl_c_to_w(c).awaddr  <= unsigned(pop_std_ulogic_vector(aw_queue(c)));
          ctrl_c_to_w(c).awlen   <= to_unsigned(pop_integer(aw_queue(c)), 8);
          ctrl_c_to_w(c).awburst <= std_logic_vector(to_unsigned(pop_integer(aw_queue(c)), 2));
          ctrl_c_to_w(c).awlock  <= '1' when pop_integer(aw_queue(c))=1 else '0';
          ctrl_c_to_w(c).awcache <= std_logic_vector(to_unsigned(pop_integer(aw_queue(c)), 4));
          ctrl_c_to_w(c).awprot  <= std_logic_vector(to_unsigned(pop_integer(aw_queue(c)), 3));
          ctrl_c_to_w(c).awqos   <= std_logic_vector(to_unsigned(pop_integer(aw_queue(c)), 4));
          ctrl_c_to_w(c).awvalid <= '1';
          wait until rising_edge(ctrl_clk(c)) and (ctrl_w_to_c(c).awready='1' or reset='1');
          ctrl_c_to_w(c).awvalid <= '0';
        end if;
      end loop;
    end process aw_channel;

    w_channel : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(g_seed, g_name & "w" & to_string(c)));
      ctrl_c_to_w(c).wvalid <= '0';
      ctrl_c_to_w(c).wdata  <= (others => '0');
      ctrl_c_to_w(c).wstrb  <= (others => '0');
      ctrl_c_to_w(c).wlast  <= '0';
      loop
        wait until rising_edge(ctrl_clk(c));
        if reset='0' and not is_empty(w_queue(c)) and rnd.RandInt(0, 99) < ctrl_valid_percent + 10 then
          ctrl_c_to_w(c).wdata  <= pop_std_ulogic_vector(w_queue(c));
          ctrl_c_to_w(c).wstrb  <= pop_std_ulogic_vector(w_queue(c));
          ctrl_c_to_w(c).wlast  <= '1' when pop_boolean(w_queue(c)) else '0';
          ctrl_c_to_w(c).wvalid <= '1';
          wait until rising_edge(ctrl_clk(c)) and (ctrl_w_to_c(c).wready='1' or reset='1');
          ctrl_c_to_w(c).wvalid <= '0';
        end if;
      end loop;
    end process w_channel;

    b_channel : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(g_seed, g_name & "b" & to_string(c)));
      ctrl_c_to_w(c).bready <= '0';
      loop
        wait until rising_edge(ctrl_clk(c));
        if reset='1' then
          ctrl_c_to_w(c).bready <= '0';
          b_done(c)             <= 0;
        else
          if ctrl_w_to_c(c).bvalid='1' and ctrl_c_to_w(c).bready='1' then
            if is_empty(b_queue(c)) then
              check_failed(tag("write response without a write, controller " & to_string(c)));
            else
              check_equal(ctrl_w_to_c(c).bid, pop_integer(b_queue(c)), tag("BID, controller " & to_string(c)));
              check_equal(ctrl_w_to_c(c).bresp, pop_std_ulogic_vector(b_queue(c)), tag("BRESP, controller " & to_string(c)));
              b_done(c) <= b_done(c) + 1;
            end if;
          end if;
          ctrl_c_to_w(c).bready <= '1' when rnd.RandInt(0, 99) < ctrl_ready_percent else '0';
        end if;
      end loop;
    end process b_channel;

    ar_channel : process
      variable rnd  : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(g_seed, g_name & "ar" & to_string(c)));
      ctrl_c_to_w(c).arvalid <= '0';
      ctrl_c_to_w(c).arid    <= (others => '0');
      ctrl_c_to_w(c).araddr  <= (others => '0');
      ctrl_c_to_w(c).arlen   <= (others => '0');
      ctrl_c_to_w(c).arsize  <= to_unsigned(c_axsize, 3);
      ctrl_c_to_w(c).arburst <= "01";
      ctrl_c_to_w(c).arlock  <= '0';
      ctrl_c_to_w(c).arcache <= (others => '0');
      ctrl_c_to_w(c).arprot  <= (others => '0');
      ctrl_c_to_w(c).arqos   <= (others => '0');
      loop
        wait until rising_edge(ctrl_clk(c));
        if reset='0' and not is_empty(ar_queue(c)) and rnd.RandInt(0, 99) < ctrl_valid_percent then
          ctrl_c_to_w(c).arid    <= to_unsigned(pop_integer(ar_queue(c)), g_id_width);
          ctrl_c_to_w(c).araddr  <= unsigned(pop_std_ulogic_vector(ar_queue(c)));
          ctrl_c_to_w(c).arlen   <= to_unsigned(pop_integer(ar_queue(c)), 8);
          ctrl_c_to_w(c).arburst <= std_logic_vector(to_unsigned(pop_integer(ar_queue(c)), 2));
          ctrl_c_to_w(c).arlock  <= '1' when pop_integer(ar_queue(c))=1 else '0';
          ctrl_c_to_w(c).arcache <= std_logic_vector(to_unsigned(pop_integer(ar_queue(c)), 4));
          ctrl_c_to_w(c).arprot  <= std_logic_vector(to_unsigned(pop_integer(ar_queue(c)), 3));
          ctrl_c_to_w(c).arqos   <= std_logic_vector(to_unsigned(pop_integer(ar_queue(c)), 4));
          ctrl_c_to_w(c).arvalid <= '1';
          wait until rising_edge(ctrl_clk(c)) and (ctrl_w_to_c(c).arready='1' or reset='1');
          ctrl_c_to_w(c).arvalid <= '0';
        end if;
      end loop;
    end process ar_channel;

    r_channel : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(g_seed, g_name & "r" & to_string(c)));
      ctrl_c_to_w(c).rready <= '0';
      loop
        wait until rising_edge(ctrl_clk(c));
        if reset='1' then
          ctrl_c_to_w(c).rready <= '0';
          r_done(c)             <= 0;
          r_bursts(c)           <= 0;
        else
          if ctrl_w_to_c(c).rvalid='1' and ctrl_c_to_w(c).rready='1' then
            if is_empty(r_queue(c)) then
              check_failed(tag("read data without a read, controller " & to_string(c)));
            else
              check_equal(ctrl_w_to_c(c).rid, pop_integer(r_queue(c)), tag("RID, controller " & to_string(c)));
              check_equal(ctrl_w_to_c(c).rdata, pop_std_ulogic_vector(r_queue(c)), tag("RDATA, controller " & to_string(c)));
              check_equal(ctrl_w_to_c(c).rresp, pop_std_ulogic_vector(r_queue(c)), tag("RRESP, controller " & to_string(c)));
              check_equal(ctrl_w_to_c(c).rlast='1', pop_boolean(r_queue(c)), tag("RLAST, controller " & to_string(c)));
              r_done(c) <= r_done(c) + 1;
              if ctrl_w_to_c(c).rlast='1' then
                r_bursts(c) <= r_bursts(c) + 1;
              end if;
            end if;
          end if;
          ctrl_c_to_w(c).rready <= '1' when rnd.RandInt(0, 99) < ctrl_ready_percent else '0';
        end if;
      end loop;
    end process r_channel;

    -- Counts what the crossbar accepts and how long it holds the controller back, and
    -- checks that a response that is waiting stays as it is
    controller_monitor : process (ctrl_clk(c))
      variable before       : t_w_to_c;
      variable before_ready : t_c_to_w;
      variable armed        : boolean := false;
    begin
      if rising_edge(ctrl_clk(c)) then
        if reset='1' then
          c_aw_taken(c) <= 0;
          c_w_taken(c)  <= 0;
          c_ar_taken(c) <= 0;
          armed := false;
        else
          if ctrl_c_to_w(c).awvalid='1' then
            if ctrl_w_to_c(c).awready='1' then
              c_aw_taken(c) <= c_aw_taken(c) + 1;
            else
              c_aw_stall(c) <= c_aw_stall(c) + 1;
            end if;
          end if;
          if ctrl_c_to_w(c).wvalid='1' then
            if ctrl_w_to_c(c).wready='1' then
              c_w_taken(c) <= c_w_taken(c) + 1;
            else
              c_w_stall(c) <= c_w_stall(c) + 1;
            end if;
          end if;
          if ctrl_c_to_w(c).arvalid='1' then
            if ctrl_w_to_c(c).arready='1' then
              c_ar_taken(c) <= c_ar_taken(c) + 1;
            else
              c_ar_stall(c) <= c_ar_stall(c) + 1;
            end if;
          end if;
          if ctrl_w_to_c(c).bvalid='1' and ctrl_c_to_w(c).bready='0' then
            c_b_stall(c) <= c_b_stall(c) + 1;
          end if;
          if ctrl_w_to_c(c).rvalid='1' and ctrl_c_to_w(c).rready='0' then
            c_r_stall(c) <= c_r_stall(c) + 1;
          end if;
          if armed and before.bvalid='1' and before_ready.bready='0' then
            check(ctrl_w_to_c(c).bvalid='1' and ctrl_w_to_c(c).bid=before.bid and ctrl_w_to_c(c).bresp=before.bresp,
                  tag("a write response that was waiting at controller " & to_string(c) & " changed"));
          end if;
          if armed and before.rvalid='1' and before_ready.rready='0' then
            check(ctrl_w_to_c(c).rvalid='1' and ctrl_w_to_c(c).rid=before.rid and ctrl_w_to_c(c).rresp=before.rresp
                  and ctrl_w_to_c(c).rdata=before.rdata and ctrl_w_to_c(c).rlast=before.rlast,
                  tag("a read data beat that was waiting at controller " & to_string(c) & " changed"));
          end if;
          before       := ctrl_w_to_c(c);
          before_ready := ctrl_c_to_w(c);
          armed        := true;
        end if;
      end if;
    end process controller_monitor;

  end generate controller_gen;

  ------------------------------------------------------------------------------
  -- The crossbar
  ------------------------------------------------------------------------------
  uut : entity siriushdl.aximm_cross_bar_1_0
    generic map (
      g_upstream_controllers             => g_controllers,
      g_upstream_controller_ports_to_use => g_controller_ports,
      g_downstream_workers               => g_workers,
      g_downstream_worker_ports_to_use   => g_worker_ports,
      g_axi_addr_width                   => g_addr_width,
      g_axi_data_width                   => g_data_width,
      g_axi_id_width                     => g_id_width,
      g_linger_cycles                    => g_linger_cycles,
      g_max_burst_log2                   => g_max_burst_log2,
      g_worker_address                   => g_worker_address,
      g_worker_mask                      => g_worker_mask,
      g_worker_clk_is_async              => g_controller_async, -- the clocks of the ports to the controllers
      g_controller_clk_is_async          => g_worker_async)     -- the clocks of the ports to the workers
    port map (
      i_worker_clk       => ctrl_clk,
      i_worker_reset     => ctrl_resets,
      i_aximm_c_to_w     => ctrl_c_to_w,
      o_aximm_w_to_c     => ctrl_w_to_c,
      i_axixb_clk        => xbar_clk,
      i_axixb_reset      => reset,
      i_controller_clk   => wrk_clk,
      i_controller_reset => wrk_resets,
      o_aximm_c_to_w     => wrk_c_to_w,
      i_aximm_w_to_c     => wrk_w_to_c);

  ------------------------------------------------------------------------------
  -- Worker side: a model of a worker with a memory
  ------------------------------------------------------------------------------
  worker_gen : for w in 0 to g_workers-1 generate
  begin

    clk_gen : process
    begin
      wait until i_run='1';
      loop
        wrk_clk(w) <= '0';
        wait for f_half_period(g_worker_async(w), g_worker_half_period(w));
        wrk_clk(w) <= '1';
        wait for f_half_period(g_worker_async(w), g_worker_half_period(w));
      end loop;
    end process clk_gen;

    -- Takes write address beats and checks them against what the controllers sent
    aw_accept : process
      variable rnd        : RandomPType;
      variable controller : integer;
      variable local      : natural;
      variable previous   : integer := -1;
    begin
      rnd.InitSeed(get_string_seed(g_seed, g_name & "worker aw" & to_string(w)));
      wrk_w_to_c(w).awready <= '0';
      loop
        wait until rising_edge(wrk_clk(w));
        if reset='1' then
          wrk_w_to_c(w).awready <= '0';
          aw_count(w)           <= (others => 0);
          previous              := -1;
        else
          if wrk_c_to_w(w).awvalid='1' and wrk_w_to_c(w).awready='1' then
            check_at_worker(w, true, wrk_c_to_w(w).awid, wrk_c_to_w(w).awaddr, wrk_c_to_w(w).awlen, wrk_c_to_w(w).awsize,
                            wrk_c_to_w(w).awburst, wrk_c_to_w(w).awlock, wrk_c_to_w(w).awcache, wrk_c_to_w(w).awprot,
                            wrk_c_to_w(w).awqos, controller, local);
            if controller >= 0 then
              aw_count(w)(controller) <= aw_count(w)(controller) + 1;
              if previous >= 0 and previous /= controller then
                aw_switches(w) <= aw_switches(w) + 1;
              end if;
              previous := controller;
              push(wr_burst_queue(w), to_integer(wrk_c_to_w(w).awid));
              push(wr_burst_queue(w), local);
              push(wr_burst_queue(w), to_integer(wrk_c_to_w(w).awlen));
            end if;
          end if;
          wrk_w_to_c(w).awready <= '1' when rnd.RandInt(0, 99) < wrk_ready_percent else '0';
        end if;
      end loop;
    end process aw_accept;

    -- Takes write data beats
    w_accept : process
      variable rnd : RandomPType;
    begin
      rnd.InitSeed(get_string_seed(g_seed, g_name & "worker w" & to_string(w)));
      wrk_w_to_c(w).wready <= '0';
      loop
        wait until rising_edge(wrk_clk(w));
        if reset='1' then
          wrk_w_to_c(w).wready <= '0';
          w_count(w)           <= 0;
        else
          if wrk_c_to_w(w).wvalid='1' and wrk_w_to_c(w).wready='1' then
            push_std_ulogic_vector(wr_data_queue(w), wrk_c_to_w(w).wdata);
            push_std_ulogic_vector(wr_data_queue(w), wrk_c_to_w(w).wstrb);
            push(wr_data_queue(w), wrk_c_to_w(w).wlast='1');
            w_count(w) <= w_count(w) + 1;
          end if;
          wrk_w_to_c(w).wready <= '1' when rnd.RandInt(0, 99) < wrk_ready_percent else '0';
        end if;
      end loop;
    end process w_accept;

    -- Puts the write data beats of the bursts in the memory, in the order of the write
    -- address beats, and asks for the write response after the last beat
    write_to_memory : process
      variable in_burst : boolean := false;
      variable id       : natural;
      variable address  : natural;
      variable len      : natural;
      variable beat     : natural;
      variable data     : std_logic_vector(g_data_width-1 downto 0);
      variable strobe   : std_logic_vector(c_bytes-1 downto 0);
      variable last     : boolean;
    begin
      loop
        wait until rising_edge(wrk_clk(w));
        if reset='1' then
          flush(wr_burst_queue(w));
          flush(wr_data_queue(w));
          flush(wr_resp_queue(w));
          in_burst := false;
        elsif not is_empty(wr_data_queue(w)) and (in_burst or not is_empty(wr_burst_queue(w))) then
          if not in_burst then
            id       := pop_integer(wr_burst_queue(w));
            address  := pop_integer(wr_burst_queue(w));
            len      := pop_integer(wr_burst_queue(w));
            beat     := 0;
            in_burst := true;
          end if;
          data   := pop_std_ulogic_vector(wr_data_queue(w));
          strobe := pop_std_ulogic_vector(wr_data_queue(w));
          last   := pop_boolean(wr_data_queue(w));
          for byte in 0 to c_bytes-1 loop
            if strobe(byte)='1' then
              write_byte(checked_memories(w), address + beat*c_bytes + byte, to_integer(unsigned(data(8*byte+7 downto 8*byte))));
            elsif strobe(byte)/='0' then
              check_failed(tag("unknown write strobe at worker " & to_string(w)));
            end if;
          end loop;
          check_equal(last, beat=len, tag("WLAST at worker " & to_string(w) & ", beat " & to_string(beat) & " of a burst of " & to_string(len+1)));
          if beat=len then
            push(wr_resp_queue(w), id);
            in_burst := false;
          else
            beat := beat + 1;
          end if;
        end if;
      end loop;
    end process write_to_memory;

    -- Sends the write responses
    b_send : process
      variable rnd : RandomPType;
      variable id  : unsigned(g_id_width-1 downto 0);
    begin
      rnd.InitSeed(get_string_seed(g_seed, g_name & "worker b" & to_string(w)));
      wrk_w_to_c(w).bvalid <= '0';
      wrk_w_to_c(w).bid    <= (others => '0');
      wrk_w_to_c(w).bresp  <= "00";
      loop
        wait until rising_edge(wrk_clk(w));
        if reset='0' and not is_empty(wr_resp_queue(w)) and rnd.RandInt(0, 99) < wrk_valid_percent then
          id := to_unsigned(pop_integer(wr_resp_queue(w)), g_id_width);
          wrk_w_to_c(w).bid    <= id;
          wrk_w_to_c(w).bresp  <= error_resp when id(g_id_width-1)='1' else "00";
          wrk_w_to_c(w).bvalid <= '1';
          wait until rising_edge(wrk_clk(w)) and (wrk_c_to_w(w).bready='1' or reset='1');
          wrk_w_to_c(w).bvalid <= '0';
        end if;
      end loop;
    end process b_send;

    -- Takes read address beats and checks them against what the controllers sent
    ar_accept : process
      variable rnd        : RandomPType;
      variable controller : integer;
      variable local      : natural;
      variable previous   : integer := -1;
    begin
      rnd.InitSeed(get_string_seed(g_seed, g_name & "worker ar" & to_string(w)));
      wrk_w_to_c(w).arready <= '0';
      loop
        wait until rising_edge(wrk_clk(w));
        if reset='1' then
          wrk_w_to_c(w).arready <= '0';
          ar_count(w)           <= (others => 0);
          previous              := -1;
        else
          if wrk_c_to_w(w).arvalid='1' and wrk_w_to_c(w).arready='1' then
            check_at_worker(w, false, wrk_c_to_w(w).arid, wrk_c_to_w(w).araddr, wrk_c_to_w(w).arlen, wrk_c_to_w(w).arsize,
                            wrk_c_to_w(w).arburst, wrk_c_to_w(w).arlock, wrk_c_to_w(w).arcache, wrk_c_to_w(w).arprot,
                            wrk_c_to_w(w).arqos, controller, local);
            if controller >= 0 then
              ar_count(w)(controller) <= ar_count(w)(controller) + 1;
              if previous >= 0 and previous /= controller then
                ar_switches(w) <= ar_switches(w) + 1;
              end if;
              previous := controller;
              push(rd_burst_queue(w), to_integer(wrk_c_to_w(w).arid));
              push(rd_burst_queue(w), local);
              push(rd_burst_queue(w), to_integer(wrk_c_to_w(w).arlen));
            end if;
          end if;
          wrk_w_to_c(w).arready <= '1' when rnd.RandInt(0, 99) < wrk_ready_percent else '0';
        end if;
      end loop;
    end process ar_accept;

    -- Sends the read data of the bursts from the memory
    r_send : process
      variable rnd     : RandomPType;
      variable id      : unsigned(g_id_width-1 downto 0);
      variable address : natural;
      variable len     : natural;
    begin
      rnd.InitSeed(get_string_seed(g_seed, g_name & "worker r" & to_string(w)));
      wrk_w_to_c(w).rvalid <= '0';
      wrk_w_to_c(w).rid    <= (others => '0');
      wrk_w_to_c(w).rdata  <= (others => '0');
      wrk_w_to_c(w).rresp  <= "00";
      wrk_w_to_c(w).rlast  <= '0';
      loop
        wait until rising_edge(wrk_clk(w));
        if reset='1' then
          flush(rd_burst_queue(w));
        elsif not is_empty(rd_burst_queue(w)) then
          id      := to_unsigned(pop_integer(rd_burst_queue(w)), g_id_width);
          address := pop_integer(rd_burst_queue(w));
          len     := pop_integer(rd_burst_queue(w));
          beats : for beat in 0 to len loop
            while reset='0' and rnd.RandInt(0, 99) >= wrk_valid_percent loop
              wait until rising_edge(wrk_clk(w));
            end loop;
            exit beats when reset='1';
            wrk_w_to_c(w).rid    <= id;
            wrk_w_to_c(w).rdata  <= read_word(checked_memories(w), address + beat*c_bytes, c_bytes);
            wrk_w_to_c(w).rresp  <= error_resp when id(g_id_width-1)='1' else "00";
            wrk_w_to_c(w).rlast  <= '1' when beat=len else '0';
            wrk_w_to_c(w).rvalid <= '1';
            wait until rising_edge(wrk_clk(w)) and (wrk_c_to_w(w).rready='1' or reset='1');
            wrk_w_to_c(w).rvalid <= '0';
            exit beats when reset='1';
          end loop beats;
        end if;
      end loop;
    end process r_send;

    -- Counts how long each channel is held back, and checks that a request that is
    -- waiting at the worker stays as it is
    worker_monitor : process (wrk_clk(w))
      variable before       : t_c_to_w;
      variable before_ready : t_w_to_c;
      variable armed        : boolean := false;
    begin
      if rising_edge(wrk_clk(w)) then
        if reset='1' then
          armed := false;
          w_aw_valid(w) <= 0;
          w_w_valid(w)  <= 0;
          w_ar_valid(w) <= 0;
        else
          if wrk_c_to_w(w).awvalid='1' then
            w_aw_valid(w) <= w_aw_valid(w) + 1;
            if wrk_w_to_c(w).awready='0' then
              w_aw_stall(w) <= w_aw_stall(w) + 1;
            end if;
          end if;
          if wrk_c_to_w(w).wvalid='1' then
            w_w_valid(w) <= w_w_valid(w) + 1;
            if wrk_w_to_c(w).wready='0' then
              w_w_stall(w) <= w_w_stall(w) + 1;
            end if;
          end if;
          if wrk_c_to_w(w).arvalid='1' then
            w_ar_valid(w) <= w_ar_valid(w) + 1;
            if wrk_w_to_c(w).arready='0' then
              w_ar_stall(w) <= w_ar_stall(w) + 1;
            end if;
          end if;
          if wrk_w_to_c(w).bvalid='1' and wrk_c_to_w(w).bready='0' then
            w_b_stall(w) <= w_b_stall(w) + 1;
          end if;
          if wrk_w_to_c(w).rvalid='1' and wrk_c_to_w(w).rready='0' then
            w_r_stall(w) <= w_r_stall(w) + 1;
          end if;
          if armed and before.awvalid='1' and before_ready.awready='0' then
            check(wrk_c_to_w(w).awvalid='1' and wrk_c_to_w(w).awid=before.awid and wrk_c_to_w(w).awaddr=before.awaddr
                  and wrk_c_to_w(w).awlen=before.awlen and wrk_c_to_w(w).awsize=before.awsize and wrk_c_to_w(w).awburst=before.awburst
                  and wrk_c_to_w(w).awlock=before.awlock and wrk_c_to_w(w).awcache=before.awcache and wrk_c_to_w(w).awprot=before.awprot
                  and wrk_c_to_w(w).awqos=before.awqos,
                  tag("a write address beat that was waiting at worker " & to_string(w) & " changed"));
          end if;
          if armed and before.wvalid='1' and before_ready.wready='0' then
            check(wrk_c_to_w(w).wvalid='1' and wrk_c_to_w(w).wdata=before.wdata and wrk_c_to_w(w).wstrb=before.wstrb
                  and wrk_c_to_w(w).wlast=before.wlast,
                  tag("a write data beat that was waiting at worker " & to_string(w) & " changed"));
          end if;
          if armed and before.arvalid='1' and before_ready.arready='0' then
            check(wrk_c_to_w(w).arvalid='1' and wrk_c_to_w(w).arid=before.arid and wrk_c_to_w(w).araddr=before.araddr
                  and wrk_c_to_w(w).arlen=before.arlen and wrk_c_to_w(w).arsize=before.arsize and wrk_c_to_w(w).arburst=before.arburst
                  and wrk_c_to_w(w).arlock=before.arlock and wrk_c_to_w(w).arcache=before.arcache and wrk_c_to_w(w).arprot=before.arprot
                  and wrk_c_to_w(w).arqos=before.arqos,
                  tag("a read address beat that was waiting at worker " & to_string(w) & " changed"));
          end if;
          before       := wrk_c_to_w(w);
          before_ready := wrk_w_to_c(w);
          armed        := true;
        end if;
      end if;
    end process worker_monitor;

  end generate worker_gen;

end architecture aximm_cross_bar_1_0_harness_arch;

--------------------------------------------------------------------------------
-- The testbench
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib;
context vunit_lib.vunit_context;

library siriushdl;
use siriushdl.pkg_sirius_def.all;

use work.tb_aximm_cross_bar_1_0_pkg.all;

entity tb_aximm_cross_bar_1_0 is
  generic (runner_cfg : string);
end entity tb_aximm_cross_bar_1_0;

architecture tb_aximm_cross_bar_1_0_arch of tb_aximm_cross_bar_1_0 is
constant c_num_uuts      : integer := 6;
constant c_plain         : integer := 0;
constant c_datacollector : integer := 1;
constant c_demo          : integer := 2;
constant c_crossings     : integer := 3;
constant c_single        : integer := 4;
constant c_one_clock     : integer := 5;
subtype t_uuts is std_logic_vector(0 to c_num_uuts-1);
constant c_all           : t_uuts := "111111";
constant c_asynchronous  : t_uuts := "010100"; -- those with clocks of their own on some ports
constant c_two_ctrl      : t_uuts := "111101"; -- those with two or more controllers
constant c_two_workers   : t_uuts := "100111"; -- those with two or more workers

signal test         : t_test := t_every_pair;
signal run_uut      : t_uuts := (others => '0');
signal done         : t_uuts;
signal bursts       : integer_array(0 to c_num_uuts-1);
signal other_clocks : boolean := false;

function f_only(uut : natural) return t_uuts is
  variable result : t_uuts := (others => '0');
begin
  result(uut) := '1';
  return result;
end function f_only;

begin

  test_runner_watchdog(runner, 200 ms);

  main : process
    -- Run a test on some of the crossbars, at the same time, and wait until all are done
    procedure run_on(uuts : t_uuts; which : t_test) is
    begin
      test    <= which;
      run_uut <= uuts;
      wait until (done and uuts) = uuts;
      for uut in uuts'range loop
        if uuts(uut)='1' then
          check(bursts(uut) > 0, "crossbar " & to_string(uut) & " must have passed some bursts");
          info("crossbar " & to_string(uut) & ": " & to_string(bursts(uut)) & " bursts answered and checked");
        end if;
      end loop;
    end procedure run_on;
  begin
    test_runner_setup(runner, runner_cfg);

    while test_suite loop
      if run("every_controller_reaches_every_worker") then
        run_on(c_all, t_every_pair);
      elsif run("two_controllers_share_a_worker") then
        run_on(c_two_ctrl, t_shared_worker);
      elsif run("one_controller_alternates_between_workers") then
        run_on(c_two_workers, t_alternate);
      elsif run("random_traffic") then
        run_on(c_all, t_random);
      elsif run("random_traffic_other_clock_ratios") then
        other_clocks <= true;
        run_on(c_asynchronous, t_random);
      elsif run("unmapped_address_gets_an_error") then
        run_on(c_all, t_unmapped);
      elsif run("unmapped_writes_back_to_back_keep_their_ids") then
        run_on(c_all, t_unmapped_back_to_back);
      elsif run("worker_error_responses_reach_their_controller") then
        run_on(c_all, t_worker_errors);
      elsif run("back_pressure_on_every_channel") then
        run_on(c_all, t_back_pressure);
      elsif run("write_only_controller_takes_no_reads") then
        run_on(f_only(c_crossings), t_wo_controller);
      elsif run("read_only_controller_takes_no_writes") then
        run_on(f_only(c_crossings), t_ro_controller);
      elsif run("write_only_worker_gets_no_reads") then
        run_on(f_only(c_crossings), t_wo_worker);
      elsif run("read_only_worker_gets_no_writes") then
        run_on(f_only(c_crossings), t_ro_worker);
      elsif run("one_clock_write_only_controller_takes_no_reads") then
        run_on(f_only(c_one_clock), t_wo_controller);
      elsif run("one_clock_read_only_controller_takes_no_writes") then
        run_on(f_only(c_one_clock), t_ro_controller);
      elsif run("one_clock_write_only_worker_gets_no_reads") then
        run_on(f_only(c_one_clock), t_wo_worker);
      elsif run("one_clock_read_only_worker_gets_no_writes") then
        run_on(f_only(c_one_clock), t_ro_worker);
      elsif run("datacollector_write_only_controller_takes_no_reads") then
        run_on(f_only(c_datacollector), t_wo_controller);
      elsif run("reset_in_the_middle_of_traffic") then
        run_on(c_all, t_reset);
      end if;
    end loop;

    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  -- The default generics of the crossbar, three controllers and three workers on one clock.
  -- Addresses below 10000000 and from 30000000 to 7FFFFFFF belong to no worker.
  plain_inst : entity work.aximm_cross_bar_1_0_harness
    generic map (
      g_name                   => "plain",
      g_seed                   => runner_cfg,
      g_controllers            => 3,
      g_controller_ports       => (0 => 0, 1 => 0, 2 => 0),
      g_controller_async       => "000",
      g_controller_half_period => (5 ns, 5 ns, 5 ns),
      g_workers                => 3,
      g_worker_ports           => (0 => 0, 1 => 0, 2 => 0),
      g_worker_async           => "000",
      g_worker_half_period     => (5 ns, 5 ns, 5 ns),
      g_addr_width             => 32,
      g_data_width             => 32,
      g_id_width               => 8,
      g_linger_cycles          => 8,
      g_max_burst_log2         => 3,
      g_worker_address         => (0 => x"10000000", 1 => x"20000000", 2 => x"80000000"),
      g_worker_mask            => (0 => x"F0000000", 1 => x"F0000000", 2 => x"C0000000"),
      g_memory_bits            => 16,
      g_max_beats              => 16)
    port map (
      i_test         => test,
      i_run          => run_uut(c_plain),
      i_other_clocks => other_clocks,
      o_done         => done(c_plain),
      o_bursts       => bursts(c_plain));

  -- aximm_datacollector_ddr_1_0 and _2_0: the host (controller 0) on its own clock, the
  -- data collector (controller 1) set to write only, one DDR memory
  datacollector_inst : entity work.aximm_cross_bar_1_0_harness
    generic map (
      g_name                   => "datacollector",
      g_seed                   => runner_cfg,
      g_controllers            => 2,
      g_controller_ports       => (0 => 0, 1 => 1),
      g_controller_async       => "01",
      g_controller_half_period => (6.3 ns, 5 ns),
      g_workers                => 1,
      g_worker_ports           => (0 => 0),
      g_worker_async           => "0",
      g_worker_half_period     => (0 => 5 ns),
      g_addr_width             => 64,
      g_data_width             => 512,
      g_id_width               => 4,
      g_linger_cycles          => 8,
      g_max_burst_log2         => 3,
      g_worker_address         => (0 => x"0000000000000000"),
      g_worker_mask            => (0 => x"FFFFFFFE00000000"),
      g_memory_bits            => 20,
      g_max_beats              => 8)
    port map (
      i_test         => test,
      i_run          => run_uut(c_datacollector),
      i_other_clocks => other_clocks,
      o_done         => done(c_datacollector),
      o_bursts       => bursts(c_datacollector));

  -- dbe_proto_top_intel_demo_1_0: two controllers and one DDR memory, all on one clock
  demo_inst : entity work.aximm_cross_bar_1_0_harness
    generic map (
      g_name                   => "demo",
      g_seed                   => runner_cfg,
      g_controllers            => 2,
      g_controller_ports       => (0 => 0, 1 => 0),
      g_controller_async       => "00",
      g_controller_half_period => (5 ns, 5 ns),
      g_workers                => 1,
      g_worker_ports           => (0 => 0),
      g_worker_async           => "0",
      g_worker_half_period     => (0 => 5 ns),
      g_addr_width             => 64,
      g_data_width             => 512,
      g_id_width               => 4,
      g_linger_cycles          => 8,
      g_max_burst_log2         => 3,
      g_worker_address         => (0 => x"0000000000000000"),
      g_worker_mask            => (0 => x"FFFFFFFE00000000"),
      g_memory_bits            => 20,
      g_max_beats              => 8)
    port map (
      i_test         => test,
      i_run          => run_uut(c_demo),
      i_other_clocks => other_clocks,
      o_done         => done(c_demo),
      o_bursts       => bursts(c_demo));

  -- Clocks of their own on both sides, faster and slower than the crossbar clock, with
  -- write only and read only ports. Worker 3 has a small address range next to worker 2.
  crossings_inst : entity work.aximm_cross_bar_1_0_harness
    generic map (
      g_name                   => "crossings",
      g_seed                   => runner_cfg,
      g_controllers            => 4,
      g_controller_ports       => (0 => 0, 1 => 1, 2 => 2, 3 => 0),
      g_controller_async       => "0111",
      g_controller_half_period => (3.7 ns, 11.9 ns, 6.1 ns, 5 ns),
      g_workers                => 4,
      g_worker_ports           => (0 => 0, 1 => 1, 2 => 2, 3 => 0),
      g_worker_async           => "0111",
      g_worker_half_period     => (8.3 ns, 4.1 ns, 13.7 ns, 5 ns),
      g_addr_width             => 40,
      g_data_width             => 64,
      g_id_width               => 5,
      g_linger_cycles          => 0,
      g_max_burst_log2         => 2,
      g_worker_address         => (0 => x"0000000000", 1 => x"0100000000", 2 => x"8000000000", 3 => x"4000000000"),
      g_worker_mask            => (0 => x"FF00000000", 1 => x"FF00000000", 2 => x"C000000000", 3 => x"FFFFF00000"),
      g_memory_bits            => 16,
      g_max_beats              => 16)
    port map (
      i_test         => test,
      i_run          => run_uut(c_crossings),
      i_other_clocks => other_clocks,
      o_done         => done(c_crossings),
      o_bursts       => bursts(c_crossings));

  -- One controller, narrow buses
  single_inst : entity work.aximm_cross_bar_1_0_harness
    generic map (
      g_name                   => "single",
      g_seed                   => runner_cfg,
      g_controllers            => 1,
      g_controller_ports       => (0 => 0),
      g_controller_async       => "0",
      g_controller_half_period => (0 => 5 ns),
      g_workers                => 2,
      g_worker_ports           => (0 => 0, 1 => 0),
      g_worker_async           => "00",
      g_worker_half_period     => (5 ns, 5 ns),
      g_addr_width             => 16,
      g_data_width             => 16,
      g_id_width               => 2,
      g_linger_cycles          => 3,
      g_max_burst_log2         => 4,
      g_worker_address         => (0 => x"4000", 1 => x"8000"),
      g_worker_mask            => (0 => x"C000", 1 => x"C000"),
      g_memory_bits            => 14,
      g_max_beats              => 32)
    port map (
      i_test         => test,
      i_run          => run_uut(c_single),
      i_other_clocks => other_clocks,
      o_done         => done(c_single),
      o_bursts       => bursts(c_single));

  -- Write only and read only ports on the clock of the crossbar
  one_clock_inst : entity work.aximm_cross_bar_1_0_harness
    generic map (
      g_name                   => "one_clock",
      g_seed                   => runner_cfg,
      g_controllers            => 3,
      g_controller_ports       => (0 => 0, 1 => 1, 2 => 2),
      g_controller_async       => "000",
      g_controller_half_period => (5 ns, 5 ns, 5 ns),
      g_workers                => 3,
      g_worker_ports           => (0 => 0, 1 => 1, 2 => 2),
      g_worker_async           => "000",
      g_worker_half_period     => (5 ns, 5 ns, 5 ns),
      g_addr_width             => 32,
      g_data_width             => 32,
      g_id_width               => 4,
      g_linger_cycles          => 4,
      g_max_burst_log2         => 3,
      g_worker_address         => (0 => x"10000000", 1 => x"20000000", 2 => x"80000000"),
      g_worker_mask            => (0 => x"F0000000", 1 => x"F0000000", 2 => x"C0000000"),
      g_memory_bits            => 16,
      g_max_beats              => 16)
    port map (
      i_test         => test,
      i_run          => run_uut(c_one_clock),
      i_other_clocks => other_clocks,
      o_done         => done(c_one_clock),
      o_bursts       => bursts(c_one_clock));

end architecture tb_aximm_cross_bar_1_0_arch;
