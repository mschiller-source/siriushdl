--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   pkg_siriushdl
-- Created by: Matthew Schiller
-- Created on: December 12, 2022
-- Description: Package incorporating type definiitions and functions for the SiriusHDL Library
-- This package should be included in most blocks in the library as well as in higher level
-- Designs that use the SiriusHDL library

--------------------------------------------------------------------------------
-- Copyright NRAO 12/12/2022
--------------------------------------------------------------------------------
--
--
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library cern_general_cores;
use cern_general_cores.gencores_pkg;
use cern_general_cores.genram_pkg;
use cern_general_cores.memory_loader_pkg;

--------------------------------------------------------------------------------
package pkg_sirius_def is

-- These functions were leveraged from CERN'S GENcores Pkg
-- https://www.ohwr.org/projects/general-cores so they pass through to their implementation
-- But we define them here in case we want to replace their implementation in the future.
function f_log2_ceil(N : natural)                 return positive;

-- Define some matrix types we will use to pass signal between files
type unsigned_array is array(natural range <>)    of unsigned;
type slv_array is array(natural range <>)         of std_logic_vector;
type signed_array is array(natural range <>)      of unsigned;
      
end package pkg_sirius_def;

package body pkg_sirius_def is


  ------------------------------------------------------------------------------
  -- Returns log of 2 of a natural number
  ------------------------------------------------------------------------------
  function f_log2_ceil(N : natural) return positive is
  variable temp : positive;
  begin
    temp := cern_general_cores.gencores_pkg.f_log2_ceil(N); 
    return temp;
  end;

  
end package body pkg_sirius_def;
