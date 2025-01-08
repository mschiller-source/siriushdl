--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   pkg_math_casper_wb_fft_def
-- Created by: Matthew Schiller
-- Created on: March 4, 2024
-- Description: Reusable Testbench procedures for NCI block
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
use work.math_casper_wb_fft_dbe_axi_cheby_1_0_consts_pkg.all;
use std.textio.all;
use siriushdl.aximm_reset_cheby_1_0_consts_pkg.all;

library vunit_lib; 
context vunit_lib.vunit_context;
context vunit_lib.vc_context;

package pkg_math_casper_wb_fft_def is

  type t_fft_settings is record
      fft_size            : integer;
      in_data_width       : integer;
      data_length         : integer;
      scale_sched         : std_logic_vector(31 downto 0);
  end record t_fft_settings;

  impure function read_fft_settings(
    constant dfilename      : string
  ) return t_fft_settings;
  
  procedure set_fft_settings(
    variable fft_settings   : t_fft_settings;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t);

  procedure set_fft_reset(
    constant assert_reset   : boolean;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t);

procedure check_fft_status(
  constant baseaddr       : natural;
  signal net              : inout network_t;
  constant axil_bus       : bus_master_t);

end package pkg_math_casper_wb_fft_def;
package body pkg_math_casper_wb_fft_def Is
  impure function read_fft_settings(
    constant dfilename      : string) return t_fft_settings is
    
    variable line_var           : line;
    file text_file              : text;
    variable temp_number        : integer;
    variable fft_settings       : t_fft_settings;
  begin
    -- First we need to read the data file in from python
    -- in some testbenches this is only the header of a data input file, so 
    -- if that's the case we ignore the data after the header.
    file_open(text_file,dfilename,READ_MODE);
    -- header (first 8 integers):
    -- <fftsize>
    -- <g_in_dat_w>
    -- <num_words_to_read>
    -- <scale_schedule>
    -- 0 (spare)
    -- 0 (spare)
    -- 0 (spare)
    -- 2122219905 (Magic Header End field 0x7E7E8181)
    readline(text_file,line_var);
    read(line_var,temp_number);
    fft_settings.fft_size := temp_number;
    
    readline(text_file,line_var);
    read(line_var,temp_number);
    fft_settings.in_data_width := temp_number;

    readline(text_file,line_var);
    read(line_var,temp_number);
    fft_settings.data_length := temp_number;

    readline(text_file,line_var);
    read(line_var,temp_number);
    fft_settings.scale_sched := std_logic_vector(to_unsigned(temp_number,32));
    for n in 4 to 6 loop
        -- Read in the spare fields and verify = 0
        readline(text_file,line_var);
        read(line_var,temp_number);
        check(temp_number=0,"read_fft_settings: Spare header fields must be 0");
    end loop;
    -- Word=7 Read in the magic word
    readline(text_file,line_var);
    read(line_var,temp_number);
    check(temp_number=2122219905,"read_nci_settings: Magic word must be 0x7E7E8181");
    file_close(text_file);
    return fft_settings;
  end function read_fft_settings;

  procedure set_fft_settings(
    variable fft_settings   : t_fft_settings;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t) is

  begin
    -- write the scalesched into the hardware
    write_bus(net,axil_bus,baseaddr+c_MATH_CASPER_WB_FFT_DBE_AXI_SCALESCHED_ADDR,fft_settings.scale_sched,"1111");

  end procedure set_fft_settings;

  procedure set_fft_reset(
    constant assert_reset   : boolean;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t) is

    variable dtemp : std_logic_vector(31 downto 0);
  begin
    if assert_reset then
      dtemp := x"00000000";
    else
      dtemp := x"0000FFFF";
    end if;
    write_bus(net,axil_bus,baseaddr+c_MATH_CASPER_WB_FFT_DBE_AXI_FFTRESET_ADDR+c_AXIMM_RESET_RESETCONTROL_ADDR,dtemp,"1111");
    wait for 1 us;
    read_bus(net,axil_bus,baseaddr+c_MATH_CASPER_WB_FFT_DBE_AXI_FFTRESET_ADDR+c_AXIMM_RESET_RESETSTATUS_ADDR,dtemp);
    report "FFT Reset Release Status = 0x" & to_hstring(dtemp) severity note;
  end procedure set_fft_reset;

procedure check_fft_status(
  constant baseaddr       : natural;
  signal net              : inout network_t;
  constant axil_bus       : bus_master_t) is
--variable d_read           : std_logic_vector(31 downto 0);
variable check_var        : std_logic_vector(31 downto 0);
begin

  check_var := (others => '0');
  check_bus(net,axil_bus,baseaddr+c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_OVERFLOW_ADDR,check_var,"FFT Overflow error occurred!");
  check_bus(net,axil_bus,baseaddr+c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_ADDR,check_var,"FFT error occurred!");

end procedure check_fft_status;


end package body pkg_math_casper_wb_fft_def;