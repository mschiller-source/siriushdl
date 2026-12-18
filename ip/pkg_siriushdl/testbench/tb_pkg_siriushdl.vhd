--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_pkg_siriushdl
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: Testbench for the SiriusHDL packages
-- Checks the functions of pkg_sirius_def, the functions and the GenJESDData procedure of
-- pkg_testbench_def, and the init constants of pkg_sirius_axi_def and pkg_sirius_avl_def
-- (those two packages have nothing else in them that can be run).
--------------------------------------------------------------------------------
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

library vunit_lib; 
context vunit_lib.vunit_context;

library osvvm;
use osvvm.RandomPkg.all;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.pkg_sirius_avl_def.all;
use siriushdl.pkg_testbench_def.all;

entity tb_pkg_siriushdl is
  generic (runner_cfg : string);
end entity tb_pkg_siriushdl;

architecture tb_pkg_siriushdl_arch of tb_pkg_siriushdl is
-- GenJESDData is given this many words of samples (not a multiple of 32, the spacing of the commands)
constant c_jesd_words       : integer := 70;
constant c_jesd_idle_words  : integer := 70;
constant c_jesd_word_width  : integer := g_jesdsamples_word*g_jesdsample_width;

signal test_done            : std_logic := '0';
signal clk                  : std_logic := '0';
signal jesd_start           : std_logic := '0';
signal jesd_done            : std_logic := '0';
signal pps                  : std_logic := '0';
signal jesd_data            : std_logic_vector(c_jesd_word_width-1 downto 0);
signal jesd_data_valid      : std_logic;
signal jesd_link_ready      : std_logic;
signal cmd_data             : std_logic_vector(23 downto 0);
signal cmd_data_valid       : std_logic;
signal always_ready         : std_logic := '1';

-- The value of sample number 'index' in the file that is given to GenJESDData.
-- Goes through the whole range of a sample, negative values included
function f_jesd_sample(index : integer) return integer is
begin
  return ((index*37+11) mod 2**g_jesdsample_width) - 2**(g_jesdsample_width-1);
end function f_jesd_sample;

-- The range of what a function returned (an attribute can not be put on the function call itself)
function f_left(slv : std_logic_vector) return integer is
begin
  return slv'left;
end function f_left;

function f_right(slv : std_logic_vector) return integer is
begin
  return slv'right;
end function f_right;

function f_num_elements(slva : slv_array) return integer is
begin
  return slva'length;
end function f_num_elements;

function f_num_elements(sa : signed_array) return integer is
begin
  return sa'length;
end function f_num_elements;

begin

  clk_gen : process
  begin
    clk <= '0';
    wait for 5 ns;
    clk <= '1';
    wait for 5 ns;
    if test_done='1' then
      wait;
    end if;
  end process clk_gen;

  -- GenJESDData only returns at the end of the file, so it gets a process of its own
  jesd_gen : process
  begin
    wait until jesd_start='1';
    GenJESDData(
      dfilename       => output_path(runner_cfg) & "jesd_samples.txt",
      jesd_clock      => clk,
      pps             => pps,
      jesd_data       => jesd_data,
      jesd_data_valid => jesd_data_valid,
      jesd_data_ready => always_ready,
      jesd_link_ready => jesd_link_ready,
      cmd_data        => cmd_data,
      cmd_data_valid  => cmd_data_valid,
      cmd_data_ready  => always_ready);
    jesd_done <= '1';
    wait;
  end process jesd_gen;

  main : process
    variable rnd              : RandomPType;
    variable ints_to          : integer_array(3 to 7) := (3, -5, 7, 7, 0);
    variable ints_negative    : integer_array(2 downto 0) := (-30, -2, -17);
    variable signed_in        : signed_array(2 downto 0)(7 downto 0);
    variable slv_to           : std_logic_vector(0 to 3);
    variable slv_high         : std_logic_vector(11 downto 4);
    variable slv4             : std_logic_vector(3 downto 0);
    variable slv12            : std_logic_vector(11 downto 0);
    variable slv32            : std_logic_vector(31 downto 0);
    variable slva             : slv_array(2 downto 0)(3 downto 0);
    variable slv_random       : std_logic_vector(59 downto 0);
    variable hex_chars        : string(1 to 22) := "0123456789ABCDEFabcdef";
    variable hex_value        : integer;
    file     sample_file      : text;
    variable sample_line      : line;
    variable expected_word    : std_logic_vector(c_jesd_word_width-1 downto 0);
    variable expected_valid   : std_logic;
  begin
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(get_string_seed(runner_cfg));
    while test_suite loop

      if run("f_log2_ceil") then
        -- Number of bits needed to count N things, never less than 1
        check_equal(f_log2_ceil(0),1);
        check_equal(f_log2_ceil(1),1);
        check_equal(f_log2_ceil(2),1);
        check_equal(f_log2_ceil(3),2);
        check_equal(f_log2_ceil(4),2);
        check_equal(f_log2_ceil(5),3);
        check_equal(f_log2_ceil(8),3);
        check_equal(f_log2_ceil(9),4);
        check_equal(f_log2_ceil(1024),10);
        check_equal(f_log2_ceil(1025),11);
        check_equal(f_log2_ceil(2**30),30);

      elsif run("maxintarray") then
        -- also with a range that does not start at 0, and with only negative numbers
        check_equal(maxintarray(ints_to),7);
        check_equal(maxintarray(ints_negative),-2);
        check_equal(maxintarray((0 => 42)),42);
        check_equal(maxintarray((integer'low, integer'high, 0)),integer'high);

      elsif run("resize_signedarray") then
        -- Every element is sign extended, or cut down to the sign bit and the bits that fit
        signed_in := (to_signed(-128,8), to_signed(100,8), to_signed(-1,8));
        check_equal(resize_signedarray(signed_in,12)(2),to_signed(-128,12));
        check_equal(resize_signedarray(signed_in,12)(1),to_signed(100,12));
        check_equal(resize_signedarray(signed_in,12)(0),to_signed(-1,12));
        check_equal(f_num_elements(resize_signedarray(signed_in,12)),3);
        signed_in := (to_signed(-3,8), to_signed(5,8), to_signed(-1,8));
        check_equal(resize_signedarray(signed_in,4)(2),to_signed(-3,4));
        check_equal(resize_signedarray(signed_in,4)(1),to_signed(5,4));
        check_equal(resize_signedarray(signed_in,4)(0),to_signed(-1,4));

      elsif run("sel_a_b") then
        check_equal(sel_a_b(true,11,22),11);
        check_equal(sel_a_b(false,11,22),22);
        check_equal(sel_a_b(true,1.5,-2.5),1.5);
        check_equal(sel_a_b(false,1.5,-2.5),-2.5);

      elsif run("f_lcm") then
        check_equal(f_lcm(4,6),12);
        check_equal(f_lcm(6,4),12);
        check_equal(f_lcm(7,13),91);
        check_equal(f_lcm(5,5),5);
        check_equal(f_lcm(1,9),9);
        check_equal(f_lcm(12,18),36);
        check_equal(f_lcm(40,12),120);

      elsif run("f_lowest_zero") then
        -- Index of the lowest '0', or the length of the vector when there is none
        slv4 := "1110"; check_equal(f_lowest_zero(slv4),0);
        slv4 := "1001"; check_equal(f_lowest_zero(slv4),1);
        slv4 := "1011"; check_equal(f_lowest_zero(slv4),2);
        slv4 := "0111"; check_equal(f_lowest_zero(slv4),3);
        slv4 := "0000"; check_equal(f_lowest_zero(slv4),0);
        slv4 := "1111"; check_equal(f_lowest_zero(slv4),4);
        slv32 := x"7FFFFFFF"; check_equal(f_lowest_zero(slv32),31);
        slv32 := x"FFFFFFFF"; check_equal(f_lowest_zero(slv32),32);
        slv32 := x"FFFEFFFF"; check_equal(f_lowest_zero(slv32),16);
        -- it goes by index, so with a "to" range index 0 is the leftmost bit
        slv_to := "1101";
        check_equal(f_lowest_zero(slv_to),2);

      elsif run("f_div_ceil") then
        check_equal(f_div_ceil(0,5),0);
        check_equal(f_div_ceil(1,5),1);
        check_equal(f_div_ceil(5,5),1);
        check_equal(f_div_ceil(6,5),2);
        check_equal(f_div_ceil(7,2),4);
        check_equal(f_div_ceil(8,2),4);
        check_equal(f_div_ceil(10,3),4);
        check_equal(f_div_ceil(480,12),40);
        check_equal(f_div_ceil(481,12),41);

      elsif run("f_sum_slv") then
        -- Number of '1's, for both directions of range
        slv_to := "0111";
        check_equal(f_sum_slv(slv_to),3);
        check_equal(f_sum_slv("10110"),3);
        check_equal(f_sum_slv("00000"),0);
        check_equal(f_sum_slv(x"FFFFFFFF"),32);
        check_equal(f_sum_slv("1"),1);

      elsif run("f_normalize_slv_range_downto") then
        -- The range is turned around, every bit keeps its index
        slv_to := "1000";
        check_equal(f_left(f_normalize_slv_range_downto(slv_to)),3);
        check_equal(f_right(f_normalize_slv_range_downto(slv_to)),0);
        check_equal(f_normalize_slv_range_downto(slv_to),std_logic_vector'("0001"));
        slv_to := "1101";
        check_equal(f_normalize_slv_range_downto(slv_to)(0),'1');
        check_equal(f_normalize_slv_range_downto(slv_to)(1),'1');
        check_equal(f_normalize_slv_range_downto(slv_to)(2),'0');
        check_equal(f_normalize_slv_range_downto(slv_to)(3),'1');
        -- A downto range stays as it is, also when it does not end at 0
        slv_high := x"A5";
        check_equal(f_left(f_normalize_slv_range_downto(slv_high)),11);
        check_equal(f_right(f_normalize_slv_range_downto(slv_high)),4);
        check_equal(f_normalize_slv_range_downto(slv_high),std_logic_vector'(x"A5"));

      elsif run("slv_array_conversions") then
        -- Element 0 of the array is the least significant end of the vector
        slva := (x"A", x"B", x"C");
        check_equal(f_slv_array_to_slv(slva),std_logic_vector'(x"ABC"));
        check_equal(f_left(f_slv_array_to_slv(slva)),11);
        check_equal(f_right(f_slv_array_to_slv(slva)),0);
        slv12 := x"ABC";
        check_equal(f_slv_to_slv_array(slv12,4)(2),std_logic_vector'(x"A"));
        check_equal(f_slv_to_slv_array(slv12,4)(1),std_logic_vector'(x"B"));
        check_equal(f_slv_to_slv_array(slv12,4)(0),std_logic_vector'(x"C"));
        check_equal(f_num_elements(f_slv_to_slv_array(slv12,4)),3);
        check_equal(f_num_elements(f_slv_to_slv_array(slv12,12)),1);
        check_equal(f_slv_to_slv_array(slv12,12)(0),std_logic_vector'(x"ABC"));
        check_equal(f_num_elements(f_slv_to_slv_array(slv12,1)),12);
        check_equal(f_slv_to_slv_array(slv12,1)(11),std_logic_vector'("1"));
        check_equal(f_slv_to_slv_array(slv12,1)(0),std_logic_vector'("0"));
        -- Splitting a vector and joining it again gives the same vector, for every bin size
        for repeat in 1 to 50 loop
          slv_random := rnd.RandSlv(slv_random'length);
          check_equal(f_slv_array_to_slv(f_slv_to_slv_array(slv_random,1)),slv_random);
          check_equal(f_slv_array_to_slv(f_slv_to_slv_array(slv_random,3)),slv_random);
          check_equal(f_slv_array_to_slv(f_slv_to_slv_array(slv_random,12)),slv_random);
          check_equal(f_slv_array_to_slv(f_slv_to_slv_array(slv_random,60)),slv_random);
          check_equal(f_slv_to_slv_array(slv_random,12)(3),slv_random(47 downto 36));
        end loop;

      elsif run("axi_and_avl_init_constants") then
        -- An idle bus: nothing valid, nothing ready, all zeros
        check_equal(c_t_axi_mm_lite32_c_to_w_init.awvalid,'0');
        check_equal(c_t_axi_mm_lite32_c_to_w_init.awaddr,to_unsigned(0,32));
        check_equal(c_t_axi_mm_lite32_c_to_w_init.awprot,std_logic_vector'("000"));
        check_equal(c_t_axi_mm_lite32_c_to_w_init.wvalid,'0');
        check_equal(c_t_axi_mm_lite32_c_to_w_init.wdata,std_logic_vector'(x"00000000"));
        check_equal(c_t_axi_mm_lite32_c_to_w_init.wstrb,std_logic_vector'(x"0"));
        check_equal(c_t_axi_mm_lite32_c_to_w_init.bready,'0');
        check_equal(c_t_axi_mm_lite32_c_to_w_init.arvalid,'0');
        check_equal(c_t_axi_mm_lite32_c_to_w_init.araddr,to_unsigned(0,32));
        check_equal(c_t_axi_mm_lite32_c_to_w_init.arprot,std_logic_vector'("000"));
        check_equal(c_t_axi_mm_lite32_c_to_w_init.rready,'0');
        check_equal(c_t_axi_mm_lite32_w_to_c_init.awready,'0');
        check_equal(c_t_axi_mm_lite32_w_to_c_init.wready,'0');
        check_equal(c_t_axi_mm_lite32_w_to_c_init.bvalid,'0');
        check_equal(c_t_axi_mm_lite32_w_to_c_init.bresp,std_logic_vector'("00"));
        check_equal(c_t_axi_mm_lite32_w_to_c_init.arready,'0');
        check_equal(c_t_axi_mm_lite32_w_to_c_init.rvalid,'0');
        check_equal(c_t_axi_mm_lite32_w_to_c_init.rdata,std_logic_vector'(x"00000000"));
        check_equal(c_t_axi_mm_lite32_w_to_c_init.rresp,std_logic_vector'("00"));
        check_equal(c_t_avl_mm_c_to_w_init.address,to_unsigned(0,32));
        check_equal(c_t_avl_mm_c_to_w_init.writedata,std_logic_vector'(x"00000000"));
        check_equal(c_t_avl_mm_c_to_w_init.byteenable,std_logic_vector'(x"0"));
        check_equal(c_t_avl_mm_c_to_w_init.avl_read,'0');
        check_equal(c_t_avl_mm_c_to_w_init.avl_write,'0');
        check_equal(c_t_avl_mm_w_to_c_init.waitrequest,'0');
        check_equal(c_t_avl_mm_w_to_c_init.readdatavalid,'0');
        check_equal(c_t_avl_mm_w_to_c_init.readdata,std_logic_vector'(x"00000000"));

      elsif run("hchar_to_slv") then
        -- Every hex digit, upper and lower case
        for index in hex_chars'range loop
          if index<=16 then
            hex_value := index-1;
          else
            hex_value := index-7;
          end if;
          check_equal(hchar_to_slv(hex_chars(index)),std_logic_vector(to_unsigned(hex_value,4)),
                      result("hchar_to_slv of " & hex_chars(index)));
        end loop;

      elsif run("hstring_to_slv") then
        -- "0x" and hex digits to a vector, with zeros in front when the string is shorter
        check_equal(hstring_to_slv("0x5",8),std_logic_vector'(x"05"),result("0x5 to 8 bits"));
        check_equal(hstring_to_slv("0xAB",8),std_logic_vector'(x"AB"),result("0xAB to 8 bits"));
        check_equal(hstring_to_slv("0X7",4),std_logic_vector'(x"7"),result("0X7 to 4 bits"));
        check_equal(hstring_to_slv("0xAB",16),std_logic_vector'(x"00AB"),result("0xAB to 16 bits"));
        check_equal(hstring_to_slv("0x1234",16),std_logic_vector'(x"1234"),result("0x1234 to 16 bits"));
        check_equal(hstring_to_slv("0XdeadBEEF",32),std_logic_vector'(x"DEADBEEF"),result("0XdeadBEEF to 32 bits"));

      elsif run("file_exists") then
        file_open(sample_file,output_path(runner_cfg) & "file_exists.txt",write_mode);
        write(sample_line,string'("here"));
        writeline(sample_file,sample_line);
        file_close(sample_file);
        check_true(file_exists(output_path(runner_cfg) & "file_exists.txt"),result("a file that is there"));
        check_false(file_exists(output_path(runner_cfg) & "no_such_file.txt"),result("a file that is not there"));
        check_false(file_exists(output_path(runner_cfg) & "no_such_directory/file_exists.txt"),result("a directory that is not there"));

      elsif run("GenJESDData") then
        file_open(sample_file,output_path(runner_cfg) & "jesd_samples.txt",write_mode);
        for index in 0 to c_jesd_words*g_jesdsamples_word-1 loop
          write(sample_line,f_jesd_sample(index));
          writeline(sample_file,sample_line);
        end loop;
        file_close(sample_file);

        -- Until the pps: words of zeros, link not ready, and a command with sample number 0 on
        -- every 32nd word. These change on the falling clock edge.
        pps <= '0';
        wait until falling_edge(clk);
        jesd_start <= '1';
        for word in 0 to c_jesd_idle_words-1 loop
          wait until rising_edge(clk);
          check_equal(jesd_data_valid,'1',result("data valid before pps, word " & integer'image(word)));
          check_equal(jesd_data,std_logic_vector(to_unsigned(0,c_jesd_word_width)),result("data before pps, word " & integer'image(word)));
          check_equal(jesd_link_ready,'0',result("link ready before pps, word " & integer'image(word)));
          expected_valid := '1' when (word mod 32)=0 else '0';
          check_equal(cmd_data_valid,expected_valid,result("command valid before pps, word " & integer'image(word)));
          if expected_valid='1' then
            check_equal(cmd_data,std_logic_vector(to_unsigned(0,24)),result("command before pps, word " & integer'image(word)));
          end if;
        end loop;

        -- From the first rising clock edge with pps high: the samples of the file, 40 to a word
        -- with the first one in the lowest bits, and on every 32nd word a command with the
        -- number of the first sample of that word. These change on the rising clock edge.
        pps <= '1';
        wait until rising_edge(clk);
        for word in 0 to c_jesd_words-1 loop
          wait until falling_edge(clk);
          for sample in 0 to g_jesdsamples_word-1 loop
            expected_word((sample+1)*g_jesdsample_width-1 downto sample*g_jesdsample_width) :=
              std_logic_vector(to_signed(f_jesd_sample(word*g_jesdsamples_word+sample),g_jesdsample_width));
          end loop;
          check_equal(jesd_data_valid,'1',result("data valid, word " & integer'image(word)));
          check_equal(jesd_data,expected_word,result("data, word " & integer'image(word)));
          check_equal(jesd_link_ready,'1',result("link ready, word " & integer'image(word)));
          expected_valid := '1' when (word mod 32)=0 else '0';
          check_equal(cmd_data_valid,expected_valid,result("command valid, word " & integer'image(word)));
          if expected_valid='1' then
            check_equal(cmd_data,std_logic_vector(to_unsigned(word*g_jesdsamples_word,24)),result("command, word " & integer'image(word)));
          end if;
          check_equal(jesd_done,'0',result("still running at word " & integer'image(word)));
        end loop;

        -- At the end of the file the procedure returns, with nothing valid any more
        wait until falling_edge(clk);
        check_equal(jesd_done,'1',result("returned at the end of the file"));
        check_equal(jesd_data_valid,'0',result("data valid after the end of the file"));
        check_equal(cmd_data_valid,'0',result("command valid after the end of the file"));
      end if;
    end loop;
    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  test_runner_watchdog(runner, 10 ms);

end architecture tb_pkg_siriushdl_arch;
