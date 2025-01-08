--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_fifo_async_1_0
-- Created by: Matthew Schiller
-- Created on: October 31, 2023
-- Description: Implement an async fifo testbench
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

entity tb_fifo_async_1_0 is
  generic (runner_cfg : string);
end entity tb_fifo_async_1_0;

architecture tb_fifo_async_1_0_arch of tb_fifo_async_1_0 is
signal teststimgo               : std_logic := '0';
signal test_stimdone            : std_logic := '0';
signal test_done                : std_logic := '0';
signal clkA                     : std_logic := '0';
signal clkB                     : std_logic := '0';



constant c_size                 : integer := 256;
constant c_pipe_width           : integer := 16;
constant c_data_width           : integer := 16;
signal reset                    : std_logic;
signal wr_data                  : std_logic_vector(c_data_width-1 downto 0);
signal wren                     : std_logic;
signal rden                     : std_logic;
signal rd_pipe_in               : std_logic_vector(c_pipe_width-1 downto 0);
signal rd_data                  : std_logic_vector(c_data_width-1 downto 0);
signal rddata_valid             : std_logic;
signal rd_pipe_out              : std_logic_vector(c_pipe_width-1 downto 0);
--signal fifo_empty     : std_logic;
--signal fifo_full      : std_logic;
--signal almost_empty   : std_logic;
--signal almost_full    : std_logic;
--signal count          : unsigned(f_log2_ceil(c_size) downto 0);
signal fifo_overflow            : std_logic;
signal fifo_underflow           : std_logic;
signal fifo_overflow_expected   : std_logic;
signal fifo_underflow_expected  : std_logic;
signal fifo_overflow_count      : integer := 0;
signal fifo_underflow_count     : integer := 0;
signal reads_recvd              : integer := 0;
signal full_wrclk               : std_logic;
signal almost_full_wrclk        : std_logic;
--signal almost_empty_wrclk       : std_logic;
--signal empty_wrclk              : std_logic;
signal count_wrclk              : unsigned(f_log2_ceil(c_size) downto 0);
signal empty_rdclk              : std_logic;
--signal full_rdclk               : std_logic;
--signal almost_full_rdclk        : std_logic;
signal almost_empty_rdclk       : std_logic;
signal count_rdclk              : unsigned(f_log2_ceil(c_size) downto 0);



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

  begin
    
    test_runner_setup(runner, runner_cfg);
    while test_suite loop
      rnd.InitSeed(rnd'instance_name);
      test_done               <= '0';
      teststimgo              <= '0';
      reset                   <= '1';
      rden                    <= '0';
      rd_pipe_in              <= (others => '0');
      fifo_overflow_expected  <= '0';
      fifo_underflow_expected <= '0';
      wait for 1 us;
      reset                   <= '0';
      wait until clkB'event and clkB='1';
      wait until clkB'event and clkB='1';
      wait until clkB'event and clkB='1';
      wait until clkB'event and clkB='1';
      wait until clkA'event and clkA='1';
      wait until clkA'event and clkA='1';
      wait until clkA'event and clkA='1';
      wait until clkA'event and clkA='1';
      if run("FullCheck") then
        -- Fill the fifo with c_size elements
        
        -- Then Verify the following:
        -- Full Line is high
        -- No errors occur (seperate error process checks errors)
        -- Can read back all elements correctly.
        -- Almost Full and Almost Empty assert as expected.
        
        -- Reset just occured, verify FIFO is empty
        -- We can check the flags on both sides here
        wait until clkA'event and clkA='1';
        --check(empty_wrclk='1',"Fifo Was expected empty and was not empty");
        check(count_wrclk=0,"Fifo Should have count = 0 at this point");
        --check(almost_empty_wrclk='1',"Fifo not almost empty");
        check(almost_full_wrclk='0',"Fifo was unexpectedly almost full");
        check(full_wrclk='0',"Fifo SHould be empty but was full");
        check(empty_rdclk='1',"Fifo Was expected empty and was not empty");
        check(count_rdclk=0,"Fifo Should have count = 0 at this point");
        check(almost_empty_rdclk='1',"Fifo not almost empty");
        -- Start the stimulus.
        teststimgo  <= '1';
        -- Filling the fifo should take less than 260 write clocks
        -- we verifiy write side flags as this process goes
        -- and ignore the read side flags entirely.
        for idx in 1 to c_size+4 loop
          -- We are basically going to trust the counter to verify flags
          --if (count_wrclk>0) then
          --  check(empty_wrclk='0',"Fifo empty unexpectedly");
          --else
          --  check(empty_wrclk='1',"Fifo not empty unexpectedly");
          --end if;
          --if (count_wrclk<=16) then
          --  check(almost_empty_wrclk='1',"Fifo Not almost Empty as expected");
          --else
          --  check(almost_empty_wrclk='0',"Fifo Not almost Empty as expected");
          --end if;
          if (count_wrclk<=(c_size-16)) then
            check(almost_full_wrclk='0',"Fifo Was expected to not be almost full");
          else
            check(almost_full_wrclk='1',"Fifo Was expected to almost full but wasn't");
          end if;
          if (count_wrclk=c_size) then
            check(full_wrclk='1',"Fifo Was expected to be full");
          else
            check(full_wrclk='0',"Fifo Full unexpectedly");
          end if;
          wait until clkA'event and clkA='1';
        end loop;
        check(count_wrclk=256, "Fifo did not get to the expected count value");
        
        check(test_stimdone='1', "Stimulus did not complete as expected!");
        teststimgo  <= '0';
        -- Reads will be verified in their own process
        -- But we need to assert the rden C_size times here
        wait until clkB'event and clkB='1';
        wait until clkB'event and clkB='1';
        wait until clkB'event and clkB='1'; -- It takes many clocks to get data across
        wait until clkB'event and clkB='1';
        wait until clkB'event and clkB='1';
        wait until clkB'event and clkB='1';        
        -- verify the rd side count got to the full value.
        check(count_rdclk=256, "Fifo did not get to the expected count value");       
        
        for idx in 1 to c_size loop
          rden        <= '1';
          if (count_rdclk>0) then
            check(empty_rdclk='0',"Fifo empty unexpectedly");
          else
            check(empty_rdclk='1',"Fifo not empty unexpectedly");
          end if;
          if (count_rdclk<16) then
            check(almost_empty_rdclk='1',"Fifo Not almost Empty as expected");
          else
            check(almost_empty_rdclk='0',"Fifo Not almost Empty as expected");
          end if;
          --if (count_rdclk<(c_size-16)) then
          --  check(almost_full_rdclk='0',"Fifo Was expected to not be almost full");
          --else
          --  check(almost_full_rdclk='1',"Fifo Was expected to almost full but wasn't");
          --end if;
          --if (count_rdclk=c_size) then
          --  check(full_rdclk='1',"Fifo Was expected to be full");
          --else
          --  check(full_rdclk='0',"Fifo Full unexpectedly");
          --end if;
          -- use the rd_pipe_in to be the compare data, Two for one Tests!
          rd_pipe_in  <= std_logic_Vector(to_signed(0-idx,8)) & std_logic_Vector(to_signed(idx,8));
          wait until clkB'event and clkB='1';
          rden        <= '0';
        end loop;
        wait until clkB'event and clkB='1';
        wait until clkB'event and clkB='1';
        wait until clkB'event and clkB='1';
        wait until clkB'event and clkB='1';
        
        -- But we verify that everything is empty again
        check(count_rdclk=0, "Fifo should be empty again after C_SIZE reads");
        check(empty_rdclk='1',"Fifo Should be empty again");
        check(almost_empty_rdclk='1',"FIFO Should be almost empty");
        --check(full_rdclk='0', "fifo should not be full");
        --check(almost_full_rdclk='0',"fifo should not be almost full");
        check(count_wrclk=0, "Fifo should be empty again after C_SIZE reads");
        --check(empty_wrclk='1',"Fifo Should be empty again");
        --check(almost_empty_wrclk='1',"FIFO Should be almost empty");
        check(full_wrclk='0', "fifo should not be full");
        check(almost_full_wrclk='0',"fifo should not be almost full");
        check(reads_recvd=256,"Incorrect number of reads received");

      elsif run("underflow check") then
        fifo_underflow_expected <= '1';
        wait until clkB'event and clkB='1';
        rden <= '1';
        wait until clkB'event and clkB='1';
        rden <= '1';
        wait until clkB'event and clkB='1';
        wait until clkB'event and clkB='1';
        check(fifo_underflow_count=1,"Underflow was expected but did not occur");
        check(reads_recvd=0,"No Reads are expected during underflow check");
      elsif run("overflowcheck") then
        fifo_overflow_expected  <= '1';
        teststimgo              <= '1';
        wait until clkA'event and clkA='1' and test_stimdone='1';
        teststimgo              <= '0';
        wait until clkA'event and clkA='1';
        wait until clkA'event and clkA='1';
        check(fifo_overflow_count=1,"Overflow was expected but did not occur");
      end if;
    end loop;       
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

uut : entity siriushdl.fifo_async_1_0
  generic map(
    g_data_width              => c_data_width,
    g_pipe_width              => 16,
    g_size                    => c_size,
    g_show_ahead              => false,
    g_almost_empty_threshold  => 16,
    g_almost_full_threshold   => c_size-16
  ) 
  port map(
    i_wrclk                   => clkA,
    i_wrreset                 => reset,
    i_wr_data                 => wr_data,
    i_wren                    => wren,
    o_full_wrclk              => full_wrclk,
    o_almost_full_wrclk       => almost_full_wrclk,
    --o_almost_empty_wrclk      => almost_empty_wrclk,
    --o_empty_wrclk             => empty_wrclk,
    o_count_wrclk             => count_wrclk,
    o_fifo_overflow_wrclk     => fifo_overflow,
    i_rdclk                   => clkB,
    i_rdreset                 => reset,
    i_rden                    => rden,
    i_rd_pipe                 => rd_pipe_in,
    o_rd_data                 => rd_data,
    o_rddata_valid            => rddata_valid,
    o_rd_pipe                 => rd_pipe_out,
    o_empty_rdclk             => empty_rdclk,
    --o_full_rdclk              => full_rdclk,
    --o_almost_full_rdclk       => almost_full_rdclk,
    o_almost_empty_rdclk      => almost_empty_rdclk,
    o_count_rdclk             => count_rdclk,
    o_fifo_underflow          => fifo_underflow
  ) ;


  error_checkClkA : process(clkA)
  begin
    if falling_edge(clkA) then
      if reset='0' then
        if fifo_overflow_expected='0' then
          check(fifo_overflow='0',"Unexpected Fifo Overflow");
        else
          if fifo_overflow='1' then
            fifo_overflow_count   <= fifo_overflow_count + 1;
          end if;
        end if;
      else
        fifo_overflow_count     <= 0;
      end if;
    end if;
  end process error_checkClkA;
  error_checkClkB : process(clkB)
  begin
    if falling_edge(clkB) then
      if reset='0' then
        if fifo_underflow_expected='0' then
          check(fifo_underflow='0',"Unexpected Fifo Underflow");
        else
           if fifo_underflow='1' then
            fifo_underflow_count  <= fifo_underflow_count + 1;
          end if;
        end if;
      else
        fifo_underflow_count    <= 0;
      end if;
    end if;
  end process error_checkClkB;        


  stim_gen : process
  begin
    test_stimdone   <= '0';
    wr_data         <= (others => '0');
    wren            <= '0';
    wait until clkA'event and clkA='1' and teststimgo='1';
    if running_test_case = "FullCheck" then
      info("Testing FIFO full Logic (and general read/write");
      for idx in 1 to c_size loop
        wr_data     <= std_logic_Vector(to_signed(0-idx,8)) & std_logic_Vector(to_signed(idx,8));
        wren        <= '1';
        wait until clkA'event and clkA='1';
        wren        <= '0';
      end loop;
      test_stimdone <= '1';
      wait until clkA'event and clkA='1' and teststimgo='0';
    elsif running_test_case = "overflowcheck" then
      info("Testing Overflows");
      for idx in 1 to c_size+1 loop
        wr_data     <= std_logic_Vector(to_signed(0-idx,8)) & std_logic_Vector(to_signed(idx,8));
        wren        <= '1';
        wait until clkA'event and clkA='1';
        wren        <= '0';
      end loop;
      test_stimdone <= '1';
      wait until clkA'event and clkA='1' and teststimgo='0';
    end if;
  end process stim_gen;
  
  fifo_read : process (clkB)
  begin
    if rising_edge(clkB) then
      if rddata_valid='1' then
        check(rd_data=rd_pipe_out,"Read Data not as expected");
        reads_recvd <= reads_recvd + 1;
      end if;
      if reset='1' then
        reads_recvd <= 0;
      end if;
    end if;
  end process fifo_read;
  
      
    
        

  
  

end architecture tb_fifo_async_1_0_arch;
