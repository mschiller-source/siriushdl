--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  axis_width_adapter_1_0
-- Created by: Matthew Schiller
-- Created on: Oct 17, 2023
-- Description: Converts an axi bus from one input width to another output width
-- supports arbitrary input/output widths
-- If Tlast occurs the the buffer will be flushed.
--
--------------------------------------------------------------------------------
-- Copyright NRAO 10/17/2023
--------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity axis_width_adapter_1_0 is
  GENERIC
  (
    g_input_width_tdata       : natural ;  -- NOTE TSTRB, are NOT supported by this block and are not handled, output TSTRB will be '1' and input TSTRB will be ignored.   A wrapper for this block or a derivative could be made to support those signals
                                                -- Because this block can support non-standard sizes (eg 18 bits), the block will round up TSTRB/TKEEP to next higher multiple of 8
                                                -- we will never use TSTRB (always set to '1') on output, and ignored on input.  But output Tkeep will be set based on used bits.
                                                
    g_output_width_tdata      : natural ;
    --g_input_has_start         : boolean := false;
    g_input_uses_tkeep        : boolean := false;
    g_use_tid                 : boolean := false;  -- buffer the TID signal through the buffer when true; when false TID will be set to 0 on the output o_controller_axis
    g_use_tuser               : boolean := false;  -- when true: buffer the TUSER signal through the buffer, when false TUSER will be dropped and be set to 0 on the output o_controller_axis
    g_use_tdest               : boolean := false  -- when true: buffer the TDEST signal through the buffer, when false TDEST will be dropped and be set to 0 on the output o_controller_axis

  );
  Port 
  ( 

      -- Worker[slave] input port (From Controller [master])
      i_clk             : in  STD_LOGIC;
      i_reset           : in  STD_LOGIC;
      i_worker_axis     : in t_axi_s_c_to_w;
      o_worker_axis     : out t_axi_s_w_to_c;
    

      -- Controller [master] output port (to workers [slaves])
      o_controller_axis : out t_axi_s_c_to_w;
      i_controller_axis : in t_axi_s_w_to_c;
     
      o_out_fifo_ovf    : out std_logic;   -- Out fifo overflow flag  on cclk
      o_data_fifo_uf    : out std_logic;   -- Data fifo underflow on cclk
      o_data_fifo_ovf   : out std_logic   -- Data fifo overflow flag  on wclk
   );
end axis_width_adapter_1_0;

architecture axis_width_adapter_1_0_arch of axis_width_adapter_1_0 is

function f_lcm (numa:integer;numb:integer) return integer is
variable numa_sum     : integer;
variable numb_sum     : integer;
variable numa_smaller : boolean;
begin
  numa_sum := numa;
  numb_sum := numb;

  while numa_sum/=numb_sum
    if numa_sum<numb_sum then
      numa_sum := numa_sum + numa;
    else
      numb_sum := numb_sum + numb;
    end if;
  end loop;
  return numa_sum;
end function f_lcm;

constant c_mux_stages := integer := f_lcm(g_input_width_tdata,g_output_width_tdata);

begin
  width_adpt_proc : process (i_Clk)
  begin
    if i_clk'event and i_clk'event then
      for idx=
end architecture axis_width_adapter_1_0_arch;
