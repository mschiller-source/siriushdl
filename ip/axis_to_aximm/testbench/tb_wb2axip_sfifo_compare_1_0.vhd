--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  tb_wb2axip_sfifo_compare_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Compares wb2axip_sfifo_1_0 (VHDL) with wb2axip_sfifo.v (WB2AXIP), cycle by cycle
--
-- Both get the same inputs. Every output of the two is compared in every clock cycle, at the
-- falling edge, so that combinational outputs have settled. Needs a mixed language simulator.
--   random    write, read and data are random, with a reset now and then; the share of
--             cycles with a write and with a read changes every few hundred cycles, so the
--             FIFO runs full, runs empty and sits in between
--   directed  fill past full, drain past empty, read and write together when full and when
--             empty, one word in and out, reset while full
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

entity tb_wb2axip_sfifo_compare_1_0 is
  generic (
    runner_cfg          : string;
    g_bw                : natural := 8;
    g_lgflen            : natural := 4;
    g_opt_async_read    : natural := 1;
    g_opt_write_on_full : natural := 0;
    g_opt_read_on_empty : natural := 0;
    g_cycles            : natural := 40000
  );
end entity tb_wb2axip_sfifo_compare_1_0;

architecture tb of tb_wb2axip_sfifo_compare_1_0 is

  component wb2axip_sfifo
    generic (
      BW                : integer;
      LGFLEN            : integer;
      OPT_ASYNC_READ    : integer;
      OPT_WRITE_ON_FULL : integer;
      OPT_READ_ON_EMPTY : integer
    );
    port (
      i_clk   : in  std_logic;
      i_reset : in  std_logic;
      i_wr    : in  std_logic;
      i_data  : in  std_logic_vector(BW-1 downto 0);
      o_full  : out std_logic;
      o_fill  : out std_logic_vector(LGFLEN downto 0);
      i_rd    : in  std_logic;
      o_data  : out std_logic_vector(BW-1 downto 0);
      o_empty : out std_logic
    );
  end component;

  constant c_clk_period : time := 10 ns;
  constant c_depth      : natural := 2**g_lgflen;
  -- Cycles for which the share of writes and reads stays the same: long enough to fill
  constant c_phase      : natural := maximum(512, 4*c_depth);

  signal clk       : std_logic := '0';
  signal test_done : boolean := false;
  signal reset     : std_logic := '1';
  signal wr        : std_logic := '0';
  signal rd        : std_logic := '0';
  signal data      : std_logic_vector(g_bw-1 downto 0) := (others => '0');

  signal v_full,  h_full  : std_logic;
  signal v_empty, h_empty : std_logic;
  signal v_fill,  h_fill  : std_logic_vector(g_lgflen downto 0);
  signal v_data,  h_data  : std_logic_vector(g_bw-1 downto 0);

  signal cycles_compared : natural := 0;
  signal words_in        : natural := 0;
  signal words_out       : natural := 0;
  signal full_cycles     : natural := 0;
  signal empty_cycles    : natural := 0;
  signal refused_writes  : natural := 0;
  signal refused_reads   : natural := 0;

  -- Bits that are not 0 or 1 count as equal to each other: Verilog shows X where VHDL shows U
  function f_same(a, b : std_logic_vector) return boolean is
    variable xa : std_logic_vector(a'length-1 downto 0) := to_x01(a);
    variable xb : std_logic_vector(b'length-1 downto 0) := to_x01(b);
  begin
    return xa = xb;
  end function;

begin

  clk <= not clk after c_clk_period/2 when not test_done;

  verilog_inst : component wb2axip_sfifo
    generic map (
      BW => g_bw, LGFLEN => g_lgflen, OPT_ASYNC_READ => g_opt_async_read,
      OPT_WRITE_ON_FULL => g_opt_write_on_full, OPT_READ_ON_EMPTY => g_opt_read_on_empty)
    port map (
      i_clk => clk, i_reset => reset, i_wr => wr, i_data => data, o_full => v_full,
      o_fill => v_fill, i_rd => rd, o_data => v_data, o_empty => v_empty);

  vhdl_inst : entity siriushdl.wb2axip_sfifo_1_0
    generic map (
      BW => g_bw, LGFLEN => g_lgflen, OPT_ASYNC_READ => g_opt_async_read,
      OPT_WRITE_ON_FULL => g_opt_write_on_full, OPT_READ_ON_EMPTY => g_opt_read_on_empty)
    port map (
      i_clk => clk, i_reset => reset, i_wr => wr, i_data => data, o_full => h_full,
      o_fill => h_fill, i_rd => rd, o_data => h_data, o_empty => h_empty);

  ------------------------------------------------------------------------------
  -- The comparison, in every cycle
  ------------------------------------------------------------------------------
  compare_proc : process(clk)
  begin
    if falling_edge(clk) then
      check(f_same((0 => v_full), (0 => h_full)), "o_full differs: Verilog " & to_string(v_full) & " VHDL " & to_string(h_full));
      check(f_same((0 => v_empty), (0 => h_empty)), "o_empty differs: Verilog " & to_string(v_empty) & " VHDL " & to_string(h_empty));
      check(f_same(v_fill, h_fill), "o_fill differs: Verilog " & to_string(v_fill) & " VHDL " & to_string(h_fill));
      check(f_same(v_data, h_data), "o_data differs: Verilog " & to_string(v_data) & " VHDL " & to_string(h_data));
      cycles_compared <= cycles_compared + 1;
      if reset = '0' then
        if wr = '1' and h_full = '0' then words_in <= words_in + 1; end if;
        if rd = '1' and h_empty = '0' then words_out <= words_out + 1; end if;
        if wr = '1' and h_full = '1' then refused_writes <= refused_writes + 1; end if;
        if rd = '1' and h_empty = '1' then refused_reads <= refused_reads + 1; end if;
        if h_full = '1' then full_cycles <= full_cycles + 1; end if;
        if h_empty = '1' then empty_cycles <= empty_cycles + 1; end if;
      end if;
    end if;
  end process compare_proc;

  ------------------------------------------------------------------------------
  -- Stimulus
  ------------------------------------------------------------------------------
  main : process
    variable rnd    : RandomPType;
    variable wr_pct : integer := 50;
    variable rd_pct : integer := 50;

    procedure drive(w, r, rst : std_logic; d : integer := 0) is
    begin
      wait until rising_edge(clk);
      wr <= w; rd <= r; reset <= rst;
      data <= std_logic_vector(to_unsigned(d mod 2**minimum(g_bw, 30), g_bw));
    end procedure;
  begin
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(get_string_seed(runner_cfg));

    while test_suite loop
      if run("random") then
        for i in 0 to g_cycles-1 loop
          if i mod c_phase = 0 then
            wr_pct := rnd.RandInt(0, 4) * 25;
            rd_pct := rnd.RandInt(0, 4) * 25;
            -- make sure both ends are reached, whatever the seed
            if i = 0 then wr_pct := 100; rd_pct := 25; end if;
            if i = c_phase then wr_pct := 25; rd_pct := 100; end if;
            if i = 2*c_phase then wr_pct := 100; rd_pct := 100; end if;
          end if;
          wait until rising_edge(clk);
          if i < 3 or rnd.RandInt(0, 1999) = 0 then
            reset <= '1';
          else
            reset <= '0';
          end if;
          if rnd.RandInt(0, 99) < wr_pct then wr <= '1'; else wr <= '0'; end if;
          if rnd.RandInt(0, 99) < rd_pct then rd <= '1'; else rd <= '0'; end if;
          data <= rnd.RandSlv(g_bw);
        end loop;
        wait until rising_edge(clk);
        check(words_in > g_cycles/10, "too few words written: " & to_string(words_in));
        check(words_out > g_cycles/10, "too few words read: " & to_string(words_out));
        check(full_cycles > 50, "the FIFO was hardly ever full: " & to_string(full_cycles));
        check(empty_cycles > 50, "the FIFO was hardly ever empty: " & to_string(empty_cycles));
        if g_opt_write_on_full = 0 then
          check(refused_writes > 50, "too few writes to a full FIFO: " & to_string(refused_writes));
        end if;
        if g_opt_read_on_empty = 0 then
          check(refused_reads > 50, "too few reads from an empty FIFO: " & to_string(refused_reads));
        end if;

      elsif run("directed") then
        for i in 0 to 3 loop drive('0', '0', '1'); end loop;
        -- read from an empty FIFO
        for i in 0 to 2 loop drive('0', '1', '0', 7); end loop;
        -- one word in, a pause, one word out
        drive('1', '0', '0', 1); drive('0', '0', '0'); drive('0', '0', '0'); drive('0', '1', '0'); drive('0', '0', '0');
        -- one word in and out again in the very next cycle
        drive('1', '0', '0', 2); drive('0', '1', '0'); drive('0', '0', '0');
        -- write and read together while empty
        for i in 3 to 8 loop drive('1', '1', '0', i); end loop;
        for i in 0 to 3 loop drive('0', '1', '0'); end loop;
        -- fill, four writes more than fit
        for i in 1 to c_depth + 4 loop drive('1', '0', '0', 16 + i); end loop;
        -- write and read together while full
        for i in 1 to 6 loop drive('1', '1', '0', 100 + i); end loop;
        -- drain, four reads more than there are words
        for i in 1 to c_depth + 4 loop drive('0', '1', '0'); end loop;
        -- two words, then read and write together down at the last word
        drive('1', '0', '0', 201); drive('1', '0', '0', 202); drive('0', '1', '0');
        for i in 1 to 5 loop drive('1', '1', '0', 210 + i); end loop;
        for i in 0 to 3 loop drive('0', '1', '0'); end loop;
        -- around the memory more than once, with the FIFO half full
        for i in 1 to c_depth/2 loop drive('1', '0', '0', 300 + i); end loop;
        for i in 1 to 3*c_depth loop drive('1', '1', '0', 400 + i); end loop;
        -- fill, then reset while full, with a write and a read in the reset cycle
        for i in 1 to c_depth loop drive('1', '0', '0', 500 + i); end loop;
        drive('1', '1', '1', 99);
        drive('0', '0', '0');
        drive('1', '0', '0', 601); drive('0', '1', '0'); drive('0', '1', '0');
        for i in 0 to 3 loop drive('0', '0', '0'); end loop;
        wait until rising_edge(clk);
        check(words_in > 4*c_depth, "too few words written: " & to_string(words_in));
        check(full_cycles > 4, "the FIFO was not full for long enough");
      end if;
    end loop;

    wait until rising_edge(clk);
    info("Compared " & to_string(cycles_compared) & " cycles, " & to_string(words_in) & " words in, " &
         to_string(words_out) & " words out, full for " & to_string(full_cycles) & " cycles, empty for " &
         to_string(empty_cycles));
    test_done <= true;
    test_runner_cleanup(runner);
  end process main;

  test_runner_watchdog(runner, 100 ms);

end architecture tb;
