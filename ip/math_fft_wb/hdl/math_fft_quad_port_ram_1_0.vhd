--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_fft_qual_port_ram_1_0 (Submodule of math_fft_wb)
-- Created by: Matthew Schiller
-- Created on: Oct 28, 2025
-- Description: Create a simple quad port ram
--

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
-- based on Quartus Template.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
--library altera_mf;
--use altera_mf.altera_mf_components.all;

entity math_fft_quad_port_ram_1_0 is

	generic 
	(
		g_use_xilinx		: boolean := False;
		g_data_width        : natural := 20;
		g_addr_width        : natural := 12
	);

	port 
	(
		i_clk		        : in std_logic;
		i_read_addr_a	    : in unsigned(g_addr_width-1 downto 0); --natural range 0 to 2**g_addr_width - 1;
		i_read_addr_b	    : in unsigned(g_addr_width-1 downto 0);
		i_write_addr_a	    : in unsigned(g_addr_width-1 downto 0);
		i_write_addr_b	    : in unsigned(g_addr_width-1 downto 0);
		i_data_a	        : in std_logic_vector((g_data_width-1) downto 0);
		i_data_b	        : in std_logic_vector((g_data_width-1) downto 0);
		i_we_a	            : in std_logic := '1';
		i_we_b	            : in std_logic := '1';
		o_q_a		        : out std_logic_vector((g_data_width -1) downto 0);
		o_q_b		        : out std_logic_vector((g_data_width -1) downto 0)
	);

end math_fft_quad_port_ram_1_0;

architecture math_fft_quad_port_ram_1_0_arch of math_fft_quad_port_ram_1_0 is
signal read_addr_a : unsigned(g_addr_width-1 downto 0);
signal read_addr_b : unsigned(g_addr_width-1 downto 0);


component math_fft_quad_port_verilog_1_0
	generic(
		g_addr_width : integer;
		g_data_width : integer
	);
	port(
		clock           : in  std_logic;
		data_a          : in  std_logic_vector(g_data_width-1 downto 0);
		data_b          : in  std_logic_vector(g_data_width-1 downto 0);
		read_address_a  : in  std_logic_vector(g_addr_width-1 downto 0);
		read_address_b  : in  std_logic_vector(g_addr_width-1 downto 0);
		wren_a          : in  std_logic;
		wren_b          : in  std_logic;
		write_address_a : in  std_logic_vector(g_addr_width-1 downto 0);
		write_address_b : in  std_logic_vector(g_addr_width-1 downto 0);
		q_a             : out std_logic_vector(g_data_width-1 downto 0);
		q_b             : out std_logic_vector(g_data_width-1 downto 0)
	);
end component math_fft_quad_port_verilog_1_0;

begin

reg_inputs_outputs : process(i_clk)
begin
	if rising_edge(i_clk) then
		read_addr_a <= i_read_addr_a;
		read_addr_b <= i_read_addr_b;
	end if;
end process reg_inputs_outputs;

assert g_use_xilinx=False report "Xilinx version not implemented!!!!" severity Failure;

altera_mf_gen : if g_use_xilinx=False generate
begin
	verilog_wrapper : component math_fft_quad_port_verilog_1_0
		generic map(
			g_addr_width => g_addr_width,
			g_data_width => g_data_width
		)
		port map(
			clock           => i_clk,
			data_a          => i_data_a,
			data_b          => i_data_b,
			read_address_a  => std_logic_vector(read_addr_a),
			read_address_b  => std_logic_vector(read_addr_b),
			wren_a          => i_we_a,
			wren_b          => i_we_b,
			write_address_a => std_logic_vector(i_write_addr_a),
			write_address_b => std_logic_vector(i_write_addr_b),
			q_a             => o_q_a,
			q_b             => o_q_b
		);
end generate altera_mf_gen;	

end math_fft_quad_port_ram_1_0_arch;

