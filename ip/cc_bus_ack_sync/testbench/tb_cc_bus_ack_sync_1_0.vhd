--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_cc_bus_ack_sync_1_0
-- Created by: Matthew Schiller
-- Created on: September 27, 2023
-- Description: Ack Based Clock Crossing Block Testbench

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib; 
context vunit_lib.vunit_context;

library osvvm;
use osvvm.RandomPkg.all;

entity tb_cc_bus_ack_sync_1_0 is
  generic (runner_cfg : string);
end entity tb_cc_bus_ack_sync_1_0;

architecture tb_cc_bus_ack_sync_1_0_arch of tb_cc_bus_ack_sync_1_0 is
signal test_done            : std_logic := '0';
signal clkA                 : std_logic := '0';
signal clkB                 : std_logic := '0';

signal reset_clkA           : std_logic := '0';
signal datain               : unsigned(31 downto 0);
signal datain_valid         : std_logic := '0';
constant c_num_tests_to_run : integer := 20000;
signal data_ready           : std_logic;
signal dataout              : unsigned(31 downto 0);
signal dataout_valid        : std_logic;
signal tests_complete       : integer;
   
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
  
  clkB_gen : process
  begin
    clkB <= '0';
    wait for 30 nS;
    clkB <= '1';
    wait for 30 nS;
    if test_done='1' then
      wait;
    end if;
  end process clkB_gen;  
  
  
  main : process
    variable rnd : RandomPType;
    variable test_delay : unsigned(7 downto 0);
    variable num_tests : integer;
  begin
    
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(rnd'instance_name);
    num_tests     := 0;
    test_done     <= '0';
    datain_valid  <= '0';
    reset_clkA    <= '1';
    datain        <= x"0000FFFF";
    wait for 1 us;
    reset_clkA    <= '0';
    wait until clkA'event and clkA='1';
    while num_tests < c_num_tests_to_run loop
      test_delay := unsigned(rnd.RandSlv(test_delay'length));
      while test_delay >0 loop
        wait until clkA'event and clkA='1';
        test_delay := test_delay-1;
      end loop;
      datain(15 downto 0)   <= datain(15 downto 0) + 1;
      datain(31 downto 16)  <= datain(31 downto 16) - 1;
      datain_valid  <= '1';
      wait until clkA'event and clkA='1' and data_ready='1';
      datain_valid  <= '0';
      num_tests := num_tests + 1;
    end loop;
    wait for 1 us;
    check_equal(tests_complete,num_tests,result("Missing Data"));
    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

uut : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => 32
  ) 
  port map(
    i_clkA            => clkA,
    i_reset_clkA      => reset_clkA,
    i_data_clkA       => std_logic_vector(datain),
    i_data_valid_clkA => datain_valid,
    o_data_ready_clkA => data_ready,
    o_data_ack_clkA   => open,
    i_clkB            => clkB,
    i_reset_clkB      => reset_clkA,
    unsigned(o_data)  => dataout,
    o_data_valid      => dataout_valid
  ) ;

  checker_proc : process
    variable check_data           : unsigned(31 downto 0);
    variable data_to_check        : unsigned(31 downto 0);
    variable num_tests_passed     : integer := 0;
  begin
    check_data  := x"FFFF0000";
    wait until clkB'event and clkB='1' and reset_clkA='0';
    while num_tests_passed <= c_num_tests_to_run loop
      --report "Checking test #" & integer'image(num_tests_passed) severity note;
      
      wait until clkB'event and clkB='0' and dataout_valid='1';
      data_to_check := dataout;
      report "Data = 0x" & to_hstring(data_to_check) & " Expecting 0x" & to_hstring(check_data) severity note;
      check_equal(data_to_check,check_data,result("Data"));
      num_tests_passed := num_tests_passed + 1;
      tests_complete <= num_tests_passed;
      wait until clkB'event and clkB='1';
      check_data(31 downto 16) := check_data(31 downto 16) - 1;
      check_data(15 downto 00) := check_data(15 downto 00) + 1;
    end loop;
    wait;    
  end process checker_proc;
  
  

end architecture tb_cc_bus_ack_sync_1_0_arch;
