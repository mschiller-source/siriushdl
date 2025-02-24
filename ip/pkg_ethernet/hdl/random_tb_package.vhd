--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Provides a uniform distrbution of integers.
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.math_real.uniform;
  use ieee.math_real.floor;

package random_tb_package is
  procedure rand_int(         int_min  : in    integer;
                              int_max  : in    integer;
                     variable seed1    : inout integer;
                     variable seed2    : inout integer;
                     variable int_rand : out   integer);
end package;

package body random_tb_package is
  procedure rand_int(         int_min  : in    integer;
                              int_max  : in    integer;
                     variable seed1    : inout integer;
                     variable seed2    : inout integer;
                     variable int_rand : out   integer) is
    variable random_scalar : real;
    variable range_delta   : real;
    variable random_delta  : integer;
    variable int_rand_i    : integer;
  begin
    -- random_scalar is uniformly distributed on the interval (0.0, 1.0)
    uniform(seed1, seed2, random_scalar);
    range_delta := real(int_max - int_min);
    -- To get a uniform random variable between the specific min/max ints
    -- add a random variable ~ uniform(0.0,range_delta) to the min int
    -- Since the interval of random_scalar doesn't include 1.0, add 1 to range_delta
    -- Since the interval of random_scalar doesn't include 0.0/1.0, take the floor of the multiplication to create uniform binning
    -- to ensure random_delta is on [0.0, byte_len_delta]
    random_delta := integer(floor(random_scalar*(range_delta+1.0)));
    int_rand_i := int_min + random_delta;
    assert (int_rand_i>=int_min) report "random_tb_package.vhd: int_rand was smaller than requested" severity error;
    assert (int_rand_i<=int_max) report "random_tb_package.vhd: int_rand was larger than requested" severity error;
    int_rand := int_rand_i;
  end procedure;
end package body;