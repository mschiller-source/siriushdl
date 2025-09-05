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
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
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
type unsigned_array is array(natural range <>)      of unsigned;
type unsigned_tensor is array(natural range <>)     of unsigned_array;
type slv_array is array(natural range <>)           of std_logic_vector;
type slv_tensor is array(natural range <>)    of slv_array;
subtype slv_array_pipe is slv_tensor;
type slv_tensor_pipe is array(natural range <>)     of slv_tensor;
type signed_array is array(natural range <>)        of signed;
type signed_tensor is array(natural range <>)       of signed_array;
type integer_array is array(natural range <>)       of integer;
type natural_array is array (natural range <>)      of natural;
type boolean_array is array (natural range <>)      of boolean;
type real_array is array (natural range <>)         of real;

function maxintarray(N: integer_array)            return integer;
function resize_signedarray(input: signed_array; output_width : integer) return signed_array;
function sel_a_b(sel : boolean; a : integer; b : integer) return integer;
function sel_a_b(sel : boolean; a : real; b : real) return real;
function f_lcm (numa:integer;numb:integer) return integer;
function f_lowest_zero (data : std_logic_vector) return integer;
function f_div_ceil(dividend, divisor : integer) return integer;
function f_sum_slv(slv : std_logic_vector) return natural;
function f_normalize_slv_range_downto(slv : std_logic_vector) return std_logic_vector;
function f_slv_array_to_slv(slva : slv_array) return std_logic_vector;
function f_slv_to_slv_array(slv : std_logic_vector; constant c_bin_size : natural) return slv_array;
      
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

  
  function maxintarray(N: integer_array) return integer is
  variable cur_max : integer;
  begin
    cur_max := N(N'low);
    for idx in N'low to N'high loop
      cur_max := maximum(cur_max,N(idx));
    end loop;
    return cur_max;
  end function maxintarray;

  function resize_signedarray(input: signed_array; output_width : integer) return signed_array is
  -- Processed each element of signed_array and resizes it to the requested output_width
  -- Note this function does not attempt to fix saturation issues and will cause roll-over if used improperly!
  variable output : signed_array(input'length-1 downto 0)(output_width-1 downto 0);
  begin
    for idx in 0 to input'length-1 loop
      output(idx) := resize(input(idx),output_width);
    end loop;
    return output;
  end function resize_signedarray;

  function sel_a_b(sel : boolean; a : integer; b : integer) return integer is
  begin
    if sel then
      return a;
    else
      return b;
    end if;
  end function sel_a_b;

  function sel_a_b(sel : boolean; a : real; b : real) return real is
  begin
    if sel then
      return a;
    else
      return b;
    end if;
  end function sel_a_b;  

  function f_lcm (numa:integer;numb:integer) return integer is
  variable numa_sum     : integer;
  variable numb_sum     : integer;
  begin
    numa_sum := numa;
    numb_sum := numb;

    while numa_sum/=numb_sum loop
      if numa_sum<numb_sum then
        numa_sum := numa_sum + numa;
      else
        numb_sum := numb_sum + numb;
      end if;
    end loop;
    return numa_sum;
  end function f_lcm;
  
  function f_lowest_zero (data : std_logic_vector) return integer is
  variable lowest_found : integer range 0 to data'length;
  begin
    lowest_found := data'length; -- if we return this, no '0' was found!
    for idx in data'length-1 downto 0 loop
      if data(idx)='0' then
        lowest_found := idx;
      end if;
    end loop;
    return lowest_found;
  end function f_lowest_zero;

  function f_div_ceil(dividend, divisor : integer) return integer is
  begin
    if(dividend mod divisor = 0) then
      return (dividend/divisor);
    else
      return (dividend/divisor)+1;
    end if;
  end function f_div_ceil;

  function f_sum_slv(slv : std_logic_vector) return natural is
    variable sum : natural;
  begin
    sum := 0;
    for i in slv'range loop
      if(slv(i)='1') then
        sum := sum + 1;
      end if;
    end loop;
    return sum;
  end function;

  -- Takes an unconstrained SLV and normalizes it to use a downto range type.
  -- Helpful when a user is expected to pass in a value on a generic with an unconstrained range
  -- or pass in a signal on a port with an unconstrained range.
  function f_normalize_slv_range_downto(slv : std_logic_vector) return std_logic_vector is
    variable normalized_slv : std_logic_vector(slv'high downto slv'low);
  begin
    for slv_bit in slv'low to slv'high loop
      normalized_slv(slv_bit) := slv(slv_bit);
    end loop;

    return normalized_slv;
  end function;

-- Takes an unconstrained slv_array and concatenates the elements together to form a single slv.
-- Returns an SLV using the downto range.
function f_slv_array_to_slv(slva : slv_array) return std_logic_vector is
  constant c_bin_size : natural := slva(0)'length;
  constant c_slv_len  : natural := slva'length * c_bin_size;
  variable v_slv      : std_logic_vector(c_slv_len-1 downto 0);
begin
  for bin in slva'range loop
    v_slv((bin+1)*c_bin_size-1 downto bin*c_bin_size) := slva(bin);
  end loop;
  return v_slv;
end function;

-- Takes an unconstrained slv and separates the elements into bin_size bins to form an slv_array.
-- Returns an slv_array using the downto range for both ranges.
function f_slv_to_slv_array(slv : std_logic_vector; constant c_bin_size : natural) return slv_array is
  constant c_num_bins : natural := slv'length/c_bin_size;
  constant c_div_rem  : natural := slv'length mod c_bin_size;
  variable v_slva     : slv_array(c_num_bins-1 downto 0)(c_bin_size-1 downto 0);
begin
  assert (c_div_rem=0) report "pkg_sirius_def.vhd, f_slv_to_slv_array: bin_size must evenly divide length of slv." severity failure;
  for bin in c_num_bins-1 downto 0 loop
    v_slva(bin) := slv((bin+1)*c_bin_size-1 downto bin*c_bin_size);
  end loop;
  return v_slva;
end function;
  
end package body pkg_sirius_def;
