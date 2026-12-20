--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  tb_addrdecode_compare_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Compares addrdecode_1_0 (VHDL) with addrdecode.v (WB2AXIP), cycle by cycle
--
-- Both get the same inputs. Every output of the two is compared in every clock cycle, at the
-- falling edge, so that combinational outputs have settled. Needs a mixed language simulator.
--   random    requests with addresses of every slave and of no slave, random stall, a reset
--             now and then. In half of the time a stalled request is held (as a bus master
--             would), in the other half the inputs change freely.
--   directed  the lowest and highest address of every slave and the addresses next to them,
--             with and without stall, and a reset while a request is stalled
--
-- g_map picks the address map:
--   0  slave k has the addresses whose top four bits are k
--   1  as 0, but slave 0 is the default slave (mask zero): no address is without a slave
--   2  slave k has the addresses whose top g_aw/2-1 bits are k (for one slave, 64 bits:
--      address 0, mask FFFFFFFE00000000, as used with the DDR memories)
-- g_access is ACCESS_ALLOWED as a number, -1 for all slaves allowed.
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

entity tb_addrdecode_compare_1_0 is
  generic (
    runner_cfg   : string;
    g_ns         : natural := 4;
    g_aw         : natural := 32;
    g_dw         : natural := 12;
    g_registered : natural := 1;
    g_lowpower   : natural := 0;
    g_map        : natural := 0;
    g_access     : integer := -1;
    g_cycles     : natural := 30000
  );
end entity tb_addrdecode_compare_1_0;

architecture tb of tb_addrdecode_compare_1_0 is

  component addrdecode
    generic (
      NS             : integer;
      AW             : integer;
      DW             : integer;
      SLAVE_ADDR     : std_logic_vector;
      SLAVE_MASK     : std_logic_vector;
      ACCESS_ALLOWED : std_logic_vector;
      OPT_REGISTERED : integer;
      OPT_LOWPOWER   : integer
    );
    port (
      i_clk    : in  std_logic;
      i_reset  : in  std_logic;
      i_valid  : in  std_logic;
      o_stall  : out std_logic;
      i_addr   : in  std_logic_vector(AW-1 downto 0);
      i_data   : in  std_logic_vector(DW-1 downto 0);
      o_valid  : out std_logic;
      i_stall  : in  std_logic;
      o_decode : out std_logic_vector(NS downto 0);
      o_addr   : out std_logic_vector(AW-1 downto 0);
      o_data   : out std_logic_vector(DW-1 downto 0)
    );
  end component;

  -- The address (mask = false) or the mask (mask = true) of all slaves
  function f_map(mask : boolean) return std_logic_vector is
    variable r : std_logic_vector(g_ns*g_aw-1 downto 0) := (others => '0');
    variable w : natural := 4;
    variable a : std_logic_vector(g_aw-1 downto 0);
  begin
    if g_map = 2 then
      w := g_aw/2 - 1;
    end if;
    for k in 0 to g_ns-1 loop
      a := (others => '0');
      if mask then
        a(g_aw-1 downto g_aw-w) := (others => '1');
      else
        a(g_aw-1 downto g_aw-w) := std_logic_vector(to_unsigned(k, w));
      end if;
      if g_map = 1 and k = 0 then
        a := (others => '0');
      end if;
      r(k*g_aw+g_aw-1 downto k*g_aw) := a;
    end loop;
    return r;
  end function;

  function f_access return std_logic_vector is
    variable r : std_logic_vector(g_ns-1 downto 0) := (others => '1');
  begin
    if g_access >= 0 then
      r := std_logic_vector(to_unsigned(g_access, g_ns));
    end if;
    return r;
  end function;

  constant c_slave_addr : std_logic_vector(g_ns*g_aw-1 downto 0) := f_map(false);
  constant c_slave_mask : std_logic_vector(g_ns*g_aw-1 downto 0) := f_map(true);
  constant c_access     : std_logic_vector(g_ns-1 downto 0)      := f_access;

  -- The slave that the address belongs to, g_ns for none (the testbench's own decoder)
  function f_decode(a : std_logic_vector(g_aw-1 downto 0)) return natural is
    variable hit : integer := -1;
  begin
    for k in g_ns-1 downto 0 loop
      if ((a xor c_slave_addr(k*g_aw+g_aw-1 downto k*g_aw)) and c_slave_mask(k*g_aw+g_aw-1 downto k*g_aw))
         = (g_aw-1 downto 0 => '0') and c_access(k) = '1' then
        if hit < 0 then
          hit := k;
        end if;
      end if;
    end loop;
    if hit < 0 then
      return g_ns;
    end if;
    return hit;
  end function;

  constant c_clk_period : time := 10 ns;

  signal clk       : std_logic := '0';
  signal test_done : boolean := false;
  signal reset     : std_logic := '1';
  signal valid     : std_logic := '0';
  signal stall     : std_logic := '0';
  signal addr      : std_logic_vector(g_aw-1 downto 0) := (others => '0');
  signal data      : std_logic_vector(g_dw-1 downto 0) := (others => '0');

  signal v_stall, h_stall   : std_logic;
  signal v_valid, h_valid   : std_logic;
  signal v_decode, h_decode : std_logic_vector(g_ns downto 0);
  signal v_addr, h_addr     : std_logic_vector(g_aw-1 downto 0);
  signal v_data, h_data     : std_logic_vector(g_dw-1 downto 0);

  type t_counts is array (0 to g_ns) of natural;
  signal cycles_compared : natural := 0;
  signal decoded         : t_counts := (others => 0);

  -- Bits that are not 0 or 1 count as equal to each other: Verilog shows X where VHDL shows U
  function f_same(a, b : std_logic_vector) return boolean is
    variable xa : std_logic_vector(a'length-1 downto 0) := to_x01(a);
    variable xb : std_logic_vector(b'length-1 downto 0) := to_x01(b);
  begin
    return xa = xb;
  end function;

begin

  clk <= not clk after c_clk_period/2 when not test_done;

  verilog_inst : component addrdecode
    generic map (
      NS => g_ns, AW => g_aw, DW => g_dw, SLAVE_ADDR => c_slave_addr, SLAVE_MASK => c_slave_mask,
      ACCESS_ALLOWED => c_access, OPT_REGISTERED => g_registered, OPT_LOWPOWER => g_lowpower)
    port map (
      i_clk => clk, i_reset => reset, i_valid => valid, o_stall => v_stall, i_addr => addr,
      i_data => data, o_valid => v_valid, i_stall => stall, o_decode => v_decode,
      o_addr => v_addr, o_data => v_data);

  vhdl_inst : entity siriushdl.addrdecode_1_0
    generic map (
      NS => g_ns, AW => g_aw, DW => g_dw, SLAVE_ADDR => c_slave_addr, SLAVE_MASK => c_slave_mask,
      ACCESS_ALLOWED => c_access, OPT_REGISTERED => g_registered, OPT_LOWPOWER => g_lowpower)
    port map (
      i_clk => clk, i_reset => reset, i_valid => valid, o_stall => h_stall, i_addr => addr,
      i_data => data, o_valid => h_valid, i_stall => stall, o_decode => h_decode,
      o_addr => h_addr, o_data => h_data);

  ------------------------------------------------------------------------------
  -- The comparison, in every cycle
  ------------------------------------------------------------------------------
  compare_proc : process(clk)
    variable expected : natural;
    variable onehot   : std_logic_vector(g_ns downto 0);
  begin
    if falling_edge(clk) then
      check(f_same((0 => v_stall), (0 => h_stall)), "o_stall differs: Verilog " & to_string(v_stall) & " VHDL " & to_string(h_stall));
      check(f_same((0 => v_valid), (0 => h_valid)), "o_valid differs: Verilog " & to_string(v_valid) & " VHDL " & to_string(h_valid));
      check(f_same(v_decode, h_decode), "o_decode differs: Verilog " & to_string(v_decode) & " VHDL " & to_string(h_decode));
      check(f_same(v_addr, h_addr), "o_addr differs: Verilog " & to_hstring(v_addr) & " VHDL " & to_hstring(h_addr));
      check(f_same(v_data, h_data), "o_data differs: Verilog " & to_hstring(v_data) & " VHDL " & to_hstring(h_data));
      cycles_compared <= cycles_compared + 1;

      -- What comes out must also be what the testbench's own decoder says
      if h_valid = '1' and reset = '0' then
        expected         := f_decode(h_addr);
        onehot           := (others => '0');
        onehot(expected) := '1';
        check(h_decode = onehot, "o_decode " & to_string(h_decode) & " for address " & to_hstring(h_addr)
              & ", expected slave " & to_string(expected));
        if stall = '0' then
          decoded(expected) <= decoded(expected) + 1;
        end if;
      end if;
    end if;
  end process compare_proc;

  ------------------------------------------------------------------------------
  -- Stimulus
  ------------------------------------------------------------------------------
  main : process
    variable rnd       : RandomPType;
    variable valid_pct : integer := 50;
    variable stall_pct : integer := 50;
    variable hold      : boolean := true;
    variable a         : std_logic_vector(g_aw-1 downto 0);
    variable tgt       : natural;
    variable has_none  : boolean;

    -- A random address of slave t, or of no slave for t = g_ns (if there is such an address)
    impure function f_addr_of(t : natural) return std_logic_vector is
      variable r : std_logic_vector(g_aw-1 downto 0);
    begin
      for try in 0 to 199 loop
        r := rnd.RandSlv(g_aw);
        if t < g_ns then
          r := (r and not c_slave_mask(t*g_aw+g_aw-1 downto t*g_aw)) or c_slave_addr(t*g_aw+g_aw-1 downto t*g_aw);
        end if;
        exit when f_decode(r) = t;
      end loop;
      return r;
    end function;

    procedure drive(v, s, rst : std_logic; ad : std_logic_vector(g_aw-1 downto 0)) is
    begin
      wait until rising_edge(clk);
      valid <= v; stall <= s; reset <= rst; addr <= ad;
      data  <= rnd.RandSlv(g_dw);
    end procedure;
  begin
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(get_string_seed(runner_cfg));

    while test_suite loop
      if run("random") then
        for i in 0 to g_cycles-1 loop
          if i mod 256 = 0 then
            valid_pct := rnd.RandInt(1, 4) * 25;
            stall_pct := rnd.RandInt(0, 3) * 25;
            hold      := rnd.RandInt(0, 1) = 1;
          end if;
          wait until rising_edge(clk);
          reset <= '1' when (i < 3 or rnd.RandInt(0, 499) = 0) else '0';
          stall <= '1' when rnd.RandInt(0, 99) < stall_pct else '0';
          if not (hold and valid = '1' and v_stall = '1' and reset = '0') then
            valid <= '1' when rnd.RandInt(0, 99) < valid_pct else '0';
            addr  <= f_addr_of(rnd.RandInt(0, g_ns));
            data  <= rnd.RandSlv(g_dw);
          end if;
        end loop;
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        -- Every slave that can be selected was selected, and "no slave" if that can happen
        has_none := false;
        for i in 0 to 199 loop
          has_none := has_none or f_decode(rnd.RandSlv(g_aw)) = g_ns;
        end loop;
        for k in 0 to g_ns loop
          if (k < g_ns and f_decode(f_addr_of(k)) = k) or (k = g_ns and has_none) then
            check(decoded(k) > g_cycles/(100*(g_ns+1)),
                  "slave " & to_string(k) & " was selected only " & to_string(decoded(k)) & " times");
          else
            check(decoded(k) = 0, "slave " & to_string(k) & " cannot be selected, but was");
          end if;
        end loop;

      elsif run("directed") then
        a := (others => '0');
        for i in 0 to 3 loop drive('0', '0', '1', a); end loop;
        for k in 0 to g_ns-1 loop
          for edge in 0 to 3 loop
            -- lowest address of the slave, the one below, the highest, the one above
            a := c_slave_addr(k*g_aw+g_aw-1 downto k*g_aw);
            if edge >= 2 then
              a := a or not c_slave_mask(k*g_aw+g_aw-1 downto k*g_aw);
            end if;
            if edge = 1 then
              a := std_logic_vector(unsigned(a) - 1);
            elsif edge = 3 then
              a := std_logic_vector(unsigned(a) + 1);
            end if;
            drive('1', '0', '0', a);
            drive('1', '1', '0', a);
            drive('1', '1', '0', a);
            drive('1', '0', '0', a);
            drive('0', '0', '0', a);
          end loop;
        end loop;
        -- reset while a request is stalled, then a request right after the reset
        a := f_addr_of(0);
        drive('1', '1', '0', a); drive('1', '1', '0', a); drive('1', '1', '1', a);
        drive('1', '0', '0', a); drive('0', '0', '0', a); drive('0', '0', '0', a);
        -- valid dropped while stalled
        drive('1', '1', '0', a); drive('1', '1', '0', a); drive('0', '1', '0', a);
        drive('0', '0', '0', a); drive('0', '0', '0', a);
      end if;
    end loop;

    wait until rising_edge(clk);
    info("Compared " & to_string(cycles_compared) & " cycles");
    test_done <= true;
    test_runner_cleanup(runner);
  end process main;

  test_runner_watchdog(runner, 100 ms);

end architecture tb;
