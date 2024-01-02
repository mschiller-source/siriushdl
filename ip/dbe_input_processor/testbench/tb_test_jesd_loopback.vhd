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
-- Copyright NRAO 1/2/2024
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_test_jesd_loopback is

end entity tb_test_jesd_loopback;

architecture tb_test_jesd_loopback_arch of tb_test_jesd_loopback is
signal reconfig_xcvr_clk             : std_logic                      := 'X';             
signal reconfig_xcvr_reset           : std_logic                      := 'X';             
signal reconfig_xcvr_address         : std_logic_vector(19 downto 0)  := (others => 'X'); 
signal reconfig_xcvr_read            : std_logic                      := 'X';             
signal reconfig_xcvr_write           : std_logic                      := 'X';             
signal reconfig_xcvr_writedata       : std_logic_vector(31 downto 0)  := (others => 'X'); 
signal reconfig_xcvr_readdata        : std_logic_vector(31 downto 0);                     
signal reconfig_xcvr_waitrequest     : std_logic;                                         
signal reconfig_xcvr_byteenable      : std_logic_vector(3 downto 0)   := (others => 'X'); 
signal j204c_txlink_clk              : std_logic                      := 'X';             
signal j204c_txframe_clk             : std_logic                      := 'X';             
signal j204c_tx_rst_n                : std_logic                      := 'X';             
signal j204c_tx_rst_ack_n            : std_logic;                                         
signal j204c_txlclk_ctrl             : std_logic                      := 'X';             
signal j204c_txfclk_ctrl             : std_logic                      := 'X';             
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
signal j204c_tx_csr_l                : std_logic_vector(3 downto 0);                      
signal j204c_tx_csr_f                : std_logic_vector(7 downto 0);                      
signal j204c_tx_csr_m                : std_logic_vector(7 downto 0);                      
signal j204c_tx_csr_cs               : std_logic_vector(1 downto 0);                      
signal j204c_tx_csr_n                : std_logic_vector(4 downto 0);                      
signal j204c_tx_csr_np               : std_logic_vector(4 downto 0);                      
signal j204c_tx_csr_s                : std_logic_vector(4 downto 0);                      
signal j204c_tx_csr_hd               : std_logic;                                         
signal j204c_tx_csr_cf               : std_logic_vector(4 downto 0);                      
signal j204c_tx_csr_e                : std_logic_vector(7 downto 0);                      
signal j204c_tx_int                  : std_logic;                                         
signal j204c_rx_avs_clk              : std_logic                      := 'X';             
signal j204c_rx_avs_rst_n            : std_logic                      := 'X';             
signal j204c_rx_avs_chipselect       : std_logic                      := 'X';             
signal j204c_rx_avs_address          : std_logic_vector(9 downto 0)   := (others => 'X'); 
signal j204c_rx_avs_read             : std_logic                      := 'X';             
signal j204c_rx_avs_readdata         : std_logic_vector(31 downto 0);                     
signal j204c_rx_avs_waitrequest      : std_logic;                                         
signal j204c_rx_avs_write            : std_logic                      := 'X';             
signal j204c_rx_avs_writedata        : std_logic_vector(31 downto 0)  := (others => 'X'); 
signal j204c_rx_int                  : std_logic;                                         
signal j204c_rx_csr_l                : std_logic_vector(3 downto 0);                      
signal j204c_rx_csr_f                : std_logic_vector(7 downto 0);                      
signal j204c_rx_csr_m                : std_logic_vector(7 downto 0);                      
signal j204c_rx_csr_cs               : std_logic_vector(1 downto 0);                      
signal j204c_rx_csr_n                : std_logic_vector(4 downto 0);                      
signal j204c_rx_csr_np               : std_logic_vector(4 downto 0);                      
signal j204c_rx_csr_s                : std_logic_vector(4 downto 0);                      
signal j204c_rx_csr_hd               : std_logic;                                         
signal j204c_rx_csr_cf               : std_logic_vector(4 downto 0);                      
signal j204c_rx_csr_e                : std_logic_vector(7 downto 0);                      
signal j204c_rx_csr_testmode         : std_logic_vector(1 downto 0);                      
signal j204c_rxlink_clk              : std_logic                      := 'X';             
signal j204c_rxframe_clk             : std_logic                      := 'X';             
signal j204c_rxlclk_ctrl             : std_logic                      := 'X';             
signal j204c_rxfclk_ctrl             : std_logic                      := 'X';             
signal j204c_rx_sysref               : std_logic                      := 'X';             
signal j204c_rx_rst_n                : std_logic                      := 'X';             
signal j204c_rx_rst_ack_n            : std_logic;                                         
signal j204c_rx_alldev_lane_align    : std_logic                      := 'X';             
signal j204c_rx_dev_lane_align       : std_logic;                                         
signal j204c_rx_alldev_emblock_align : std_logic                      := 'X';             
signal j204c_rx_dev_emblock_align    : std_logic;                                         
signal j204c_rx_avst_data            : std_logic_vector(239 downto 0);                    
signal j204c_rx_avst_valid           : std_logic;                                         
signal j204c_rx_avst_ready           : std_logic                      := 'X';             
signal j204c_rx_avst_control         : std_logic;                                         
signal j204c_rx_cmd_data             : std_logic_vector(23 downto 0);                     
signal j204c_rx_cmd_valid            : std_logic;                                         
signal j204c_rx_cmd_ready            : std_logic                      := 'X';             
signal j204c_rx_cmd_par_err          : std_logic_vector(3 downto 0);                      
signal j204c_rx_sh_lock              : std_logic;                                         
signal j204c_rx_emb_lock             : std_logic;                                         
signal j204c_rx_crc_err              : std_logic_vector(3 downto 0);                      
signal j204c_syspll_div2_clk         : std_logic_vector(0 downto 0);                      
signal j204c_pll_refclkA             : std_logic                      := 'X';             
signal tx_serial_data                : std_logic_vector(3 downto 0);                      
signal tx_serial_data_n              : std_logic_vector(3 downto 0);                      
--signal rx_serial_data                : std_logic_vector(3 downto 0)   := (others => 'X'); 
--signal rx_serial_data_n              : std_logic_vector(3 downto 0)   := (others => 'X');

	component jesd_sys_pll is -- @suppress "Component declaration 'jesd_sys_pll' has none or multiple matching entity declarations"
		port (
			out_systempll_synthlock_0 : out std_logic;        -- out_systempll_synthlock
			out_systempll_clk_0       : out std_logic;        -- clk
			out_refclk_fgt_0          : out std_logic;        -- clk
			in_refclk_fgt_0           : in  std_logic := 'X'  -- in_refclk_fgt_0
		);
	end component jesd_sys_pll;

	component jesd_core is -- @suppress "Component declaration 'jesd_core' has none or multiple matching entity declarations"
		port (
			reconfig_xcvr_clk             : in  std_logic                      := 'X';             -- clk
			reconfig_xcvr_reset           : in  std_logic                      := 'X';             -- reset
			reconfig_xcvr_address         : in  std_logic_vector(19 downto 0)  := (others => 'X'); -- address
			reconfig_xcvr_read            : in  std_logic                      := 'X';             -- read
			reconfig_xcvr_write           : in  std_logic                      := 'X';             -- write
			reconfig_xcvr_writedata       : in  std_logic_vector(31 downto 0)  := (others => 'X'); -- writedata
			reconfig_xcvr_readdata        : out std_logic_vector(31 downto 0);                     -- readdata
			reconfig_xcvr_waitrequest     : out std_logic;                                         -- waitrequest
			reconfig_xcvr_byteenable      : in  std_logic_vector(3 downto 0)   := (others => 'X'); -- byteenable
			j204c_txlink_clk              : in  std_logic                      := 'X';             -- clk
			j204c_txframe_clk             : in  std_logic                      := 'X';             -- clk
			j204c_tx_rst_n                : in  std_logic                      := 'X';             -- reset_n
			j204c_tx_rst_ack_n            : out std_logic;                                         -- export
			j204c_txlclk_ctrl             : in  std_logic                      := 'X';             -- export
			j204c_txfclk_ctrl             : in  std_logic                      := 'X';             -- export
			j204c_tx_avs_clk              : in  std_logic                      := 'X';             -- clk
			j204c_tx_avs_rst_n            : in  std_logic                      := 'X';             -- reset_n
			j204c_tx_avs_chipselect       : in  std_logic                      := 'X';             -- chipselect
			j204c_tx_avs_address          : in  std_logic_vector(9 downto 0)   := (others => 'X'); -- address
			j204c_tx_avs_read             : in  std_logic                      := 'X';             -- read
			j204c_tx_avs_readdata         : out std_logic_vector(31 downto 0);                     -- readdata
			j204c_tx_avs_waitrequest      : out std_logic;                                         -- waitrequest
			j204c_tx_avs_write            : in  std_logic                      := 'X';             -- write
			j204c_tx_avs_writedata        : in  std_logic_vector(31 downto 0)  := (others => 'X'); -- writedata
			j204c_tx_avst_data            : in  std_logic_vector(239 downto 0) := (others => 'X'); -- data
			j204c_tx_avst_valid           : in  std_logic                      := 'X';             -- valid
			j204c_tx_avst_ready           : out std_logic;                                         -- ready
			j204c_tx_avst_control         : in  std_logic                      := 'X';             -- export
			j204c_tx_cmd_data             : in  std_logic_vector(23 downto 0)  := (others => 'X'); -- data
			j204c_tx_cmd_valid            : in  std_logic                      := 'X';             -- valid
			j204c_tx_cmd_ready            : out std_logic;                                         -- ready
			j204c_tx_sysref               : in  std_logic                      := 'X';             -- export
			j204c_tx_csr_l                : out std_logic_vector(3 downto 0);                      -- export
			j204c_tx_csr_f                : out std_logic_vector(7 downto 0);                      -- export
			j204c_tx_csr_m                : out std_logic_vector(7 downto 0);                      -- export
			j204c_tx_csr_cs               : out std_logic_vector(1 downto 0);                      -- export
			j204c_tx_csr_n                : out std_logic_vector(4 downto 0);                      -- export
			j204c_tx_csr_np               : out std_logic_vector(4 downto 0);                      -- export
			j204c_tx_csr_s                : out std_logic_vector(4 downto 0);                      -- export
			j204c_tx_csr_hd               : out std_logic;                                         -- export
			j204c_tx_csr_cf               : out std_logic_vector(4 downto 0);                      -- export
			j204c_tx_csr_e                : out std_logic_vector(7 downto 0);                      -- export
			j204c_tx_int                  : out std_logic;                                         -- irq
			j204c_rx_avs_clk              : in  std_logic                      := 'X';             -- clk
			j204c_rx_avs_rst_n            : in  std_logic                      := 'X';             -- reset_n
			j204c_rx_avs_chipselect       : in  std_logic                      := 'X';             -- chipselect
			j204c_rx_avs_address          : in  std_logic_vector(9 downto 0)   := (others => 'X'); -- address
			j204c_rx_avs_read             : in  std_logic                      := 'X';             -- read
			j204c_rx_avs_readdata         : out std_logic_vector(31 downto 0);                     -- readdata
			j204c_rx_avs_waitrequest      : out std_logic;                                         -- waitrequest
			j204c_rx_avs_write            : in  std_logic                      := 'X';             -- write
			j204c_rx_avs_writedata        : in  std_logic_vector(31 downto 0)  := (others => 'X'); -- writedata
			j204c_rx_int                  : out std_logic;                                         -- irq
			j204c_rx_csr_l                : out std_logic_vector(3 downto 0);                      -- export
			j204c_rx_csr_f                : out std_logic_vector(7 downto 0);                      -- export
			j204c_rx_csr_m                : out std_logic_vector(7 downto 0);                      -- export
			j204c_rx_csr_cs               : out std_logic_vector(1 downto 0);                      -- export
			j204c_rx_csr_n                : out std_logic_vector(4 downto 0);                      -- export
			j204c_rx_csr_np               : out std_logic_vector(4 downto 0);                      -- export
			j204c_rx_csr_s                : out std_logic_vector(4 downto 0);                      -- export
			j204c_rx_csr_hd               : out std_logic;                                         -- export
			j204c_rx_csr_cf               : out std_logic_vector(4 downto 0);                      -- export
			j204c_rx_csr_e                : out std_logic_vector(7 downto 0);                      -- export
			j204c_rx_csr_testmode         : out std_logic_vector(1 downto 0);                      -- export
			j204c_rxlink_clk              : in  std_logic                      := 'X';             -- clk
			j204c_rxframe_clk             : in  std_logic                      := 'X';             -- clk
			j204c_rxlclk_ctrl             : in  std_logic                      := 'X';             -- export
			j204c_rxfclk_ctrl             : in  std_logic                      := 'X';             -- export
			j204c_rx_sysref               : in  std_logic                      := 'X';             -- export
			j204c_rx_rst_n                : in  std_logic                      := 'X';             -- reset_n
			j204c_rx_rst_ack_n            : out std_logic;                                         -- export
			j204c_rx_alldev_lane_align    : in  std_logic                      := 'X';             -- export
			j204c_rx_dev_lane_align       : out std_logic;                                         -- export
			j204c_rx_alldev_emblock_align : in  std_logic                      := 'X';             -- export
			j204c_rx_dev_emblock_align    : out std_logic;                                         -- export
			j204c_rx_avst_data            : out std_logic_vector(239 downto 0);                    -- data
			j204c_rx_avst_valid           : out std_logic;                                         -- valid
			j204c_rx_avst_ready           : in  std_logic                      := 'X';             -- ready
			j204c_rx_avst_control         : out std_logic;                                         -- export
			j204c_rx_cmd_data             : out std_logic_vector(23 downto 0);                     -- data
			j204c_rx_cmd_valid            : out std_logic;                                         -- valid
			j204c_rx_cmd_ready            : in  std_logic                      := 'X';             -- ready
			j204c_rx_cmd_par_err          : out std_logic_vector(3 downto 0);                      -- export
			j204c_rx_sh_lock              : out std_logic;                                         -- export
			j204c_rx_emb_lock             : out std_logic;                                         -- export
			j204c_rx_crc_err              : out std_logic_vector(3 downto 0);                      -- export
			j204c_syspll_div2_clk         : out std_logic_vector(0 downto 0);                      -- export
			j204c_pll_refclk              : in  std_logic                      := 'X';             -- clk
			sysclk                        : in  std_logic                      := 'X';             -- clk
			tx_serial_data                : out std_logic_vector(3 downto 0);                      -- export
			tx_serial_data_n              : out std_logic_vector(3 downto 0);                      -- export
			rx_serial_data                : in  std_logic_vector(3 downto 0)   := (others => 'X'); -- export
			rx_serial_data_n              : in  std_logic_vector(3 downto 0)   := (others => 'X')  -- export
		);
	end component jesd_core;
signal j204c_pll_refclk : std_logic;
signal sysclk : std_logic;

begin
	u0_sysclkpll : component jesd_sys_pll
		port map (
			out_systempll_synthlock_0 => open, -- out_systempll_synthlock_0.out_systempll_synthlock
			out_systempll_clk_0       => sysclk,       --       out_systempll_clk_0.clk
			out_refclk_fgt_0          => j204c_pll_refclk,          --          out_refclk_fgt_0.clk
			in_refclk_fgt_0           => j204c_pll_refclkA            --                refclk_fgt.in_refclk_fgt_0
		);
	u0 : component jesd_core
		port map (
			reconfig_xcvr_clk             => reconfig_xcvr_clk,             --             reconfig_xcvr_clk.clk
			reconfig_xcvr_reset           => reconfig_xcvr_reset,           --           reconfig_xcvr_reset.reset
			reconfig_xcvr_address         => reconfig_xcvr_address,         --                 reconfig_xcvr.address
			reconfig_xcvr_read            => reconfig_xcvr_read,            --                              .read
			reconfig_xcvr_write           => reconfig_xcvr_write,           --                              .write
			reconfig_xcvr_writedata       => reconfig_xcvr_writedata,       --                              .writedata
			reconfig_xcvr_readdata        => reconfig_xcvr_readdata,        --                              .readdata
			reconfig_xcvr_waitrequest     => reconfig_xcvr_waitrequest,     --                              .waitrequest
			reconfig_xcvr_byteenable      => reconfig_xcvr_byteenable,      --                              .byteenable
			j204c_txlink_clk              => j204c_txlink_clk,              --              j204c_txlink_clk.clk
			j204c_txframe_clk             => j204c_txframe_clk,             --             j204c_txframe_clk.clk
			j204c_tx_rst_n                => j204c_tx_rst_n,                --                j204c_tx_rst_n.reset_n
			j204c_tx_rst_ack_n            => j204c_tx_rst_ack_n,            --            j204c_tx_rst_ack_n.export
			j204c_txlclk_ctrl             => j204c_txlclk_ctrl,             --             j204c_txlclk_ctrl.export
			j204c_txfclk_ctrl             => j204c_txfclk_ctrl,             --             j204c_txfclk_ctrl.export
			j204c_tx_avs_clk              => j204c_tx_avs_clk,              --              j204c_tx_avs_clk.clk
			j204c_tx_avs_rst_n            => j204c_tx_avs_rst_n,            --            j204c_tx_avs_rst_n.reset_n
			j204c_tx_avs_chipselect       => j204c_tx_avs_chipselect,       --                  j204c_tx_avs.chipselect
			j204c_tx_avs_address          => j204c_tx_avs_address,          --                              .address
			j204c_tx_avs_read             => j204c_tx_avs_read,             --                              .read
			j204c_tx_avs_readdata         => j204c_tx_avs_readdata,         --                              .readdata
			j204c_tx_avs_waitrequest      => j204c_tx_avs_waitrequest,      --                              .waitrequest
			j204c_tx_avs_write            => j204c_tx_avs_write,            --                              .write
			j204c_tx_avs_writedata        => j204c_tx_avs_writedata,        --                              .writedata
			j204c_tx_avst_data            => j204c_tx_avst_data,            --                 j204c_tx_avst.data
			j204c_tx_avst_valid           => j204c_tx_avst_valid,           --                              .valid
			j204c_tx_avst_ready           => j204c_tx_avst_ready,           --                              .ready
			j204c_tx_avst_control         => j204c_tx_avst_control,         --         j204c_tx_avst_control.export
			j204c_tx_cmd_data             => j204c_tx_cmd_data,             --                  j204c_tx_cmd.data
			j204c_tx_cmd_valid            => j204c_tx_cmd_valid,            --                              .valid
			j204c_tx_cmd_ready            => j204c_tx_cmd_ready,            --                              .ready
			j204c_tx_sysref               => j204c_tx_sysref,               --               j204c_tx_sysref.export
			j204c_tx_csr_l                => j204c_tx_csr_l,                --                j204c_tx_csr_l.export
			j204c_tx_csr_f                => j204c_tx_csr_f,                --                j204c_tx_csr_f.export
			j204c_tx_csr_m                => j204c_tx_csr_m,                --                j204c_tx_csr_m.export
			j204c_tx_csr_cs               => j204c_tx_csr_cs,               --               j204c_tx_csr_cs.export
			j204c_tx_csr_n                => j204c_tx_csr_n,                --                j204c_tx_csr_n.export
			j204c_tx_csr_np               => j204c_tx_csr_np,               --               j204c_tx_csr_np.export
			j204c_tx_csr_s                => j204c_tx_csr_s,                --                j204c_tx_csr_s.export
			j204c_tx_csr_hd               => j204c_tx_csr_hd,               --               j204c_tx_csr_hd.export
			j204c_tx_csr_cf               => j204c_tx_csr_cf,               --               j204c_tx_csr_cf.export
			j204c_tx_csr_e                => j204c_tx_csr_e,                --                j204c_tx_csr_e.export
			j204c_tx_int                  => j204c_tx_int,                  --                  j204c_tx_int.irq
			j204c_rx_avs_clk              => j204c_rx_avs_clk,              --              j204c_rx_avs_clk.clk
			j204c_rx_avs_rst_n            => j204c_rx_avs_rst_n,            --            j204c_rx_avs_rst_n.reset_n
			j204c_rx_avs_chipselect       => j204c_rx_avs_chipselect,       --                  j204c_rx_avs.chipselect
			j204c_rx_avs_address          => j204c_rx_avs_address,          --                              .address
			j204c_rx_avs_read             => j204c_rx_avs_read,             --                              .read
			j204c_rx_avs_readdata         => j204c_rx_avs_readdata,         --                              .readdata
			j204c_rx_avs_waitrequest      => j204c_rx_avs_waitrequest,      --                              .waitrequest
			j204c_rx_avs_write            => j204c_rx_avs_write,            --                              .write
			j204c_rx_avs_writedata        => j204c_rx_avs_writedata,        --                              .writedata
			j204c_rx_int                  => j204c_rx_int,                  --                  j204c_rx_int.irq
			j204c_rx_csr_l                => j204c_rx_csr_l,                --                j204c_rx_csr_l.export
			j204c_rx_csr_f                => j204c_rx_csr_f,                --                j204c_rx_csr_f.export
			j204c_rx_csr_m                => j204c_rx_csr_m,                --                j204c_rx_csr_m.export
			j204c_rx_csr_cs               => j204c_rx_csr_cs,               --               j204c_rx_csr_cs.export
			j204c_rx_csr_n                => j204c_rx_csr_n,                --                j204c_rx_csr_n.export
			j204c_rx_csr_np               => j204c_rx_csr_np,               --               j204c_rx_csr_np.export
			j204c_rx_csr_s                => j204c_rx_csr_s,                --                j204c_rx_csr_s.export
			j204c_rx_csr_hd               => j204c_rx_csr_hd,               --               j204c_rx_csr_hd.export
			j204c_rx_csr_cf               => j204c_rx_csr_cf,               --               j204c_rx_csr_cf.export
			j204c_rx_csr_e                => j204c_rx_csr_e,                --                j204c_rx_csr_e.export
			j204c_rx_csr_testmode         => j204c_rx_csr_testmode,         --         j204c_rx_csr_testmode.export
			j204c_rxlink_clk              => j204c_rxlink_clk,              --              j204c_rxlink_clk.clk
			j204c_rxframe_clk             => j204c_rxframe_clk,             --             j204c_rxframe_clk.clk
			j204c_rxlclk_ctrl             => j204c_rxlclk_ctrl,             --             j204c_rxlclk_ctrl.export
			j204c_rxfclk_ctrl             => j204c_rxfclk_ctrl,             --             j204c_rxfclk_ctrl.export
			j204c_rx_sysref               => j204c_rx_sysref,               --               j204c_rx_sysref.export
			j204c_rx_rst_n                => j204c_rx_rst_n,                --                j204c_rx_rst_n.reset_n
			j204c_rx_rst_ack_n            => j204c_rx_rst_ack_n,            --            j204c_rx_rst_ack_n.export
			j204c_rx_alldev_lane_align    => j204c_rx_alldev_lane_align,    --    j204c_rx_alldev_lane_align.export
			j204c_rx_dev_lane_align       => j204c_rx_dev_lane_align,       --       j204c_rx_dev_lane_align.export
			j204c_rx_alldev_emblock_align => j204c_rx_alldev_emblock_align, -- j204c_rx_alldev_emblock_align.export
			j204c_rx_dev_emblock_align    => j204c_rx_dev_emblock_align,    --    j204c_rx_dev_emblock_align.export
			j204c_rx_avst_data            => j204c_rx_avst_data,            --                 j204c_rx_avst.data
			j204c_rx_avst_valid           => j204c_rx_avst_valid,           --                              .valid
			j204c_rx_avst_ready           => j204c_rx_avst_ready,           --                              .ready
			j204c_rx_avst_control         => j204c_rx_avst_control,         --         j204c_rx_avst_control.export
			j204c_rx_cmd_data             => j204c_rx_cmd_data,             --                  j204c_rx_cmd.data
			j204c_rx_cmd_valid            => j204c_rx_cmd_valid,            --                              .valid
			j204c_rx_cmd_ready            => j204c_rx_cmd_ready,            --                              .ready
			j204c_rx_cmd_par_err          => j204c_rx_cmd_par_err,          --          j204c_rx_cmd_par_err.export
			j204c_rx_sh_lock              => j204c_rx_sh_lock,              --              j204c_rx_sh_lock.export
			j204c_rx_emb_lock             => j204c_rx_emb_lock,             --             j204c_rx_emb_lock.export
			j204c_rx_crc_err              => j204c_rx_crc_err,              --              j204c_rx_crc_err.export
			j204c_syspll_div2_clk         => j204c_syspll_div2_clk,         --         j204c_syspll_div2_clk.export
			j204c_pll_refclk              => j204c_pll_refclk,              --              j204c_pll_refclk.clk
			sysclk                        => sysclk,                        --                        sysclk.clk
			tx_serial_data                => tx_serial_data,                --                tx_serial_data.export
			tx_serial_data_n              => tx_serial_data_n,              --              tx_serial_data_n.export
			rx_serial_data                => tx_serial_data,                --                rx_serial_data.export
			rx_serial_data_n              => tx_serial_data_n               --              rx_serial_data_n.export
		);


-- This needs signals generated
j204c_pll_refclkA 			<= '0';
j204c_txlink_clk  			<= '0';
j204c_txframe_clk 			<= '0';
j204c_tx_rst_n    			<= '0';
j204c_txlclk_ctrl 			<= '0';
j204c_tx_avs_clk  			<= '0';
j204c_tx_avs_rst_n			<= '1';

j204c_tx_avst_data      <= (others => '0');
j204c_tx_avst_valid     <= '0';
j204c_tx_avst_control   <= '0';
j204c_tx_cmd_data       <= (others => '0');
j204c_tx_cmd_valid      <= '0';


j204c_rx_avs_clk        <= '0';
j204c_rx_avs_rst_n      <= '1';

j204c_rxlink_clk        <= '0';
j204c_rxframe_clk				<= '0';
j204c_rxlclk_ctrl				<= '0';
j204c_rxfclk_ctrl       <= '0';
j204c_rx_sysref					<= '0';
j204c_rx_rst_n					<= '1';

j204c_rx_avst_ready			<= '1';
j204c_rx_cmd_ready			<= '1';

-- Form signals that a loop back
j204c_rx_alldev_lane_align <= j204c_rx_dev_lane_align;
j204c_rx_alldev_emblock_align <= j204c_rx_dev_emblock_align;

-- Drive signals that we don't use yet in this testbench
reconfig_xcvr_clk        <= '0';
reconfig_xcvr_reset      <= '0';
reconfig_xcvr_address    <= (others => '0');
reconfig_xcvr_read       <= '0';
reconfig_xcvr_write      <= '0';
reconfig_xcvr_writedata  <= (others => '0');
reconfig_xcvr_byteenable <= (others => '0');

j204c_tx_avs_chipselect	<= '0';
j204c_tx_avs_address    <= (others => '0');
j204c_tx_avs_read       <= '0';
j204c_tx_avs_write      <= '0';
j204c_tx_avs_writedata  <= (others => '0');

j204c_rx_avs_chipselect	<= '0';
j204c_rx_avs_address		<= (others => '0');
j204c_rx_avs_read				<= '0';
j204c_rx_avs_write			<= '0';
j204c_rx_avs_writedata	<= (others => '0');


end architecture tb_test_jesd_loopback_arch;
