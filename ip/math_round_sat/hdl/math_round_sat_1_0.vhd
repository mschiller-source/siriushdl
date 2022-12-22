--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_round_sat_1_0
-- Created by: Matthew Schiller
-- Created on: December 20, 2022
-- Description: Implements convergent rounding (Round nearest even).  
-- Followed by Saturation of a fixed point signed number.
--------------------------------------------------------------------------------
-- Copyright NRAO 12/22/2022
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;

entity math_round_sat_1_0 is
  generic (
    g_input_int_width         : natural;
    g_input_frac_width        : natural;
    g_output_int_width        : natural;  
    g_output_frac_width       : natural;
    g_do_saturate             : boolean := true;
    g_do_rounding             : boolean := true;
    g_pipe_width              : natural := 1

    );
  
  port(
    i_clk                     : in  std_logic;
    i_reset                   : in  std_logic;
    
    i_data                    : in  signed(g_input_int_width+g_input_frac_width downto 0);  -- Data S<g_input_int_width>.<g_input_frac_width> for (g_input_frac_width+g_input_int_width)+1 total bit
    i_pipe                    : in  std_logic_vector(g_pipe_width-1 downto 0) := (others => '0');
    
    
    o_data                    : out signed(g_output_int_width+g_output_frac_width downto 0);
    o_pipe                    : out std_logic_vector(g_pipe_width-1 downto 0);
    
    -- Error Flags
    o_saturated               : out std_logic 
    
  );
end entity math_round_sat_1_0;

architecture math_round_sat_1_0_arch of math_round_sat_1_0 is
constant c_internal_int_width : integer := maximum(g_input_int_width+1,g_output_int_width);

signal data_pre_rounding_int  : signed(c_internal_int_width-1 downto 0);

begin

end architecture math_round_sat_1_0_arch;