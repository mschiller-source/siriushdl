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
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
--library cern_general_cores;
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
    --i_reset                   : in  std_logic;
    
    i_data                    : in  signed(g_input_int_width+g_input_frac_width downto 0);  -- Data S<g_input_int_width>.<g_input_frac_width> for (g_input_frac_width+g_input_int_width)+1 total bit
    i_div2_en                 : in std_logic := '0';
    i_pipe                    : in  std_logic_vector(g_pipe_width-1 downto 0) := (others => '0');
    
    
    o_data                    : out signed(g_output_int_width+g_output_frac_width downto 0);
    o_pipe                    : out std_logic_vector(g_pipe_width-1 downto 0);
    
    -- Error Flags
    o_saturated               : out std_logic 
    
  );
end entity math_round_sat_1_0;

architecture math_round_sat_1_0_arch of math_round_sat_1_0 is
constant c_bits_to_round        : integer := g_input_frac_width-g_output_frac_width+1;

signal pre_round_data           : signed(g_input_int_width+g_input_frac_width+2 downto 0); 
signal pre_round_pipe           : std_logic_vector(g_pipe_width-1 downto 0);
signal rounded_pipe             : std_logic_vector(g_pipe_width-1 downto 0);
signal rounded_data             : signed(g_input_int_width+g_output_frac_width+1 downto 0); 
begin
input_register : process (i_clk)
begin
  if rising_edge(i_clk) then
    if i_div2_en='1' then --implement div2 support
      pre_round_data            <= resize(i_data,pre_round_data'length); -- Increase by 1 bit for potential round off overflow.
    else
      pre_round_data            <= resize(i_data & "0",pre_round_data'length); -- Increase by 1 bit for potential round off overflow.
    end if;
    pre_round_pipe              <= i_pipe;
  end if;
end process input_register;

-- Generates rounding logic when there is bits to round off
-- Round nearest Even does the following assuming two fractional bits and two integer bits
-- with an output of no fractional and two integer bits.
-- #     Binary    Round out
-- -1.75  "10.01"     -2   "10"
-- -1.5   "10.10"     -2   "10"
-- -1.25  "10.11"     -1   "11"
-- -1.00  "11.00"     -1   "11"
-- -0.75  "11.01"     -1   "11"
-- -0.5   "11.10"      0   "00"
-- -0.25  "11.11"      0   "00"
--  0.00  "00.00"      0   "00"
--  0.25  "00.01"      0   "00"
--  0.50  "00.10"      0   "00"
--  0.75  "00.11"      1   "01"
--  1.00  "01.00"      1   "01"
--  1.25  "01.01"      1   "01"
--  1.5   "01.10"      2   "10"
--  1.75  "01.11"      2   "10"

rounding_generate : if c_bits_to_round>0 generate
  rounding_block : block
  constant c_one_half             : unsigned(c_bits_to_round-1 downto 0) := to_unsigned(2**(c_bits_to_round-1),c_bits_to_round);
  signal bits_to_round            : unsigned(c_bits_to_round-1 downto 0);
  signal bits_to_preserve         : signed(pre_round_data'length-c_bits_to_round-1 downto 0);
  signal rounded_bits_to_preserve : signed(pre_round_data'length-c_bits_to_round-1 downto 0);
  begin
    bits_to_round             <= unsigned(pre_round_data(c_bits_to_round-1 downto 0));
    bits_to_preserve          <= pre_round_data(pre_round_data'length-1 downto c_bits_to_round);
    round_proc : process(i_clk)
    begin
      if rising_edge(i_clk) then
        rounded_pipe                    <= pre_round_pipe;
        if g_do_rounding then
          if bits_to_round=c_one_half then
            --exactly 1/2 so we care about the sign bit and lsb bit of the bits to_preserve
            if bits_to_preserve(bits_to_preserve'length-1)='0' then -- it's positive
              if bits_to_preserve(0)='1' then
                --It's odd and positive we're rounding up!
                rounded_bits_to_preserve  <= bits_to_preserve + 1;
              else
                -- it's even so truncation is correct.
                rounded_bits_to_preserve  <= bits_to_preserve;
              end if;
            else -- it's negative!
              if bits_to_preserve(0)='1' then -- and even so we are going to a bigger number.  eg -0.5 => 0.0 
                rounded_bits_to_preserve  <= bits_to_preserve + 1;
              else -- it's odd, eg -1.5 => -1.0 do nothing.
                rounded_bits_to_preserve  <= bits_to_preserve;
              end if;
            end if;
          elsif bits_to_round(bits_to_round'length-1)='1' then 
            -- It's either positive >0.5 or negative <0.5 either way we need a bigger output
            rounded_bits_to_preserve      <= bits_to_preserve + 1;
          else
            -- it's either positive <0.5 or negative >0.5  either way we are doing nothing
            rounded_bits_to_preserve      <= bits_to_preserve;
          end if;
        else
          rounded_bits_to_preserve        <= bits_to_preserve;
        end if;
      end if;
    end process;
    rounded_data                          <= rounded_bits_to_preserve;
  end block rounding_block;
elsif c_bits_to_round<0 generate
  -- If we need to "create" fractional bits that's equivalent to adding some number of zeros to pre_round_data before setting it into rounded data
  no_round_block : block
  constant zeros_to_add       : signed(((-c_bits_to_round)-1) downto 0)   := (others => '0');
  begin
    noroundb_proc : process (i_clk)
    begin
      if rising_edge(i_clk) then
        rounded_data                      <= pre_round_data & zeros_to_add;
        rounded_pipe                      <= pre_round_pipe;
      end if;
    end process noroundb_proc;
  end block no_round_block;
else generate
  -- We get here because there is no bits to round g_input_frac_width = g_output_frac_width  this is probably a case of the block being used for saturation only.
  -- But because that's the case we don't want to use the code above that assumes that g_input_fract_Width>0 or that c_bits_to_round is negative
  -- But because the fract width must be the same if we got here, we can just pass the pre_round data into rounded data.
  noround_proc : process (i_clk)
  begin
    if rising_edge(i_clk) then
      assert (g_input_int_width+g_output_frac_width+2)=(g_input_int_width+g_input_frac_width+2) report "Unexpected data widths in generate" severity failure;
      rounded_data                        <= pre_round_data(pre_round_data'length-1 downto 1); -- @suppress "Incorrect array size in assignment: expected (<g_input_int_width + g_output_frac_width + 2>) but was (<g_input_int_width + g_input_frac_width + 2>)" -- @suppress "Incorrect array size in assignment: expected (<g_input_int_width + g_output_frac_width + 2>) but was (<g_input_frac_width + g_input_int_width + 2>)"
      rounded_pipe                        <= pre_round_pipe;
    end if;
  end process noround_proc;
end generate rounding_generate;

-- Rounded data is now available, but we still need to potentially saturate the data before going to the output port
-- This could have a couple of cases
-- 1) output width >= rounded_data width, if this occurs there is no possibility of saturation and we can just generate a register to output the data.
-- 2) Saturation is off, we just pass the data with out by truncating the top X bits if needed.
-- 3) Saturation is on, and needed, we have to check the top bits to determine what to do.

sat_proc : process (i_clk)
variable saturate : std_logic;

begin
  if rising_edge(i_clk) then

    o_pipe                          <= rounded_pipe;
    if (rounded_data'length>o_data'length) then
      saturate  := '0';
      for bidx in rounded_data'length-1 downto o_data'length loop
        if rounded_data(bidx)/= rounded_data(o_data'length-1) then
          -- proposed sign bits differ!
          saturate := '1';
        end if;
      end loop;
      o_saturated                   <= '0';
      if saturate='1' then
        o_saturated                 <= '1';
        if g_do_saturate then
          o_data(o_data'length-1)   <= rounded_data(rounded_data'length-1); -- copy the true sign bit into the sign bit
          for bidx in 0 to o_data'length-2 loop
            o_data(bidx)            <= not rounded_data(rounded_data'length-1); -- invert the sign bit to create the most negative or positive value.
          end loop;
        else
          o_data                    <= rounded_data(o_data'length-1 downto 0); -- else just truncate if not doing saturation, but still make the flag.
        end if;
      else
        o_data                    <= rounded_data(o_data'length-1 downto 0);
      end if;
    elsif o_data'length >= rounded_data'length then
      -- If the data is bigger we just flat need to resize to add integer bits (the fraction should already be fixed up above)
      o_data                      <= resize(rounded_data,o_data'length);
    end if; 
  end if;   
end process sat_proc;



end architecture math_round_sat_1_0_arch;
