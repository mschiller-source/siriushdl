-- Quartus Prime VHDL Template
-- Quad Port RAM with separate read/write addresses and
-- single read/write clock
-- This style of RAM cannot be used on Arria 10, 
-- which does not support Quad Port RAM

-- This block doesn't synthesize properly, so we use the verilog wrapper in the hdl for synthesis
-- or if using a dual language simulator we use the .v version in this directoy
-- However to allow the FFT to be simulated in GHDL this version exists.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity math_fft_quad_port_verilog_1_0 is

	generic 
	(
		g_addr_width : integer := 128;
		g_data_width : integer := 12
	);

	port 
	(
		clock						: in std_logic;
		data_a					: in std_logic_vector((g_data_width-1) downto 0);
		data_b					: in std_logic_vector((g_data_width-1) downto 0);

		read_address_a	: in std_logic_vector(g_addr_width-1 downto 0);
		read_address_b	: in std_logic_vector(g_addr_width-1 downto 0);
		wren_a					: in std_logic;
		wren_b					: in std_logic;
		write_address_a	: in std_logic_vector(g_addr_width-1 downto 0);
		write_address_b	: in std_logic_vector(g_addr_width-1 downto 0);


		q_a							: out std_logic_vector((g_data_width -1) downto 0);
		q_b							: out std_logic_vector((g_data_width -1) downto 0)
	);

end math_fft_quad_port_verilog_1_0;

architecture math_fft_quad_port_verilog_1_0_arch of math_fft_quad_port_verilog_1_0 is

	-- Build a 2-D array type for the RAM
	subtype word_t is std_logic_vector((g_data_width-1) downto 0);
	type memory_t is array(2**g_addr_width-1 downto 0) of word_t;

	-- Declare the RAM 
	shared variable ram : memory_t;
	ATTRIBUTE ramstyle : string;
	ATTRIBUTE ramstyle of ram : variable is "no_rw_check";
	signal q_a_temp : word_t;
	signal q_b_temp : word_t;
begin

	-- Port A
	process(clock)
	begin
	if(rising_edge(clock)) then 
		if(wren_a = '1') then
			ram(to_integer(unsigned(write_address_a))) := data_a;
		end if;
	end if;
	end process;

	process(clock)
	begin
	if(rising_edge(clock)) then 
		q_a_temp <= ram(to_integer(unsigned(read_address_a)));
		q_a <= q_a_temp;
	end if;
	end process;
	
	-- Port B 
	process(clock)
	begin
	if(rising_edge(clock)) then 
		if(wren_b = '1') then
			ram(to_integer(unsigned(write_address_b))) := data_b;
		end if;
	end if;
	end process;

	process(clock)
	begin
	if(rising_edge(clock)) then 
		q_b_temp <= ram(to_integer(unsigned(read_address_b)));
		q_b <= q_b_temp;
	end if;
	end process;
	
end math_fft_quad_port_verilog_1_0_arch;
