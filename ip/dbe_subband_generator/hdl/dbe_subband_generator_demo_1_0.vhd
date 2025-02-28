--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_generator_demo_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: Feb 28, 2025
-- Description: Wraps the subband Generator blocks to form a single channel of subband generator instance
-- 1) Data arrives from the Input Processor
-- 2) Data is temporarily stored into the overlap buffer, allowing data to be repacked into FFTsize packets as well as implementing
--    The required overlap function
-- 3) Data then flows to the FFT itself
-- 4) After the FFT data flows to the Scheduler
-- 5) Finally data flows into a generically specified (typically 4) IFFT processors
-- 6) Data is then combined by an arbitrated mux to generate a single output bus.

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

entity dbe_subband_generator_demo_1_0 is

end entity dbe_subband_generator_demo_1_0;

architecture dbe_subband_generator_demo_1_0_arch of dbe_subband_generator_demo_1_0 is
  
begin
  
end architecture dbe_subband_generator_demo_1_0_arch;

