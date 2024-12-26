--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_dual_port_memory_1_0
-- Created by: Matthew Schiller
-- Created on: October 31, 2023
-- Description: Implement a dual port memory testbench
-- 
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib; 
context vunit_lib.vunit_context;

library osvvm;
use osvvm.RandomPkg.all;

library SiriusHDL;
use SiriusHDL.pkg_sirius_def.all;

entity tb_dual_port_memory_1_0 is
  generic (
    g_dual_clock : boolean := true;
    runner_cfg : string);
end entity tb_dual_port_memory_1_0;

architecture tb_dual_port_memory_1_0_arch of tb_dual_port_memory_1_0 is
constant c_init_file        : string := tb_path(runner_cfg) & "dpram_init.txt";
signal test_done            : std_logic := '0';
signal clkA                 : std_logic := '0';
signal clkA_temp            : std_logic := '0';
signal clkB                 : std_logic := '0';
signal clkB_temp            : std_logic := '0';

signal reset_clkA           : std_logic := '0';
signal write_enableA        : std_logic;
signal addressA             : unsigned(f_log2_ceil(256)-1 downto 0);
signal wrdataA              : std_logic_vector(15 downto 0);
signal rddataA              : std_logic_vector(15 downto 0);
signal write_enableB        : std_logic; 
signal addressB             : unsigned(f_log2_ceil(256)-1 downto 0);
signal wrdataB              : std_logic_vector(15 downto 0); 
signal rddataB              : std_logic_vector(15 downto 0);
signal checkerA_command     : integer;
signal checkerB_command     : integer;
signal cmd_ackA             : std_logic;
signal cmd_ackB             : std_logic;

constant c_pipeA_delay      : integer := 1; -- eventually this should depend on generics but we hard coded the pipe constants
constant c_pipeB_delay      : integer := 1; -- eventually this should depend on generics but we hard coded the pipe constants

procedure command_processor (constant idstring : string; signal clk : in std_logic; signal command : integer; signal wren : out std_logic;signal addr : out unsigned;signal wrdata : out std_logic_vector;signal rddata : in std_logic_vector; signal cmd_ack: out std_logic; constant pipe_delay : integer) is
  variable check_data           : unsigned(wrdata'length-1 downto 0);
  variable data_to_check        : unsigned(wrdata'length-1 downto 0);
  begin
    wren          <= '0';
    wrdata        <= std_logic_vector(to_unsigned(0,wrdata'length));
    cmd_ack       <= '0';

    wait until clk'event and clk='1' and command>0;
    case command is
      when 0 =>
        null;
      when 1 =>
        -- Read a counting pattern from portA, start the upper bits at 0 and lower bits at 192
        report "Reading Pattern 1 on " & idstring severity note;
        check_data                    := to_unsigned(192,wrdata'length);
        for count in 0 to 255 loop
          addr                        <= to_unsigned(count,addr'length);
          wait until clk'event and clk='0';
          if count>=pipe_delay then
            -- the data from the previous address should be ready.
            data_to_check             := unsigned(rddata);
            report idstring & "Count = " & integer'image(count) & " Check Data = 0x" & to_hstring(check_data) & " Data = 0x" & to_hstring(data_to_check) severity note;
            check_equal(data_to_check,check_data,result(idstring & " Data"));
            check_data(15 downto 08)  := check_data(15 downto 08) + 1;
            check_data(07 downto 00)  := check_data(07 downto 00) + 1;
          end if;
          wait until clk'event and clk='1';
        end loop;
        -- finish checking the last read, if we convert this to allow pipelining this will have several words left to check
        for cleanupidx in 1 to pipe_delay loop
          wait until clk'event and clk='0';
          data_to_check             := unsigned(rddata);
          report idstring & "CLEANUP Count = " & integer'image(cleanupidx) & " Check Data = 0x" & to_hstring(check_data) & " Data = 0x" & to_hstring(data_to_check) severity note;
          check_equal(data_to_check,check_data,result(idstring & " Data"));
          check_data(15 downto 08)  := check_data(15 downto 08) + 1;
          check_data(07 downto 00)  := check_data(07 downto 00) + 1;
        end loop;          
      when 2 =>
        -- Read a counting pattern from portA, start the upper bits at 64 and lower bits at 64
        -- Count up on the lower bits and down from the upper bits.
        report "Reading Pattern 2 on " & idstring severity note;
        check_data(15 downto 0)       := to_unsigned(64,8) & to_unsigned(64,8);
        for count in 0 to 255 loop
          addr                    <= to_unsigned(count,addr'length);
          wait until clk'event and clk='0';
          if count>=pipe_delay then
            -- the data from the previous address should be ready.
            data_to_check             := unsigned(rddata);
            report idstring & "Count = " & integer'image(count) & " Check Data = 0x" & to_hstring(check_data) & " Data = 0x" & to_hstring(data_to_check) severity note;
            check_equal(data_to_check,check_data,result(idstring & "Data"));
            check_data(15 downto 08)  := check_data(15 downto 08) - 1;
            check_data(07 downto 00)  := check_data(07 downto 00) + 1;
          end if;
          wait until clk'event and clk='1';
        end loop;
          -- finish checking the last read, if we convert this to allow pipelining this will have several words left to check
        for cleanupidx in 1 to pipe_delay loop
          wait until clk'event and clk='0';
          data_to_check        := unsigned(rddata);
          report idstring & "CLEANUP Count = " & integer'image(cleanupidx) & " Check Data = 0x" & to_hstring(check_data) & " Data = 0x" & to_hstring(data_to_check) severity note;
          check_equal(data_to_check,check_data,result(idstring & "Data"));
          check_data(15 downto 08)  := check_data(15 downto 08) - 1;
          check_data(07 downto 00)  := check_data(07 downto 00) + 1;
        end loop;          

      when 3 =>
        -- This command will write pattern 1 to the memory
        report "Writing Pattern 1 on " & idstring severity note;
        check_data                    := to_unsigned(192,check_data'length);
        for count in 0 to 255 loop
          addr                        <= to_unsigned(count,addr'length);
          wrdata                      <= std_logic_vector(check_data);
          wren                        <= '1';
          check_data(15 downto 08)    := check_data(15 downto 08) + 1;
          check_data(07 downto 00)    := check_data(07 downto 00) + 1;
          wait until clk'event and clk='1';
          wren                        <= '0';
        end loop;
      when 4 =>
        -- This command will write pattern 2 to the memory
        report "Writing Pattern 2 on " & idstring severity note;
        check_data(15 downto 0)       := to_unsigned(64,8) & to_unsigned(64,8);
        for count in 0 to 255 loop
          addr                        <= to_unsigned(count,addr'length);
          wrdata                      <= std_logic_vector(check_data);
          wren                        <= '1';
          check_data(15 downto 08)    := check_data(15 downto 08) - 1;
          check_data(07 downto 00)    := check_data(07 downto 00) + 1;
          wait until clk'event and clk='1';
          wren                        <= '0';
        end loop;
      when others =>
        report "Unexpected Command" severity failure;
    end case;
    cmd_ack                           <= '1';
    wait until clk'event and clk='1' and command=0;
    cmd_ack                           <= '0';
    
end procedure command_processor; 

begin
  
  clkA_gen : process
  begin
    clkA_temp <= '0';
    wait for 3.66 nS;
    clkA_temp <= '1';
    wait for 3.66 nS;
    if test_done='1' then
      wait;
    end if;
  end process clkA_gen;
  
  clkB_gen : process
  begin
    clkB_temp <= '0';
    wait for 30 nS;
    clkB_temp <= '1';
    wait for 30 nS;
    if test_done='1' then
      wait;
    end if;
  end process clkB_gen;
  clkA <= clkA_temp;
  clkB <= clkB_temp when g_dual_clock else clkA; -- Note this will cause a delta cycle, but it should be fine if everything is synced properly to clkB

  
  main : process
    variable rnd : RandomPType;
    --variable test_delay : unsigned(7 downto 0);
    --variable num_tests : integer;
  begin
    
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(rnd'instance_name);
    --num_tests         := 0;
    test_done         <= '0';
    checkerA_command  <= 0;
    checkerB_command  <= 0;
    reset_clkA        <= '1';
    wait for 1 us;
    reset_clkA        <= '0';
    wait until clkA'event and clkA='1';
    
    -- first kick off the checker procs in pattern A to verify data in parallel, we should get the init pattern
    -- which is a counthing pattern starting at 0x00C0 then 0x01C1 etc
    -- (two 8-bit counters concattenated together but offset by 192.
    checkerA_command <= 1;
    checkerB_command <= 1;
    info("Checking Init Ram (pattern1) on both ports");
    wait until clkA'event and clkA='1' and cmd_ackA='1' and cmd_ackB='1';
    checkerA_command <= 0;
    checkerB_command <= 0;
    wait for 1 us;
    -- Now use port A to write a different pattern;
    checkerA_command <= 4;
    info("Writing Pattern 2 with portA");
    wait until clkA'event and clkA='1' and cmd_ackA='1';
    checkerA_command <= 0;
    checkerB_command <= 0;
    wait for 1 us;   
    checkerA_command <= 2;
    checkerB_command <= 2;
    info("Checking Ram (pattern2) on both ports");
    wait until clkA'event and clkA='1' and cmd_ackA='1' and cmd_ackB='1';
    checkerA_command <= 0;
    checkerB_command <= 0;
    wait for 1 us;
    if g_dual_clock then
      -- Now use port A to write a different pattern (remember we only support a single write port so port B no longer supports writes)
      checkerA_command <= 3;
      info("Writing Pattern 1 with portA");
      wait until clkA'event and clkA='1' and cmd_ackA='1';
    else
      -- in single clock mode we can use the other port, but the actual clocks are the same
      checkerB_command <= 3;
      info("Writing Pattern 1 with portB");
      wait until clkB'event and clkB='1' and cmd_ackB='1';
    end if;   
    checkerA_command <= 0;
    checkerB_command <= 0;
    wait for 1 us;
    checkerA_command <= 1;
    checkerB_command <= 1;
    info("Checking the write of patten 1 on both ports");
    wait until clkA'event and clkA='1' and cmd_ackA='1' and cmd_ackB='1';
    checkerA_command <= 0;
    checkerB_command <= 0;
    
       
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

uut: entity work.dual_port_memory_1_0
  generic map(
    g_data_width               => 16,
    g_size                     => 256,
    g_reg_inputs_clka          => false,
    g_reg_outputs_clka         => false,
    g_reg_inputs_clkb          => false,
    g_reg_outputs_clkb         => false,
    g_with_byte_enable         => false,
    g_addr_conflict_resolution => "read_first",
    g_init_file                => c_init_file, 
    g_dual_clock               => g_dual_clock,
    g_fail_if_file_not_found   => true
  ) 
  port map(
    i_clkA                   => clkA,
    i_resetA                 => reset_clkA,
    i_byte_write_enable_clkA => "11",
    i_write_enable_clkA      => write_enableA,
    i_address_clkA           => addressA,
    i_wr_data_clkA           => wrdataA,
    o_rd_data_clkA           => rddataA,
    i_clkB                   => clkB,
    i_resetB                 => reset_clkA,
    i_byte_write_enable_clkB => "11",
    i_write_enable_clkB      => write_enableB,
    i_address_clkB           => addressB,
    i_wr_data_clkB           => wrdataB,
    o_rd_data_clkB           => rddataB
  ) ;


  checker_procA : process
  begin
    command_processor ("PortA",clkA,checkerA_command,write_enableA,addressA,wrdataA,rddataA,cmd_ackA,c_pipeA_delay);
  end process checker_procA;
  
  checker_procB : process
  begin
    command_processor ("PortB",clkB,checkerB_command,write_enableB,addressB,wrdataB,rddataB,cmd_ackB,c_pipeB_delay);
  end process checker_procB;  
    

    
        

  
  

end architecture tb_dual_port_memory_1_0_arch;
