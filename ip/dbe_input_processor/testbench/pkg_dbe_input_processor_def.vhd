--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   pkg_dbe_input_processor_def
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
use work.dbe_input_processor_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_reset_cheby_1_0_consts_pkg.all;
use work.jesd_input_processor_with_aximm_cheby_1_0_consts_pkg.all;
use std.textio.all;

library vunit_lib; 
context vunit_lib.vunit_context;
context vunit_lib.vc_context;

package pkg_dbe_input_processor_def is

  type t_input_proc_settings is record
      mux_control           : integer_array(0 to 9);
      resize_message_size   : integer_array(0 to 4);
      resize_input_mapping  : integer_array(0 to 4);
      length_of_second      : integer_array(0 to 9);
      delay_time            : integer_array(0 to 9);
      stream_number         : slv_array(0 to 9)(31 downto 0);
      epoch_sec             : slv_array(0 to 9)(31 downto 0);
      sample_count          : slv_array(0 to 9)(31 downto 0);

  end record t_input_proc_settings;

  procedure set_mux_control(
    variable input_proc_settings   : t_input_proc_settings;
    constant c_num_input_processors : integer;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t);    
  
  procedure set_input_proc_settings(
    variable input_proc_settings   : t_input_proc_settings;
    constant c_num_input_processors : integer;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t);
  
  procedure start_input_proc_channel(
    constant input_proc_num : integer; -- channel to operate on
    constant fpga_chan_num  : integer;
    constant channel_change : boolean;
    constant pps_sync       : boolean;
    constant delay_mux      : integer;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t);

  procedure set_input_proc_reset(
    constant assert_reset   : boolean;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t);

  procedure check_input_processor(
    variable first_pps_rxed : inout std_logic;
    variable second_pps_rxed: inout std_logic;
    constant input_proc_idx : integer;
    signal data_gen_complete_n : std_logic;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t);

  procedure check_resize_processor(
    constant c_num_resize_proc : natural;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t);

end package pkg_dbe_input_processor_def;
package body pkg_dbe_input_processor_def Is

  procedure set_mux_control(
    variable input_proc_settings    : t_input_proc_settings;
    constant c_num_input_processors : integer;
    constant baseaddr               : natural;
    signal net                      : inout network_t;
    constant axil_bus               : bus_master_t) is

    variable a_to_write_aximm       : natural; 
    variable d_to_write_aximm       : std_logic_vector(31 downto 0);
  begin
  
    for idx in 0 to c_num_input_processors-1 loop
      -- calculate the muxcontrol register for the input processor
      a_to_write_aximm := baseaddr+c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_MUXCONTROL_ADDR + ((c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_MUXCONTROL_ADDR - c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_MUXCONTROL_ADDR)*idx);
      d_to_write_aximm := std_logic_vector(to_unsigned(input_proc_settings.mux_control(idx),32));
      -- configure the mux control register
      write_bus(net,axil_bus,a_to_write_aximm,d_to_write_aximm);
    end loop;
  end procedure set_mux_control;

  procedure set_input_proc_settings(
    variable input_proc_settings    : t_input_proc_settings;
    constant c_num_input_processors : integer;
    constant baseaddr               : natural;
    signal net                      : inout network_t;
    constant axil_bus               : bus_master_t) is

    variable a_to_write_aximm       : natural; 
    variable d_to_write_aximm       : std_logic_vector(31 downto 0);
  begin
  
    set_mux_control(input_proc_settings,c_num_input_processors,baseaddr,net,axil_bus);
    for idx in 0 to (c_num_input_processors/2)-1 loop
      a_to_write_aximm := baseaddr+c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_MESSAGESIZE_ADDR + ((c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_1_MESSAGESIZE_ADDR - c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_MESSAGESIZE_ADDR)*idx);
      d_to_write_aximm := std_logic_vector(to_unsigned(input_proc_settings.resize_message_size(idx),32));
      -- configure the Resizer Message size.
      write_bus(net,axil_bus,a_to_write_aximm,d_to_write_aximm);

      a_to_write_aximm := baseaddr+c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_INPUTMAPPING_ADDR + ((c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_1_INPUTMAPPING_ADDR - c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_INPUTMAPPING_ADDR)*idx);
      d_to_write_aximm := std_logic_vector(to_unsigned(input_proc_settings.resize_input_mapping(idx),32));
      -- configure the Resizer Input Mapping
      write_bus(net,axil_bus,a_to_write_aximm,d_to_write_aximm);
    end loop;
    for idx in 0 to c_num_input_processors-1 loop
      a_to_write_aximm := c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*idx;
      d_to_write_aximm := std_logic_vector(to_unsigned(input_proc_settings.length_of_second(idx),32));
      write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_LENGTH_OF_SECOND_ADDR,d_to_write_aximm,"1111");
      d_to_write_aximm := std_logic_vector(to_unsigned(input_proc_settings.delay_time(idx),32));
      write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_SECOND_DELAY_TIME_ADDR,d_to_write_aximm,"1111");
      d_to_write_aximm := input_proc_settings.stream_number(idx);
      write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STREAM_NUMBER_ADDR,d_to_write_aximm,"1111");      
      d_to_write_aximm := input_proc_settings.epoch_sec(idx);
      write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_EPOCH_SEC_ADDR,d_to_write_aximm,"1111"); 
      d_to_write_aximm := input_proc_settings.sample_count(idx);
      write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_SYNC_SAMPLE_COUNT_ADDR,d_to_write_aximm,"1111");
    end loop;    
  end procedure set_input_proc_settings;

  procedure start_input_proc_channel(
    constant input_proc_num : integer; -- channel to operate on
    constant fpga_chan_num  : integer;
    constant channel_change : boolean;
    constant pps_sync       : boolean;
    constant delay_mux      : integer;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t) Is
    
    variable a_to_write_aximm       : natural; 
    variable dtemp : std_logic_vector(31 downto 0);

  begin
    dtemp(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_FPGA_CHANNEL_NUM_OFFSET+7 downto c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_FPGA_CHANNEL_NUM_OFFSET) := std_logic_vector(to_unsigned(fpga_chan_num,8));
    
    -- Go ahead and set the enable bit
    dtemp(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_ENABLE_INPUT_PROCESSOR_OFFSET) := '1';
    if channel_change then
      dtemp(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_CHANNEL_CHANGING_FLAG_OFFSET) := '1';
    else
      dtemp(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_CHANNEL_CHANGING_FLAG_OFFSET) := '0';
    end if;
    if pps_sync then
      dtemp(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_PPS_SYNC_REQ_OFFSET) := '1';
    else
      dtemp(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_PPS_SYNC_REQ_OFFSET) := '0';
    end if;
    dtemp(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_DELAY_MUX_REG_OFFSET+7 downto c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_DELAY_MUX_REG_OFFSET) := std_logic_vector(to_unsigned(delay_mux,8));
    a_to_write_aximm := c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*input_proc_num; 
    write_bus(net,axil_bus,baseaddr+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_ADDR+a_to_write_aximm,dtemp,"1111");
  end procedure start_input_proc_channel;

  procedure set_input_proc_reset(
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
    write_bus(net,axil_bus,baseaddr+c_DBE_INPUT_PROCESSOR_DBEINPUTRESETGEN_ADDR+c_AXIMM_RESET_RESETCONTROL_ADDR,dtemp,"1111");
    wait for 1 us;
    read_bus(net,axil_bus,baseaddr+c_DBE_INPUT_PROCESSOR_DBEINPUTRESETGEN_ADDR+c_AXIMM_RESET_RESETSTATUS_ADDR,dtemp);
    report "InputProc Reset Release Status = 0x" & to_hstring(dtemp) severity note;
  end procedure set_input_proc_reset;

  procedure check_input_processor(
    variable first_pps_rxed : inout std_logic;
    variable second_pps_rxed: inout std_logic;
    constant input_proc_idx : integer;
    signal data_gen_complete_n : std_logic;
    constant baseaddr       : natural;
    signal net              : inout network_t;
    constant axil_bus       : bus_master_t) is
  variable d_read           : std_logic_vector(31 downto 0);
  variable check_var        : std_logic_vector(31 downto 0);
  variable a_to_write_aximm : natural;

  begin
    a_to_write_aximm := baseaddr+c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*input_proc_idx;
    read_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_PPS_ERROR_ADDR,d_read);
    report "Input Processor #" & integer'image(input_proc_idx) & " PPS Error =" & integer'image(to_integer(signed(d_read))) severity note;
    read_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_MULTI_FRAMES_COUNTER_ADDR,d_read);
    report "Input Processor #" & integer'image(input_proc_idx) & " Multi Frames Received =" & integer'image(to_integer(unsigned(d_read))) severity note;
    read_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_ADDR,d_read);
    -- ack errors
    report "Input Processor #" & integer'image(input_proc_idx) & " Arrival Frame =" & integer'image(to_integer(unsigned(d_read(7 downto 0)))) severity note;
    report "Input Processor #" & integer'image(input_proc_idx) & " J204 Error Reg = 0x" & to_hstring(d_read) severity note;
    d_read := d_read and x"FFFF0000"; -- only reset error flags in this register.
    write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_ADDR,d_read);
    check_var := (others => '0');
    if first_pps_rxed='0' then
      -- we expect error on the first 1pps
      first_pps_rxed := '1';
      -- errors can occur on the first pps
      --check(unsigned(d_read(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_META_FIFO_OVF_OFFSET downto c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ERROR_FLAG_OFFSET))=1,"Input Processor #" & integer'image(input_proc_idx) & " no 1pps error initially!");
    elsif second_pps_rxed='0' then
      second_pps_rxed := '1';
    else
      if data_gen_complete_n='1' then -- data is running
        check(unsigned(d_read(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_META_FIFO_OVF_OFFSET downto c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ERROR_FLAG_OFFSET))=0,"Input Processor #" & integer'image(input_proc_idx) & " J204 Error Occurred");
        check_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_ERROR_CNT_ADDR,check_var,"Input Processor #" & integer'image(input_proc_idx) & " Frame error occurred!");
        check_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_ADDR,check_var,"Input Processor #" & integer'image(input_proc_idx) & " AXI Buffer Error Occurred");
      else
        -- if data is stopped we expect long frame errors!!
        -- stop checking errors entirely
        --check(unsigned(d_read(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_META_FIFO_OVF_OFFSET downto c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ERROR_FLAG_OFFSET))=2,"Input Processor #" & integer'image(input_proc_idx) & " J204 Error Occurred");
      end if;
    end if;
    -- no errors are expected, so verify error registers are zero

end procedure check_input_processor;

procedure check_resize_processor(
  constant c_num_resize_proc : natural;
  constant baseaddr       : natural;
  signal net              : inout network_t;
  constant axil_bus       : bus_master_t) is
--variable d_read           : std_logic_vector(31 downto 0);
variable check_var        : std_logic_vector(31 downto 0);
variable a_to_write_aximm : natural;
begin
  for resizeidx in 0 to (c_num_resize_proc-1) loop
    a_to_write_aximm := baseaddr+c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_RESIZEERRORS_ADDR+(c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_1_RESIZEERRORS_ADDR-c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_RESIZEERRORS_ADDR)*resizeidx;
    check_var := (others => '0');
    check_bus(net,axil_bus,a_to_write_aximm,check_var,"Resize Processor #" & integer'image(resizeidx) & " error occurred!");
  end loop;
end procedure check_resize_processor;

end package body pkg_dbe_input_processor_def;