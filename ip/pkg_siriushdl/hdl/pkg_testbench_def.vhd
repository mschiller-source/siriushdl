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

  function hchar_to_slv(c : character) return std_logic_vector;
  function hstring_to_slv(s : string; bits_of_slv : integer) return std_logic_vector;
  impure function file_exists(filename : in string) return boolean;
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


  function hchar_to_slv(c : character) return std_logic_vector is
  variable slv : std_logic_vector(3 downto 0);
  
  begin
      case c is
        when '0'       => slv := "0000";
        when '1'       => slv := "0001";
        when '2'       => slv := "0010";
        when '3'       => slv := "0011";
        when '4'       => slv := "0100";
        when '5'       => slv := "0101";
        when '6'       => slv := "0110";
        when '7'       => slv := "0111";
        when '8'       => slv := "1000";
        when '9'       => slv := "1001";
        when 'A' | 'a' => slv := "1010";
        when 'B' | 'b' => slv := "1011";
        when 'C' | 'c' => slv := "1100";
        when 'D' | 'd' => slv := "1101";
        when 'E' | 'e' => slv := "1110";
        when 'F' | 'f' => slv := "1111";
        when others =>
          slv := "XXXX";
          report "Invalid value passed into hchar_to_slv: " & c severity failure;
      end case;
      return slv;
  end function hchar_to_slv;

  function hstring_to_slv(s : string; bits_of_slv : integer) return std_logic_vector is
  variable input_string : string(1 to s'length) := s;
  variable out_slv : std_logic_vector(bits_of_slv-1 downto 0);
  variable cur_idx : integer;
  variable cur_bit_idx : integer;
  begin
    -- All Input Strings must start with 0x
    input_string := s;
    assert input_string'length>=3 report "hstring_to_slv: String must be at least 3 character eg 0x0" severity failure;
    assert input_string(1)='0' report "hstring_to_slv: String Must start with 0x" severity failure;
    assert input_string(2)='x' or input_string(2)='X' report "hstring_to_slv: String Must start with 0x" severity failure;
    assert (bits_of_slv mod 4)=0 report "hstring_to_slv: SLV must be a multiple of 4 long" severity failure;
    assert (input_string'length-2)<=(bits_of_slv/4) report "hstring_to_slv: Input string is too long" severity failure;
    out_slv := (others => '0');
    cur_idx := input_string'length;
    cur_bit_idx := 4;
    while cur_idx>2 loop
      -- The last character is the least significant digit
      out_slv(cur_bit_idx-1 downto cur_bit_idx-4) := hchar_to_slv(input_string(cur_idx));
      cur_idx := cur_idx-1;
      cur_bit_idx := cur_bit_idx + 4;
    end loop;
    return out_slv;
  end function hstring_to_slv;


    impure function file_exists(
      filename : in string
  ) return boolean is
      variable open_status :FILE_OPEN_STATUS;
      file     infile      :text;
  begin
      file_open(open_status, infile, filename, read_mode);
      if open_status /= open_ok then
          return false;
      else
          file_close(infile);
          return true;
      end if;
  end function;



end package body pkg_testbench_def;


