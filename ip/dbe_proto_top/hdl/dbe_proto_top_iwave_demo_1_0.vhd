--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_proto_top_intel_demo_1_0
-- Created by: Matthew Schiller
-- Created on: July 9th, 2024
-- Description: Wraps dbe_proto_top, to export ports (not VHDL structure) for instantiation in a verilog top file
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.pkg_sirius_avl_def.all;
use siriushdl.seg_bus_package_common.all;
use siriushdl.seg_bus_package.all;

entity dbe_proto_top_iwave_demo_1_0 is
  generic (     
      g_pps_clock_hz                : positive := 200000000; --199999999;
      g_build_year                  : positive;
      g_build_month                 : positive;
      g_build_day                   : positive;
      g_build_hour                  : natural;
      g_build_minute                : natural;
      g_build_second                : natural;
      g_build_flags                 : std_logic_vector(7 downto 0);
      g_build_major_version         : natural;
      g_build_minor_version         : natural;
      g_build_patch_version         : natural;
      g_build_git_hash              : std_logic_vector(31 downto 0);  
      g_build_rom_filename          : string;
      g_modules_to_include          : std_logic_vector(15 downto 0);
      -- Bit0 = JESD Enable 0
      -- Bit1 = JESD Enable 1
      -- Bit2 = DBE Input Enable
      -- Bit3 = FFT/NCI Spec Analyzer Enable
      -- Bit4 = Jesd Datacollector Enable 
      -- Bit5 = Subband Generator Enable

      g_use_patented                : boolean := false
  );
  port(
      -- no defined clock for pps
      --i_pps_no_clock                : in std_logic;
      i_sys_ref                     : in std_logic;
      i_dsp_pll_lock                : in std_logic;
      i_jesd_fpga_pll_lock          : in std_logic;
      i_sys_pll_lock                : in std_logic_vector(3 downto 0);
      i_jesd_locked_to_ref          : in std_logic_vector(15 downto 0);
      i_jesd_locked_to_data         : in std_logic_vector(15 downto 0);
      -- i_j204_rx_clk clock domain!
      i_j204_phy_clk                : in  std_logic_vector(1 downto 0);             -- J204 Receiver clock from GTX
      i_j204_datalane0              : in std_logic_vector(31 downto 0);
      i_j204_datalane0_valid        : in std_logic;
      i_j204_datalane1              : in std_logic_vector(31 downto 0);
      i_j204_datalane1_valid        : in std_logic;
      i_j204_datalane2              : in std_logic_vector(31 downto 0);
      i_j204_datalane2_valid        : in std_logic;
      i_j204_datalane3              : in std_logic_vector(31 downto 0);
      i_j204_datalane3_valid        : in std_logic;
      i_j204_datalane4              : in std_logic_vector(31 downto 0);
      i_j204_datalane4_valid        : in std_logic;
      i_j204_datalane5              : in std_logic_vector(31 downto 0);
      i_j204_datalane5_valid        : in std_logic;
      i_j204_datalane6              : in std_logic_vector(31 downto 0);
      i_j204_datalane6_valid        : in std_logic;
      i_j204_datalane7              : in std_logic_vector(31 downto 0);
      i_j204_datalane7_valid        : in std_logic;
      i_j204_datalane8              : in std_logic_vector(31 downto 0);
      i_j204_datalane8_valid        : in std_logic;
      i_j204_datalane9              : in std_logic_vector(31 downto 0);
      i_j204_datalane9_valid        : in std_logic;
      i_j204_datalane10             : in std_logic_vector(31 downto 0);
      i_j204_datalane10_valid       : in std_logic;
      i_j204_datalane11             : in std_logic_vector(31 downto 0);
      i_j204_datalane11_valid       : in std_logic;
      i_j204_datalane12             : in std_logic_vector(31 downto 0);
      i_j204_datalane12_valid       : in std_logic;
      i_j204_datalane13             : in std_logic_vector(31 downto 0);
      i_j204_datalane13_valid       : in std_logic;
      i_j204_datalane14             : in std_logic_vector(31 downto 0);
      i_j204_datalane14_valid       : in std_logic;
      i_j204_datalane15             : in std_logic_vector(31 downto 0);
      i_j204_datalane15_valid       : in std_logic;
      i_j204_phy_data_ready         : in std_logic_vector(1 downto 0);
      i_lane_lock_to_ref            : in std_logic_vector(15 downto 0);
      i_lane_lock_to_data           : in std_logic_vector(15 downto 0);                 
      o_j204_phy_reset              : out std_logic_vector(1 downto 0);

      i_j204_frame_clk              : in std_logic;              -- From local PLL, but should be same frequency as i_j204_rx_clk
      

      i_aximm_clk                   : in    std_logic;
      i_aximm_reset                 : in    std_logic; -- positive asserted reset!
      o_jesd_pllreset               : out std_logic;
      


      aximml_awvalid                : in    std_logic;
      aximml_awready                : out   std_logic := '1'; -- @suppress "Unused port: aximml_awready is not used in siriushdl.dbe_proto_top_iwave_demo_1_0(dbe_proto_top_iwave_demo_1_0_arch)"
      aximml_awaddr                 : in    std_logic_vector(19 downto 0);
      aximml_awprot                 : in    std_logic_vector(2 downto 0);
      aximml_wvalid                 : in    std_logic;
      aximml_wready                 : out   std_logic := '1'; -- @suppress "Unused port: aximml_wready is not used in siriushdl.dbe_proto_top_iwave_demo_1_0(dbe_proto_top_iwave_demo_1_0_arch)"
      aximml_wdata                  : in    std_logic_vector(31 downto 0);
      aximml_wstrb                  : in    std_logic_vector(3 downto 0);
      aximml_bvalid                 : out   std_logic := '0'; -- @suppress "Unused port: aximml_bvalid is not used in siriushdl.dbe_proto_top_iwave_demo_1_0(dbe_proto_top_iwave_demo_1_0_arch)"
      aximml_bready                 : in    std_logic;
      aximml_bresp                  : out   std_logic_vector(1 downto 0) := "00"; -- @suppress "Unused port: aximml_bresp is not used in siriushdl.dbe_proto_top_iwave_demo_1_0(dbe_proto_top_iwave_demo_1_0_arch)"
      aximml_arvalid                : in    std_logic;
      aximml_arready                : out   std_logic := '1'; -- @suppress "Unused port: aximml_arready is not used in siriushdl.dbe_proto_top_iwave_demo_1_0(dbe_proto_top_iwave_demo_1_0_arch)"
      aximml_araddr                 : in    std_logic_vector(19 downto 0);
      aximml_arprot                 : in    std_logic_vector(2 downto 0);
      aximml_rvalid                 : out   std_logic := '0'; -- @suppress "Unused port: aximml_rvalid is not used in siriushdl.dbe_proto_top_iwave_demo_1_0(dbe_proto_top_iwave_demo_1_0_arch)"
      aximml_rready                 : in    std_logic;
      aximml_rdata                  : out   std_logic_vector(31 downto 0) := (others => '0'); -- @suppress "Unused port: aximml_rdata is not used in siriushdl.dbe_proto_top_iwave_demo_1_0(dbe_proto_top_iwave_demo_1_0_arch)"
      aximml_rresp                  : out   std_logic_vector(1 downto 0) := "00"; -- @suppress "Unused port: aximml_rresp is not used in siriushdl.dbe_proto_top_iwave_demo_1_0(dbe_proto_top_iwave_demo_1_0_arch)"

      --------------------
      -- 400G Eth MAC 0
      --------------------
      -- Clocks
      i_eth_mac_400g_0_if_clk                : in  std_logic;

      -- Resets
      o_eth_mac_400g_0_reconfig_reset        : out std_logic;
      o_eth_mac_400g_0_arst_n                : out std_logic;
      o_eth_mac_400g_0_tx_arst_n             : out std_logic;
      o_eth_mac_400g_0_rx_arst_n             : out std_logic;

      -- Eth 0 MAC Avalon Bus
      o_eth_mac_400g_0_regs_address          :  out   std_logic_vector(15 downto 2);
      o_eth_mac_400g_0_regs_writedata        :  out   std_logic_vector(31 downto 0);
      o_eth_mac_400g_0_regs_byteenable       :  out   std_logic_vector(3 downto 0);
      o_eth_mac_400g_0_regs_read             :  out   std_logic;
      o_eth_mac_400g_0_regs_write            :  out   std_logic;
      i_eth_mac_400g_0_regs_readdata         :  in    std_logic_vector(31 downto 0);
      i_eth_mac_400g_0_regs_readdatavalid    :  in    std_logic;
      i_eth_mac_400g_0_regs_waitrequest      :  in    std_logic;

      -- Status
      i_eth_mac_400g_0_rst_ack_n             : in  std_logic;
      i_eth_mac_400g_0_tx_rst_ack_n          : in  std_logic;
      i_eth_mac_400g_0_rx_rst_ack_n          : in  std_logic;
      i_eth_mac_400g_0_sys_pll_locked        : in  std_logic;
      i_eth_mac_400g_0_cdr_lock              : in  std_logic;
      i_eth_mac_400g_0_tx_pll_locked         : in  std_logic;
      i_eth_mac_400g_0_tx_lanes_stable       : in  std_logic;
      i_eth_mac_400g_0_rx_pcs_ready          : in  std_logic;
      i_eth_mac_400g_0_rx_block_lock         : in  std_logic;
      i_eth_mac_400g_0_rx_am_lock            : in  std_logic;
      i_eth_mac_400g_0_rx_pcs_fully_aligned  : in  std_logic;
  
      -- TX Seg Bus (IP defined version) synchronous to MAC provided tx_clk
      o_eth_mac_400g_0_tx_mac_data           : out std_logic_vector(seg_bus_width-1 downto 0);
      o_eth_mac_400g_0_tx_mac_valid          : out std_logic;
      o_eth_mac_400g_0_tx_mac_inframe        : out std_logic_vector(num_segs-1 downto 0);
      o_eth_mac_400g_0_tx_mac_eop_empty      : out std_logic_vector(num_segs*3-1 downto 0);
      i_eth_mac_400g_0_tx_mac_ready          : in  std_logic;
      o_eth_mac_400g_0_tx_mac_error          : out std_logic_vector(num_segs-1 downto 0);
      o_eth_mac_400g_0_tx_mac_skip_crc       : out std_logic_vector(num_segs-1 downto 0);

      -- RX Seg Bus (IP defined version) synchronous to MAC provided rx_clk
      i_eth_mac_400g_0_rx_mac_data           : in  std_logic_vector(seg_bus_width-1 downto 0);
      i_eth_mac_400g_0_rx_mac_valid          : in  std_logic;
      i_eth_mac_400g_0_rx_mac_inframe        : in  std_logic_vector(num_segs-1 downto 0);
      i_eth_mac_400g_0_rx_mac_eop_empty      : in  std_logic_vector(num_segs*3-1 downto 0);
      i_eth_mac_400g_0_rx_mac_fcs_error      : in  std_logic_vector(num_segs-1 downto 0);
      i_eth_mac_400g_0_rx_mac_error          : in  std_logic_vector(num_segs*2-1 downto 0);
      i_eth_mac_400g_0_rx_mac_status         : in  std_logic_vector(num_segs*3-1 downto 0);
      
      --------------------
      -- 400G Eth MAC 1
      --------------------
      -- Clocks
      i_eth_mac_400g_1_if_clk                : in  std_logic;

      -- Resets
      o_eth_mac_400g_1_reconfig_reset        : out std_logic;
      o_eth_mac_400g_1_arst_n                : out std_logic;
      o_eth_mac_400g_1_tx_arst_n             : out std_logic;
      o_eth_mac_400g_1_rx_arst_n             : out std_logic;

      -- Eth 1 MAC Avalon Bus
      o_eth_mac_400g_1_regs_address          :  out   std_logic_vector(15 downto 2);
      o_eth_mac_400g_1_regs_writedata        :  out   std_logic_vector(31 downto 0);
      o_eth_mac_400g_1_regs_byteenable       :  out   std_logic_vector(3 downto 0);
      o_eth_mac_400g_1_regs_read             :  out   std_logic;
      o_eth_mac_400g_1_regs_write            :  out   std_logic;
      i_eth_mac_400g_1_regs_readdata         :  in    std_logic_vector(31 downto 0);
      i_eth_mac_400g_1_regs_readdatavalid    :  in    std_logic;
      i_eth_mac_400g_1_regs_waitrequest      :  in    std_logic;

      -- Status
      i_eth_mac_400g_1_rst_ack_n             : in  std_logic;
      i_eth_mac_400g_1_tx_rst_ack_n          : in  std_logic;
      i_eth_mac_400g_1_rx_rst_ack_n          : in  std_logic;
      i_eth_mac_400g_1_sys_pll_locked        : in  std_logic;
      i_eth_mac_400g_1_cdr_lock              : in  std_logic;
      i_eth_mac_400g_1_tx_pll_locked         : in  std_logic;
      i_eth_mac_400g_1_tx_lanes_stable       : in  std_logic;
      i_eth_mac_400g_1_rx_pcs_ready          : in  std_logic;
      i_eth_mac_400g_1_rx_block_lock         : in  std_logic;
      i_eth_mac_400g_1_rx_am_lock            : in  std_logic;
      i_eth_mac_400g_1_rx_pcs_fully_aligned  : in  std_logic;
  
      -- TX Seg Bus (IP defined version) synchronous to MAC provided tx_clk
      o_eth_mac_400g_1_tx_mac_data           : out std_logic_vector(seg_bus_width-1 downto 0);
      o_eth_mac_400g_1_tx_mac_valid          : out std_logic;
      o_eth_mac_400g_1_tx_mac_inframe        : out std_logic_vector(num_segs-1 downto 0);
      o_eth_mac_400g_1_tx_mac_eop_empty      : out std_logic_vector(num_segs*3-1 downto 0);
      i_eth_mac_400g_1_tx_mac_ready          : in  std_logic;
      o_eth_mac_400g_1_tx_mac_error          : out std_logic_vector(num_segs-1 downto 0);
      o_eth_mac_400g_1_tx_mac_skip_crc       : out std_logic_vector(num_segs-1 downto 0);

      -- RX Seg Bus (IP defined version) synchronous to MAC provided rx_clk
      i_eth_mac_400g_1_rx_mac_data           : in  std_logic_vector(seg_bus_width-1 downto 0);
      i_eth_mac_400g_1_rx_mac_valid          : in  std_logic;
      i_eth_mac_400g_1_rx_mac_inframe        : in  std_logic_vector(num_segs-1 downto 0);
      i_eth_mac_400g_1_rx_mac_eop_empty      : in  std_logic_vector(num_segs*3-1 downto 0);
      i_eth_mac_400g_1_rx_mac_fcs_error      : in  std_logic_vector(num_segs-1 downto 0);
      i_eth_mac_400g_1_rx_mac_error          : in  std_logic_vector(num_segs*2-1 downto 0);
      i_eth_mac_400g_1_rx_mac_status         : in  std_logic_vector(num_segs*3-1 downto 0);

      --------------------
      -- 400G Eth XCVR 0
      --------------------
      o_eth_xcvr_0_regs_address              :  out   std_logic_vector(19 downto 2);
      o_eth_xcvr_0_regs_writedata            :  out   std_logic_vector(31 downto 0);
      o_eth_xcvr_0_regs_byteenable           :  out   std_logic_vector(3 downto 0);
      o_eth_xcvr_0_regs_read                 :  out   std_logic;
      o_eth_xcvr_0_regs_write                :  out   std_logic;
      i_eth_xcvr_0_regs_readdata             :  in    std_logic_vector(31 downto 0);
      i_eth_xcvr_0_regs_readdatavalid        :  in    std_logic;
      i_eth_xcvr_0_regs_waitrequest          :  in    std_logic;

      --------------------
      -- 400G Eth XCVR 1
      --------------------
      o_eth_xcvr_1_regs_address              :  out   std_logic_vector(19 downto 2);
      o_eth_xcvr_1_regs_writedata            :  out   std_logic_vector(31 downto 0);
      o_eth_xcvr_1_regs_byteenable           :  out   std_logic_vector(3 downto 0);
      o_eth_xcvr_1_regs_read                 :  out   std_logic;
      o_eth_xcvr_1_regs_write                :  out   std_logic;
      i_eth_xcvr_1_regs_readdata             :  in    std_logic_vector(31 downto 0);
      i_eth_xcvr_1_regs_readdatavalid        :  in    std_logic;
      i_eth_xcvr_1_regs_waitrequest          :  in    std_logic;

      --------------------
      -- 400G Eth XCVR 2
      --------------------
      o_eth_xcvr_2_regs_address              :  out   std_logic_vector(19 downto 2);
      o_eth_xcvr_2_regs_writedata            :  out   std_logic_vector(31 downto 0);
      o_eth_xcvr_2_regs_byteenable           :  out   std_logic_vector(3 downto 0);
      o_eth_xcvr_2_regs_read                 :  out   std_logic;
      o_eth_xcvr_2_regs_write                :  out   std_logic;
      i_eth_xcvr_2_regs_readdata             :  in    std_logic_vector(31 downto 0);
      i_eth_xcvr_2_regs_readdatavalid        :  in    std_logic;
      i_eth_xcvr_2_regs_waitrequest          :  in    std_logic;

      --------------------
      -- 400G Eth XCVR 3
      --------------------
      o_eth_xcvr_3_regs_address              :  out   std_logic_vector(19 downto 2);
      o_eth_xcvr_3_regs_writedata            :  out   std_logic_vector(31 downto 0);
      o_eth_xcvr_3_regs_byteenable           :  out   std_logic_vector(3 downto 0);
      o_eth_xcvr_3_regs_read                 :  out   std_logic;
      o_eth_xcvr_3_regs_write                :  out   std_logic;
      i_eth_xcvr_3_regs_readdata             :  in    std_logic_vector(31 downto 0);
      i_eth_xcvr_3_regs_readdatavalid        :  in    std_logic;
      i_eth_xcvr_3_regs_waitrequest          :  in    std_logic;

      --------------------
      -- 400G Eth XCVR 4
      --------------------
      o_eth_xcvr_4_regs_address              :  out   std_logic_vector(19 downto 2);
      o_eth_xcvr_4_regs_writedata            :  out   std_logic_vector(31 downto 0);
      o_eth_xcvr_4_regs_byteenable           :  out   std_logic_vector(3 downto 0);
      o_eth_xcvr_4_regs_read                 :  out   std_logic;
      o_eth_xcvr_4_regs_write                :  out   std_logic;
      i_eth_xcvr_4_regs_readdata             :  in    std_logic_vector(31 downto 0);
      i_eth_xcvr_4_regs_readdatavalid        :  in    std_logic;
      i_eth_xcvr_4_regs_waitrequest          :  in    std_logic;

      --------------------
      -- 400G Eth XCVR 5
      --------------------
      o_eth_xcvr_5_regs_address              :  out   std_logic_vector(19 downto 2);
      o_eth_xcvr_5_regs_writedata            :  out   std_logic_vector(31 downto 0);
      o_eth_xcvr_5_regs_byteenable           :  out   std_logic_vector(3 downto 0);
      o_eth_xcvr_5_regs_read                 :  out   std_logic;
      o_eth_xcvr_5_regs_write                :  out   std_logic;
      i_eth_xcvr_5_regs_readdata             :  in    std_logic_vector(31 downto 0);
      i_eth_xcvr_5_regs_readdatavalid        :  in    std_logic;
      i_eth_xcvr_5_regs_waitrequest          :  in    std_logic;

      --------------------
      -- 400G Eth XCVR 6
      --------------------
      o_eth_xcvr_6_regs_address              :  out   std_logic_vector(19 downto 2);
      o_eth_xcvr_6_regs_writedata            :  out   std_logic_vector(31 downto 0);
      o_eth_xcvr_6_regs_byteenable           :  out   std_logic_vector(3 downto 0);
      o_eth_xcvr_6_regs_read                 :  out   std_logic;
      o_eth_xcvr_6_regs_write                :  out   std_logic;
      i_eth_xcvr_6_regs_readdata             :  in    std_logic_vector(31 downto 0);
      i_eth_xcvr_6_regs_readdatavalid        :  in    std_logic;
      i_eth_xcvr_6_regs_waitrequest          :  in    std_logic;

      --------------------
      -- 400G Eth XCVR 7
      --------------------
      o_eth_xcvr_7_regs_address              :  out   std_logic_vector(19 downto 2);
      o_eth_xcvr_7_regs_writedata            :  out   std_logic_vector(31 downto 0);
      o_eth_xcvr_7_regs_byteenable           :  out   std_logic_vector(3 downto 0);
      o_eth_xcvr_7_regs_read                 :  out   std_logic;
      o_eth_xcvr_7_regs_write                :  out   std_logic;
      i_eth_xcvr_7_regs_readdata             :  in    std_logic_vector(31 downto 0);
      i_eth_xcvr_7_regs_readdatavalid        :  in    std_logic;
      i_eth_xcvr_7_regs_waitrequest          :  in    std_logic;

      -- Controller Ports (to/from downstream Workers)
      --DDRA Memery Controller ports
      ddra_awready                  : in std_logic;
      ddra_awvalid                  : out std_logic;
      ddra_awaddr                   : out std_logic_vector(63 downto 0);
      ddra_awid                     : out std_logic_vector(7 downto 0);
      ddra_awprot                   : out std_logic_vector(2 downto 0);
      ddra_awlen                    : out std_logic_vector(7 downto 0);
      ddra_awsize                   : out std_logic_vector(2 downto 0);
      ddra_awburst                  : out std_logic_vector(1 downto 0);
      ddra_awlock                   : out std_logic;
      ddra_awcache                  : out std_logic_vector(3 downto 0);
      ddra_awqos                    : out std_logic_vector(3 downto 0);

      ddra_wready                   : in std_logic;
      ddra_wvalid                   : out std_logic;
      ddra_wdata                    : out std_logic_vector(511 downto 0);
      ddra_wstrb                    : out std_logic_vector(63 downto 0);
      ddra_wlast                    : out std_logic;

      ddra_bready                   : out  std_logic;
      ddra_bvalid                   : in std_logic;
      ddra_bresp                    : in std_logic_vector(1 downto 0);
      ddra_bid                      : in std_logic_vector(7 downto 0);

      ddra_arready                  : in std_logic;    
      ddra_arvalid                  : out std_logic;
      ddra_araddr                   : out std_logic_vector(63 downto 0);
      ddra_arid                     : out std_logic_vector(7 downto 0);
      ddra_arlen                    : out std_logic_vector(7 downto 0);
      ddra_arsize                   : out std_logic_vector(2 downto 0);
      ddra_arburst                  : out std_logic_vector(1 downto 0);
      ddra_arlock                   : out std_logic;
      ddra_arcache                  : out std_logic_vector(3 downto 0);
      ddra_arprot                   : out std_logic_vector(2 downto 0);
      ddra_arqos                    : out std_logic_vector(3 downto 0);

      ddra_rready                   : out std_logic;
      ddra_rvalid                   : in std_logic;
      ddra_rdata                    : in std_logic_vector(511 downto 0);
      ddra_rid                      : in std_logic_vector(7 downto 0);
      ddra_rresp                    : in std_logic_vector(1 downto 0);
      ddra_rlast                    : in std_logic;  

      --DDRB Memery Controller ports
      ddrb_awready                  : in std_logic;
      ddrb_awvalid                  : out std_logic;
      ddrb_awaddr                   : out std_logic_vector(63 downto 0);
      ddrb_awid                     : out std_logic_vector(7 downto 0);
      ddrb_awprot                   : out std_logic_vector(2 downto 0);
      ddrb_awlen                    : out std_logic_vector(7 downto 0);
      ddrb_awsize                   : out std_logic_vector(2 downto 0);
      ddrb_awburst                  : out std_logic_vector(1 downto 0);
      ddrb_awlock                   : out std_logic;
      ddrb_awcache                  : out std_logic_vector(3 downto 0);
      ddrb_awqos                    : out std_logic_vector(3 downto 0);

      ddrb_wready                   : in std_logic;
      ddrb_wvalid                   : out std_logic;
      ddrb_wdata                    : out std_logic_vector(511 downto 0);
      ddrb_wstrb                    : out std_logic_vector(63 downto 0);
      ddrb_wlast                    : out std_logic;

      ddrb_bready                   : out  std_logic;
      ddrb_bvalid                   : in std_logic;
      ddrb_bresp                    : in std_logic_vector(1 downto 0);
      ddrb_bid                      : in std_logic_vector(7 downto 0);

      ddrb_arready                  : in std_logic;    
      ddrb_arvalid                  : out std_logic;
      ddrb_araddr                   : out std_logic_vector(63 downto 0);
      ddrb_arid                     : out std_logic_vector(7 downto 0);
      ddrb_arlen                    : out std_logic_vector(7 downto 0);
      ddrb_arsize                   : out std_logic_vector(2 downto 0);
      ddrb_arburst                  : out std_logic_vector(1 downto 0);
      ddrb_arlock                   : out std_logic;
      ddrb_arcache                  : out std_logic_vector(3 downto 0);
      ddrb_arprot                   : out std_logic_vector(2 downto 0);
      ddrb_arqos                    : out std_logic_vector(3 downto 0);

      ddrb_rready                   : out std_logic;
      ddrb_rvalid                   : in std_logic;
      ddrb_rdata                    : in std_logic_vector(511 downto 0);
      ddrb_rid                      : in std_logic_vector(7 downto 0);
      ddrb_rresp                    : in std_logic_vector(1 downto 0);
      ddrb_rlast                    : in std_logic;  

      
      i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 625MHz
      i_dsp_clk_div2                : in std_logic;
      i_dsp_clk_div3                : in std_logic;
      i_dsp_clk625                  : in std_logic;
      i_dsp_clk625_lock             : in std_logic;

      i_clk525                      : in std_logic;
      --i_dsp_reset                   : in std_logic

      -- Controller Ports (to/from downstream Workers)
      i_ddra_clock                  : in  std_logic;
      i_ddra_reset                  : in std_logic; -- @suppress "Unused port: i_ddra_reset is not used in siriushdl.dbe_proto_top_iwave_demo_1_0(dbe_proto_top_iwave_demo_1_0_arch)"
      -- Controller Ports (to/from downstream Workers)
      i_ddrb_clock                  : in  std_logic;
      i_ddrb_reset                  : in std_logic -- @suppress "Unused port: i_ddrb_reset is not used in siriushdl.dbe_proto_top_iwave_demo_1_0(dbe_proto_top_iwave_demo_1_0_arch)"



  );
end entity dbe_proto_top_iwave_demo_1_0;

architecture dbe_proto_top_iwave_demo_1_0_arch of dbe_proto_top_iwave_demo_1_0 is

signal host_axi_busI_c_to_w             : t_axi_mm_full_c_to_w(awaddr(32 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(32 downto 0), arid(3 downto 0));
signal host_axi_busI_w_to_c             : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));

signal host_axi_busQ_c_to_w             : t_axi_mm_full_c_to_w(awaddr(32 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(32 downto 0), arid(3 downto 0));
signal host_axi_busQ_w_to_c             : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));



signal j204_status                      : std_logic_vector(31 downto 0);
signal j204_phy_data_ready              : slv_array(1 downto 0)(7 downto 0);
signal j204_phy_data                    : slv_array(1 downto 0)(255 downto 0);

-- These are from/to ports to decode axi structures/*  */

signal aximm_reset_synced               : std_logic;
signal pps_simulated                    : std_logic := '0';
-- AXI for 400G Ethernet MAC IP from dbe_proto_top to dbe_proto_top_eth
signal eth_ip_if_aximm_c_to_w           : t_axi_mm_lite32_c_to_w;
signal eth_ip_if_aximm_w_to_c           : t_axi_mm_lite32_w_to_c;


-- 400G Ethernet MAC 0
signal eth_mac_400g_0_if_clk_srst       : std_logic;
signal eth_mac_400G_0_avl_c_to_w        : t_avl_mm_c_to_w;
signal eth_mac_400G_0_avl_w_to_c        : t_avl_mm_w_to_c;
signal eth_mac_400g_0_sys_tx_mac_ready  : std_logic;
signal eth_mac_400g_0_seg_bus_rx_if     : seg_bus_if_record(
                                            data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                                            inframe(num_segs-1 downto 0),
                                            eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                          );
signal eth_mac_400g_0_seg_bus_rx_abort  : std_logic_vector(num_segs-1 downto 0);

signal eth_mac_400g_0_seg_bus_tx_if     : seg_bus_if_record(
                                            data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                                            inframe(num_segs-1 downto 0),
                                            eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                          );

-- 400G Ethernet MAC 1
signal eth_mac_400g_1_if_clk_srst       : std_logic;
signal eth_mac_400G_1_avl_c_to_w        : t_avl_mm_c_to_w;
signal eth_mac_400G_1_avl_w_to_c        : t_avl_mm_w_to_c;
signal eth_xcvrs_avl_c_to_w             : t_array_avl_mm_c_to_w(7 downto 0);
signal eth_xcvrs_avl_w_to_c             : t_array_avl_mm_w_to_c(7 downto 0);
signal eth_mac_400g_1_sys_tx_mac_ready  : std_logic;

signal eth_mac_400g_1_seg_bus_rx_if     : seg_bus_if_record(
                                            data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                                            inframe(num_segs-1 downto 0),
                                            eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                          );
signal eth_mac_400g_1_seg_bus_rx_abort  : std_logic_vector(num_segs-1 downto 0);

signal eth_mac_400g_1_seg_bus_tx_if     : seg_bus_if_record(
                                            data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                                            inframe(num_segs-1 downto 0),
                                            eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                          );

signal pps_counter : integer range 0 to (g_pps_clock_hz-1);
begin

pps_proc : process (i_j204_frame_clk)

begin
  if rising_edge(i_j204_frame_clk) then
    if pps_counter=3000 then -- these values are pretty arbitrary in hardware, but in simulation help us to get rising/fall edges early.
      pps_simulated <= '1';
    elsif pps_counter=3256 then
      pps_simulated <= '0';
    end if;
    if pps_counter=(g_pps_clock_hz-1) then
      pps_counter   <= 0;
    else
      pps_counter   <= pps_counter + 1;
    end if;
  end if;
end process pps_proc;



reset_dreg : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => true,
    g_width     => 1
  )
  port map(
    clk_i     => i_aximm_clk,
    rst_n_a_i => '0',
    d_i(0)    => i_aximm_reset,
    q_o(0)    => aximm_reset_synced
  );













j204_phy_data(0)(031 downto 000)  <= i_j204_datalane0;
j204_phy_data(0)(063 downto 032)  <= i_j204_datalane1;
j204_phy_data(0)(095 downto 064)  <= i_j204_datalane2;
j204_phy_data(0)(127 downto 096)  <= i_j204_datalane3;
j204_phy_data(0)(159 downto 128)  <= i_j204_datalane4;
j204_phy_data(0)(191 downto 160)  <= i_j204_datalane5;
j204_phy_data(0)(223 downto 192)  <= i_j204_datalane6;
j204_phy_data(0)(255 downto 224)  <= i_j204_datalane7;
j204_phy_data_ready(0)(0)         <= i_j204_phy_data_ready(0) and i_j204_datalane0_valid;
j204_phy_data_ready(0)(1)         <= i_j204_phy_data_ready(0) and i_j204_datalane1_valid;
j204_phy_data_ready(0)(2)         <= i_j204_phy_data_ready(0) and i_j204_datalane2_valid;
j204_phy_data_ready(0)(3)         <= i_j204_phy_data_ready(0) and i_j204_datalane3_valid;
j204_phy_data_ready(0)(4)         <= i_j204_phy_data_ready(0) and i_j204_datalane4_valid;
j204_phy_data_ready(0)(5)         <= i_j204_phy_data_ready(0) and i_j204_datalane5_valid;
j204_phy_data_ready(0)(6)         <= i_j204_phy_data_ready(0) and i_j204_datalane6_valid;
j204_phy_data_ready(0)(7)         <= i_j204_phy_data_ready(0) and i_j204_datalane7_valid;


j204_phy_data(1)(031 downto 000)  <= i_j204_datalane8;
j204_phy_data(1)(063 downto 032)  <= i_j204_datalane9;
j204_phy_data(1)(095 downto 064)  <= i_j204_datalane10;
j204_phy_data(1)(127 downto 096)  <= i_j204_datalane11;
j204_phy_data(1)(159 downto 128)  <= i_j204_datalane12;
j204_phy_data(1)(191 downto 160)  <= i_j204_datalane13;
j204_phy_data(1)(223 downto 192)  <= i_j204_datalane14;
j204_phy_data(1)(255 downto 224)  <= i_j204_datalane15;
j204_phy_data_ready(1)(0)         <= i_j204_phy_data_ready(1) and i_j204_datalane8_valid;
j204_phy_data_ready(1)(1)         <= i_j204_phy_data_ready(1) and i_j204_datalane9_valid;
j204_phy_data_ready(1)(2)         <= i_j204_phy_data_ready(1) and i_j204_datalane10_valid;
j204_phy_data_ready(1)(3)         <= i_j204_phy_data_ready(1) and i_j204_datalane11_valid;
j204_phy_data_ready(1)(4)         <= i_j204_phy_data_ready(1) and i_j204_datalane12_valid;
j204_phy_data_ready(1)(5)         <= i_j204_phy_data_ready(1) and i_j204_datalane13_valid;
j204_phy_data_ready(1)(6)         <= i_j204_phy_data_ready(1) and i_j204_datalane14_valid;
j204_phy_data_ready(1)(7)         <= i_j204_phy_data_ready(1) and i_j204_datalane15_valid;

j204_status(15 downto 0)          <= i_lane_lock_to_ref;
j204_status(31 downto 16)         <= i_lane_lock_to_data;

-- Eth MAC 0 Avalon break outs
o_eth_mac_400g_0_regs_address           <= std_logic_vector(eth_mac_400g_0_avl_c_to_w.address(15 downto 2));
o_eth_mac_400g_0_regs_writedata         <= eth_mac_400g_0_avl_c_to_w.writedata;
o_eth_mac_400g_0_regs_byteenable        <= eth_mac_400g_0_avl_c_to_w.byteenable;
o_eth_mac_400g_0_regs_read              <= eth_mac_400g_0_avl_c_to_w.avl_read;
o_eth_mac_400g_0_regs_write             <= eth_mac_400g_0_avl_c_to_w.avl_write;
eth_mac_400g_0_avl_w_to_c.readdata      <= i_eth_mac_400g_0_regs_readdata;
eth_mac_400g_0_avl_w_to_c.readdatavalid <= i_eth_mac_400g_0_regs_readdatavalid;
eth_mac_400g_0_avl_w_to_c.waitrequest   <= i_eth_mac_400g_0_regs_waitrequest;

-- Eth MAC 1 Avalon break outs
o_eth_mac_400g_1_regs_address           <= std_logic_vector(eth_mac_400g_1_avl_c_to_w.address(15 downto 2));
o_eth_mac_400g_1_regs_writedata         <= eth_mac_400g_1_avl_c_to_w.writedata;
o_eth_mac_400g_1_regs_byteenable        <= eth_mac_400g_1_avl_c_to_w.byteenable;
o_eth_mac_400g_1_regs_read              <= eth_mac_400g_1_avl_c_to_w.avl_read;
o_eth_mac_400g_1_regs_write             <= eth_mac_400g_1_avl_c_to_w.avl_write;
eth_mac_400g_1_avl_w_to_c.readdata      <= i_eth_mac_400g_1_regs_readdata;
eth_mac_400g_1_avl_w_to_c.readdatavalid <= i_eth_mac_400g_1_regs_readdatavalid;
eth_mac_400g_1_avl_w_to_c.waitrequest   <= i_eth_mac_400g_1_regs_waitrequest;

-- Eth XCVR 0 Avalon break outs
o_eth_xcvr_0_regs_address               <= std_logic_vector(eth_xcvrs_avl_c_to_w(0).address(19 downto 2));
o_eth_xcvr_0_regs_writedata             <= eth_xcvrs_avl_c_to_w(0).writedata;
o_eth_xcvr_0_regs_byteenable            <= eth_xcvrs_avl_c_to_w(0).byteenable;
o_eth_xcvr_0_regs_read                  <= eth_xcvrs_avl_c_to_w(0).avl_read;
o_eth_xcvr_0_regs_write                 <= eth_xcvrs_avl_c_to_w(0).avl_write;
eth_xcvrs_avl_w_to_c(0).readdata        <= i_eth_xcvr_0_regs_readdata;
eth_xcvrs_avl_w_to_c(0).readdatavalid   <= i_eth_xcvr_0_regs_readdatavalid;
eth_xcvrs_avl_w_to_c(0).waitrequest     <= i_eth_xcvr_0_regs_waitrequest;

-- Eth XCVR 1 Avalon break outs
o_eth_xcvr_1_regs_address               <= std_logic_vector(eth_xcvrs_avl_c_to_w(1).address(19 downto 2));
o_eth_xcvr_1_regs_writedata             <= eth_xcvrs_avl_c_to_w(1).writedata;
o_eth_xcvr_1_regs_byteenable            <= eth_xcvrs_avl_c_to_w(1).byteenable;
o_eth_xcvr_1_regs_read                  <= eth_xcvrs_avl_c_to_w(1).avl_read;
o_eth_xcvr_1_regs_write                 <= eth_xcvrs_avl_c_to_w(1).avl_write;
eth_xcvrs_avl_w_to_c(1).readdata        <= i_eth_xcvr_1_regs_readdata;
eth_xcvrs_avl_w_to_c(1).readdatavalid   <= i_eth_xcvr_1_regs_readdatavalid;
eth_xcvrs_avl_w_to_c(1).waitrequest     <= i_eth_xcvr_1_regs_waitrequest;

-- Eth XCVR 2 Avalon break outs
o_eth_xcvr_2_regs_address               <= std_logic_vector(eth_xcvrs_avl_c_to_w(2).address(19 downto 2));
o_eth_xcvr_2_regs_writedata             <= eth_xcvrs_avl_c_to_w(2).writedata;
o_eth_xcvr_2_regs_byteenable            <= eth_xcvrs_avl_c_to_w(2).byteenable;
o_eth_xcvr_2_regs_read                  <= eth_xcvrs_avl_c_to_w(2).avl_read;
o_eth_xcvr_2_regs_write                 <= eth_xcvrs_avl_c_to_w(2).avl_write;
eth_xcvrs_avl_w_to_c(2).readdata        <= i_eth_xcvr_2_regs_readdata;
eth_xcvrs_avl_w_to_c(2).readdatavalid   <= i_eth_xcvr_2_regs_readdatavalid;
eth_xcvrs_avl_w_to_c(2).waitrequest     <= i_eth_xcvr_2_regs_waitrequest;

-- Eth XCVR 3 Avalon break outs
o_eth_xcvr_3_regs_address               <= std_logic_vector(eth_xcvrs_avl_c_to_w(3).address(19 downto 2));
o_eth_xcvr_3_regs_writedata             <= eth_xcvrs_avl_c_to_w(3).writedata;
o_eth_xcvr_3_regs_byteenable            <= eth_xcvrs_avl_c_to_w(3).byteenable;
o_eth_xcvr_3_regs_read                  <= eth_xcvrs_avl_c_to_w(3).avl_read;
o_eth_xcvr_3_regs_write                 <= eth_xcvrs_avl_c_to_w(3).avl_write;
eth_xcvrs_avl_w_to_c(3).readdata        <= i_eth_xcvr_3_regs_readdata;
eth_xcvrs_avl_w_to_c(3).readdatavalid   <= i_eth_xcvr_3_regs_readdatavalid;
eth_xcvrs_avl_w_to_c(3).waitrequest     <= i_eth_xcvr_3_regs_waitrequest;

-- Eth XCVR 4 Avalon break outs
o_eth_xcvr_4_regs_address               <= std_logic_vector(eth_xcvrs_avl_c_to_w(4).address(19 downto 2));
o_eth_xcvr_4_regs_writedata             <= eth_xcvrs_avl_c_to_w(4).writedata;
o_eth_xcvr_4_regs_byteenable            <= eth_xcvrs_avl_c_to_w(4).byteenable;
o_eth_xcvr_4_regs_read                  <= eth_xcvrs_avl_c_to_w(4).avl_read;
o_eth_xcvr_4_regs_write                 <= eth_xcvrs_avl_c_to_w(4).avl_write;
eth_xcvrs_avl_w_to_c(4).readdata        <= i_eth_xcvr_4_regs_readdata;
eth_xcvrs_avl_w_to_c(4).readdatavalid   <= i_eth_xcvr_4_regs_readdatavalid;
eth_xcvrs_avl_w_to_c(4).waitrequest     <= i_eth_xcvr_4_regs_waitrequest;

-- Eth XCVR 5 Avalon break outs
o_eth_xcvr_5_regs_address               <= std_logic_vector(eth_xcvrs_avl_c_to_w(5).address(19 downto 2));
o_eth_xcvr_5_regs_writedata             <= eth_xcvrs_avl_c_to_w(5).writedata;
o_eth_xcvr_5_regs_byteenable            <= eth_xcvrs_avl_c_to_w(5).byteenable;
o_eth_xcvr_5_regs_read                  <= eth_xcvrs_avl_c_to_w(5).avl_read;
o_eth_xcvr_5_regs_write                 <= eth_xcvrs_avl_c_to_w(5).avl_write;
eth_xcvrs_avl_w_to_c(5).readdata        <= i_eth_xcvr_5_regs_readdata;
eth_xcvrs_avl_w_to_c(5).readdatavalid   <= i_eth_xcvr_5_regs_readdatavalid;
eth_xcvrs_avl_w_to_c(5).waitrequest     <= i_eth_xcvr_5_regs_waitrequest;

-- Eth XCVR 6 Avalon break outs
o_eth_xcvr_6_regs_address               <= std_logic_vector(eth_xcvrs_avl_c_to_w(6).address(19 downto 2));
o_eth_xcvr_6_regs_writedata             <= eth_xcvrs_avl_c_to_w(6).writedata;
o_eth_xcvr_6_regs_byteenable            <= eth_xcvrs_avl_c_to_w(6).byteenable;
o_eth_xcvr_6_regs_read                  <= eth_xcvrs_avl_c_to_w(6).avl_read;
o_eth_xcvr_6_regs_write                 <= eth_xcvrs_avl_c_to_w(6).avl_write;
eth_xcvrs_avl_w_to_c(6).readdata        <= i_eth_xcvr_6_regs_readdata;
eth_xcvrs_avl_w_to_c(6).readdatavalid   <= i_eth_xcvr_6_regs_readdatavalid;
eth_xcvrs_avl_w_to_c(6).waitrequest     <= i_eth_xcvr_6_regs_waitrequest;

-- Eth XCVR 7 Avalon break outs
o_eth_xcvr_7_regs_address               <= std_logic_vector(eth_xcvrs_avl_c_to_w(7).address(19 downto 2));
o_eth_xcvr_7_regs_writedata             <= eth_xcvrs_avl_c_to_w(7).writedata;
o_eth_xcvr_7_regs_byteenable            <= eth_xcvrs_avl_c_to_w(7).byteenable;
o_eth_xcvr_7_regs_read                  <= eth_xcvrs_avl_c_to_w(7).avl_read;
o_eth_xcvr_7_regs_write                 <= eth_xcvrs_avl_c_to_w(7).avl_write;
eth_xcvrs_avl_w_to_c(7).readdata        <= i_eth_xcvr_7_regs_readdata;
eth_xcvrs_avl_w_to_c(7).readdatavalid   <= i_eth_xcvr_7_regs_readdatavalid;
eth_xcvrs_avl_w_to_c(7).waitrequest     <= i_eth_xcvr_7_regs_waitrequest;


eth_wrapper : entity siriushdl.eth_ip_if_1_0
  port map(
    -------------------------------
    -- AXI
    -------------------------------
    i_aximm_clk                            => i_aximm_clk,
    i_aximm_reset                          => aximm_reset_synced,
    i_aximm_c_to_w                         => eth_ip_if_aximm_c_to_w,
    o_aximm_w_to_c                         => eth_ip_if_aximm_w_to_c,

    -------------------------------
    -- 400G Eth MAC 0 IP IF
    -------------------------------
    -- Clocks
    i_eth_mac_400g_0_if_clk                => i_eth_mac_400g_0_if_clk,

    -- Resets to IP (generated internally)
    o_eth_mac_400g_0_reconfig_reset        => o_eth_mac_400g_0_reconfig_reset,
    o_eth_mac_400g_0_arst_n                => o_eth_mac_400g_0_arst_n,
    o_eth_mac_400g_0_tx_arst_n             => o_eth_mac_400g_0_tx_arst_n,
    o_eth_mac_400g_0_rx_arst_n             => o_eth_mac_400g_0_rx_arst_n,

    -- Avalon Regs IF
    o_eth_mac_0_avl_c_to_w                 => eth_mac_400g_0_avl_c_to_w,
    i_eth_mac_0_avl_w_to_c                 => eth_mac_400g_0_avl_w_to_c,
                                              
    -- Status
    i_eth_mac_400g_0_rst_ack_n             => i_eth_mac_400g_0_rst_ack_n,
    i_eth_mac_400g_0_tx_rst_ack_n          => i_eth_mac_400g_0_tx_rst_ack_n,
    i_eth_mac_400g_0_rx_rst_ack_n          => i_eth_mac_400g_0_rx_rst_ack_n,
    i_eth_mac_400g_0_sys_pll_locked        => i_eth_mac_400g_0_sys_pll_locked,
    i_eth_mac_400g_0_cdr_lock              => i_eth_mac_400g_0_cdr_lock,
    i_eth_mac_400g_0_tx_pll_locked         => i_eth_mac_400g_0_tx_pll_locked,
    i_eth_mac_400g_0_tx_lanes_stable       => i_eth_mac_400g_0_tx_lanes_stable,
    i_eth_mac_400g_0_rx_pcs_ready          => i_eth_mac_400g_0_rx_pcs_ready,
    i_eth_mac_400g_0_rx_block_lock         => i_eth_mac_400g_0_rx_block_lock,
    i_eth_mac_400g_0_rx_am_lock            => i_eth_mac_400g_0_rx_am_lock,
    i_eth_mac_400g_0_rx_pcs_fully_aligned  => i_eth_mac_400g_0_rx_pcs_fully_aligned,
                                              
    -- TX Seg Bus (IP defined version) synchronous to eth_mac_400g_0_if_clk
    o_eth_mac_400g_0_tx_mac_data           => o_eth_mac_400g_0_tx_mac_data,
    o_eth_mac_400g_0_tx_mac_valid          => o_eth_mac_400g_0_tx_mac_valid,
    o_eth_mac_400g_0_tx_mac_inframe        => o_eth_mac_400g_0_tx_mac_inframe,
    o_eth_mac_400g_0_tx_mac_eop_empty      => o_eth_mac_400g_0_tx_mac_eop_empty,
    i_eth_mac_400g_0_tx_mac_ready          => i_eth_mac_400g_0_tx_mac_ready,
    o_eth_mac_400g_0_tx_mac_error          => o_eth_mac_400g_0_tx_mac_error,
    o_eth_mac_400g_0_tx_mac_skip_crc       => o_eth_mac_400g_0_tx_mac_skip_crc,
                                              
    -- RX Seg Bus (IP defined version) synchronous to eth_mac_400g_0_if_clk
    i_eth_mac_400g_0_rx_mac_data           => i_eth_mac_400g_0_rx_mac_data,
    i_eth_mac_400g_0_rx_mac_valid          => i_eth_mac_400g_0_rx_mac_valid,
    i_eth_mac_400g_0_rx_mac_inframe        => i_eth_mac_400g_0_rx_mac_inframe,
    i_eth_mac_400g_0_rx_mac_eop_empty      => i_eth_mac_400g_0_rx_mac_eop_empty,
    i_eth_mac_400g_0_rx_mac_fcs_error      => i_eth_mac_400g_0_rx_mac_fcs_error,
    i_eth_mac_400g_0_rx_mac_error          => i_eth_mac_400g_0_rx_mac_error,
    i_eth_mac_400g_0_rx_mac_status         => i_eth_mac_400g_0_rx_mac_status,

    -------------------------------
    -- 400G Eth MAC 0 System IF
    -------------------------------
    -- Resets to System blocks using MAC provided tx_clk
    o_eth_mac_400g_0_if_clk_srst           => eth_mac_400g_0_if_clk_srst,
                                             
    -- TX Seg Bus (system defined version) synchronous to eth_mac_400g_0_if_clk
    o_eth_mac_400g_0_tx_mac_ready          => eth_mac_400g_0_sys_tx_mac_ready,
    i_eth_mac_400g_0_seg_bus_tx_if         => eth_mac_400g_0_seg_bus_tx_if,
                                             
    -- RX Seg Bus (system defined version) synchronous to eth_mac_400g_0_if_clk
    o_eth_mac_400g_0_seg_bus_rx_if         => eth_mac_400g_0_seg_bus_rx_if,
    o_eth_mac_400g_0_seg_bus_rx_abort      => eth_mac_400g_0_seg_bus_rx_abort,
    
    -------------------------------
    -- 400G Eth MAC 1 IP IF
    -------------------------------
    -- Clocks
    i_eth_mac_400g_1_if_clk                => i_eth_mac_400g_1_if_clk,
                                              
    -- Resets to IP (generated internally)
    o_eth_mac_400g_1_reconfig_reset        => o_eth_mac_400g_1_reconfig_reset,
    o_eth_mac_400g_1_arst_n                => o_eth_mac_400g_1_arst_n,
    o_eth_mac_400g_1_tx_arst_n             => o_eth_mac_400g_1_tx_arst_n,
    o_eth_mac_400g_1_rx_arst_n             => o_eth_mac_400g_1_rx_arst_n,

    -- Avalon Regs IF
    o_eth_mac_1_avl_c_to_w                 => eth_mac_400g_1_avl_c_to_w,
    i_eth_mac_1_avl_w_to_c                 => eth_mac_400g_1_avl_w_to_c,
                                              
    -- Status
    i_eth_mac_400g_1_rst_ack_n             => i_eth_mac_400g_1_rst_ack_n,
    i_eth_mac_400g_1_tx_rst_ack_n          => i_eth_mac_400g_1_tx_rst_ack_n,
    i_eth_mac_400g_1_rx_rst_ack_n          => i_eth_mac_400g_1_rx_rst_ack_n,
    i_eth_mac_400g_1_sys_pll_locked        => i_eth_mac_400g_1_sys_pll_locked,
    i_eth_mac_400g_1_cdr_lock              => i_eth_mac_400g_1_cdr_lock,
    i_eth_mac_400g_1_tx_pll_locked         => i_eth_mac_400g_1_tx_pll_locked,
    i_eth_mac_400g_1_tx_lanes_stable       => i_eth_mac_400g_1_tx_lanes_stable,
    i_eth_mac_400g_1_rx_pcs_ready          => i_eth_mac_400g_1_rx_pcs_ready,
    i_eth_mac_400g_1_rx_block_lock         => i_eth_mac_400g_1_rx_block_lock,
    i_eth_mac_400g_1_rx_am_lock            => i_eth_mac_400g_1_rx_am_lock,
    i_eth_mac_400g_1_rx_pcs_fully_aligned  => i_eth_mac_400g_1_rx_pcs_fully_aligned,
                                              
    -- TX Seg Bus (IP defined version) synchronous to eth_mac_400g_1_if_clk
    o_eth_mac_400g_1_tx_mac_data           => o_eth_mac_400g_1_tx_mac_data,
    o_eth_mac_400g_1_tx_mac_valid          => o_eth_mac_400g_1_tx_mac_valid,
    o_eth_mac_400g_1_tx_mac_inframe        => o_eth_mac_400g_1_tx_mac_inframe,
    o_eth_mac_400g_1_tx_mac_eop_empty      => o_eth_mac_400g_1_tx_mac_eop_empty,
    i_eth_mac_400g_1_tx_mac_ready          => i_eth_mac_400g_1_tx_mac_ready,
    o_eth_mac_400g_1_tx_mac_error          => o_eth_mac_400g_1_tx_mac_error,
    o_eth_mac_400g_1_tx_mac_skip_crc       => o_eth_mac_400g_1_tx_mac_skip_crc,
                                              
    -- RX Seg Bus (IP defined version) synchronous to eth_mac_400g_1_if_clk
    i_eth_mac_400g_1_rx_mac_data           => i_eth_mac_400g_1_rx_mac_data,
    i_eth_mac_400g_1_rx_mac_valid          => i_eth_mac_400g_1_rx_mac_valid,
    i_eth_mac_400g_1_rx_mac_inframe        => i_eth_mac_400g_1_rx_mac_inframe,
    i_eth_mac_400g_1_rx_mac_eop_empty      => i_eth_mac_400g_1_rx_mac_eop_empty,
    i_eth_mac_400g_1_rx_mac_fcs_error      => i_eth_mac_400g_1_rx_mac_fcs_error,
    i_eth_mac_400g_1_rx_mac_error          => i_eth_mac_400g_1_rx_mac_error,
    i_eth_mac_400g_1_rx_mac_status         => i_eth_mac_400g_1_rx_mac_status,

    -------------------------------
    -- 400G Eth MAC 1 System IF
    -------------------------------
    -- Resets to System blocks using MAC provided tx_clk
    o_eth_mac_400g_1_if_clk_srst           => eth_mac_400g_1_if_clk_srst,
                                             
    -- TX Seg Bus (system defined version) synchronous to eth_mac_400g_1_if_clk
    o_eth_mac_400g_1_tx_mac_ready          => eth_mac_400g_1_sys_tx_mac_ready,
    i_eth_mac_400g_1_seg_bus_tx_if         => eth_mac_400g_1_seg_bus_tx_if,
                                             
    -- RX Seg Bus (system defined version) synchronous to eth_mac_400g_1_if_clk
    o_eth_mac_400g_1_seg_bus_rx_if         => eth_mac_400g_1_seg_bus_rx_if,
    o_eth_mac_400g_1_seg_bus_rx_abort      => eth_mac_400g_1_seg_bus_rx_abort,

    -------------------------------
    -- XCVR IP IF
    -------------------------------
    -- Avalon Regs IF
    o_xcvrs_avl_c_to_w                     => eth_xcvrs_avl_c_to_w,
    i_xcvrs_avl_w_to_c                     => eth_xcvrs_avl_w_to_c
    
  );

dbe_proto_inst : entity siriushdl.dbe_proto_top_1_0
  generic map(
    g_build_year          => g_build_year,
    g_build_month         => g_build_month,
    g_build_day           => g_build_day,
    g_build_hour          => g_build_hour,
    g_build_minute        => g_build_minute,
    g_build_second        => g_build_second,
    g_build_flags         => g_build_flags,
    g_build_major_version => g_build_major_version,
    g_build_minor_version => g_build_minor_version,
    g_build_patch_version => g_build_patch_version,
    g_build_git_hash      => g_build_git_hash,
    g_build_rom_filename  => g_build_rom_filename,
    g_is_xilinx           => false,
    g_nci_fft_size        => 8192,
    g_use_patented        => g_use_patented,
    g_modules_to_include  => g_modules_to_include,
    g_ddr_address_width   => 33
  )
  port map(
    i_pps_no_clock        => pps_simulated,
    i_dsp_pll_lock        => i_dsp_pll_lock,
    i_jesd_fpga_pll_lock  => i_jesd_fpga_pll_lock,
    i_sys_pll_lock        => i_sys_pll_lock,
    i_jesd_locked_to_ref(0)  => or(i_jesd_locked_to_ref(07 downto 00)),
    i_jesd_locked_to_ref(1)  => or(i_jesd_locked_to_ref(15 downto 08)),
    i_jesd_locked_to_data(0) => or(i_jesd_locked_to_data(07 downto 00)),
    i_jesd_locked_to_data(1) => or(i_jesd_locked_to_data(15 downto 08)),
    i_j204_phy_clk        => i_j204_phy_clk,
    i_j204_phy_data       => j204_phy_data,
    i_j204_phy_data_ready => j204_phy_data_ready,
    i_j204_status         => j204_status,
    o_j204_phy_reset      => o_j204_phy_reset,
    o_jesd_pllreset       => o_jesd_pllreset,
   
    i_sys_ref             => i_sys_ref,
    i_j204_frame_clk      => i_j204_frame_clk,
    i_aximm_clk           => i_aximm_clk,
    i_aximm_reset         => aximm_reset_synced,
    
    i_aximm_c_to_w.awvalid     => aximml_awvalid,
    i_aximm_c_to_w.awaddr      => x"00" & "0000" & unsigned(aximml_awaddr),
    i_aximm_c_to_w.awprot      => aximml_awprot,
    i_aximm_c_to_w.wvalid      => aximml_wvalid,
    i_aximm_c_to_w.wdata       => aximml_wdata,
    i_aximm_c_to_w.wstrb       => aximml_wstrb,
    i_aximm_c_to_w.bready      => aximml_bready,
    i_aximm_c_to_w.arvalid     => aximml_arvalid,
    i_aximm_c_to_w.araddr      => x"00" & "0000" & unsigned(aximml_araddr),
    i_aximm_c_to_w.arprot      => aximml_arprot,
    i_aximm_c_to_w.rready      => aximml_rready,
    o_aximm_w_to_c.awready     => aximml_awready,
    o_aximm_w_to_c.wready      => aximml_wready,
    o_aximm_w_to_c.bvalid      => aximml_bvalid,
    o_aximm_w_to_c.bresp       => aximml_bresp,
    o_aximm_w_to_c.arready     => aximml_arready,
    o_aximm_w_to_c.rvalid      => aximml_rvalid,
    o_aximm_w_to_c.rdata       => aximml_rdata,
    o_aximm_w_to_c.rresp       => aximml_rresp,


    i_dsp_clk             => i_dsp_clk,
    i_dsp_clk_div2        => i_dsp_clk_div2,
    i_dsp_clk_div3        => i_dsp_clk_div3,

    i_dsp_clk625          => i_dsp_clk625,
    i_dsp_clk625_lock     => i_dsp_clk625_lock,
    i_clk525              => i_clk525,

    --------------------
    -- All Eth MAC IP Regs
    --------------------
    o_eth_ip_if_aximm_c_to_w           => eth_ip_if_aximm_c_to_w,
    i_eth_ip_if_aximm_w_to_c           => eth_ip_if_aximm_w_to_c,

    --------------------
    -- 400G Eth MAC 0
    --------------------
    -- Clock/Reset
    i_eth_mac_400g_0_if_clk_pll_lock   => i_eth_mac_400g_0_tx_pll_locked,
    i_eth_mac_400g_0_if_clk            => i_eth_mac_400g_0_if_clk,
    i_eth_mac_400g_0_if_clk_srst       => eth_mac_400g_0_if_clk_srst,

    -- Seg Bus Interfaces
    i_eth_mac_400g_0_tx_mac_ready      => eth_mac_400g_0_sys_tx_mac_ready,
    o_eth_mac_400g_0_seg_bus_tx_if     => eth_mac_400g_0_seg_bus_tx_if,
    i_eth_mac_400g_0_seg_bus_rx_if     => eth_mac_400g_0_seg_bus_rx_if,
    i_eth_mac_400g_0_seg_bus_rx_abort  => eth_mac_400g_0_seg_bus_rx_abort,

    --------------------
    -- 400G Eth MAC 1
    --------------------
    -- Clock/Reset
    i_eth_mac_400g_1_if_clk_pll_lock   => i_eth_mac_400g_1_tx_pll_locked,
    i_eth_mac_400g_1_if_clk            => i_eth_mac_400g_1_if_clk,
    i_eth_mac_400g_1_if_clk_srst       => eth_mac_400g_1_if_clk_srst,

    -- Seg Bus Interfaces
    i_eth_mac_400g_1_tx_mac_ready      => eth_mac_400g_1_sys_tx_mac_ready,
    o_eth_mac_400g_1_seg_bus_tx_if     => eth_mac_400g_1_seg_bus_tx_if,
    i_eth_mac_400g_1_seg_bus_rx_if     => eth_mac_400g_1_seg_bus_rx_if,
    i_eth_mac_400g_1_seg_bus_rx_abort  => eth_mac_400g_1_seg_bus_rx_abort,

    i_ddra_clock                      => i_ddra_clock,
    o_ddra_c_to_w                     => host_axi_busI_c_to_w,
    i_ddra_w_to_c                     => host_axi_busI_w_to_c,
    i_ddrb_clock                      => i_ddrb_clock,
    o_ddrb_c_to_w                     => host_axi_busQ_c_to_w,
    i_ddrb_w_to_c                     => host_axi_busQ_w_to_c
  );


ddra_araddr                           <= std_logic_vector(resize(host_axi_busI_c_to_w.araddr,64));
ddra_arburst                          <= host_axi_busI_c_to_w.arburst;
ddra_arcache                          <= host_axi_busI_c_to_w.arcache;
ddra_arid                             <= std_logic_vector(resize(host_axi_busI_c_to_w.arid,8));
ddra_arlen                            <= std_logic_vector(host_axi_busI_c_to_w.arlen);
ddra_arlock                           <= host_axi_busI_c_to_w.arlock;
ddra_arprot                           <= host_axi_busI_c_to_w.arprot;
ddra_arqos                            <= host_axi_busI_c_to_w.arqos;
ddra_arsize                           <= std_logic_vector(host_axi_busI_c_to_w.arsize);
ddra_arvalid                          <= host_axi_busI_c_to_w.arvalid;

ddra_awaddr                           <= std_logic_vector(resize(host_axi_busI_c_to_w.awaddr,64));
ddra_awburst                          <= host_axi_busI_c_to_w.awburst;
ddra_awcache                          <= host_axi_busI_c_to_w.awcache;
ddra_awid                             <= std_logic_vector(resize(host_axi_busI_c_to_w.awid,8));
ddra_awlen                            <= std_logic_vector(host_axi_busI_c_to_w.awlen);
ddra_awlock                           <= host_axi_busI_c_to_w.awlock;
ddra_awprot                           <= host_axi_busI_c_to_w.awprot;
ddra_awqos                            <= host_axi_busI_c_to_w.awqos;
ddra_awsize                           <= std_logic_vector(host_axi_busI_c_to_w.awsize);
ddra_awvalid                          <= host_axi_busI_c_to_w.awvalid;

ddra_wdata                            <= host_axi_busI_c_to_w.wdata;
ddra_wvalid                           <= host_axi_busI_c_to_w.wvalid;
ddra_wstrb                            <= host_axi_busI_c_to_w.wstrb;
ddra_wlast                            <= host_axi_busI_c_to_w.wlast;
ddra_bready                           <= host_axi_busI_c_to_w.bready;
ddra_rready                           <= host_axi_busI_c_to_w.rready;

host_axi_busI_w_to_c.awready          <= ddra_awready;
host_axi_busI_w_to_c.wready           <= ddra_wready;
host_axi_busI_w_to_c.bvalid           <= ddra_bvalid;
host_axi_busI_w_to_c.bresp            <= ddra_bresp;
host_axi_busI_w_to_c.bid              <= unsigned(ddra_bid(3 downto 0));  
host_axi_busI_w_to_c.arready          <= ddra_arready;
host_axi_busI_w_to_c.rvalid           <= ddra_rvalid;
host_axi_busI_w_to_c.rdata            <= ddra_rdata;
host_axi_busI_w_to_c.rid              <= unsigned(ddra_rid(3 downto 0));   
host_axi_busI_w_to_c.rresp            <= ddra_rresp;
host_axi_busI_w_to_c.rlast            <= ddra_rlast;

ddrb_araddr                           <= std_logic_vector(resize(host_axi_busQ_c_to_w.araddr,64));
ddrb_arburst                          <= host_axi_busQ_c_to_w.arburst;
ddrb_arcache                          <= host_axi_busQ_c_to_w.arcache;
ddrb_arid                             <= std_logic_vector(resize(host_axi_busQ_c_to_w.arid,8));
ddrb_arlen                            <= std_logic_vector(host_axi_busQ_c_to_w.arlen);
ddrb_arlock                           <= host_axi_busQ_c_to_w.arlock;
ddrb_arprot                           <= host_axi_busQ_c_to_w.arprot;
ddrb_arqos                            <= host_axi_busQ_c_to_w.arqos;
ddrb_arsize                           <= std_logic_vector(host_axi_busQ_c_to_w.arsize);
ddrb_arvalid                          <= host_axi_busQ_c_to_w.arvalid;
ddrb_awaddr                           <= std_logic_vector(resize(host_axi_busQ_c_to_w.awaddr,64));
ddrb_awburst                          <= host_axi_busQ_c_to_w.awburst;
ddrb_awcache                          <= host_axi_busQ_c_to_w.awcache;
ddrb_awid                             <= std_logic_vector(resize(host_axi_busQ_c_to_w.awid,8));
ddrb_awlen                            <= std_logic_vector(host_axi_busQ_c_to_w.awlen);
ddrb_awlock                           <= host_axi_busQ_c_to_w.awlock;
ddrb_awprot                           <= host_axi_busQ_c_to_w.awprot;
ddrb_awqos                            <= host_axi_busQ_c_to_w.awqos;
ddrb_awsize                           <= std_logic_vector(host_axi_busQ_c_to_w.awsize);
ddrb_awvalid                          <= host_axi_busQ_c_to_w.awvalid;
ddrb_wdata                            <= host_axi_busQ_c_to_w.wdata;
ddrb_wvalid                           <= host_axi_busQ_c_to_w.wvalid;
ddrb_wstrb                            <= host_axi_busQ_c_to_w.wstrb;
ddrb_wlast                            <= host_axi_busQ_c_to_w.wlast;
ddrb_bready                           <= host_axi_busQ_c_to_w.bready;
ddrb_rready                           <= host_axi_busQ_c_to_w.rready;

host_axi_busQ_w_to_c.awready          <= ddrb_awready;
host_axi_busQ_w_to_c.wready           <= ddrb_wready;
host_axi_busQ_w_to_c.bvalid           <= ddrb_bvalid;
host_axi_busQ_w_to_c.bresp            <= ddrb_bresp;
host_axi_busQ_w_to_c.bid              <= unsigned(ddrb_bid(3 downto 0));  
host_axi_busQ_w_to_c.arready          <= ddrb_arready;
host_axi_busQ_w_to_c.rvalid           <= ddrb_rvalid;
host_axi_busQ_w_to_c.rdata            <= ddrb_rdata;
host_axi_busQ_w_to_c.rid              <= unsigned(ddrb_rid(3 downto 0));   
host_axi_busQ_w_to_c.rresp            <= ddrb_rresp;
host_axi_busQ_w_to_c.rlast            <= ddrb_rlast;


end architecture dbe_proto_top_iwave_demo_1_0_arch;
