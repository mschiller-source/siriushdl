--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_fft_mc_pipeline_1_0 (Submodule of math_fft_sp)
-- Created by: Matthew Schiller
-- Created on: July 25, 2025
-- Description: Implements a multi-channel pipelined FFT consisting of N pipelined FFTs
-- using a shared coefficient memory.



--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.math_fft_sp_pkg_1_0.all;


entity math_fft_mc_pipeline_1_0 is
  generic (
    g_is_xilinx               : boolean;  -- When true= a Xilinx (versal) is targeted, when false = an Intel AgileX is targeted
    g_fft_stages              : integer range 1 to 23;   -- support upto 32 parallel busses, also defines the size FFT this block processes internally.
    g_data_width              : integer;  -- Max Datawidth is 17 bits in DIF mode, this is the max possible width for any stage
    g_output_width            : integer range 1 to 25;  -- Typically this wants to be g_data_width but you can get extra bits from a stage using this if desired (But the stage width would need to be as large)
    g_num_parallel_channels   : integer range 1 to 32;
    
    
    
    g_stagein_width           : integer_array(g_fft_stages-1 downto 0);  -- stage 0 is a trivial stage with no butterfly!
    g_stageout_width          : integer_array(g_fft_stages-1 downto 0);  -- stage 0 is a trivial stage with no butterfly!
    g_twiddle_width           : integer_array(g_fft_stages-1 downto 0);  -- stage 0 is a trivial stage with no butterfly!
    g_bits_to_round_off       : integer_array(g_fft_stages-1 downto 0);  -- stage 0 is a trivial stage with no butterfly!

    g_do_rounding             : boolean; -- Rounding and saturation must be all on or all off for all stages
    g_do_saturation           : boolean; -- Rounding and saturation must be all on or all off for all stages
    
    g_pipe_width              : natural := 1;    -- used for all stages.
    g_do_ifft                 : boolean := false;
    g_do_dif                  : boolean := false --when true a DIF butterflies are generated, when false a DIT butterflies are generated

    );

  port(
    i_clk                     : in  std_logic;
    i_reset                   : in  std_logic;
    
    i_data_real               : in  signed_array(g_num_parallel_channels-1 downto 0)(g_data_width-1 downto 0);
    i_data_imag               : in  signed_array(g_num_parallel_channels-1 downto 0)(g_data_width-1 downto 0);
    i_data_valid              : in std_logic;

    i_pipe                    : in std_logic_vector(g_pipe_width-1 downto 0);

   
    o_data_real               : out signed_array(g_num_parallel_channels-1 downto 0)(g_output_width-1 downto 0);
    o_data_imag               : out signed_array(g_num_parallel_channels-1 downto 0)(g_output_width-1 downto 0);

    o_data_valid              : out std_logic;
    o_pipe                    : out std_logic_vector(g_pipe_width-1 downto 0);

    o_saturated               : out std_logic_vector(g_fft_stages-1 downto 0)
  );
end entity math_fft_mc_pipeline_1_0;

architecture math_fft_mc_pipeline_1_0_arch of math_fft_mc_pipeline_1_0 is

begin

end architecture math_fft_mc_pipeline_1_0_arch;