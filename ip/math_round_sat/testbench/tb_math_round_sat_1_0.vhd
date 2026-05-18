--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_math_round_sat_1_0
-- Created by: Matthew Schiller
-- Created on: December 20, 2022
-- Description: RoundSat Testbench
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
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

entity tb_math_round_sat_1_0 is
  generic (
    g_number_random_checks    : integer := 1000;
    g_input_int_width         : natural := 7;
    g_input_frac_width        : natural := 8;
    g_output_int_width        : natural := 5;
    g_output_frac_width       : natural := 4;
    g_do_saturate             : boolean := true;
    g_do_rounding             : boolean := true;    
    runner_cfg : string);
end entity tb_math_round_sat_1_0;

architecture tb_math_round_sat_1_0_arch of tb_math_round_sat_1_0 is
signal test_done            : std_logic := '0';
signal clkA                 : std_logic := '0';
--signal clkB                 : std_logic := '0';
signal reset                : std_logic := '0';
signal in_data              : signed(g_input_int_width+g_input_frac_width downto 0);
signal in_data_sfix         : sfixed(g_input_int_width downto (-g_input_frac_width)); -- @suppress "Signal in_data_sfix is never read"
signal out_data             : signed(g_output_int_width+g_output_frac_width downto 0);
signal out_data_sfix        : sfixed(g_output_int_width downto (-g_output_frac_width)); -- @suppress "Signal out_data_sfix is never read"
signal in_data_valid        : std_logic := '0';
signal out_data_valid       : std_logic := '0';
signal dqueue               : queue_t := new_queue; -- @suppress "Signal dqueue is never written"
signal sat_flag             : std_logic := '0';
constant c_directed_round_test_cases : integer := 22; --number of testcases above/below 0 to test during directed rounding.  0 will also be checked.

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
  
--  clkB_gen : process
--  begin
--    clkB <= '0';
--    wait for 30 nS;
--    clkB <= '1';
--    wait for 30 nS;
--    if test_done='1' then
--      wait;
--    end if;
--  end process clkB_gen;  
  
  
  main : process
    variable rnd : RandomPType;
    variable input_data_fixed : sfixed(g_input_int_width downto (-g_input_frac_width));
    variable ffloat : real;
    variable ffloat_mult : real;
    variable expect_sat : std_logic;
    variable idx : integer;
  begin
    
    test_runner_setup(runner, runner_cfg);
    while test_suite loop
      rnd.InitSeed(rnd'instance_name);
      test_done               <= '0';
      in_data_valid           <= '0';
      reset                   <= '1';
      wait for 1 us;
      reset                   <= '0';

      if run("Directed Check") then
        wait until clkA'event and clkA='1';
        -- In the Directed Check we deliberatly create values that check key logic
        -- Eg we check -2.75:0.25:2.75 
        -- We then deliberately check max_positive-0.25 (should round up and saturate)
        -- we then check values that need to saturate.
        -- We only run this test in the specific case of some generics though
        if g_input_frac_width>2 and g_input_frac_width>(g_output_frac_width+2) and g_input_int_width>=(g_output_int_width+2) and g_input_int_width>2 then
          for ridx in 0 to c_directed_round_test_cases loop
            -- generate -2:75:0.25:2.75 (if g_output_frac_width=0)
            -- For other sizes generate something 1/4 the output fract width
            ffloat_mult       := 1.0/real(2**(g_output_frac_width+2));
            ffloat            := real(ridx)*ffloat_mult - real(c_directed_round_test_cases/2)*ffloat_mult; -- we test above and below 0
            input_data_fixed  := to_sfixed(ffloat,input_data_fixed);
            report "input_data_fixed=" & real'image(to_real(input_data_fixed)) severity note;
            in_data_sfix      <= input_data_fixed;
            in_data           <= signed(to_slv(input_data_fixed)); --take a binary representation of the signed value as input data;
            in_data_valid     <= '1';
            expect_sat        := '0';
            push(dqueue,signed(to_slv(input_data_fixed)));
            push(dqueue,expect_sat);
            report "Added Data #" & integer'image(ridx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
            wait until clkA'event and clkA='1';
            in_data_valid     <= '0';
          end loop;
          idx                                     := c_directed_round_test_cases + 1;
          -- Place several non enabled clocks in before starting saturation testing
          wait until clkA'event and clkA='1';
          wait until clkA'event and clkA='1';
          wait until clkA'event and clkA='1';
          -- Now let's verify satuation logic, we know the output size is smaller than the input so first check
          -- the saturated in data size
          input_data_fixed                        := (others => '1');
          input_data_fixed(input_data_fixed'left) := '0';
          report "input_data_fixed=" & real'image(to_real(input_data_fixed)) severity note;
          in_data_sfix                            <= input_data_fixed;
          in_data                                 <= signed(to_slv(input_data_fixed)); --take a binary representation of the signed value as input data;
          in_data_valid                           <= '1';
          expect_sat                              := '1'; 
          push(dqueue,signed(to_slv(input_data_fixed)));
          push(dqueue,expect_sat);
          report "Added Data #" & integer'image(idx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
          wait until clkA'event and clkA='1';
          in_data_valid                           <= '0';
          idx                                     := idx + 1;
          -- Let's verify the saturation flag resets properly for non saturated data
          input_data_fixed                        := (others => '0');
          input_data_fixed(input_data_fixed'left) := '0';
          report "input_data_fixed=" & real'image(to_real(input_data_fixed)) severity note;
          in_data_sfix                            <= input_data_fixed;
          in_data                                 <= signed(to_slv(input_data_fixed)); --take a binary representation of the signed value as input data;
          in_data_valid                           <= '1';
          expect_sat                              := '0'; 
          push(dqueue,signed(to_slv(input_data_fixed)));
          push(dqueue,expect_sat);
          report "Added Data #" & integer'image(idx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
          wait until clkA'event and clkA='1';
          in_data_valid                           <= '0';
          idx                                     := idx + 1;          
           -- Let's verify Negative Saturations
          input_data_fixed                        := (others => '0');
          input_data_fixed(input_data_fixed'left) := '1';
          report "input_data_fixed=" & real'image(to_real(input_data_fixed)) severity note;
          in_data_sfix                            <= input_data_fixed;
          in_data                                 <= signed(to_slv(input_data_fixed)); --take a binary representation of the signed value as input data;
          in_data_valid                           <= '1';
          expect_sat                              := '1'; 
          push(dqueue,signed(to_slv(input_data_fixed)));
          push(dqueue,expect_sat);
          report "Added Data #" & integer'image(idx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
          wait until clkA'event and clkA='1';
          in_data_valid                           <= '0';  
          idx                                     := idx + 1;         
          -- Let's verify  Positive saturation
          -- In this case we want to take a value that is not saturated in the input
          -- Format but would be in the output format, but not due to rounding.
          -- eg in the default case of 7 integer bits in 5 integer bits out we send in +2^6
          input_data_fixed                        := to_sfixed(real(2**(g_output_int_width+1)),input_data_fixed);
          report "input_data_fixed=" & real'image(to_real(input_data_fixed)) severity note;
          in_data_sfix                            <= input_data_fixed;
          in_data                                 <= signed(to_slv(input_data_fixed)); --take a binary representation of the signed value as input data;
          in_data_valid                           <= '1';
          expect_sat                              := '1'; 
          push(dqueue,signed(to_slv(input_data_fixed)));
          push(dqueue,expect_sat);
          report "Added Data #" & integer'image(idx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
          wait until clkA'event and clkA='1';
          in_data_valid                           <= '0';            
          -- Let's verify  Negative saturation
          -- In this case we want to take a value that is not saturated in the input
          -- Format but would be in the output format, but not due to rounding.
          -- eg in the default case of 7 integer bits in 5 integer bits out we send in -2^6
          input_data_fixed                        := to_sfixed(0.0-real(2**(g_output_int_width+1)),input_data_fixed);
          report "chkBinput_data_fixed=" & real'image(to_real(input_data_fixed)) & " = 0x" & to_hstring(input_data_fixed)  severity note;
          input_data_fixed                        := to_sfixed(real(-2**(g_output_int_width+1)),input_data_fixed);
          report "chkAinput_data_fixed=" & real'image(to_real(input_data_fixed)) & " = 0x" & to_hstring(input_data_fixed) severity note;
          in_data_sfix                            <= input_data_fixed;
          in_data                                 <= signed(to_slv(input_data_fixed)); --take a binary representation of the signed value as input data;
          in_data_valid                           <= '1';
          expect_sat                              := '1'; 
          push(dqueue,signed(to_slv(input_data_fixed)));
          push(dqueue,expect_sat);
          report "Added Data #" & integer'image(idx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
          wait until clkA'event and clkA='1';
          in_data_valid                           <= '0';
          idx                                     := idx + 1;
          -- Let's verify  Saturation due to rounding. positive side.

          input_data_fixed                        := to_sfixed(real(2**(g_output_int_width))-(1.0/(2.0**(g_input_frac_width))),input_data_fixed);
          report "input_data_fixed=" & real'image(to_real(input_data_fixed)) severity note;
          in_data_sfix                            <= input_data_fixed;
          in_data                                 <= signed(to_slv(input_data_fixed)); --take a binary representation of the signed value as input data;
          in_data_valid                           <= '1';
          if g_do_rounding then
            expect_sat                            := '1';
          else
            expect_sat                            := '0'; -- With no rounding saturation doesn't occur here
          end if;
          push(dqueue,signed(to_slv(input_data_fixed)));
          push(dqueue,expect_sat);
          report "Added Data #" & integer'image(idx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
          wait until clkA'event and clkA='1';
          in_data_valid                           <= '0';
          idx                                     := idx + 1;          
          -- Let's verify  Saturation due to rounding. negative side.
          input_data_fixed                        := to_sfixed(0.0-(real(2**(g_output_int_width))-(1.0/(2.0**(g_input_frac_width)))),input_data_fixed);
          report "chkBinput_data_fixed=" & real'image(to_real(input_data_fixed)) & " = 0x" & to_hstring(input_data_fixed) severity note;
          input_data_fixed                        := to_sfixed((real(-2**(g_output_int_width))+(1.0/(2.0**(g_input_frac_width)))),input_data_fixed);
          report "chkAinput_data_fixed=" & real'image(to_real(input_data_fixed)) & " = 0x" & to_hstring(input_data_fixed) severity note;
          in_data_sfix                            <= input_data_fixed;
          in_data                                 <= signed(to_slv(input_data_fixed)); --take a binary representation of the signed value as input data;
          in_data_valid                           <= '1';
          expect_sat                              := '0'; -- This actually isn't saturated, it rounds to most negative representative number which is not technically saturated.
          push(dqueue,signed(to_slv(input_data_fixed)));
          push(dqueue,expect_sat);
          report "Added Data #" & integer'image(idx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
          wait until clkA'event and clkA='1';
          in_data_valid                           <= '0';
          idx                                     := idx + 1;          
          -- Let's verify the saturation flag resets properly for non saturated data
          input_data_fixed                        := (others => '0');
          input_data_fixed(input_data_fixed'left) := '0';
          report "input_data_fixed=" & real'image(to_real(input_data_fixed)) severity note;
          in_data_sfix                            <= input_data_fixed;
          in_data                                 <= signed(to_slv(input_data_fixed)); --take a binary representation of the signed value as input data;
          in_data_valid                           <= '1';
          expect_sat                              := '0'; 
          push(dqueue,signed(to_slv(input_data_fixed)));
          push(dqueue,expect_sat);
          report "Added Data #" & integer'image(idx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
          wait until clkA'event and clkA='1';
          in_data_valid                           <= '0';                         
          idx                                     := idx + 1;          
          -- Let's verify  Saturation due to rounding. negative side.
          input_data_fixed                        := to_sfixed(0.0-(real(2**(g_output_int_width))+(3.0/(2.0**(g_output_frac_width)))),input_data_fixed);
          report "chkBinput_data_fixed=" & real'image(to_real(input_data_fixed)) & " = 0x" & to_hstring(input_data_fixed) severity note;
          input_data_fixed                        := to_sfixed((real(-2**(g_output_int_width))-(3.0/(2.0**(g_output_frac_width)))),input_data_fixed);
          report "chkAinput_data_fixed=" & real'image(to_real(input_data_fixed)) & " = 0x" & to_hstring(input_data_fixed) severity note;
          in_data_sfix                            <= input_data_fixed;
          in_data                                 <= signed(to_slv(input_data_fixed)); --take a binary representation of the signed value as input data;
          in_data_valid                           <= '1';
          --if g_do_rounding then
          expect_sat                            := '1';  -- This actually is saturated, its should round away from teh representatable most negative number.
          --else
          --  expect_sat                            := '0'; -- With no rounding saturation doesn't occur here
          --end if;
          push(dqueue,signed(to_slv(input_data_fixed)));
          push(dqueue,expect_sat);
          report "Added Data #" & integer'image(idx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
          wait until clkA'event and clkA='1';
          in_data_valid                           <= '0';          
          
                        
          wait for 1 us;
          if is_empty(dqueue) then
            report "Queue Emptied as Expected" severity note;
          end if;
          check(is_empty(dqueue),"Queue did not Empty not all data processed!");
        else
          report"Skipping Directed Check" severity note;
        end if;
      elsif run("RandNumCheck") then
        wait until clkA'event and clkA='1';
        for idx in 0 to g_number_random_checks loop
          input_data_fixed                        := sfixed(signed(rnd.RandSlv(input_data_fixed'length)));
          in_data_sfix                            <= input_data_fixed;
          in_data                                 <= signed(to_slv(input_data_fixed)); --take a binary representation of the signed value as input data;
          in_data_valid                           <= '1';
          expect_sat                              := 'X';
          push(dqueue,signed(to_slv(input_data_fixed)));
          push(dqueue,expect_sat);
          report "Added Data #" & integer'image(idx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
          wait until clkA'event and clkA='1';
          in_data_valid                           <= '0'; 
        end loop;
        wait for 1 us;
        if is_empty(dqueue) then
          report "Queue Emptied as Expected" severity note;
        end if;
        check(is_empty(dqueue),"Queue did not Empty not all data processed!");
          
      end if;
    end loop;       
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;


  uut : entity siriushdl.math_round_sat_1_0
    generic map(
      g_input_int_width   => g_input_int_width,
      g_input_frac_width  => g_input_frac_width,
      g_output_int_width  => g_output_int_width,
      g_output_frac_width => g_output_frac_width,
      g_do_saturate       => g_do_saturate,
      g_do_rounding       => g_do_rounding,
      g_pipe_width        => 1
    )
    port map(
      i_clk               => clkA,
      i_data              => in_data,
      i_div2_en           => '0', -- don't divide by 2.
      i_pipe(0)           => in_data_valid,
      o_data              => out_data,
      o_pipe(0)           => out_data_valid,
      o_saturated         => sat_flag
    );
  
checker_proc : process
variable signed_input       : signed(g_input_int_width+g_input_frac_width downto 0);
variable signed_fixed_in    : sfixed(g_input_int_width downto (-g_input_frac_width));
variable calculated_output  : sfixed(g_output_int_width downto (-g_output_frac_width));
variable expected_sat      : std_logic;

function return_wrap (sat:boolean) return fixed_overflow_style_type IS
  begin
    if sat then
      return FIXED_SATURATE;
    else
      return FIXED_WRAP;
    end if;
  end function return_wrap;
function return_round (round:boolean) return fixed_round_style_type IS
  begin
    if round then
      return FIXED_ROUND;
    else
      return FIXED_TRUNCATE;
    end if;
  end function return_round;
begin
  report "Checker Process Startup" severity note;
  wait until clkA'event and clkA='0' and reset='0';
  if running_test_case="Directed Check" then
    report "Checking in Directed Check mode" severity note;
    check(out_data_valid='0',"Expected no valid data at start");
    for didx in 0 to c_directed_round_test_cases+9 loop
      wait until clkA'event and clkA='0' and out_data_valid='1';
      signed_input:= pop(dqueue);
      expected_sat:= pop(dqueue);
      signed_fixed_in := sfixed(signed_input);
      calculated_output := resize(signed_fixed_in,calculated_output,return_wrap(g_do_saturate),return_round(g_do_rounding));
      report "Checking Data #" & integer'image(didx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
      check(out_data = signed(to_slv(calculated_output)),"Unexpected Rounded/Saturated Value");
      if expected_sat='1' or expected_sat='0' then
        check(sat_flag=expected_sat,"Unexpected Saturated Flag");
      end if;
    end loop;
    wait;
  elsif running_test_case="RandNumCheck" then
    report "Checking in Ramdom Check mode" severity note;
    check(out_data_valid='0',"Expected no valid data at start");
    for didx in 0 to g_number_random_checks loop
      wait until clkA'event and clkA='0' and out_data_valid='1';
      signed_input:= pop(dqueue);
      expected_sat:= pop(dqueue);
      signed_fixed_in := sfixed(signed_input);
      calculated_output := resize(signed_fixed_in,calculated_output,return_wrap(g_do_saturate),return_round(g_do_rounding));
      report "Checking Data #" & integer'image(didx) & " Queue Length Bytes " & integer'image(length(dqueue)) severity note;
      check(out_data = signed(to_slv(calculated_output)),"Unexpected Rounded/Saturated Value");
      if expected_sat='1' or expected_sat='0' then
        check(sat_flag=expected_sat,"Unexpected Saturated Flag");
      end if;
    end loop;
    wait;  
  else
    report "Checker not running" severity note;
    wait;
  end if;
end process checker_proc;
out_data_sfix <= sfixed(out_data);
    
        

  
  

end architecture tb_math_round_sat_1_0_arch;
