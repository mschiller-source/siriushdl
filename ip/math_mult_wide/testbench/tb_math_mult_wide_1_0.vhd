--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.fixed_float_types.all;
use ieee.fixed_pkg.all;

library vunit_lib; 
context vunit_lib.vunit_context;
use vunit_lib.queue_pkg;

library osvvm;
use osvvm.RandomPkg.all;

library SiriusHDL;
use SiriusHDL.pkg_sirius_def.all;

entity tb_math_mult_wide_1_0 is
  generic ( 
    g_inputA_width         : natural range 1 to 51;
    g_inputB_width         : natural range 1 to 36;
    g_output_width         : natural range 1 to 87;
    g_number_random_checks : integer := 100000;
    runner_cfg : string);
end entity tb_math_mult_wide_1_0;


architecture tb_math_mult_wide_1_0_arch of tb_math_mult_wide_1_0 is

  signal test_done            : std_logic := '0';
  signal clkA                 : std_logic := '0';
  signal reset                : std_logic := '0';
  
  signal dqueue_intel         : queue_t := new_queue; -- @suppress "signal dqueue_intel is never written"
  
  signal dataAI               : unsigned(g_inputA_width-1 downto 0);
  signal dataBI               : unsigned(g_inputB_width-1 downto 0);
  signal datavalid            : std_logic;
  signal pipe_test            : std_logic_vector(7 downto 0);
  signal intel_data           : unsigned(g_output_width-1 downto 0);
  signal intel_data_valid     : std_logic;
  signal intel_pipe           : std_logic_vector(pipe_test'range);
  
  procedure checker_proc (
    signal   queue      : inout queue_t; 
    constant ident      : in    string;
    signal   data       : in    unsigned(g_output_width-1 downto 0);
    signal   data_valid : in    std_logic;
    signal   data_pipe  : in    std_logic_vector(pipe_test'range)
  ) is
    variable v_ai        : unsigned(g_inputA_width-1 downto 0);
    variable v_bi        : unsigned(g_inputB_width-1 downto 0);
    variable v_mult_test : unsigned(g_output_width-1 downto 0);
    variable v_pipe_test : std_logic_vector(data_pipe'range);
  begin
    -- This is designed to be run in a clocked process
    if data_valid='1' then
      v_ai         := pop(queue);
      v_bi         := pop(queue);
      v_pipe_test  := pop(queue);
      v_mult_test  := resize(v_ai*v_bi,v_mult_test'length);
      check(v_mult_test = data, ident & ": Product incorrect.  Expected 0x" & to_hstring(v_mult_test) & " Received 0x" & to_hstring(data));
      check(v_pipe_test = data_pipe,ident & ": pipe data incorrect.  Expected 0x" & to_hstring(v_pipe_test) & " Received 0x" & to_hstring(data_pipe));
    end if;
  end procedure checker_proc;

begin

  clkA_gen : process
  begin
    clkA <= '0';
    wait for 3.66 nS;
    clkA <= '1';
    wait for 3.66 nS;
    if test_done='1' then
      wait;
    end if;
  end process clkA_gen;

  uut_intel : entity siriushdl.math_mult_wide_1_0
    generic map(
      g_inputA_width => g_inputA_width,
      g_inputB_width => g_inputB_width,
      g_output_width => g_output_width,
      g_pipe_width   => pipe_test'length
    )
    port map(
      i_clk        => clkA,
      i_dataA      => dataAI,
      i_dataB      => dataBI,
      i_pipe       => pipe_test,
      i_data_valid => datavalid,
      o_data       => intel_data,
      o_data_valid => intel_data_valid,
      o_pipe       => intel_pipe
    );

  main : process
    variable v_rnd           : RandomPType;
    variable v_randAUnsigned : unsigned(g_inputA_width-1 downto 0);
    variable v_randBUnsigned : unsigned(g_inputB_width-1 downto 0);
    variable v_rand_pipe     : std_logic_vector(7 downto 0);
    variable v_rand_delayslv : std_logic_vector(4 downto 0);
    variable v_rand_delay    : integer;
  begin
    
    test_runner_setup(runner, runner_cfg);
    while test_suite loop
      v_rnd.InitSeed(v_rnd'instance_name);
      test_done               <= '0';
      datavalid               <= '0';
      dataAI                  <= (others => '0');
      dataBI                  <= (others => '0');
      reset                   <= '1';
      wait for 1 us;
      reset                   <= '0';
      if run("RandNumCheck") then
        wait until clkA'event and clkA='1';
        for idx in 0 to g_number_random_checks-1 loop
          v_randAUnsigned                         := unsigned(v_rnd.RandSlv(v_randAUnsigned'length));
          v_randBUnsigned                         := unsigned(v_rnd.RandSlv(v_randBUnsigned'length));
          dataAI                                  <= v_randAUnsigned;
          dataBI                                  <= v_randBUnsigned;
          v_rand_pipe                             := v_rnd.RandSlv(v_rand_pipe'length);
          pipe_test                               <= v_rand_pipe;
          push(dqueue_intel,v_randAUnsigned);
          push(dqueue_intel,v_randBUnsigned);
          push(dqueue_intel,v_rand_pipe);
          v_rand_delayslv                         := v_rnd.RandSlv(v_rand_delayslv'length);
          if v_rand_delayslv(4)='1' then
            v_rand_delayslv                       := (others => '0'); -- Make it more likely that there will be no delay between samples.
          end if;
          v_rand_delay                            := to_integer(unsigned(v_rand_delayslv));
          datavalid                               <= '1';
          wait until clkA'event and clkA='1';
          datavalid                               <= '0';
          while v_rand_delay>0 loop
            wait until clkA'event and clkA='1';
            v_rand_delay                          := v_rand_delay -1;
          end loop;
        end loop;
        wait for 1 us;
        if is_empty(dqueue_intel) then
          report "Queue Emptied as Expected" severity note;
        end if;
        check(is_empty(dqueue_intel),"Intel Queue did not Empty not all data processed!");  
      end if;
    end loop;       
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  check_data : process (clkA)
  begin
    if rising_edge(clkA) then
      if reset='0' then
        checker_proc(dqueue_intel,"Intel", intel_data, intel_data_valid, intel_pipe);
      end if;
    end if;
  end process;

end architecture tb_math_mult_wide_1_0_arch;