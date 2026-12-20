--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  tb_skidbuffer_compare_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Compares skidbuffer_1_0 (VHDL) with skidbuffer.v (WB2AXIP), cycle by cycle
--
-- Both get the same inputs. Every output of the two is compared in every clock cycle, at the
-- falling edge, so that combinational outputs have settled. Needs a mixed language simulator.
--   random    valid, ready and data are random, with a reset now and then; the share of
--             cycles with valid and with ready changes every few hundred cycles
--   directed  fill, stall, drain, reset while full, valid dropped without ready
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

entity tb_skidbuffer_compare_1_0 is
  generic (
    runner_cfg        : string;
    g_opt_lowpower    : natural := 0;
    g_opt_outreg      : natural := 1;
    g_opt_passthrough : natural := 0;
    g_dw              : natural := 8;
    g_opt_initial     : natural := 1;
    g_cycles          : natural := 20000
  );
end entity tb_skidbuffer_compare_1_0;

architecture tb of tb_skidbuffer_compare_1_0 is

  component skidbuffer
    generic (
      OPT_LOWPOWER    : integer;
      OPT_OUTREG      : integer;
      OPT_PASSTHROUGH : integer;
      DW              : integer;
      OPT_INITIAL     : integer
    );
    port (
      i_clk   : in  std_logic;
      i_reset : in  std_logic;
      i_valid : in  std_logic;
      o_ready : out std_logic;
      i_data  : in  std_logic_vector(DW-1 downto 0);
      o_valid : out std_logic;
      i_ready : in  std_logic;
      o_data  : out std_logic_vector(DW-1 downto 0)
    );
  end component;

  constant c_clk_period : time := 10 ns;

  signal clk       : std_logic := '0';
  signal test_done : boolean := false;
  signal reset     : std_logic := '1';
  signal valid     : std_logic := '0';
  signal ready     : std_logic := '0';
  signal data      : std_logic_vector(g_dw-1 downto 0) := (others => '0');

  signal v_ready, h_ready : std_logic;
  signal v_valid, h_valid : std_logic;
  signal v_data,  h_data  : std_logic_vector(g_dw-1 downto 0);

  signal cycles_compared : natural := 0;
  signal handshakes      : natural := 0;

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

  clk <= not clk after c_clk_period/2 when not test_done;

  verilog_inst : component skidbuffer
    generic map (
      OPT_LOWPOWER => g_opt_lowpower, OPT_OUTREG => g_opt_outreg, OPT_PASSTHROUGH => g_opt_passthrough,
      DW => g_dw, OPT_INITIAL => g_opt_initial)
    port map (
      i_clk => clk, i_reset => reset, i_valid => valid, o_ready => v_ready, i_data => data,
      o_valid => v_valid, i_ready => ready, o_data => v_data);

  vhdl_inst : entity siriushdl.skidbuffer_1_0
    generic map (
      OPT_LOWPOWER => g_opt_lowpower, OPT_OUTREG => g_opt_outreg, OPT_PASSTHROUGH => g_opt_passthrough,
      DW => g_dw, OPT_INITIAL => g_opt_initial)
    port map (
      i_clk => clk, i_reset => reset, i_valid => valid, o_ready => h_ready, i_data => data,
      o_valid => h_valid, i_ready => ready, o_data => h_data);

  ------------------------------------------------------------------------------
  -- The comparison, in every cycle
  ------------------------------------------------------------------------------
  compare_proc : process(clk)
  begin
    if falling_edge(clk) then
      check(f_same((0 => v_ready), (0 => h_ready)), "o_ready differs: Verilog " & to_string(v_ready) & " VHDL " & to_string(h_ready));
      check(f_same((0 => v_valid), (0 => h_valid)), "o_valid differs: Verilog " & to_string(v_valid) & " VHDL " & to_string(h_valid));
      check(f_same(v_data, h_data), "o_data differs: Verilog " & to_hstring(v_data) & " VHDL " & to_hstring(h_data));
      cycles_compared <= cycles_compared + 1;
      if h_valid = '1' and ready = '1' then
        handshakes <= handshakes + 1;
      end if;
    end if;
  end process compare_proc;

  ------------------------------------------------------------------------------
  -- Stimulus
  ------------------------------------------------------------------------------
  main : process
    variable rnd         : RandomPType;
    variable valid_pct   : integer := 50;
    variable ready_pct   : integer := 50;

    procedure drive(v, r, rst : std_logic; d : integer := 0) is
    begin
      wait until rising_edge(clk);
      valid <= v; ready <= r; reset <= rst;
      data  <= std_logic_vector(to_unsigned(d mod 2**minimum(g_dw, 30), g_dw));
    end procedure;
  begin
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(get_string_seed(runner_cfg));

    while test_suite loop
      -- Before the first reset the inputs are already driven: with OPT_INITIAL=0 the registers
      -- of both start undefined and have to come out of that the same way
      if run("random") then
        for i in 0 to g_cycles-1 loop
          if i mod 256 = 0 then
            valid_pct := rnd.RandInt(0, 4) * 25;
            ready_pct := rnd.RandInt(0, 4) * 25;
          end if;
          wait until rising_edge(clk);
          reset <= '1' when (i < 3 or rnd.RandInt(0, 499) = 0) else '0';
          valid <= '1' when rnd.RandInt(0, 99) < valid_pct else '0';
          ready <= '1' when rnd.RandInt(0, 99) < ready_pct else '0';
          data  <= rnd.RandSlv(g_dw);
        end loop;
        check(handshakes > g_cycles/20, "too few words went through: " & to_string(handshakes));

      elsif run("directed") then
        for i in 0 to 3 loop drive('0', '0', '1'); end loop;
        -- words straight through
        for i in 1 to 8 loop drive('1', '1', '0', i); end loop;
        -- stall with valid held: both registers fill
        for i in 9 to 14 loop drive('1', '0', '0', i); end loop;
        -- drain with no new input
        for i in 0 to 5 loop drive('0', '1', '0'); end loop;
        -- fill again, then reset while full
        for i in 20 to 24 loop drive('1', '0', '0', i); end loop;
        drive('1', '0', '1', 99);
        drive('0', '0', '0');
        -- valid dropped without ready (not allowed by AXI, the two still have to agree)
        drive('1', '0', '0', 30); drive('0', '0', '0', 31); drive('1', '0', '0', 32);
        drive('0', '1', '0'); drive('0', '1', '0');
        -- ready toggling every cycle with valid high, then valid toggling with ready high
        for i in 40 to 60 loop drive('1', f_sl(i mod 2 = 0), '0', i); end loop;
        for i in 61 to 80 loop drive(f_sl(i mod 2 = 0), '1', '0', i); end loop;
        -- reset in the same cycle as a handshake
        drive('1', '1', '0', 90); drive('1', '1', '1', 91); drive('1', '1', '0', 92);
        for i in 0 to 5 loop drive('0', '1', '0'); end loop;
      end if;
    end loop;

    wait until rising_edge(clk);
    info("Compared " & to_string(cycles_compared) & " cycles, " & to_string(handshakes) & " words out");
    test_done <= true;
    test_runner_cleanup(runner);
  end process main;

  test_runner_watchdog(runner, 100 ms);

end architecture tb;
