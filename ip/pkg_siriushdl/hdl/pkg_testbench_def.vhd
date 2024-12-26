--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  pkg_testbench_def
-- Created by: Matthew Schiller
-- Created on: Feb 28, 2024
-- Description: Package defining useful testbench procedures and functions
-- includes:
-- GenJESDData
--    * Ability to generate JESD formatted data from text files
--    * Ability to synchronize data generation with 1pps
--

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use std.textio.all;

package pkg_testbench_def is
  --generic(g_jesdsamples_word   : integer := 40; g_jesdsample_width   : integer := 12);
  constant g_jesdsamples_word : integer := 40;
  constant g_jesdsample_width : integer := 12;
  procedure GenJESDData(
    constant dfilename      : string;
    signal jesd_clock       : in std_logic;
    signal pps              : in std_logic;
    signal jesd_data        : out std_logic_vector((g_jesdsamples_word*g_jesdsample_width)-1 downto 0);
    signal jesd_data_valid  : out std_logic;
    signal jesd_data_ready  : in std_logic;
    signal jesd_link_ready  : out std_logic;
    signal cmd_data         : out std_logic_vector(23 downto 0);
    signal cmd_data_valid   : out std_logic;
    signal cmd_data_ready   : in std_logic);


end package pkg_testbench_def;

package body pkg_testbench_def is

  procedure GenJESDData(
    constant dfilename      : string;
    signal jesd_clock       : in std_logic;
    signal pps              : in std_logic;
    signal jesd_data        : out std_logic_vector((g_jesdsamples_word*g_jesdsample_width)-1 downto 0); 
    signal jesd_data_valid  : out std_logic; 
    signal jesd_data_ready  : in std_logic;
    signal jesd_link_ready  : out std_logic;
    signal cmd_data         : out std_logic_vector(23 downto 0);
    signal cmd_data_valid   : out std_logic;
    signal cmd_data_ready   : in std_logic) is

  variable line_var         : line;
  file text_file            : text;
  variable temp_number      : integer;
  variable temp_data_slv    : std_logic_vector((g_jesdsamples_word*g_jesdsample_width)-1 downto 0); 
  variable fidx             : integer;
  variable sample_idx       : integer;
  variable rolloveridx      : integer;
  begin
    fidx                    := 0;
    sample_idx              := 0;
    rolloveridx             := 0;
    jesd_link_ready         <= '0';
    while pps='0' loop
      assert (cmd_data_ready='1' and jesd_data_ready='1') report "We don't support ready processing on JESD here!" severity failure;
      if (fidx mod 32)= 0 then
        cmd_data            <= std_logic_vector(to_unsigned(sample_idx,24));
        cmd_data_valid      <= '1';
      else
        cmd_data_valid      <= '0';
      end if;
      fidx            := fidx + 1;
      jesd_data             <= (others => '0');
      jesd_data_valid       <= '1';  
      wait until falling_edge(jesd_clock);
      --jesd_data_valid       <= '0';
      --cmd_data_valid        <= '0';
    end loop;
    fidx                    := 0;
    wait until rising_edge(jesd_clock) and pps='1'; -- synchronize to the provided 1pps   
    file_open(text_file,dfilename,READ_MODE);
    while not endfile(text_file) loop
      if (sample_idx mod 100000)>=0 and (sample_idx mod 100000)<g_jesdsamples_word  then
        report "GenJESDData: Generating Sample # " & integer'image(sample_idx) severity note;
      end if; 
      assert (cmd_data_ready='1' and jesd_data_ready='1') report "We don't support ready processing on JESD here!" severity failure;
      -- Read the sample from the file, and parallelize them as required.
      if (fidx mod 32)= 0 then
        cmd_data            <= std_logic_vector(to_unsigned(sample_idx,24));
        cmd_data_valid      <= '1';
      else
        cmd_data_valid      <= '0';
      end if;
      fidx            := fidx + 1;
      for sidx in 1 to g_jesdsamples_word loop
        if endfile(text_file) then
          exit;
        end if;
        --assert endfile(text_file)=false report "Unexpected end of file while reading samples" severity failure;
        readline(text_file,line_var);
        read(line_var,temp_number);
        temp_data_slv := std_logic_vector(to_signed(temp_number,g_jesdsample_width))  & temp_data_slv(temp_data_slv'length-1 downto g_jesdsample_width);
        sample_idx    := sample_idx + 1;
        if sample_idx=16777216 then
          sample_idx  := 0; -- roll over at 2^24
          rolloveridx := rolloveridx + 1;
        end if;
      end loop;
      jesd_data             <= temp_data_slv;
      jesd_link_ready       <= '1';
      jesd_data_valid       <= '1';
      wait until rising_edge(jesd_clock);
      jesd_data_valid       <= '0';
      cmd_data_valid        <= '0';
    end loop;
    report "GenJESDData: Finished on Sample # " & integer'image(sample_idx + rolloveridx*16777216) severity note;
    --- there is no wait here, so the procedure will return when data generation completes and the higher level should implement any needed multi-process flow control
    --- data generation will also stop at that point.
   end procedure GenJESDData;


    






end package body pkg_testbench_def;


