--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  tb_wb2axip_afifo_compare_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Compares wb2axip_afifo_1_0 (VHDL) with afifo.v (WB2AXIP), cycle by cycle
--
-- Both get the same inputs on two unrelated clocks. o_wr_full is compared in every cycle of
-- the write clock, o_rd_data and o_rd_empty in every cycle of the read clock, each half a
-- period after the active edge so that combinational outputs have settled. Needs a mixed
-- language simulator.
--   random            writes and reads with a share of active cycles that changes every few
--                     hundred cycles; now and then a reset of both sides or of one side only.
--                     A write is held, with its data, until the FIFO takes it.
--   directed          fill to full, drain to empty, both at once, reset while full, reset of
--                     the write side only and of the read side only, writes pushed at a full
--                     FIFO with changing data
--   write_reset_late  the write side is not in reset at the start and gets its first reset
--                     later: its registers start undefined in both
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

library siriushdl;
library wb2axip;

entity tb_wb2axip_afifo_compare_1_0 is
  generic (
    runner_cfg           : string;
    g_lgfifo             : natural := 3;
    g_width              : natural := 16;
    g_nff                : natural := 2;
    g_write_on_posedge   : natural := 1;
    g_opt_register_reads : natural := 1;
    -- Clock periods and the delay of the read clock, in picoseconds (even numbers)
    g_wclk_period_ps     : natural := 10000;
    g_rclk_period_ps     : natural := 7310;
    g_rclk_phase_ps      : natural := 1700;
    g_cycles             : natural := 30000
  );
end entity tb_wb2axip_afifo_compare_1_0;

architecture tb of tb_wb2axip_afifo_compare_1_0 is

  component wb2axip_afifo
    generic (
      LGFIFO             : integer;
      WIDTH              : integer;
      NFF                : integer;
      WRITE_ON_POSEDGE   : integer;
      OPT_REGISTER_READS : integer
    );
    port (
      i_wclk       : in  std_logic;
      i_wr_reset_n : in  std_logic;
      i_wr         : in  std_logic;
      i_wr_data    : in  std_logic_vector(WIDTH-1 downto 0);
      o_wr_full    : out std_logic;
      i_rclk       : in  std_logic;
      i_rd_reset_n : in  std_logic;
      i_rd         : in  std_logic;
      o_rd_data    : out std_logic_vector(WIDTH-1 downto 0);
      o_rd_empty   : out std_logic
    );
  end component;

  constant c_wclk_period : time := g_wclk_period_ps * 1 ps;
  constant c_rclk_period : time := g_rclk_period_ps * 1 ps;
  constant c_rclk_phase  : time := g_rclk_phase_ps * 1 ps;

  -- Level of the write clock right after its active edge
  function f_wr_edge return std_logic is
  begin
    if g_write_on_posedge = 1 then return '1'; end if;
    return '0';
  end function;
  constant c_wr_edge : std_logic := f_wr_edge;

  signal wclk      : std_logic := '0';
  signal rclk      : std_logic := '0';
  signal test_done : boolean := false;

  -- What the test asks of the two stimulus processes
  signal started    : boolean := false;
  signal wr_rst_req : boolean := true;
  signal rd_rst_req : boolean := true;
  signal k_wr_pct   : integer := 0;     -- share of cycles with a write offered, in percent
  signal k_rd_pct   : integer := 0;     -- share of cycles with i_rd high, in percent
  signal k_wr_hold  : boolean := true;  -- a write that was not taken is repeated unchanged

  signal wr_reset_n : std_logic := '1';
  signal wr         : std_logic := '0';
  signal wr_data    : std_logic_vector(g_width-1 downto 0) := (others => '0');
  signal rd_reset_n : std_logic := '1';
  signal rd         : std_logic := '0';

  signal v_wr_full,  h_wr_full  : std_logic;
  signal v_rd_empty, h_rd_empty : std_logic;
  signal v_rd_data,  h_rd_data  : std_logic_vector(g_width-1 downto 0);

  signal wr_cycles  : natural := 0;
  signal rd_cycles  : natural := 0;
  signal writes     : natural := 0;
  signal reads      : natural := 0;
  signal full_seen  : natural := 0;
  signal empty_seen : natural := 0;

  -- Bits that are not 0 or 1 count as equal to each other: Verilog shows X where VHDL shows U
  function f_same(a, b : std_logic_vector) return boolean is
    variable xa : std_logic_vector(a'length-1 downto 0) := to_x01(a);
    variable xb : std_logic_vector(b'length-1 downto 0) := to_x01(b);
  begin
    return xa = xb;
  end function;

  function f_sl(b : boolean) return std_logic is
  begin
    if b then return '1'; end if;
    return '0';
  end function;

begin

  -- With a phase of zero and equal periods the edges of the two clocks coincide. Both clocks
  -- are made with "after" so that coinciding edges also fall in the same simulation delta.
  wclk <= not wclk after c_wclk_period/2 when not test_done;

  rclk_proc : process
  begin
    wait for c_rclk_phase;
    while not test_done loop
      rclk <= '1' after c_rclk_period/2, '0' after c_rclk_period;
      wait for c_rclk_period;
    end loop;
    wait;
  end process rclk_proc;

  verilog_inst : component wb2axip_afifo
    generic map (
      LGFIFO => g_lgfifo, WIDTH => g_width, NFF => g_nff,
      WRITE_ON_POSEDGE => g_write_on_posedge, OPT_REGISTER_READS => g_opt_register_reads)
    port map (
      i_wclk => wclk, i_wr_reset_n => wr_reset_n, i_wr => wr, i_wr_data => wr_data,
      o_wr_full => v_wr_full,
      i_rclk => rclk, i_rd_reset_n => rd_reset_n, i_rd => rd,
      o_rd_data => v_rd_data, o_rd_empty => v_rd_empty);

  vhdl_inst : entity siriushdl.wb2axip_afifo_1_0
    generic map (
      LGFIFO => g_lgfifo, WIDTH => g_width, NFF => g_nff,
      WRITE_ON_POSEDGE => g_write_on_posedge, OPT_REGISTER_READS => g_opt_register_reads)
    port map (
      i_wclk => wclk, i_wr_reset_n => wr_reset_n, i_wr => wr, i_wr_data => wr_data,
      o_wr_full => h_wr_full,
      i_rclk => rclk, i_rd_reset_n => rd_reset_n, i_rd => rd,
      o_rd_data => h_rd_data, o_rd_empty => h_rd_empty);

  ------------------------------------------------------------------------------
  -- The comparison, in every cycle of each clock
  ------------------------------------------------------------------------------
  wr_compare_proc : process
  begin
    wait until wclk'event and wclk = not c_wr_edge;
    check(f_same((0 => v_wr_full), (0 => h_wr_full)),
          "o_wr_full differs: Verilog " & to_string(v_wr_full) & " VHDL " & to_string(h_wr_full));
    wr_cycles <= wr_cycles + 1;
    if wr_reset_n = '1' and h_wr_full = '1' then
      full_seen <= full_seen + 1;
    end if;
    if wr_reset_n = '1' and wr = '1' and h_wr_full = '0' then
      writes <= writes + 1;
    end if;
  end process wr_compare_proc;

  rd_compare_proc : process(rclk)
  begin
    if falling_edge(rclk) then
      check(f_same((0 => v_rd_empty), (0 => h_rd_empty)),
            "o_rd_empty differs: Verilog " & to_string(v_rd_empty) & " VHDL " & to_string(h_rd_empty));
      check(f_same(v_rd_data, h_rd_data),
            "o_rd_data differs: Verilog " & to_hstring(v_rd_data) & " VHDL " & to_hstring(h_rd_data));
      rd_cycles <= rd_cycles + 1;
      if rd_reset_n = '1' and h_rd_empty = '1' then
        empty_seen <= empty_seen + 1;
      end if;
      if rd_reset_n = '1' and rd = '1' and h_rd_empty = '0' then
        reads <= reads + 1;
      end if;
    end if;
  end process rd_compare_proc;

  ------------------------------------------------------------------------------
  -- Stimulus of the write side, in step with the write clock
  ------------------------------------------------------------------------------
  wr_stim_proc : process
    variable rnd : RandomPType;
  begin
    rnd.InitSeed(get_string_seed(runner_cfg) & "wr");
    wait until started;
    wr_reset_n <= not f_sl(wr_rst_req);
    loop
      wait until wclk'event and wclk = c_wr_edge;
      if wr_rst_req then
        wr_reset_n <= '0';
        wr         <= '0';
      else
        wr_reset_n <= '1';
        -- A write that the FIFO did not take stays as it is
        if not (k_wr_hold and wr = '1' and h_wr_full = '1') then
          wr      <= f_sl(rnd.RandInt(0, 99) < k_wr_pct);
          wr_data <= rnd.RandSlv(g_width);
        end if;
      end if;
    end loop;
  end process wr_stim_proc;

  ------------------------------------------------------------------------------
  -- Stimulus of the read side, in step with the read clock
  ------------------------------------------------------------------------------
  rd_stim_proc : process
    variable rnd : RandomPType;
  begin
    rnd.InitSeed(get_string_seed(runner_cfg) & "rd");
    wait until started;
    rd_reset_n <= not f_sl(rd_rst_req);
    loop
      wait until rising_edge(rclk);
      if rd_rst_req then
        rd_reset_n <= '0';
        rd         <= '0';
      else
        rd_reset_n <= '1';
        rd         <= f_sl(rnd.RandInt(0, 99) < k_rd_pct);
      end if;
    end loop;
  end process rd_stim_proc;

  ------------------------------------------------------------------------------
  -- The tests
  ------------------------------------------------------------------------------
  main : process
    variable rnd  : RandomPType;
    variable pick : integer;

    procedure wait_w(n : natural) is
    begin
      for i in 1 to n loop
        wait until wclk'event and wclk = c_wr_edge;
      end loop;
    end procedure;

    procedure wait_r(n : natural) is
    begin
      for i in 1 to n loop
        wait until rising_edge(rclk);
      end loop;
    end procedure;

    -- Long enough for either side to move a whole FIFO and for the flags to cross
    procedure wait_both is
    begin
      wait_w(2**g_lgfifo + 4*g_nff + 20);
      wait_r(2**g_lgfifo + 4*g_nff + 20);
    end procedure;

    procedure rates(wr_pct, rd_pct : integer) is
    begin
      k_wr_pct <= wr_pct;
      k_rd_pct <= rd_pct;
    end procedure;

    procedure reset(wr_side, rd_side : boolean; n : natural := 3) is
    begin
      wr_rst_req <= wr_side;
      rd_rst_req <= rd_side;
      wait_w(n);
      wait_r(n);
      wr_rst_req <= false;
      rd_rst_req <= false;
    end procedure;

    procedure fill is
    begin
      rates(100, 0);
      wait_both;
      check_equal(h_wr_full, '1', "the FIFO did not fill");
    end procedure;

    procedure drain is
    begin
      rates(0, 100);
      wait_both;
      check_equal(h_rd_empty, '1', "the FIFO did not drain");
    end procedure;
  begin
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(get_string_seed(runner_cfg));

    while test_suite loop
      if run("random") then
        started <= true;
        reset(true, true);
        while wr_cycles < g_cycles or rd_cycles < g_cycles loop
          rates(rnd.RandInt(0, 4) * 25, rnd.RandInt(0, 4) * 25);
          pick := rnd.RandInt(0, 23);
          if pick = 0 then
            reset(true, true, rnd.RandInt(1, 4));
          elsif pick = 1 then
            reset(true, false, rnd.RandInt(1, 4));
          elsif pick = 2 then
            reset(false, true, rnd.RandInt(1, 4));
          end if;
          wait_w(rnd.RandInt(20, 400));
        end loop;
        check(writes > g_cycles/20, "too few words written: " & to_string(writes));
        check(reads > g_cycles/20, "too few words read: " & to_string(reads));
        check(full_seen > 100, "the FIFO was hardly ever full: " & to_string(full_seen));
        check(empty_seen > 100, "the FIFO was hardly ever empty: " & to_string(empty_seen));

      elsif run("directed") then
        started <= true;
        reset(true, true);
        wait_both;
        -- fill to full, drain to empty, twice so that the addresses wrap
        fill; drain; fill; drain;
        -- both sides at full speed, then each side slower than the other
        rates(100, 100); wait_both; wait_both;
        rates(100, 25);  wait_both; wait_both;
        rates(25, 100);  wait_both; wait_both;
        -- reset of both sides while full
        fill;
        reset(true, true);
        wait_both;
        check_equal(h_wr_full, '1', "the FIFO did not fill again after the reset");
        drain;
        -- reset of the write side only while full, then run on
        fill;
        reset(true, false);
        rates(100, 100); wait_both; wait_both;
        -- reset of the read side only while full, then run on
        reset(true, true);
        fill;
        reset(false, true);
        rates(100, 100); wait_both; wait_both;
        -- one cycle resets while words flow
        reset(true, true, 1); wait_both;
        reset(true, false, 1); wait_both;
        reset(false, true, 1); wait_both;
        -- writes pushed at a full FIFO with data that changes every cycle
        reset(true, true);
        k_wr_hold <= false;
        fill;
        wait_both;
        k_wr_hold <= true;
        drain;
        check(writes > 6 * 2**g_lgfifo, "too few words written: " & to_string(writes));
        check(reads > 6 * 2**g_lgfifo, "too few words read: " & to_string(reads));
        check(full_seen > 0 and empty_seen > 0, "full or empty was never seen");

      elsif run("write_reset_late") then
        -- Only the read side starts in reset. The write side registers are undefined, and
        -- so becomes what the read side gets from them.
        wr_rst_req <= false;
        rd_rst_req <= true;
        started    <= true;
        wait_r(3);
        rd_rst_req <= false;
        rates(100, 50);
        wait_both;
        check_equal(writes, 0, "words written by a write side that was never reset");
        reset(true, false);
        wait_both;
        reset(true, true);
        rates(100, 100);
        wait_both; wait_both;
        check(writes > 2**g_lgfifo, "too few words written: " & to_string(writes));
        check(reads > 2**g_lgfifo, "too few words read: " & to_string(reads));
      end if;
    end loop;

    wait_w(2);
    info("Compared " & to_string(wr_cycles) & " write clock cycles and " & to_string(rd_cycles)
         & " read clock cycles in " & to_string(now) & ": " & to_string(writes) & " words written, "
         & to_string(reads) & " read, full in " & to_string(full_seen) & " cycles, empty in "
         & to_string(empty_seen));
    test_done <= true;
    test_runner_cleanup(runner);
  end process main;

  test_runner_watchdog(runner, 200 ms);

end architecture tb;
