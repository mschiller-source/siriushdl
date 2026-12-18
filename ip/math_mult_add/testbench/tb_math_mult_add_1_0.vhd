--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_math_mult_add_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: Multiply-Add Testbench
-- Checks o_data = (A * B) + C, cut down to the lowest g_output_width bits, and that the valid and
-- the pipe signals come out together with the result, 4 clock cycles after the inputs.
-- There is one copy of the block for every row of c_configs (signed and unsigned, full width,
-- narrow inputs, and an output that is narrower than the result), and one test for each copy.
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

entity tb_math_mult_add_1_0 is
  generic (runner_cfg : string);
end entity tb_math_mult_add_1_0;

architecture tb_math_mult_add_1_0_arch of tb_math_mult_add_1_0 is

type t_config is record
  is_unsigned   : boolean;
  inputA_width  : natural;
  inputB_width  : natural;
  inputC_width  : natural;
  output_width  : natural;
  pipe_width    : natural;
end record t_config;
type t_config_array is array(natural range <>) of t_config;

constant c_signed_full_width          : integer := 0;
constant c_signed_narrow_inputs       : integer := 1;
constant c_signed_narrow_output       : integer := 2;
constant c_unsigned_full_width        : integer := 3;
constant c_unsigned_narrow_inputs     : integer := 4;
constant c_unsigned_narrow_output     : integer := 5;
constant c_configs : t_config_array(0 to 5) := (
  c_signed_full_width       => (false, 18, 18, 36, 37, 1),
  c_signed_narrow_inputs    => (false,  8, 12, 16, 21, 5),
  c_signed_narrow_output    => (false, 18, 18, 36, 16, 3),
  c_unsigned_full_width     => (true,  18, 18, 36, 37, 1),
  c_unsigned_narrow_inputs  => (true,   5,  9, 10, 15, 4),
  c_unsigned_narrow_output  => (true,  18, 18, 36, 12, 2));

-- Clock cycles from the inputs to the result
constant c_latency          : integer := 4;
-- Width of the full result of an 18 x 18 multiply and a 36 bit add
constant c_full_width       : integer := 37;
constant c_num_inputs       : integer := 5000;

-- Results worked out by hand, for the blocks with full width inputs
type t_known_result is record
  a       : std_logic_vector(19 downto 0);  -- lowest 18 bits are used
  b       : std_logic_vector(19 downto 0);  -- lowest 18 bits are used
  c       : std_logic_vector(35 downto 0);
  result  : std_logic_vector(39 downto 0);  -- lowest 37 bits are used
end record t_known_result;
type t_known_result_array is array(natural range <>) of t_known_result;
constant c_signed_known_results : t_known_result_array := (
  (x"00000", x"00000", x"000000000", x"0000000000"),    --  0 * 0 + 0 = 0
  (x"00003", x"3FFFB", x"000000007", x"1FFFFFFFF8"),    --  3 * -5 + 7 = -8
  (x"3FFFF", x"3FFFF", x"FFFFFFFFF", x"0000000000"),    --  -1 * -1 + -1 = 0
  (x"20000", x"20000", x"7FFFFFFFF", x"0BFFFFFFFF"),    --  -2^17 * -2^17 + (2^35-1), the highest result
  (x"20000", x"1FFFF", x"800000000", x"1400020000"),    --  -2^17 * (2^17-1) + -2^35, the lowest result
  (x"1FFFF", x"1FFFF", x"7FFFFFFFF", x"0BFFFC0000"));   --  (2^17-1) * (2^17-1) + (2^35-1)
constant c_unsigned_known_results : t_known_result_array := (
  (x"00000", x"00000", x"000000000", x"0000000000"),    --  0 * 0 + 0 = 0
  (x"00003", x"00005", x"000000007", x"0000000016"),    --  3 * 5 + 7 = 22
  (x"3FFFF", x"00001", x"000000000", x"000003FFFF"),    --  (2^18-1) * 1 + 0
  (x"20000", x"20000", x"000000001", x"0400000001"),    --  2^17 * 2^17 + 1
  (x"3FFFF", x"3FFFF", x"FFFFFFFFF", x"1FFFF80000"));   --  (2^18-1) * (2^18-1) + (2^36-1), the highest result

-- (A * B) + C in full, by the numeric_std operators on the inputs at their own widths
function f_expected(is_unsigned : boolean; a, b, c : std_logic_vector) return std_logic_vector is
begin
  if is_unsigned then
    return std_logic_vector(resize(unsigned(a)*unsigned(b),c_full_width) + resize(unsigned(c),c_full_width));
  else
    return std_logic_vector(resize(signed(a)*signed(b),c_full_width) + resize(signed(c),c_full_width));
  end if;
end function f_expected;

type t_integer_array is array(c_configs'range) of integer;

signal test_done            : std_logic := '0';
signal clk                  : std_logic := '0';
-- The copy of the block that is being tested, -1 for none
signal active_config        : integer := -1;
signal stimulus_done        : std_logic_vector(c_configs'range) := (others => '0');
signal valids_in            : t_integer_array := (others => 0);
signal valids_out           : t_integer_array := (others => 0);

begin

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
    procedure test_config(config : integer) is
    begin
      active_config <= config;
      wait until stimulus_done(config)='1';
      -- A check on the testbench itself: every result that was asked for was seen and checked
      check_equal(valids_out(config),valids_in(config),result("number of valid results"));
      check(valids_in(config)>c_num_inputs/2,"number of valid inputs");
      active_config <= -1;
    end procedure test_config;
  begin
    test_runner_setup(runner, runner_cfg);
    while test_suite loop
      if run("signed_full_width") then
        test_config(c_signed_full_width);
      elsif run("signed_narrow_inputs") then
        test_config(c_signed_narrow_inputs);
      elsif run("signed_narrow_output") then
        test_config(c_signed_narrow_output);
      elsif run("unsigned_full_width") then
        test_config(c_unsigned_full_width);
      elsif run("unsigned_narrow_inputs") then
        test_config(c_unsigned_narrow_inputs);
      elsif run("unsigned_narrow_output") then
        test_config(c_unsigned_narrow_output);
      end if;
    end loop;
    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  test_runner_watchdog(runner, 10 ms);

  config_gen : for config in c_configs'range generate
    constant c_config         : t_config := c_configs(config);
    signal dataA              : std_logic_vector(c_config.inputA_width-1 downto 0) := (others => '0');
    signal dataB              : std_logic_vector(c_config.inputB_width-1 downto 0) := (others => '0');
    signal dataC              : std_logic_vector(c_config.inputC_width-1 downto 0) := (others => '0');
    signal dataA_signed       : signed(c_config.inputA_width-1 downto 0);
    signal dataB_signed       : signed(c_config.inputB_width-1 downto 0);
    signal dataC_signed       : signed(c_config.inputC_width-1 downto 0);
    signal dataA_unsigned     : unsigned(c_config.inputA_width-1 downto 0);
    signal dataB_unsigned     : unsigned(c_config.inputB_width-1 downto 0);
    signal dataC_unsigned     : unsigned(c_config.inputC_width-1 downto 0);
    signal data_valid         : std_logic := '0';
    signal pipe_in            : std_logic_vector(c_config.pipe_width-1 downto 0) := (others => '0');
    signal dataout_signed     : signed(c_config.output_width-1 downto 0);
    signal dataout_unsigned   : unsigned(c_config.output_width-1 downto 0);
    signal dataout            : std_logic_vector(c_config.output_width-1 downto 0);
    signal dataout_valid      : std_logic;
    signal pipe_out           : std_logic_vector(c_config.pipe_width-1 downto 0);
  begin

    -- The block has a set of ports for signed and a set for unsigned, and uses one of them
    dataA_signed    <= signed(dataA);
    dataB_signed    <= signed(dataB);
    dataC_signed    <= signed(dataC);
    dataA_unsigned  <= unsigned(dataA);
    dataB_unsigned  <= unsigned(dataB);
    dataC_unsigned  <= unsigned(dataC);
    dataout         <= std_logic_vector(dataout_unsigned) when c_config.is_unsigned else std_logic_vector(dataout_signed);

    uut : entity work.math_mult_add_1_0
      generic map(
        g_unsigned      => c_config.is_unsigned,
        g_inputA_width  => c_config.inputA_width,
        g_inputB_width  => c_config.inputB_width,
        g_inputC_width  => c_config.inputC_width,
        g_output_width  => c_config.output_width,
        g_pipe_width    => c_config.pipe_width
      )
      port map(
        i_clk             => clk,
        i_dataA_signed    => dataA_signed,
        i_dataB_signed    => dataB_signed,
        i_dataC_signed    => dataC_signed,
        i_dataA_unsigned  => dataA_unsigned,
        i_dataB_unsigned  => dataB_unsigned,
        i_dataC_unsigned  => dataC_unsigned,
        i_data_valid      => data_valid,
        i_pipe            => pipe_in,
        o_data_signed     => dataout_signed,
        o_data_unsigned   => dataout_unsigned,
        o_data_valid      => dataout_valid,
        o_pipe            => pipe_out
      );

    stimulus : process
      variable rnd : RandomPType;

      -- Mostly random values, with a good share of the lowest and highest values of both signed
      -- and unsigned numbers, which is where a result is most likely to overflow
      impure function f_random(width : integer) return std_logic_vector is
        variable value : std_logic_vector(width-1 downto 0);
      begin
        case rnd.RandInt(0,9) is
          when 0      => value := (others => '0');
          when 1      => value := (others => '1');
          when 2      => value := (others => '0'); value(width-1) := '1';
          when 3      => value := (others => '1'); value(width-1) := '0';
          when others => value := rnd.RandSlv(width);
        end case;
        return value;
      end function f_random;

      procedure check_known_results(known : t_known_result_array) is
      begin
        for index in known'range loop
          dataA       <= known(index).a(dataA'range);
          dataB       <= known(index).b(dataB'range);
          dataC       <= known(index).c;
          data_valid  <= '1';
          -- The result that the checker below is going to expect has to be the one worked out by hand
          check_equal(f_expected(c_config.is_unsigned,known(index).a(dataA'range),known(index).b(dataB'range),known(index).c),
                      known(index).result(c_full_width-1 downto 0),result("known result " & integer'image(index)));
          wait until rising_edge(clk);
        end loop;
      end procedure check_known_results;
    begin
      wait until active_config=config;
      rnd.InitSeed(get_string_seed(runner_cfg,integer'image(config)));
      wait until rising_edge(clk);
      if c_config.inputA_width=18 and c_config.inputB_width=18 and c_config.inputC_width=36 then
        if c_config.is_unsigned then
          check_known_results(c_unsigned_known_results);
        else
          check_known_results(c_signed_known_results);
        end if;
      end if;
      for input in 1 to c_num_inputs loop
        dataA       <= f_random(dataA'length);
        dataB       <= f_random(dataB'length);
        dataC       <= f_random(dataC'length);
        pipe_in     <= rnd.RandSlv(pipe_in'length);
        -- runs of valids and gaps in between
        data_valid  <= '1' when rnd.RandInt(0,9)<7 else '0';
        wait until rising_edge(clk);
      end loop;
      data_valid <= '0';
      -- let the last results come out
      for cycle in 1 to c_latency+2 loop
        wait until rising_edge(clk);
      end loop;
      stimulus_done(config) <= '1';
      wait;
    end process stimulus;

    -- Keeps what the inputs were on each of the last c_latency clock edges, and compares the
    -- outputs with what they have to be for the inputs of c_latency edges ago
    checker : process
      type t_slv_delay is array(1 to c_latency) of std_logic_vector(c_full_width-1 downto 0);
      type t_pipe_delay is array(1 to c_latency) of std_logic_vector(pipe_in'range);
      variable expected_data  : t_slv_delay;
      variable expected_pipe  : t_pipe_delay;
      variable expected_valid : std_logic_vector(1 to c_latency);
      variable edges          : integer := 0;
    begin
      wait until rising_edge(clk) and active_config=config;
      if edges>=c_latency then
        check_equal(dataout_valid,expected_valid(c_latency),result("o_data_valid"));
        check_equal(pipe_out,expected_pipe(c_latency),result("o_pipe"));
        if expected_valid(c_latency)='1' then
          check_equal(dataout,expected_data(c_latency)(dataout'range),result("o_data"));
          valids_out(config) <= valids_out(config) + 1;
        end if;
      end if;
      expected_data(2 to c_latency)   := expected_data(1 to c_latency-1);
      expected_pipe(2 to c_latency)   := expected_pipe(1 to c_latency-1);
      expected_valid(2 to c_latency)  := expected_valid(1 to c_latency-1);
      expected_data(1)                := f_expected(c_config.is_unsigned,dataA,dataB,dataC);
      expected_pipe(1)                := pipe_in;
      expected_valid(1)               := data_valid;
      edges                           := edges + 1;
      if data_valid='1' then
        valids_in(config) <= valids_in(config) + 1;
      end if;
    end process checker;

  end generate config_gen;

end architecture tb_math_mult_add_1_0_arch;
