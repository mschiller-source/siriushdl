library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib; 
context vunit_lib.vunit_context;

library osvvm;
use osvvm.RandomPkg.all;

library SiriusHDL;
use SiriusHDL.pkg_sirius_def.all;

entity tb_math_round_sat_1_0 is
  generic (runner_cfg : string);
end entity tb_math_round_sat_1_0;

architecture tb_math_round_sat_1_0_arch of tb_math_round_sat_1_0 is
signal test_done            : std_logic := '0';
signal clkA                 : std_logic := '0';
--signal clkB                 : std_logic := '0';
signal reset                : std_logic := '0';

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

  begin
    
    test_runner_setup(runner, runner_cfg);
    while test_suite loop
      rnd.InitSeed(rnd'instance_name);
      test_done               <= '0';
      reset                   <= '1';
      wait for 1 us;
      reset                   <= '0';

      if run("FullCheck") then

      elsif run("underflow check") then
      elsif run("overflowcheck") then
      end if;
    end loop;       
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;


  
      
    
        

  
  

end architecture tb_math_round_sat_1_0_arch;
