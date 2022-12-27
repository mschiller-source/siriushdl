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
--signal reset                : std_logic := '0';
signal in_data              : signed(g_input_int_width+g_input_frac_width downto 0);
signal out_data             : signed(g_output_int_width+g_output_frac_width downto 0);
signal in_data_valid        : std_logic := '0';
signal out_data_valid       : std_logic := '0';
signal dqueue               : queue_t := new_queue; -- @suppress "signal dqueue is never written"
signal sat_flag             : std_logic := '0';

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
  begin
    
    test_runner_setup(runner, runner_cfg);
    while test_suite loop
      rnd.InitSeed(rnd'instance_name);
      test_done               <= '0';
      in_data_valid           <= '0';
      --reset                   <= '1';
      wait for 1 us;
      --reset                   <= '0';

      if run("Directed Check") then
        wait until clkA'event and clkA='1';
        -- In the Directed Check we deliberatly create values that check key logic
        -- Eg we check -2.75:0.25:2.75 
        -- We then deliberately check max_positive-0.25 (should round up and saturate)
        -- we then check values that need to saturate.
        -- We only run this test in the specific case of some generics though
        if g_input_frac_width>2 and g_input_frac_width>(g_output_frac_width+2) and g_input_int_width>(g_output_int_width+2) and g_input_int_width>2 then
          for idx in 0 to 22 loop
            -- generate -2:75:0.25:2.75
            
            ffloat            := real(idx)*0.25 - 2.75;
            input_data_fixed  := to_sfixed(ffloat,input_data_fixed);
            in_data           <= signed(to_slv(input_data_fixed)); --take a binary representation of the signed value as input data;
            in_data_valid     <= '1';
            push(dqueue,signed(to_slv(input_data_fixed)));
            wait until clkA'event and clkA='1';
            in_data_valid     <= '0';
          end loop;

        else
          report"Skipping Directed Check" severity note;
        end if;
     --elsif run("RandNumCheckk") then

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
      i_pipe(0)           => in_data_valid,
      o_data              => out_data,
      o_pipe(0)           => out_data_valid,
      o_saturated         => sat_flag
    );
  
checker_proc : process
variable signed_input       : signed(g_input_int_width+g_input_frac_width downto 0);
variable signed_fixed_in    : sfixed(g_input_int_width downto (-g_input_frac_width));
variable calculated_output  : sfixed(g_output_int_width downto (-g_output_frac_width));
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
  if running_test_case="Directed Check" then
    check(out_data_valid='0',"Expected no valid data at start");
    for didx in 0 to 22 loop
      wait until clkA'event and clkA='0' and out_data_valid='1';
      signed_input:= pop(dqueue);
      signed_fixed_in := to_sfixed(signed_input,g_input_int_width,-g_input_frac_width);
      calculated_output := resize(signed_fixed_in,calculated_output,return_wrap(g_do_saturate),return_round(g_do_rounding));
      check(out_data = signed(to_slv(calculated_output)),"Unexpected Rounded/Saturated Value");
      check(sat_flag='0',"Unexpected Saturated Flag");
    end loop;
  else
    wait;
  end if;
end process checker_proc;

    
        

  
  

end architecture tb_math_round_sat_1_0_arch;
