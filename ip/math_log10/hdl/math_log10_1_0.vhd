--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_log10_1_0
-- Created by: Matthew Schiller
-- Created on: October 6, 2023
-- Description: This block takes the log10 of the input unsigned number
-- The incoming number must be already a magnitude.  Most users of this block
-- will do a x^2, abs, or a * conj(a) outside of this block to get a magnitude
--
-- The block will then first calculate the log2 of the input
-- The Integer portion of this is simply the highest significant bit = '1'
-- The fraction portion can then be calculated using the most significant bits lower than the found bit
-- fraction_bits = log2(1+input/<2**g_residual_bits>)*<2**c_ram_fractional_bits>
-- 
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------


library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
--library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use ieee.fixed_pkg.all;
use ieee.fixed_float_types.all;
use ieee.math_real.all;

entity math_log10_1_0 is
  generic (
    g_input_width               : natural := 32;
    g_out_fractional_bits       : natural := 8;
    g_residual_bits             : natural := 10;   -- Defined the loop up table size, the width will be automatically calculated based on the output_multiply
    g_output_multiply           : integer := 10;   -- can optionaly multiply by 1, 10, or 20 (note block is not sized for any other values).
    g_pipe_width                : natural := 1

    );
  
  port(
    i_clk                       : in  std_logic;
    --i_reset                   : in  std_logic;
    
    i_data                      : in  unsigned(g_input_width-1 downto 0);  
    i_data_valid                : in  std_logic; 
    i_pipe                      : in  std_logic_vector(g_pipe_width-1 downto 0) := (others => '0');
    
    
    o_data                      : out ufixed(f_log2_ceil(g_input_width)+2 downto (-g_out_fractional_bits));
    o_data_valid                : out std_logic; 
    o_pipe                      : out std_logic_vector(g_pipe_width-1 downto 0)

  );
end entity math_log10_1_0;

architecture math_log10_1_0_arch of math_log10_1_0 is
constant c_log10_pipe_delay     : integer := 11;
signal pipe_d                   : slv_array(c_log10_pipe_delay-1 downto 0)(g_pipe_width downto 0);
signal data                     : unsigned(g_input_width-1 downto 0);
signal data_d1                  : unsigned(g_input_width-1 downto 0);
signal integer_log2             : unsigned(f_log2_ceil(g_input_width)+2 downto 0);

signal mag_residual             : unsigned(g_residual_bits-1 downto 0);
signal mag_integer              : unsigned(f_log2_ceil(g_input_width)+2 downto 0); 

constant c_lookup_width         : integer := sel_a_b(g_output_multiply=1,g_out_fractional_bits,g_out_fractional_bits+f_log2_ceil(g_output_multiply));

type t_look_up_table is array((2**g_residual_bits)-1 downto 0)    of unsigned(c_lookup_width-1 downto 0);

function gen_lookup_table (residual_bits : integer; out_fractional_bits : integer) return t_look_up_table is
  variable temp_real : real;
  variable lookup_table : t_look_up_table;
  begin
    for idx in 0 to ((2**residual_bits)-1) loop
      temp_real := round(log2(1.0 + (real(idx)/(2.0**residual_bits)))*(2.0**out_fractional_bits));
      lookup_table(idx) := to_unsigned(natural(temp_real),out_fractional_bits);
    end loop;
    return lookup_table;
  end function gen_lookup_table;

signal mag_residual_d1          : unsigned(g_residual_bits-1 downto 0);
signal mag_integer_d1           : unsigned(f_log2_ceil(g_input_width)+2 downto 0); 
constant c_ram_contents         : t_look_up_table := gen_lookup_table(g_residual_bits,c_lookup_width);
signal ram_fractional_bits_d2   : unsigned(c_lookup_width-1 downto 0);
signal mag_integer_d2           : unsigned(f_log2_ceil(g_input_width)+2 downto 0); 

signal lookup_data              : ufixed(f_log2_ceil(g_input_width)+2 downto (-g_out_fractional_bits));
signal multiply_data            : ufixed(f_log2_ceil(g_input_width)+2 downto (-g_out_fractional_bits));
signal multiply_data_d1         : ufixed(f_log2_ceil(g_input_width)+2 downto (-g_out_fractional_bits));

signal lookup_data_d1           : ufixed(f_log2_ceil(g_input_width)+2 downto (-g_out_fractional_bits));
signal lookup_data_d2           : ufixed(f_log2_ceil(g_input_width)+2 downto (-g_out_fractional_bits));
signal lookup_data_d3           : ufixed(f_log2_ceil(g_input_width)+2 downto (-g_out_fractional_bits));
constant c_mult_value           : real := real(g_output_multiply)/(log2(10.0));  -- This should be 0.3010, 3.0103 or 6.0206 depending on g_output_multiply.  So we need an 18-bit fixed point version of U3.15 

begin

o_pipe                                    <= pipe_d(c_log10_pipe_delay-1)(g_pipe_width downto 1);
o_data_valid                              <= pipe_d(c_log10_pipe_delay-1)(0);
o_data                                    <= multiply_data_d1;


log10_proc : process (i_clk)
variable integer_log2_v  : unsigned(f_log2_ceil(g_input_width)+2 downto 0);
begin
    if rising_edge(i_clk) then
      --register inputs [Stage 0]
      data                              <= i_data;
      pipe_d(0)                         <= i_pipe & i_data_valid;
      pipe_d(pipe_d'length-1 downto 1)  <= pipe_d(pipe_d'length-2 downto 0);

      -- Implement the priority encoder using a variable [Stage 1]
      integer_log2_v                    := (others => '0'); 
      for bit_idx in 0 to (g_input_width-1) loop
        if data(bit_idx)='1' then
          integer_log2_v                := to_unsigned(bit_idx,integer_log2_v'length);
        end if;
      end loop;
      integer_log2                      <= integer_log2_v;
      data_d1                           <= data;
      

      -- Calculate the Fraction [Stage 2]
      -- The Fraction is trivial if the integer_log2 turns out to be greater than g_residual_bits
      -- In that case you want to right shift data such that the integer bit is bit g_residual_bits
      -- let's assume g_residual_Bits = 4 and intger_log2 turned out to 5 which might be the case for
      -- 0000_0010_1101
      -- this case we'd want residual_bits = 0110 (dropping the original bit 0)
      -- However if instead we simple had 0000_0000_1101, then we'd end up with integer_log2=3
      -- for this scenario residual_bits "wants" to be "1010", eg 101 with an extra 0 shifted in.
      if pipe_d(1)(0)='1' then
        mag_integer                     <= integer_log2;
        if integer_log2>g_residual_bits then
          mag_residual                  <= data_d1(to_integer(integer_log2)-1 downto to_integer(integer_log2)-g_residual_bits);
        elsif integer_log2=0 then
          -- there are no residual bits! Only Integer bits
          mag_residual                  <= (others => '0');
        else
          --we have some partial bits that need to be shifted to the top bits in the residual
          -- eg ig g_residual_bits=8, and integer_log2=2, we need 2 bits shifted into the top of residual bits.
          --report "integer_log2 = 0x" & to_hstring(integer_log2) severity note;
          mag_residual                  <= (others => '0');
          mag_residual(g_residual_bits-1 downto g_residual_bits-to_integer(integer_log2)) <= data_d1(to_integer(integer_log2)-1 downto 0);
        end if;
      else
        mag_integer                     <= (others => '0');
        mag_residual                    <= (others => '0');
      end if;

      -- Now we need to make a block ram lookup table, we'll infer this so that we can make it rom-based look up.
      -- first register the address [Stage 3]
      mag_residual_d1                   <= mag_residual;
      mag_integer_d1                    <= mag_integer;

      -- Do the Ram lookup [Stage 4]
      ram_fractional_bits_d2            <= c_ram_contents(to_integer(mag_residual_d1));
      mag_integer_d2                    <= mag_integer_d1;
      
      --[Stage 5]
      --lookup_data(-1 downto lookup_data'right) <= to_ufixed(ram_fractional_bits_d2,-1,lookup_data'right);
      --lookup_data(lookup_data'left downto 0)   <= to_ufixed(mag_integer_d2,lookup_data'left,0);
      lookup_data <= resize(to_ufixed(std_logic_vector(mag_integer_d2) & std_logic_vector(ram_fractional_bits_d2),mag_integer_d2'length-1, 0-ram_fractional_bits_d2'length),lookup_data);

      assert g_output_multiply=1 or g_output_multiply=10 or g_output_multiply=20 report "g_output_multiply must be 1, 10, or 20" severity failure;
      lookup_data_d1                  <= lookup_data;
      lookup_data_d2                  <= lookup_data_d1;
      lookup_data_d3                  <= lookup_data_d2;
      if g_output_multiply=1 then
        multiply_data                 <= resize(lookup_data_d3 * to_ufixed(c_mult_value,-1,-18),multiply_data); -- we know the value is 0.3 so focus on those bits
      elsif g_output_multiply=10 then
        multiply_data                 <= resize(lookup_data_d3 * to_ufixed(c_mult_value,1,-16),multiply_data); -- we know the value is 3.01ish so focus on those bits
      elsif g_output_multiply=20 then
        multiply_data                 <= resize(lookup_data_d3 * to_ufixed(c_mult_value,2,-15),multiply_data); -- we know the value is 6.02ish so focus on those bits
      end if;
      multiply_data_d1                <= multiply_data; -- pipeline this one more, hopefully tools shove rounding logic here.
    end if;
end process log10_proc;



end architecture math_log10_1_0_arch;
