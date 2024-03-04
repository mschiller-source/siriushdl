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
-- Copyright NRAO 3/4/2024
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

end package body pkg_dbe_input_processor_def;