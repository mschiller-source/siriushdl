--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   tb_test_jesd_loopback.vhd
-- Created by: Matthew Schiller
-- Created on: Jan 2, 2024
-- Description: Simple Loopback Test bench.
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib; 
context vunit_lib.vunit_context;
context vunit_lib.vc_context;

entity tb_test_jesd_loopback is
--	generic (runner_cfg : string);
end entity tb_test_jesd_loopback;

architecture tb_test_jesd_loopback_arch of tb_test_jesd_loopback is
--signal reconfig_xcvr_clk             : std_logic                      := 'X';             
signal reconfig_xcvr_reset           : std_logic                      := 'X';             
signal reconfig_xcvr_address         : std_logic_vector(19 downto 0)  := (others => 'X'); 
signal reconfig_xcvr_read            : std_logic                      := 'X';             
signal reconfig_xcvr_write           : std_logic                      := 'X';             
signal reconfig_xcvr_writedata       : std_logic_vector(31 downto 0)  := (others => 'X'); 
signal reconfig_xcvr_readdata        : std_logic_vector(31 downto 0);                      -- @suppress "Signal reconfig_xcvr_readdata is never read"
signal reconfig_xcvr_waitrequest     : std_logic;                                          -- @suppress "Signal reconfig_xcvr_waitrequest is never read"
signal reconfig_xcvr_byteenable      : std_logic_vector(3 downto 0)   := (others => 'X'); 
signal j204c_tx_rst_n                : std_logic                      := 'X';             
signal j204c_tx_rst_ack_n            : std_logic;                                         
signal j204c_tx_avs_clk              : std_logic                      := 'X';             
signal j204c_tx_avs_rst_n            : std_logic                      := 'X';             
signal j204c_tx_avs_chipselect       : std_logic                      := 'X';             
signal j204c_tx_avs_address          : std_logic_vector(9 downto 0)   := (others => 'X'); 
signal j204c_tx_avs_read             : std_logic                      := 'X';             
signal j204c_tx_avs_readdata         : std_logic_vector(31 downto 0);                     
signal j204c_tx_avs_waitrequest      : std_logic;                                         
signal j204c_tx_avs_write            : std_logic                      := 'X';             
signal j204c_tx_avs_writedata        : std_logic_vector(31 downto 0)  := (others => 'X'); 
signal j204c_tx_avst_data            : std_logic_vector(239 downto 0) := (others => 'X'); 
signal j204c_tx_avst_valid           : std_logic                      := 'X';             
signal j204c_tx_avst_ready           : std_logic;                                         
signal j204c_tx_avst_control         : std_logic                      := 'X';             
signal j204c_tx_cmd_data             : std_logic_vector(23 downto 0)  := (others => 'X'); 
signal j204c_tx_cmd_valid            : std_logic                      := 'X';             
signal j204c_tx_cmd_ready            : std_logic;                                         
signal j204c_tx_sysref               : std_logic                      := 'X';             
signal j204c_tx_csr_l                : std_logic_vector(3 downto 0);                       -- @suppress "Signal j204c_tx_csr_l is never read"
signal j204c_tx_csr_f                : std_logic_vector(7 downto 0);                       -- @suppress "Signal j204c_tx_csr_f is never read"
signal j204c_tx_csr_m                : std_logic_vector(7 downto 0);                       -- @suppress "Signal j204c_tx_csr_m is never read"
signal j204c_tx_csr_cs               : std_logic_vector(1 downto 0);                       -- @suppress "Signal j204c_tx_csr_cs is never read"
signal j204c_tx_csr_n                : std_logic_vector(4 downto 0);                       -- @suppress "Signal j204c_tx_csr_n is never read"
signal j204c_tx_csr_np               : std_logic_vector(4 downto 0);                       -- @suppress "Signal j204c_tx_csr_np is never read"
signal j204c_tx_csr_s                : std_logic_vector(4 downto 0);                       -- @suppress "Signal j204c_tx_csr_s is never read"
signal j204c_tx_csr_hd               : std_logic;                                          -- @suppress "Signal j204c_tx_csr_hd is never read"
signal j204c_tx_csr_cf               : std_logic_vector(4 downto 0);                       -- @suppress "Signal j204c_tx_csr_cf is never read"
signal j204c_tx_csr_e                : std_logic_vector(7 downto 0);                       -- @suppress "Signal j204c_tx_csr_e is never read"
signal j204c_tx_int                  : std_logic;                                          -- @suppress "Signal j204c_tx_int is never read"
--signal j204c_rx_avs_clk              : std_logic                      := 'X';             
signal j204c_rx_avs_rst_n            : std_logic                      := 'X';             
signal j204c_rx_avs_chipselect       : std_logic                      := 'X';             
signal j204c_rx_avs_address          : std_logic_vector(9 downto 0)   := (others => 'X'); 
signal j204c_rx_avs_read             : std_logic                      := 'X';             
signal j204c_rx_avs_readdata         : std_logic_vector(31 downto 0);                     
signal j204c_rx_avs_waitrequest      : std_logic;                                         
signal j204c_rx_avs_write            : std_logic                      := 'X';             
signal j204c_rx_avs_writedata        : std_logic_vector(31 downto 0)  := (others => 'X'); 
signal j204c_rx_int                  : std_logic;                                          -- @suppress "Signal j204c_rx_int is never read"
signal j204c_rx_csr_l                : std_logic_vector(3 downto 0);                       -- @suppress "Signal j204c_rx_csr_l is never read"
signal j204c_rx_csr_f                : std_logic_vector(7 downto 0);                       -- @suppress "Signal j204c_rx_csr_f is never read"
signal j204c_rx_csr_m                : std_logic_vector(7 downto 0);                       -- @suppress "Signal j204c_rx_csr_m is never read"
signal j204c_rx_csr_cs               : std_logic_vector(1 downto 0);                       -- @suppress "Signal j204c_rx_csr_cs is never read"
signal j204c_rx_csr_n                : std_logic_vector(4 downto 0);                       -- @suppress "Signal j204c_rx_csr_n is never read"
signal j204c_rx_csr_np               : std_logic_vector(4 downto 0);                       -- @suppress "Signal j204c_rx_csr_np is never read"
signal j204c_rx_csr_s                : std_logic_vector(4 downto 0);                       -- @suppress "Signal j204c_rx_csr_s is never read"
signal j204c_rx_csr_hd               : std_logic;                                          -- @suppress "Signal j204c_rx_csr_hd is never read"
signal j204c_rx_csr_cf               : std_logic_vector(4 downto 0);                       -- @suppress "Signal j204c_rx_csr_cf is never read"
signal j204c_rx_csr_e                : std_logic_vector(7 downto 0);                       -- @suppress "Signal j204c_rx_csr_e is never read"
signal j204c_rx_csr_testmode         : std_logic_vector(1 downto 0);                       -- @suppress "Signal j204c_rx_csr_testmode is never read"
signal j204c_rx_sysref               : std_logic                      := 'X';             
signal j204c_rx_rst_n                : std_logic                      := 'X';             
signal j204c_rx_rst_ack_n            : std_logic;                                         
signal j204c_rx_alldev_lane_align    : std_logic                      := 'X';             
signal j204c_rx_dev_lane_align       : std_logic;                                         
signal j204c_rx_alldev_emblock_align : std_logic                      := 'X';             
signal j204c_rx_dev_emblock_align    : std_logic;                                         
signal j204c_rx_avst_data            : std_logic_vector(239 downto 0);                     -- @suppress "Signal j204c_rx_avst_data is never read"
signal j204c_rx_avst_valid           : std_logic;                                          -- @suppress "Signal j204c_rx_avst_valid is never read"
signal j204c_rx_avst_ready           : std_logic                      := 'X';             
signal j204c_rx_avst_control         : std_logic;                                          -- @suppress "Signal j204c_rx_avst_control is never read"
signal j204c_rx_cmd_data             : std_logic_vector(23 downto 0);                      -- @suppress "Signal j204c_rx_cmd_data is never read"
signal j204c_rx_cmd_valid            : std_logic;                                          -- @suppress "Signal j204c_rx_cmd_valid is never read"
signal j204c_rx_cmd_ready            : std_logic                      := 'X';             
signal j204c_rx_cmd_par_err          : std_logic_vector(3 downto 0);                       -- @suppress "Signal j204c_rx_cmd_par_err is never read"
signal j204c_rx_sh_lock              : std_logic;                                          -- @suppress "Signal j204c_rx_sh_lock is never read"
signal j204c_rx_emb_lock             : std_logic;                                          -- @suppress "Signal j204c_rx_emb_lock is never read"
signal j204c_rx_crc_err              : std_logic_vector(3 downto 0);                       -- @suppress "Signal j204c_rx_crc_err is never read"
signal j204c_syspll_div2_clk         : std_logic_vector(0 downto 0);                       -- @suppress "Signal j204c_syspll_div2_clk is never read"
signal j204c_pll_refclkA             : std_logic                      := 'X';             
signal tx_serial_data                : std_logic_vector(3 downto 0);                      
signal tx_serial_data_n              : std_logic_vector(3 downto 0);                      
--signal rx_serial_data                : std_logic_vector(3 downto 0)   := (others => 'X'); 
--signal rx_serial_data_n              : std_logic_vector(3 downto 0)   := (others => 'X');



--signal j204c_pll_refclk : std_logic;
--signal sysclk : std_logic;
--signal io_pll_ref_clk : std_logic;
signal linkclk : std_logic;
signal frameclk : std_logic;
signal endsim : std_logic := '0';
signal pll_reset : std_logic := '1'; -- @suppress "Signal pll_reset is never read"
signal syspll_lock : std_logic;
signal iopll_lock  : std_logic;
signal start_data  : std_logic;
signal start_sys_ref_pulsing : std_logic := '0';
component test_jesd_auto_tiles is -- @suppress "Component declaration 'test_jesd_auto_tiles' has none or multiple matching entity declarations"
end component test_jesd_auto_tiles;
constant axil_bus_rxc           : bus_master_t := new_bus(data_length => 32, address_length => 10);
constant axil_bus_txc           : bus_master_t := new_bus(data_length => 32, address_length => 10);

signal byte_enable_rx : std_logic_vector(3 downto 0); -- @suppress "Signal byte_enable_rx is never read"
signal burst_count_rx : std_logic_vector(7 downto 0); -- @suppress "Signal burst_count_rx is never read"

signal byte_enable_tx : std_logic_vector(3 downto 0); -- @suppress "Signal byte_enable_tx is never read"
signal burst_count_tx : std_logic_vector(7 downto 0); -- @suppress "Signal burst_count_tx is never read"

begin
  auto_tiles : component test_jesd_auto_tiles;

	test_jesd_inst : entity work.test_jesd
		port map(
			reconfig_xcvr_clk             => j204c_tx_avs_clk,
			reconfig_xcvr_reset           => reconfig_xcvr_reset,
			reconfig_xcvr_address         => reconfig_xcvr_address,
			reconfig_xcvr_read            => reconfig_xcvr_read,
			reconfig_xcvr_write           => reconfig_xcvr_write,
			reconfig_xcvr_writedata       => reconfig_xcvr_writedata,
			reconfig_xcvr_readdata        => reconfig_xcvr_readdata,
			reconfig_xcvr_waitrequest     => reconfig_xcvr_waitrequest,
			reconfig_xcvr_byteenable      => reconfig_xcvr_byteenable,
			j204c_tx_rst_n                => j204c_tx_rst_n,
			j204c_tx_rst_ack_n            => j204c_tx_rst_ack_n,
			j204c_tx_avs_clk              => j204c_tx_avs_clk,
			j204c_tx_avs_rst_n            => j204c_tx_avs_rst_n,
			j204c_tx_avs_chipselect       => j204c_tx_avs_chipselect,
			j204c_tx_avs_address          => j204c_tx_avs_address,
			j204c_tx_avs_read             => j204c_tx_avs_read,
			j204c_tx_avs_readdata         => j204c_tx_avs_readdata,
			j204c_tx_avs_waitrequest      => j204c_tx_avs_waitrequest,
			j204c_tx_avs_write            => j204c_tx_avs_write,
			j204c_tx_avs_writedata        => j204c_tx_avs_writedata,
			j204c_tx_avst_data            => j204c_tx_avst_data,
			j204c_tx_avst_valid           => j204c_tx_avst_valid,
			j204c_tx_avst_ready           => j204c_tx_avst_ready,
			j204c_tx_avst_control         => j204c_tx_avst_control,
			j204c_tx_cmd_data             => j204c_tx_cmd_data,
			j204c_tx_cmd_valid            => j204c_tx_cmd_valid,
			j204c_tx_cmd_ready            => j204c_tx_cmd_ready,
			j204c_tx_sysref               => j204c_tx_sysref,
			j204c_tx_csr_l                => j204c_tx_csr_l,
			j204c_tx_csr_f                => j204c_tx_csr_f,
			j204c_tx_csr_m                => j204c_tx_csr_m,
			j204c_tx_csr_cs               => j204c_tx_csr_cs,
			j204c_tx_csr_n                => j204c_tx_csr_n,
			j204c_tx_csr_np               => j204c_tx_csr_np,
			j204c_tx_csr_s                => j204c_tx_csr_s,
			j204c_tx_csr_hd               => j204c_tx_csr_hd,
			j204c_tx_csr_cf               => j204c_tx_csr_cf,
			j204c_tx_csr_e                => j204c_tx_csr_e,
			j204c_tx_int                  => j204c_tx_int,
			j204c_rx_avs_clk              => j204c_tx_avs_clk,
			j204c_rx_avs_rst_n            => j204c_rx_avs_rst_n,
			j204c_rx_avs_chipselect       => j204c_rx_avs_chipselect,
			j204c_rx_avs_address          => j204c_rx_avs_address,
			j204c_rx_avs_read             => j204c_rx_avs_read,
			j204c_rx_avs_readdata         => j204c_rx_avs_readdata,
			j204c_rx_avs_waitrequest      => j204c_rx_avs_waitrequest,
			j204c_rx_avs_write            => j204c_rx_avs_write,
			j204c_rx_avs_writedata        => j204c_rx_avs_writedata,
			j204c_rx_int                  => j204c_rx_int,
			j204c_rx_csr_l                => j204c_rx_csr_l,
			j204c_rx_csr_f                => j204c_rx_csr_f,
			j204c_rx_csr_m                => j204c_rx_csr_m,
			j204c_rx_csr_cs               => j204c_rx_csr_cs,
			j204c_rx_csr_n                => j204c_rx_csr_n,
			j204c_rx_csr_np               => j204c_rx_csr_np,
			j204c_rx_csr_s                => j204c_rx_csr_s,
			j204c_rx_csr_hd               => j204c_rx_csr_hd,
			j204c_rx_csr_cf               => j204c_rx_csr_cf,
			j204c_rx_csr_e                => j204c_rx_csr_e,
			j204c_rx_csr_testmode         => j204c_rx_csr_testmode,
			j204c_rx_sysref               => j204c_rx_sysref,
			j204c_rx_rst_n                => j204c_rx_rst_n,
			j204c_rx_rst_ack_n            => j204c_rx_rst_ack_n,
			j204c_rx_alldev_lane_align    => j204c_rx_alldev_lane_align,
			j204c_rx_dev_lane_align       => j204c_rx_dev_lane_align,
			j204c_rx_alldev_emblock_align => j204c_rx_alldev_emblock_align,
			j204c_rx_dev_emblock_align    => j204c_rx_dev_emblock_align,
			j204c_rx_avst_data            => j204c_rx_avst_data,
			j204c_rx_avst_valid           => j204c_rx_avst_valid,
			j204c_rx_avst_ready           => j204c_rx_avst_ready,
			j204c_rx_avst_control         => j204c_rx_avst_control,
			j204c_rx_cmd_data             => j204c_rx_cmd_data,
			j204c_rx_cmd_valid            => j204c_rx_cmd_valid,
			j204c_rx_cmd_ready            => j204c_rx_cmd_ready,
			j204c_rx_cmd_par_err          => j204c_rx_cmd_par_err,
			j204c_rx_sh_lock              => j204c_rx_sh_lock,
			j204c_rx_emb_lock             => j204c_rx_emb_lock,
			j204c_rx_crc_err              => j204c_rx_crc_err,
			j204c_syspll_div2_clk         => j204c_syspll_div2_clk,
			j204c_pll_refclkA             => j204c_pll_refclkA,
			tx_serial_data                => tx_serial_data,
			tx_serial_data_n              => tx_serial_data_n,
			rx_serial_data                => tx_serial_data,
			rx_serial_data_n              => tx_serial_data_n,
			o_linkclk											=> linkclk,
			o_frameclk										=> frameclk,
			syspll_lock                   => syspll_lock,
			iopll_lock                    => iopll_lock
		);
	
j204c_rx_sysref <= j204c_tx_sysref;

-- The pll sysclk is a 1000MHz reference signal
--sys_clk_gen_proc : process
--begin
--	sysclk <= '0';
--	wait for 500 ps;
--	sysclk <= '1';
--	wait for 500 ps;
--	if endsim='1' then
--		wait;
--	end if;
--end process sys_clk_gen_proc;

ref_clk_gen_proc : process
begin
	j204c_pll_refclkA <= '0';
	wait for 4 ns;
	j204c_pll_refclkA <= '1';
	wait for 4 ns;
	if endsim='1' then
		wait;
	end if;
end process ref_clk_gen_proc;

avs_clk_gen_proc : process
begin
	j204c_tx_avs_clk <= '0';
	wait for 5 ns;
	j204c_tx_avs_clk <= '1';
	wait for 5 ns;
	if endsim='1' then
		wait;
	end if;
end process avs_clk_gen_proc;

-- Form signals that need a loop back
j204c_rx_alldev_lane_align <= j204c_rx_dev_lane_align;
j204c_rx_alldev_emblock_align <= j204c_rx_dev_emblock_align;

main_proc : process
variable address   : unsigned(09 downto 0);
variable data_to_write : std_logic_vector(31 downto 0);
begin
	--test_runner_setup(runner, runner_cfg);
	--while test_suite loop
		pll_reset				<= '1';
		j204c_rx_rst_n	<= '0';
		j204c_tx_rst_n  <= '0';
		j204c_tx_avs_rst_n <= '0';
		j204c_rx_avs_rst_n <= '0';
		reconfig_xcvr_reset <= '1';
		start_data          <= '0';
		endsim							<= '0';
		start_sys_ref_pulsing <= '0';
		wait for 100 ns;
		pll_reset				<= '0';
		wait until j204c_pll_refclkA'event and j204c_pll_refclkA='1';

		reconfig_xcvr_reset<= '0';
		wait until j204c_pll_refclkA'event and j204c_pll_refclkA='1' and syspll_lock='1' and iopll_lock='1';
		address := "0001010100"; -- #sysref control
		data_to_write := x"00000002"; -- #force always init sysref
		write_bus(net,axil_bus_rxc,std_logic_vector(address),data_to_write,"1111");
		read_bus(net,axil_bus_rxc,std_logic_vector(address),data_to_write);
		report "RX Sysref mode = 0x" & to_hstring(data_to_write) severity note;

		write_bus(net,axil_bus_txc,std_logic_vector(address),data_to_write,"1111");
		read_bus(net,axil_bus_txc,std_logic_vector(address),data_to_write);
		report "TX Sysref mode = 0x" & to_hstring(data_to_write) severity note;

		wait for 1 us;
		j204c_tx_avs_rst_n <= '1';
		j204c_rx_avs_rst_n <= '1';
		-- enter configuration stage
		wait for 1 us;
		wait until rising_edge(j204c_tx_avs_clk);

		address := "0001010100"; -- #sysref control
		data_to_write := x"00000002"; -- #force always init sysref
		write_bus(net,axil_bus_rxc,std_logic_vector(address),data_to_write,"1111");
		write_bus(net,axil_bus_txc,std_logic_vector(address),data_to_write,"1111");
		wait for 1 us;
		assert j204c_rx_rst_ack_n='0' report "rx ack not as expected" severity failure;
		assert j204c_tx_rst_ack_n='0' report "tx ack not as expected" severity failure;
		j204c_tx_rst_n     <= '1';
		j204c_rx_rst_n     <= '1';
		wait until j204c_pll_refclkA'event and j204c_pll_refclkA='1' and j204c_pll_refclkA='1'and j204c_tx_rst_ack_n='1' and j204c_rx_rst_ack_n='1';

		
		--if run("Basic_JESD_Test") then
			wait until frameclk'event and frameclk='1';
			start_data <= '1';
			wait for 1000 ns;
			wait until frameclk'event and frameclk='1';
			start_sys_ref_pulsing <= '1';
			read_bus(net,axil_bus_rxc,std_logic_vector(address),data_to_write);
			report "Rx Sysref mode = 0x" & to_hstring(data_to_write) severity note;
			read_bus(net,axil_bus_txc,std_logic_vector(address),data_to_write);
			report "TX Sysref mode = 0x" & to_hstring(data_to_write) severity note;
			wait until frameclk'event and frameclk='1' and j204c_rx_dev_lane_align='1';
			wait until frameclk'event and frameclk='1' and j204c_rx_dev_emblock_align='1';
			wait for 100 us;
			endsim <= '1';
			start_data <= '0';
		--end if;
	--end loop;       
  --test_runner_cleanup(runner); -- Simulation ends here
	wait;
end process;

rxstatus_check_proc : process
variable check_var : std_logic_vector(31 downto 0);
variable address   : unsigned(09 downto 0);
begin
	wait until start_sys_ref_pulsing'event and start_sys_ref_pulsing='1';
	wait for 1 us;
	while start_sys_ref_pulsing='1' loop
		address := "0010000000"; -- set to rx status 0
		for idx in 0 to 7 loop
			read_bus(net,axil_bus_rxc,std_logic_vector(address+4*idx),check_var);
			report "Current JESD Rx Status #" & integer'image(idx) & " is 0x" & to_hstring(check_var) severity note;
		end loop;
		address := "0001100000"; -- set to rx status 0
		read_bus(net,axil_bus_rxc,std_logic_vector(address),check_var);
		report "Current JESD Rx Error is 0x" & to_hstring(check_var) severity note;
		wait for 10 us;
	end loop;
	wait;
end process rxstatus_check_proc;

txstatus_check_proc : process
variable check_var : std_logic_vector(31 downto 0);
variable address   : unsigned(09 downto 0);
begin
	wait until start_sys_ref_pulsing'event and start_sys_ref_pulsing='1';
	wait for 1 us;
	while start_sys_ref_pulsing='1' loop
		address := "0010000000"; -- set to Tx status 0
		for idx in 0 to 2 loop
			read_bus(net,axil_bus_txc,std_logic_vector(address+4*idx),check_var);
			report "Current JESD Tx Status #" & integer'image(idx) & " is 0x" & to_hstring(check_var) severity note;
		end loop;
		address := "0001100000"; -- set to tx status 0
		read_bus(net,axil_bus_txc,std_logic_vector(address),check_var);
		report "Current JESD Tx Error is 0x" & to_hstring(check_var) severity note;
		wait for 10 us;
	end loop;
	wait;
end process txstatus_check_proc;


sysref_pulsing_proc : process
begin
	if start_sys_ref_pulsing='1' then
		j204c_tx_sysref			<= '1'; -- this is a gated clock
		wait for 80 ns;
		j204c_tx_sysref			<= '0';
		wait for 80 ns;
	else
		wait until start_sys_ref_pulsing'event; -- don't forget to wait in this process if start_sys_ref_pulsing='0'
	end if;
end process sysref_pulsing_proc;


tx_data_gen : process (frameclk)
begin
	if rising_edge(frameclk) then
	  j204c_tx_avst_valid	<= '1';
		j204c_tx_avst_control <= '0';
		if j204c_tx_avst_ready='1' then
			for idx in 0 to 29 loop
				j204c_tx_avst_data(idx*8+7 downto idx*8) <= std_logic_vector(unsigned(j204c_tx_avst_data(idx*8+7 downto idx*8)) + 30); -- increment to the next word, co
			end loop;
		end if;
		if start_data='0' then
		  j204c_tx_avst_valid <= '0';
			for idx in 0 to 29 loop
				j204c_tx_avst_data(idx*8+7 downto idx*8) <= std_logic_vector(to_unsigned(idx,8));
			end loop;
		end if;
	end if;
end process;

tx_cmd_gen : process(linkclk)
begin
	if rising_edge(linkclk) then
	  j204c_tx_cmd_valid	<= '1';
		if j204c_tx_cmd_ready='1' then
			for idx in 0 to 2 loop
				j204c_tx_cmd_data(idx*8+7 downto idx*8) <= std_logic_vector(unsigned(j204c_tx_cmd_data(idx*8+7 downto idx*8)) + 3); -- increment to the next word, co
			end loop;
		end if;
		if start_data='0' then
		  j204c_tx_cmd_valid <= '0';
			for idx in 0 to 2 loop
				j204c_tx_cmd_data(idx*8+7 downto idx*8) <= std_logic_vector(to_unsigned(idx,8));
			end loop;
		end if;
	end if;
end process tx_cmd_gen;


j204c_rx_avst_ready			<= '1';
j204c_rx_cmd_ready			<= '1';



-- Drive signals that we don't use yet in this testbench
--reconfig_xcvr_clk        <= '0';
--reconfig_xcvr_reset      <= '0';
reconfig_xcvr_address    <= (others => '0');
reconfig_xcvr_read       <= '0';
reconfig_xcvr_write      <= '0';
reconfig_xcvr_writedata  <= (others => '0');
reconfig_xcvr_byteenable <= (others => '0');

j204c_tx_avs_chipselect	<= '1';

j204c_rx_avs_chipselect	<= '1';


rx_avs_avalon_inst : entity vunit_lib.avalon_master
	generic map(
		bus_handle             => axil_bus_rxc,
		use_readdatavalid      => false,
		fixed_read_latency     => 1,
		write_high_probability => 1.0,
		read_high_probability  => 1.0
	)
	port map(
		clk           => not(j204c_tx_avs_clk),
		address       => j204c_rx_avs_address,
		byteenable    => byte_enable_rx,
		burstcount    => burst_count_rx,
		waitrequest   => j204c_rx_avs_waitrequest,
		write         => j204c_rx_avs_write,
		writedata     => j204c_rx_avs_writedata,
		read          => j204c_rx_avs_read,
		readdata      => j204c_rx_avs_readdata,
		readdatavalid => '0'
	);

tx_avs_avalon_inst : entity vunit_lib.avalon_master
	generic map(
		bus_handle             => axil_bus_txc,
		use_readdatavalid      => false,
		fixed_read_latency     => 1,
		write_high_probability => 1.0,
		read_high_probability  => 1.0
	)
	port map(
		clk           => not(j204c_tx_avs_clk),
		address       => j204c_tx_avs_address,
		byteenable    => byte_enable_tx,
		burstcount    => burst_count_tx,
		waitrequest   => j204c_tx_avs_waitrequest,
		write         => j204c_tx_avs_write,
		writedata     => j204c_tx_avs_writedata,
		read          => j204c_tx_avs_read,
		readdata      => j204c_tx_avs_readdata,
		readdatavalid => '0'
	);
end architecture tb_test_jesd_loopback_arch;
