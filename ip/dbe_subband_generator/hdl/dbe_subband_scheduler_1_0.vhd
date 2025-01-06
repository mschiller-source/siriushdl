--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_scheduler_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: Jan 6, 2025
-- Description: Accepts IFFT data from IFFT, and create messages for IFFT processors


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

entity dbe_subband_scheduler_1_0 is
end entity dbe_subband_scheduler_1_0;
