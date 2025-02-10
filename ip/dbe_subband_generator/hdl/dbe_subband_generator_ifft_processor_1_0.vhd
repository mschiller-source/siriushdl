--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_generator_ifft_processor_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: Jan 6, 2025
-- Description: Accepts Data from Scheduler block consisting of nominally 512 FFT cells arriving on a nominally 16x bus
-- This data contains headers with the current settings as programmed by the scheduler block
-- This block accomplishes the following functions
-- 1) Multiplies by a pre-stored coefficient set to apply frequency domain weighting
-- 2) Executes a 512 cell IFFT
-- 3) Decimates by 2 (bringing the rate down to 250MSPS)
-- 4) Removes Overlap cells
-- 5) Multiplies by the NCO value
-- 6) Outputs data as AXI streaming data 16 sample wide I/Q

--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use work.dbe_subband_generator_pkg_1_0.all;

entity dbe_subband_generator_ifft_processor_1_0 is
  generic(
    g_samples_wide                    : integer range 8 to 32 := 16;
    g_bits_per_sample                 : integer range 8 to 24 := 18

  );
  port(
    i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 650MHz
    i_dsp_reset                   : in std_logic;

    -- inputs are assumed to have tstart! and are on dspclk
    -- Data arrives "wide" and is assumed to packed in this order:
    -- Data is assumed to be in normal (spectrum) analzer order
    -- Eg lowest frequency arrives first in S00, and highest frequency
    -- Arrives last in S511

    --    575  540 539  501       71   36   35   00
    -- W0 S15--S15 S14--S14  ... S01--S01  S00--S00
    -- W1 S31--S31 S30--S30  ... S17--S17  S16--S16

    i_inputmessage_axis           : in t_axi_s_c_to_w; 
    o_inputmessage_axis_tready    : out t_axi_s_w_to_c;
    i_live_overflow_flag          : in std_logic;
    i_live_sample_lost            : in std_logic;
    -- Outputs to IFFT Blocks
    o_outmessage_axis             : out t_axi_s_c_to_w; 
    i_outmessage_axis_tready      : in t_axi_s_w_to_c
  );
end entity dbe_subband_generator_ifft_processor_1_0;

architecture dbe_subband_generator_ifft_processor_1_0_arch of dbe_subband_generator_ifft_processor_1_0 is
begin
assert g_samples_wide=16 report "Not implemented yet";

end architecture dbe_subband_generator_ifft_processor_1_0_arch;
