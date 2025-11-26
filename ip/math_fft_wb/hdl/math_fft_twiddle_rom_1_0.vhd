--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_fft_twiddle_rom_1_0 (Submodule of math_fft_sp)
-- Created by: Matthew Schiller
-- Created on: Oct 24, 2025
-- Description: Infers a twiddle rom

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.math_fft_pkg_1_0.all;

entity math_fft_twiddle_rom_1_0 is

	generic 
	(
		g_twiddle_width : integer := 8;
        g_do_ifft       : boolean := false;
        g_wb_factor     : integer := 16;
        g_coef_idx      : integer := 0;
		g_fft_size_log2 : integer := 6
	);

	port 
	(
		i_clk		    : in std_logic;
        i_twiddle_addr  : in unsigned(g_fft_size_log2-1 downto 0);
        o_twiddleAI     : out signed(g_twiddle_width-1 downto 0);
        o_twiddleAQ     : out signed(g_twiddle_width-1 downto 0);
        o_twiddleBI     : out signed(g_twiddle_width-1 downto 0);
        o_twiddleBQ     : out signed(g_twiddle_width-1 downto 0)

	);

end math_fft_twiddle_rom_1_0;

architecture math_fft_twiddle_rom_1_0_arch of math_fft_twiddle_rom_1_0 is
	--signal twiddle_addr_d1  : unsigned(g_fft_size_log2-1 downto 0);
	--signal twiddle_addr_d2  : unsigned(g_fft_size_log2-2 downto 0);
	signal twiddle_addra_d3 : unsigned(g_fft_size_log2 downto 0);
	signal twiddle_addrb_d3 : unsigned(g_fft_size_log2 downto 0);
    -- (2**(g_fft_size_log2)-1 downto 0)(g_twiddle_width*2-1 downto 0) 
    constant c_twiddle_factor_rom : signed_array:= gen_twiddle_factor_rom_2ch(2*g_wb_factor*2**(g_fft_size_log2-1),g_coef_idx*2,g_wb_factor,g_twiddle_width,g_do_ifft);
    signal twiddle_lookupA  : signed(g_twiddle_width*2-1 downto 0);
    signal twiddle_lookupB  : signed(g_twiddle_width*2-1 downto 0);

    
begin
twiddle_rom : process (i_clk)
begin
    if rising_edge(i_clk) then
        --twiddle_addr_d1     <= i_twiddle_addr;
        --twiddle_addr_d2     <= twiddle_addr_d1;
        twiddle_addra_d3    <= "0" & i_twiddle_addr;
        twiddle_addrb_d3    <= "1" & i_twiddle_addr;


        twiddle_lookupA     <= c_twiddle_factor_rom(to_integer(twiddle_addra_d3));
        twiddle_lookupB     <= c_twiddle_factor_rom(to_integer(twiddle_addrb_d3));

        o_twiddleAI         <= twiddle_lookupA(g_twiddle_width*2-1 downto g_twiddle_width);
        o_twiddleAQ         <= twiddle_lookupA(g_twiddle_width-1 downto 0);
        o_twiddleBI         <= twiddle_lookupB(g_twiddle_width*2-1 downto g_twiddle_width);
        o_twiddleBQ         <= twiddle_lookupB(g_twiddle_width-1 downto 0);

    end if;
end process;

end architecture math_fft_twiddle_rom_1_0_arch;
