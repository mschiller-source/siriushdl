-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   tb_jesd204c_descrambler64_1_0
-- Created by: Matthew Schiller
-- Created on: May 23, 2024
-- Description: testbench for descrambler
--
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib; 
context vunit_lib.vunit_context;

library osvvm;
use osvvm.RandomPkg.all;

entity tb_jesd204c_descrambler64_1_0 is
  generic (runner_cfg : string);
end entity tb_jesd204c_descrambler64_1_0;

architecture tb_jesd204c_descrambler64_1_0_arch of tb_jesd204c_descrambler64_1_0 is
signal test_done            : std_logic := '0';
signal clkA                 : std_logic := '0';


signal reset_clkA           : std_logic := '0';
signal datain               : std_logic_vector(63 downto 0);
signal datain_valid         : std_logic := '0';
constant c_num_tests_to_run : integer := 20000;
signal dataout              : std_logic_vector(63 downto 0);
signal dataout_valid        : std_logic;
signal tests_complete       : integer;
   
begin
  
  clkA_gen : process
  begin
    clkA <= '0';
    wait for 5 nS;
    clkA <= '1';
    wait for 5 nS;
    if test_done='1' then
      wait;
    end if;
  end process clkA_gen;
  

  
  
  main : process
    variable rnd : RandomPType;
    variable test_delay : unsigned(7 downto 0);
    variable num_tests : integer;
    variable bytecnt : integer := 0;
    variable data_to_transmit           : unsigned(63 downto 0);
    variable scrambled_data_to_transmit : unsigned(63 downto 0);
    variable scrambler_state            : unsigned(57 downto 0):= to_unsigned(1,58);
    variable scrambler_nstate           : unsigned(57 downto 0);
    variable check_input_data           : unsigned(63 downto 0);
  begin
    
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(rnd'instance_name);
    num_tests     := 0;
    test_done     <= '0';
    datain_valid  <= '0';
    reset_clkA    <= '1';
    wait for 1 us;
    reset_clkA    <= '0';
    wait until clkA'event and clkA='1';
    while num_tests < c_num_tests_to_run loop
      test_delay := unsigned(rnd.RandSlv(test_delay'length));
      while test_delay >0 loop
        wait until clkA'event and clkA='1';
        test_delay := test_delay-1;
      end loop;

      for byteidx in 0 to 7 loop
        data_to_transmit := data_to_transmit(55 downto 0) & to_unsigned(bytecnt, 8);
        if bytecnt = 255 then
          bytecnt := 0;
        else
          bytecnt := bytecnt + 1;
        end if;
      end loop;
      --report "UnScrData = 0x" & to_hstring(data_to_transmit);
      for bitidx in 63 downto 0 loop
        scrambled_data_to_transmit(bitidx)  := scrambler_state(0) xor data_to_transmit(bitidx);
        scrambler_nstate                    := scrambled_data_to_transmit(bitidx) & scrambler_state(57 downto 1);
        scrambler_nstate(38)                := scrambled_data_to_transmit(bitidx) xor scrambler_state(39);
        --report "bitidx = " & integer'image(bitidx) & " Dtransmit = " & std_logic'image(scrambled_data_to_transmit(bitidx)) & " Scrambler_nstate = " & to_string(std_logic_vector(scrambler_nstate)) & " Scrambler_state = " & to_string(std_logic_vector(scrambler_state));
        scrambler_state                     := scrambler_nstate;
      end loop;

      case num_tests is
        -- test vectors are from the JESD204 scrambler examples in the spec
        when 0 =>
          check_input_data := x"8001020305050423"; -- expect 0x00_01_02_03_04_05_06_07 
          
        when 1 =>
          check_input_data := x"0E4380C20B5081CD"; -- expect 0x08_09_0A_0B_0C_0D_0E_0F
        when 2 =>
          check_input_data := x"04E783925A3CAA51"; -- expect 0x10_11_12_13_14_15_16_17
        when 3 =>
          check_input_data := x"054D87D9313D1151"; -- expect 0x18_19_1A_1B_1C_1D_1E_1F
        when others =>
          null;
          -- we don't apriory know what the scambler should do => 
      end case;
      if num_tests<4 then
        report "ScrData = 0x" & to_hstring(scrambled_data_to_transmit) & " Expecting 0x" & to_hstring(check_input_data) severity note;
        check_equal(scrambled_data_to_transmit,check_input_data); 
      end if;
      datain <= std_logic_vector(scrambled_data_to_transmit);         
      datain_valid  <= '1';
      wait until clkA'event and clkA='1';
      datain_valid  <= '0';
      num_tests := num_tests + 1;
    end loop;
    wait for 1 us;
    check_equal(tests_complete,num_tests,result("Missing Data"));
    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  uut : entity work.jesd204c_descrambler64_1_0
    generic map(
      g_meta_bits  => 1
    )
    port map(
      i_clk        => clkA,
      i_reset      => reset_clkA,
      i_data       => datain,
      i_meta_data  => "0",
      i_data_valid => datain_valid,
      o_data       => dataout,
      o_data_valid => dataout_valid,
      o_meta_data  => open
    );
  

  checker_proc : process
    variable check_data           : unsigned(63 downto 0);
    variable data_to_check        : unsigned(63 downto 0);
    variable bytecnt              : integer := 0;
    variable num_tests_passed     : integer := 0;
  begin
    wait until clkA'event and clkA='1' and reset_clkA='0';
    while num_tests_passed <= c_num_tests_to_run loop
      --report "Checking test #" & integer'image(num_tests_passed) severity note;
      
      wait until clkA'event and clkA='0' and dataout_valid='1';
      data_to_check := unsigned(dataout);
      for byteidx in 0 to 7 loop
        check_data := check_data(55 downto 0) & to_unsigned(bytecnt, 8);
        if bytecnt = 255 then
          bytecnt := 0;
        else
          bytecnt := bytecnt + 1;
        end if;
      end loop;
      --report "Data = 0x" & to_hstring(data_to_check) & " Expecting 0x" & to_hstring(check_data) severity note;
      check_equal(data_to_check,check_data,result("Data"));
      num_tests_passed  := num_tests_passed + 1;
      tests_complete    <= num_tests_passed;
      wait until clkA'event and clkA='1';
    end loop;
    wait;    
  end process checker_proc;
  
  

end architecture tb_jesd204c_descrambler64_1_0_arch;
