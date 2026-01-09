--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   pkg_dsp_nci_def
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
use work.dsp_nci_spec_analyzer_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_fifo_fpga_to_sw_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_reset_cheby_1_0_consts_pkg.all;

use std.textio.all;

library vunit_lib; 
context vunit_lib.vunit_context;
context vunit_lib.vc_context;

package pkg_dsp_nci_def is

  type t_nci_settings is record
      use_aximm  : boolean;
      use_axis   : boolean;
      nci_func   : integer;
      frames_per_output   : integer;
      offset  : integer;
  end record t_nci_settings;

  impure function read_nci_settings(
    constant dfilename      : string
  ) return t_nci_settings;
  
  procedure set_nci_settings(
    variable nci_settings   : t_nci_settings;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t);
  
  procedure set_nci_reset(
    constant assert_reset   : boolean;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t);
  procedure set_nci_fifo_reset(
    constant assert_reset   : boolean;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t);
  
  procedure nci_aximm_data_save(
    signal clk                : in std_logic;
    signal rst                : in std_logic;
    signal data_cnt_aximm     : out integer;
    signal words_expected_sig : in integer;
    signal endsim             : in std_logic;
    constant aximm_poll_rate  : integer;
    constant c_filename       : string;
    constant baseaddr         : natural;
    signal net                : inout network_t;
    constant axil_bus         : bus_master_t);

procedure check_nci_status(
  constant baseaddr       : natural;
  signal net              : inout network_t;
  constant axil_bus       : bus_master_t);

end package pkg_dsp_nci_def;
package body pkg_dsp_nci_def Is
  impure function read_nci_settings(
    constant dfilename      : string) return t_nci_settings is
    
    variable line_var           : line;
    file text_file              : text;
    variable temp_number        : integer;
    variable nci_settings       : t_nci_settings;
  begin
    -- First we need to read the register file in from python
    file_open(text_file,dfilename,READ_MODE);
    -- The Reg file has the following fields
    -- W0 Function To Test
    -- W1 Frames per output
    -- W2 Offset
    -- W3 use_Aximm 0=false,1=true
    -- W4 use_axis 0=false,1=true
    -- w5-W6 unused spare
    -- W7 0xFEEDBEEF (2129510127) magic word
    readline(text_file,line_var);
    read(line_var,temp_number);
    nci_settings.nci_func := temp_number;
    
    readline(text_file,line_var);
    read(line_var,temp_number);
    nci_settings.frames_per_output := temp_number;

    readline(text_file,line_var);
    read(line_var,temp_number);
    nci_settings.offset := temp_number;

    readline(text_file,line_var);
    read(line_var,temp_number);
    if temp_number=0 then
      nci_settings.use_aximm := false;
    else
      nci_settings.use_aximm := true;
    end if;

    readline(text_file,line_var);
    read(line_var,temp_number);
    if temp_number=0 then
      nci_settings.use_axis := false;
    else
      nci_settings.use_axis := true;
    end if;
    for n in 5 to 6 loop
        -- Read in the spare fields and verify = 0
        readline(text_file,line_var);
        read(line_var,temp_number);
        check(temp_number=0,"read_nci_settings: Spare header fields must be 0");
    end loop;
    -- Word=7 Read in the magic word
    readline(text_file,line_var);
    read(line_var,temp_number);
    check(temp_number=2129510127,"read_nci_settings: Magic word must be 0x7EEDBEEF");
    file_close(text_file);
    return nci_settings;
  end function read_nci_settings;

  procedure set_nci_settings(
    variable nci_settings   : t_nci_settings;
    constant baseaddr     : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t) is

    variable temp_slv : std_logic_vector(31 downto 0);
  begin
    -- write the offset into the hardware
    temp_slv := std_logic_vector(to_signed(nci_settings.offset,32));
    write_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_OFFSET_ADDR,temp_slv,"1111");
    -- write the mode/frames_per_output into the hardware
    temp_slv := std_logic_vector(to_unsigned(nci_settings.frames_per_output,32));
    write_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_FFT_FRAMES_PER_OUTPUT_ADDR,temp_slv,"1111");
    -- Write Mode
    temp_slv(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_FUNCTION_SELECT_OFFSET+3 downto c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_FUNCTION_SELECT_OFFSET) := std_logic_vector(to_unsigned(nci_settings.nci_func,4));
    if nci_settings.use_axis then
      temp_slv(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_AXIS_ENABLE_OFFSET) := '1';
    else
      temp_slv(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_AXIS_ENABLE_OFFSET) := '0';
    end if;
    if nci_settings.use_aximm then
      temp_slv(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_AXIMM_ENABLE_OFFSET) := '1';
    else
      temp_slv(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_AXIMM_ENABLE_OFFSET) := '0';
    end if;    
    --temp_slv(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_FFT_FRAMES_PER_OUTPUT_OFFSET+15 downto c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_FFT_FRAMES_PER_OUTPUT_OFFSET) := std_logic_vector(to_unsigned(nci_settings.frames_per_output,16));
    write_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_ADDR,temp_slv,"1111");
  end procedure set_nci_settings;
  
  procedure set_nci_reset(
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
    write_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO_ADDR+c_AXIMM_FIFO_FPGA_TO_SW_INPUTRESET_ADDR+c_AXIMM_RESET_RESETCONTROL_ADDR,dtemp,"1111");
    wait for 1 us;
    read_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO_ADDR+c_AXIMM_FIFO_FPGA_TO_SW_INPUTRESET_ADDR+c_AXIMM_RESET_RESETSTATUS_ADDR,dtemp);
    report "NCI Reset Release Status = 0x" & to_hstring(dtemp) severity note;
  end procedure set_nci_reset;

  procedure set_nci_fifo_reset(
    constant assert_reset   : boolean;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t) is

    variable dtemp : std_logic_vector(31 downto 0);
  begin
    if assert_reset then
      dtemp := x"80000000";
    else
      dtemp := x"00000000";
    end if;
    write_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO_ADDR+c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_ADDR,dtemp,"1111");

  end procedure set_nci_fifo_reset;

  procedure nci_aximm_data_save(
    signal clk                : in std_logic;
    signal rst                : in std_logic;
    signal data_cnt_aximm     : out integer;
    signal words_expected_sig : in integer;
    signal endsim             : in std_logic;
    constant aximm_poll_rate  : integer;
    constant c_filename       : string;
    constant baseaddr         : natural;
    signal net                : inout network_t;
    constant axil_bus         : bus_master_t    


  ) is

  variable line_var           : line;
  file output_file            : text;
  variable temp_number        : integer;
  variable temp_slv           : std_logic_vector(31 downto 0);
  variable fifo_count_temp    : integer;
  variable datacnt_var        : integer := 0;
  begin
    --data_cnt_aximm          <= 0; -- Reset our Data counter
    datacnt_var               := 0;
    wait until rising_edge(clk) and rst='0';
    wait for 5000 ns;
    file_open(output_file,c_filename,WRITE_MODE);
    
    loop
      --report "Looping aximm with poll_rate " & integer'image(aximm_poll_rate) & " words_expected_sig=" & integer'image(words_expected_sig);
      exit when endsim='1';
      --first poll the fifo count register
      read_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO_ADDR+c_AXIMM_FIFO_FPGA_TO_SW_FIFO_COUNT_ADDR,temp_slv);
      fifo_count_temp := to_integer(unsigned(temp_slv));
      if fifo_count_temp>0 then
        report "Reading " & integer'image(fifo_count_temp) & " from AXIMM Fifo" severity note;
      end if;
      while fifo_count_temp>0 loop
        -- there's data to read let's get that
        read_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO_ADDR+c_AXIMM_FIFO_FPGA_TO_SW_FIFO_DATA_ADDR,temp_slv);
        temp_number := to_integer(signed(temp_slv));
        write(line_var,temp_number);
        writeline(output_file,line_var);
        fifo_count_temp := fifo_count_temp -1;
        datacnt_var        := datacnt_var + 1;
        data_cnt_aximm     <= datacnt_var;
      end loop;
      -- now loop for some number of clocks to rate limit
      for clkidx in 1 to aximm_poll_rate loop
        data_cnt_aximm     <= datacnt_var;
        wait until rising_edge(clk);
      end loop;     
      exit when datacnt_var>=words_expected_sig;
    end loop;
    data_cnt_aximm     <= datacnt_var;
    file_close(output_file);
  end procedure nci_aximm_data_save;


procedure check_nci_status(
  constant baseaddr       : natural;
  signal net              : inout network_t;
  constant axil_bus       : bus_master_t) is
--variable d_read           : std_logic_vector(31 downto 0);
variable check_var        : std_logic_vector(31 downto 0);
begin

  check_var := (others => '0');
  check_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_ENGINE_ERRORS_0_ADDR,check_var,"NCI Engine Error Reg0 errors!");
  check_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_ENGINE_ERRORS_1_ADDR,check_var,"NCI Engine Error Reg1 errors!");
  check_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_ENGINE_ERRORS_2_ADDR,check_var,"NCI Engine Error Reg2 errors!");
  check_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_ENGINE_ERRORS_3_ADDR,check_var,"NCI Engine Error Reg3 errors!");
  check_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_OUTBUFFERERRORS_ADDR,check_var,"NCI OutBuff errors!");
  read_bus(net,axil_bus,baseaddr+c_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO_ADDR+c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_ADDR,check_var);
  check(check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_OVERFLOW_OFFSET)='0',"AXIMM Fifo Overflow");
  check(check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_UNDERFLOW_OFFSET)='0',"AXIMM Fifo Underflow");
end procedure check_nci_status;

end package body pkg_dsp_nci_def;