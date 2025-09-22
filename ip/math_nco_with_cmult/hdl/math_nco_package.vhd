--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Package with helper functions for the NCO and verification
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.math_real.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.signed_array;

package math_nco_package is
  --------------------------------------------
  -- Functions
  --------------------------------------------
  -- Control rounding to ensure our verification model has a well defined target
  function convergent_round(number : real) return integer;

  -- Simplify the testbench functions by calculating one full period of a sine/cosine wave.
  function gen_full_sine_rom(constant c_lut_depth_log, c_bits_per_sample : natural) return signed_array;
  function gen_full_cosine_rom(constant c_lut_depth_log, c_bits_per_sample : natural) return signed_array;
  
  -- The NCO only uses the full sine ROM to generate a quarter sine version to save RAM
  -- The cosine lookups are derived from the sine ROM
  function gen_quarter_sine_rom(constant c_lut_depth_log, c_bits_per_sample : natural) return signed_array;

end package;

package body math_nco_package is
  --------------------------------------------
  -- Functions
  --------------------------------------------
  -- Control rounding to ensure our verification model has a well defined target
  function convergent_round(number : real) return integer is
    variable is_positive : boolean;
    variable abs_mag : real;
    variable rounded : real;
  begin
    if(number>=0.0) then
      is_positive := true;
    else
      is_positive := false;
    end if;

    abs_mag := abs(number) - floor(abs(number));
    
    if(abs_mag>0.5) then
      -- No tie
      -- Positive --> Round Up
      -- Negative --> Round Down
      if(is_positive) then
        rounded := ceil(number);
      else
        rounded := floor(number);
      end if;
    elsif(abs_mag<0.5) then
      -- No tie
      -- Positive --> Round Down
      -- Negative --> Round Up
      if(is_positive) then
        rounded := floor(number);
      else
        rounded := ceil(number);
      end if;
    else
      -- Tie
      -- Round to nearest even
      -- Works for both positive/negative numbers since there is only one even choice
      if(integer(floor(number)) mod 2 = 0) then
        rounded := floor(number);
      else
        rounded := ceil(number);
      end if;
    end if;

    return integer(rounded);
  end function;

  -- Simplify the testbench functions by calculating one full period of a sine wave.
  -- The NCO uses the full sine ROM to generate a quarter sine version to save RAM
  function gen_full_sine_rom(constant c_lut_depth_log, c_bits_per_sample : natural) return signed_array is
    variable full_sine_rom   : signed_array(0 to 2**(c_lut_depth_log)-1)(c_bits_per_sample-1 downto 0);
    variable rads            : real; 
    variable sine_val        : integer;
    variable sine_val_signed : signed(c_bits_per_sample-1 downto 0); -- @suppress "Unused declaration"
  begin
    -- Each address of the full_sine_rom represents between 0 and 2**c_lut_depth_log-1/2**c_lut_depth_log of 2*math_pi
    for addr in 0 to (full_sine_rom'length)-1 loop
      rads := (real(addr)/real(full_sine_rom'length)) * (2.0 * math_pi);
      sine_val := convergent_round(real(2**(c_bits_per_sample-1)-1) * sin(rads));
      full_sine_rom(addr) := to_signed(sine_val,c_bits_per_sample);
    end loop;
    return full_sine_rom;
  end function;

  -- Simplify the testbench functions by calculating one full period of a cosine wave.
  -- The NCO only uses the full sine ROM to generate a quarter sine version to save RAM
  -- The cosine lookups are derived from the sine ROM
  function gen_full_cosine_rom(constant c_lut_depth_log, c_bits_per_sample : natural) return signed_array is
    variable full_cosine_rom   : signed_array(0 to 2**c_lut_depth_log-1)(c_bits_per_sample-1 downto 0);
    variable rads              : real; 
    variable cosine_val        : integer;
    variable cosine_val_signed : signed(c_bits_per_sample-1 downto 0); -- @suppress "Unused declaration"
  begin
    -- Each address of the full_cosine_rom represents between 0 and 2**c_lut_depth_log-1/2**c_lut_depth_log of 2*math_pi
    for addr in 0 to (full_cosine_rom'length)-1 loop
      rads := (real(addr)/real(full_cosine_rom'length)) * (2.0 * math_pi);
      cosine_val := convergent_round(real(2**(c_bits_per_sample-1)-1) * cos(rads));
      full_cosine_rom(addr) := to_signed(cosine_val,c_bits_per_sample);
    end loop;
    return full_cosine_rom;
  end function;

  -- The NCO only uses the full sine ROM to generate a quarter sine version to save RAM
  -- The cosine lookups are derived from the sine ROM
  function gen_quarter_sine_rom(constant c_lut_depth_log, c_bits_per_sample : natural) return signed_array is
    constant full_sine_rom    : signed_array(0 to 2**(c_lut_depth_log+2)-1)(c_bits_per_sample-1 downto 0) := gen_full_sine_rom(c_lut_depth_log+2,c_bits_per_sample);
    variable quarter_sine_rom : signed_array(0 to 2**(c_lut_depth_log)-1)(c_bits_per_sample-1 downto 0);
  begin
    -- Each address of the quarter_sine_rom represents between 0 and 2**c_lut_depth_log-1/2**c_lut_depth_log of math_pi/2
    for addr in 0 to (quarter_sine_rom'length)-1 loop
      quarter_sine_rom(addr) := full_sine_rom(addr);
    end loop;
    return quarter_sine_rom;
  end function;

end package body;