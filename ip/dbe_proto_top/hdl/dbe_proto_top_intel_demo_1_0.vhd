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
-- Copyright NRAO 7/9/2024
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity dbe_proto_top_intel_demo_1_0 is
  generic (     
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
      g_build_rom_filename          : string
      
  );
  port(
      -- no defined clock for pps
      --i_pps_no_clock                : in std_logic;
      i_sys_ref                     : in std_logic;
      i_dsp_pll_lock                : in std_logic;
      i_jesd_fpga_pll_lock          : in std_logic;
      i_sys_pll_lock                : in std_logic;
      i_jesd_locked_to_ref          : in std_logic;
      i_jesd_locked_to_data         : in std_logic;
      -- i_j204_rx_clk clock domain!
      i_j204_phy_clk                : in  std_logic;             -- J204 Receiver clock from GTX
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
      i_j204_phy_data_ready         : in std_logic;
      i_lane_lock_to_ref            : in std_logic_vector(15 downto 0);
      i_lane_lock_to_data           : in std_logic_vector(15 downto 0);                 
      o_j204_phy_reset              : out std_logic;

      i_j204_frame_clk              : in std_logic;              -- From local PLL, but should be same frequency as i_j204_rx_clk
      

      i_aximm_clk                   : in    std_logic;
      i_aximm_reset                 : in    std_logic; -- positive asserted reset!
      o_jesd_pllreset               : out std_logic;
      


      aximml_awvalid                : in    std_logic;
      aximml_awready                : out   std_logic;
      aximml_awaddr                 : in    std_logic_vector(19 downto 0);
      aximml_awprot                 : in    std_logic_vector(2 downto 0);
      aximml_wvalid                 : in    std_logic;
      aximml_wready                 : out   std_logic;
      aximml_wdata                  : in    std_logic_vector(31 downto 0);
      aximml_wstrb                  : in    std_logic_vector(3 downto 0);
      aximml_bvalid                 : out   std_logic;
      aximml_bready                 : in    std_logic;
      aximml_bresp                  : out   std_logic_vector(1 downto 0);
      aximml_arvalid                : in    std_logic;
      aximml_arready                : out   std_logic;
      aximml_araddr                 : in    std_logic_vector(19 downto 0);
      aximml_arprot                 : in    std_logic_vector(2 downto 0);
      aximml_rvalid                 : out   std_logic;
      aximml_rready                 : in    std_logic;
      aximml_rdata                  : out   std_logic_vector(31 downto 0);
      aximml_rresp                  : out   std_logic_vector(1 downto 0);


      -- Host access port over AXIMM full to ARM processor (on aximml clock!)
      
      aximmf_awready                : out std_logic;
      aximmf_awvalid                : in std_logic;
      aximmf_awaddr                 : in std_logic_vector(27 downto 0);
      aximmf_awid                   : in std_logic_vector(7 downto 0);
      aximmf_awprot                 : in std_logic_vector(2 downto 0);
      aximmf_awlen                  : in std_logic_vector(7 downto 0);
      aximmf_awsize                 : in std_logic_vector(2 downto 0);
      aximmf_awburst                : in std_logic_vector(1 downto 0);
      aximmf_awlock                 : in std_logic;
      aximmf_awcache                : in std_logic_vector(3 downto 0);
      aximmf_awqos                  : in std_logic_vector(3 downto 0);

      aximmf_wready                 : out std_logic;
      aximmf_wvalid                 : in std_logic;
      aximmf_wdata                  : in std_logic_vector(127 downto 0);
      aximmf_wstrb                  : in std_logic_vector(15 downto 0);
      aximmf_wlast                  : in std_logic;

      aximmf_bready                 : in  std_logic;
      aximmf_bvalid                 : out std_logic;
      aximmf_bresp                  : out std_logic_vector(1 downto 0);
      aximmf_bid                    : out std_logic_vector(7 downto 0);

      aximmf_arready                : out std_logic;    
      aximmf_arvalid                : in std_logic;
      aximmf_araddr                 : in std_logic_vector(27 downto 0);
      aximmf_arid                   : in std_logic_vector(7 downto 0);
      aximmf_arlen                  : in std_logic_vector(7 downto 0);
      aximmf_arsize                 : in std_logic_vector(2 downto 0);
      aximmf_arburst                : in std_logic_vector(1 downto 0);
      aximmf_arlock                 : in std_logic;
      aximmf_arcache                : in std_logic_vector(3 downto 0);
      aximmf_arprot                 : in std_logic_vector(2 downto 0);
      aximmf_arqos                  : in std_logic_vector(3 downto 0);

      aximmf_rready                 : in std_logic;
      aximmf_rvalid                 : out std_logic;
      aximmf_rdata                  : out std_logic_vector(127 downto 0);
      aximmf_rid                    : out std_logic_vector(7 downto 0);
      aximmf_rresp                  : out std_logic_vector(1 downto 0);
      aximmf_rlast                  : out std_logic;      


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


      
      i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 625MHz
      i_dsp_clk_div2                : in std_logic;
      i_dsp_clk_div3                : in std_logic;
      --i_dsp_reset                   : in std_logic

      -- Controller Ports (to/from downstream Workers)
      i_ddra_clock                  : in  std_logic;
      i_ddra_reset                  : in std_logic



  );
end entity dbe_proto_top_intel_demo_1_0;

architecture dbe_proto_top_intel_demo_1_0_arch of dbe_proto_top_intel_demo_1_0 is

signal host_axi_busI_c_to_w             : t_axi_mm_full_c_to_w(awaddr(32 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(32 downto 0), arid(3 downto 0));
signal host_axi_busI_w_to_c             : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));

signal host_axi_busQ_c_to_w             : t_axi_mm_full_c_to_w(awaddr(32 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(32 downto 0), arid(3 downto 0));
signal host_axi_busQ_w_to_c             : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));


signal host64_axi_busI_c_to_w           : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal host64_axi_busI_w_to_c           : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));

signal host64_axi_busQ_c_to_w           : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal host64_axi_busQ_w_to_c           : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));


signal j204_status                      : std_logic_vector(31 downto 0);
signal j204_phy_data_ready              : slv_array(1 downto 0)(7 downto 0);
signal j204_phy_data                    : slv_array(1 downto 0)(255 downto 0);

-- These are from/to ports to decode axi structures/*  */
signal ddr_aximm_c_to_w                 : t_axi_mm_full_c_to_w(awaddr(63 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(63 downto 0), arid(3 downto 0));
signal ddr_aximm_w_to_c                 : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));
signal aximm_reset_synced               : std_logic;
signal pps_simulated                    : std_logic;
begin

pps_proc : process (i_aximm_clk)
variable pps_counter : integer range 0 to 99999999;
begin
  if rising_edge(i_aximm_clk) then
    if pps_counter=0 then
      pps_simulated <= '1';
    elsif pps_counter=10000 then
      pps_simulated <= '0';
    end if;
    if pps_counter=99999999 then
      pps_counter := 0;
    else
      pps_counter := pps_counter + 1;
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


ddr_aximm_w_to_c.awready                <= ddra_awready;
ddra_awvalid                            <= ddr_aximm_c_to_w.awvalid; 
ddra_awaddr                             <= std_logic_vector(ddr_aximm_c_to_w.awaddr);
ddra_awid                               <= "0000" & std_logic_vector(ddr_aximm_c_to_w.awid);
ddra_awprot                             <= ddr_aximm_c_to_w.awprot;
ddra_awlen                              <= std_logic_vector(ddr_aximm_c_to_w.awlen);
ddra_awsize                             <= std_logic_vector(ddr_aximm_c_to_w.awsize);
ddra_awburst                            <= ddr_aximm_c_to_w.awburst;
ddra_awlock                             <= ddr_aximm_c_to_w.awlock;
ddra_awcache                            <= ddr_aximm_c_to_w.awcache;
ddra_awqos                              <= ddr_aximm_c_to_w.awqos;
ddr_aximm_w_to_c.wready                 <= ddra_wready;
ddra_wvalid                             <= ddr_aximm_c_to_w.wvalid;
ddra_wdata                              <= ddr_aximm_c_to_w.wdata;  
ddra_wstrb                              <= ddr_aximm_c_to_w.wstrb;
ddra_wlast                              <= ddr_aximm_c_to_w.wlast;
ddra_bready                             <= ddr_aximm_c_to_w.bready;
ddr_aximm_w_to_c.bvalid                 <= ddra_bvalid;
ddr_aximm_w_to_c.bresp                  <= ddra_bresp;
ddr_aximm_w_to_c.bid                    <= unsigned(ddra_bid(3 downto 0));    
ddr_aximm_w_to_c.arready                <= ddra_arready;
ddra_arvalid                            <= ddr_aximm_c_to_w.arvalid;
ddra_araddr                             <= std_logic_vector(ddr_aximm_c_to_w.araddr); 
ddra_arid                               <= "0000" & std_logic_vector(ddr_aximm_c_to_w.arid);
ddra_arlen                              <= std_logic_vector(ddr_aximm_c_to_w.arlen);
ddra_arsize                             <= std_logic_vector(ddr_aximm_c_to_w.arsize);
ddra_arburst                            <= ddr_aximm_c_to_w.arburst;
ddra_arlock                             <= ddr_aximm_c_to_w.arlock;
ddra_arcache                            <= ddr_aximm_c_to_w.arcache;
ddra_arprot                             <= ddr_aximm_c_to_w.arprot;
ddra_arqos                              <= ddr_aximm_c_to_w.arqos;
ddra_rready                             <= ddr_aximm_c_to_w.rready;       
ddr_aximm_w_to_c.rvalid                 <= ddra_rvalid; 
ddr_aximm_w_to_c.rdata                  <= ddra_rdata;  
ddr_aximm_w_to_c.rid                    <= unsigned(ddra_rid(3 downto 0));    
ddr_aximm_w_to_c.rresp                  <= ddra_rresp;  
ddr_aximm_w_to_c.rlast                  <= ddra_rlast;  










j204_phy_data(0)(031 downto 000)  <= i_j204_datalane0;
j204_phy_data(0)(063 downto 032)  <= i_j204_datalane1;
j204_phy_data(0)(095 downto 064)  <= i_j204_datalane2;
j204_phy_data(0)(127 downto 096)  <= i_j204_datalane3;
j204_phy_data(0)(159 downto 128)  <= i_j204_datalane4;
j204_phy_data(0)(191 downto 160)  <= i_j204_datalane5;
j204_phy_data(0)(223 downto 192)  <= i_j204_datalane6;
j204_phy_data(0)(255 downto 224)  <= i_j204_datalane7;
j204_phy_data_ready(0)(0)         <= i_j204_phy_data_ready and i_j204_datalane0_valid;
j204_phy_data_ready(0)(1)         <= i_j204_phy_data_ready and i_j204_datalane1_valid;
j204_phy_data_ready(0)(2)         <= i_j204_phy_data_ready and i_j204_datalane2_valid;
j204_phy_data_ready(0)(3)         <= i_j204_phy_data_ready and i_j204_datalane3_valid;
j204_phy_data_ready(0)(4)         <= i_j204_phy_data_ready and i_j204_datalane4_valid;
j204_phy_data_ready(0)(5)         <= i_j204_phy_data_ready and i_j204_datalane5_valid;
j204_phy_data_ready(0)(6)         <= i_j204_phy_data_ready and i_j204_datalane6_valid;
j204_phy_data_ready(0)(7)         <= i_j204_phy_data_ready and i_j204_datalane7_valid;


j204_phy_data(1)(031 downto 000)  <= i_j204_datalane8;
j204_phy_data(1)(063 downto 032)  <= i_j204_datalane9;
j204_phy_data(1)(095 downto 064)  <= i_j204_datalane10;
j204_phy_data(1)(127 downto 096)  <= i_j204_datalane11;
j204_phy_data(1)(159 downto 128)  <= i_j204_datalane12;
j204_phy_data(1)(191 downto 160)  <= i_j204_datalane13;
j204_phy_data(1)(223 downto 192)  <= i_j204_datalane14;
j204_phy_data(1)(255 downto 224)  <= i_j204_datalane15;
j204_phy_data_ready(1)(0)         <= i_j204_phy_data_ready and i_j204_datalane8_valid;
j204_phy_data_ready(1)(1)         <= i_j204_phy_data_ready and i_j204_datalane9_valid;
j204_phy_data_ready(1)(2)         <= i_j204_phy_data_ready and i_j204_datalane10_valid;
j204_phy_data_ready(1)(3)         <= i_j204_phy_data_ready and i_j204_datalane11_valid;
j204_phy_data_ready(1)(4)         <= i_j204_phy_data_ready and i_j204_datalane12_valid;
j204_phy_data_ready(1)(5)         <= i_j204_phy_data_ready and i_j204_datalane13_valid;
j204_phy_data_ready(1)(6)         <= i_j204_phy_data_ready and i_j204_datalane14_valid;
j204_phy_data_ready(1)(7)         <= i_j204_phy_data_ready and i_j204_datalane15_valid;

j204_status(15 downto 0)          <= i_lane_lock_to_ref;
j204_status(31 downto 16)         <= i_lane_lock_to_data;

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
    g_fft_size            => 8192,
    g_ddr_address_width   => 33
  )
  port map(
    i_pps_no_clock        => pps_simulated,
    i_dsp_pll_lock        => i_dsp_pll_lock,
    i_jesd_fpga_pll_lock  => i_jesd_fpga_pll_lock,
    i_sys_pll_lock        => i_sys_pll_lock,
    i_jesd_locked_to_ref  => i_jesd_locked_to_ref,
    i_jesd_locked_to_data => i_jesd_locked_to_data,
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
    i_aximm_c_to_w.awaddr      => x"000" & unsigned(aximml_awaddr),
    i_aximm_c_to_w.awprot      => aximml_awprot,
    i_aximm_c_to_w.wvalid      => aximml_wvalid,
    i_aximm_c_to_w.wdata       => aximml_wdata,
    i_aximm_c_to_w.wstrb       => aximml_wstrb,
    i_aximm_c_to_w.bready      => aximml_bready,
    i_aximm_c_to_w.arvalid     => aximml_arvalid,
    i_aximm_c_to_w.araddr      => x"000" & unsigned(aximml_araddr),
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

    i_aximmf_c_to_w.awvalid     => aximmf_awvalid,
    i_aximmf_c_to_w.awaddr      => "0000" & unsigned(aximmf_awaddr),
    i_aximmf_c_to_w.awid        => unsigned(aximmf_awid(3 downto 0)),
    i_aximmf_c_to_w.awlen       => unsigned(aximmf_awlen),
    i_aximmf_c_to_w.awsize      => unsigned(aximmf_awsize),
    i_aximmf_c_to_w.awburst     => aximmf_awburst,
    i_aximmf_c_to_w.awlock      => aximmf_awlock,
    i_aximmf_c_to_w.awcache     => aximmf_awcache,
    i_aximmf_c_to_w.awprot      => aximmf_awprot,
    i_aximmf_c_to_w.awqos       => aximmf_awqos,

    i_aximmf_c_to_w.wvalid      => aximmf_wvalid,
    i_aximmf_c_to_w.wdata       => aximmf_wdata,
    i_aximmf_c_to_w.wstrb       => aximmf_wstrb,
    i_aximmf_c_to_w.wlast       => aximmf_wlast,

    i_aximmf_c_to_w.bready      => aximmf_bready,

    i_aximmf_c_to_w.arvalid     => aximmf_arvalid,
    i_aximmf_c_to_w.araddr      => "0000" & unsigned(aximmf_araddr),
    i_aximmf_c_to_w.arid        => unsigned(aximmf_arid(3 downto 0)),
    i_aximmf_c_to_w.arlen       => unsigned(aximmf_arlen),
    i_aximmf_c_to_w.arsize      => unsigned(aximmf_arsize),
    i_aximmf_c_to_w.arburst     => aximmf_arburst,
    i_aximmf_c_to_w.arlock      => aximmf_arlock,
    i_aximmf_c_to_w.arcache     => aximmf_arcache,
    i_aximmf_c_to_w.arprot      => aximmf_arprot,
    i_aximmf_c_to_w.arqos       => aximmf_arqos,

    i_aximmf_c_to_w.rready      => aximmf_rready,

    o_aximmf_w_to_c.awready     => aximmf_awready,
    o_aximmf_w_to_c.wready      => aximmf_wready,
    o_aximmf_w_to_c.bvalid      => aximmf_bvalid,
    o_aximmf_w_to_c.bresp       => aximmf_bresp,
    std_logic_vector(o_aximmf_w_to_c.bid) => aximmf_bid(3 downto 0),
    o_aximmf_w_to_c.arready     => aximmf_arready,
    o_aximmf_w_to_c.rvalid      => aximmf_rvalid,
    o_aximmf_w_to_c.rdata       => aximmf_rdata,
    std_logic_vector(o_aximmf_w_to_c.rid) => aximmf_rid(3 downto 0),
    o_aximmf_w_to_c.rresp       => aximmf_rresp,
    o_aximmf_w_to_c.rlast       => aximmf_rlast,


    i_dsp_clk             => i_dsp_clk,
    i_dsp_clk_div2        => i_dsp_clk_div2,
    i_dsp_clk_div3        => i_dsp_clk_div3,

    i_ddra_clock          => i_ddra_clock,
    o_ddra_c_to_w         => host_axi_busI_c_to_w,
    i_ddra_w_to_c         => host_axi_busI_w_to_c,
    i_ddrb_clock          => i_ddra_clock,
    o_ddrb_c_to_w         => host_axi_busQ_c_to_w,
    i_ddrb_w_to_c         => host_axi_busQ_w_to_c
  );
aximmf_bid(7 downto 4) <= "0000";
aximmf_rid(7 downto 4) <= "0000";
-- Now we need to extend the 24-bit address using the programmed address to implement banking
host64_axi_busI_c_to_w.araddr         <= x"0000000" & "000" & host_axi_busI_c_to_w.araddr(32 downto 0);
host64_axi_busI_c_to_w.arburst        <= host_axi_busI_c_to_w.arburst;
host64_axi_busI_c_to_w.arcache        <= host_axi_busI_c_to_w.arcache;
host64_axi_busI_c_to_w.arid           <= host_axi_busI_c_to_w.arid;
host64_axi_busI_c_to_w.arlen          <= host_axi_busI_c_to_w.arlen;
host64_axi_busI_c_to_w.arlock         <= host_axi_busI_c_to_w.arlock;
host64_axi_busI_c_to_w.arprot         <= host_axi_busI_c_to_w.arprot;
host64_axi_busI_c_to_w.arqos          <= host_axi_busI_c_to_w.arqos;
host64_axi_busI_c_to_w.arsize         <= host_axi_busI_c_to_w.arsize;
host64_axi_busI_c_to_w.arvalid        <= host_axi_busI_c_to_w.arvalid;

host64_axi_busI_c_to_w.awaddr         <= x"0000000" & "000" & host_axi_busI_c_to_w.awaddr(32 downto 0);
host64_axi_busI_c_to_w.awburst        <= host_axi_busI_c_to_w.awburst;
host64_axi_busI_c_to_w.awcache        <= host_axi_busI_c_to_w.awcache;
host64_axi_busI_c_to_w.awid           <= host_axi_busI_c_to_w.awid;
host64_axi_busI_c_to_w.awlen          <= host_axi_busI_c_to_w.awlen;
host64_axi_busI_c_to_w.awlock         <= host_axi_busI_c_to_w.awlock;
host64_axi_busI_c_to_w.awprot         <= host_axi_busI_c_to_w.awprot;
host64_axi_busI_c_to_w.awqos          <= host_axi_busI_c_to_w.awqos;
host64_axi_busI_c_to_w.awsize         <= host_axi_busI_c_to_w.awsize;
host64_axi_busI_c_to_w.awvalid        <= host_axi_busI_c_to_w.awvalid;

host64_axi_busI_c_to_w.wdata          <= host_axi_busI_c_to_w.wdata;
host64_axi_busI_c_to_w.wvalid         <= host_axi_busI_c_to_w.wvalid;
host64_axi_busI_c_to_w.wstrb          <= host_axi_busI_c_to_w.wstrb;
host64_axi_busI_c_to_w.wlast          <= host_axi_busI_c_to_w.wlast;
host64_axi_busI_c_to_w.bready         <= host_axi_busI_c_to_w.bready;
host64_axi_busI_c_to_w.rready         <= host_axi_busI_c_to_w.rready;

host_axi_busI_w_to_c.awready          <= host64_axi_busI_w_to_c.awready;
host_axi_busI_w_to_c.wready           <= host64_axi_busI_w_to_c.wready;
host_axi_busI_w_to_c.bvalid           <= host64_axi_busI_w_to_c.bvalid;
host_axi_busI_w_to_c.bresp            <= host64_axi_busI_w_to_c.bresp;
host_axi_busI_w_to_c.bid              <= host64_axi_busI_w_to_c.bid;
host_axi_busI_w_to_c.arready          <= host64_axi_busI_w_to_c.arready;
host_axi_busI_w_to_c.rvalid           <= host64_axi_busI_w_to_c.rvalid;
host_axi_busI_w_to_c.rdata            <= host64_axi_busI_w_to_c.rdata;
host_axi_busI_w_to_c.rid              <= host64_axi_busI_w_to_c.rid;
host_axi_busI_w_to_c.rresp            <= host64_axi_busI_w_to_c.rresp;
host_axi_busI_w_to_c.rlast            <= host64_axi_busI_w_to_c.rlast;


host64_axi_busQ_c_to_w.araddr         <= x"0000000" & "000" &  host_axi_busQ_c_to_w.araddr(32 downto 0);
host64_axi_busQ_c_to_w.arburst        <= host_axi_busQ_c_to_w.arburst;
host64_axi_busQ_c_to_w.arcache        <= host_axi_busQ_c_to_w.arcache;
host64_axi_busQ_c_to_w.arid           <= host_axi_busQ_c_to_w.arid;
host64_axi_busQ_c_to_w.arlen          <= host_axi_busQ_c_to_w.arlen;
host64_axi_busQ_c_to_w.arlock         <= host_axi_busQ_c_to_w.arlock;
host64_axi_busQ_c_to_w.arprot         <= host_axi_busQ_c_to_w.arprot;
host64_axi_busQ_c_to_w.arqos          <= host_axi_busQ_c_to_w.arqos;
host64_axi_busQ_c_to_w.arsize         <= host_axi_busQ_c_to_w.arsize;
host64_axi_busQ_c_to_w.arvalid        <= host_axi_busQ_c_to_w.arvalid;
host64_axi_busQ_c_to_w.awaddr         <= x"0000000" & "000" &  host_axi_busQ_c_to_w.awaddr(32 downto 0);
host64_axi_busQ_c_to_w.awburst        <= host_axi_busQ_c_to_w.awburst;
host64_axi_busQ_c_to_w.awcache        <= host_axi_busQ_c_to_w.awcache;
host64_axi_busQ_c_to_w.awid           <= host_axi_busQ_c_to_w.awid;
host64_axi_busQ_c_to_w.awlen          <= host_axi_busQ_c_to_w.awlen;
host64_axi_busQ_c_to_w.awlock         <= host_axi_busQ_c_to_w.awlock;
host64_axi_busQ_c_to_w.awprot         <= host_axi_busQ_c_to_w.awprot;
host64_axi_busQ_c_to_w.awqos          <= host_axi_busQ_c_to_w.awqos;
host64_axi_busQ_c_to_w.awsize         <= host_axi_busQ_c_to_w.awsize;
host64_axi_busQ_c_to_w.awvalid        <= host_axi_busQ_c_to_w.awvalid;
host64_axi_busQ_c_to_w.wdata          <= host_axi_busQ_c_to_w.wdata;
host64_axi_busQ_c_to_w.wvalid         <= host_axi_busQ_c_to_w.wvalid;
host64_axi_busQ_c_to_w.wstrb          <= host_axi_busQ_c_to_w.wstrb;
host64_axi_busQ_c_to_w.wlast          <= host_axi_busQ_c_to_w.wlast;
host64_axi_busQ_c_to_w.bready         <= host_axi_busQ_c_to_w.bready;
host64_axi_busQ_c_to_w.rready         <= host_axi_busQ_c_to_w.rready;
host_axi_busQ_w_to_c.awready          <= host64_axi_busQ_w_to_c.awready;
host_axi_busQ_w_to_c.wready           <= host64_axi_busQ_w_to_c.wready;
host_axi_busQ_w_to_c.bvalid           <= host64_axi_busQ_w_to_c.bvalid;
host_axi_busQ_w_to_c.bresp            <= host64_axi_busQ_w_to_c.bresp;
host_axi_busQ_w_to_c.bid              <= host64_axi_busQ_w_to_c.bid;
host_axi_busQ_w_to_c.arready          <= host64_axi_busQ_w_to_c.arready;
host_axi_busQ_w_to_c.rvalid           <= host64_axi_busQ_w_to_c.rvalid;
host_axi_busQ_w_to_c.rdata            <= host64_axi_busQ_w_to_c.rdata;
host_axi_busQ_w_to_c.rid              <= host64_axi_busQ_w_to_c.rid;
host_axi_busQ_w_to_c.rresp            <= host64_axi_busQ_w_to_c.rresp;
host_axi_busQ_w_to_c.rlast            <= host64_axi_busQ_w_to_c.rlast;



axi_ddr_cross_bar_inst : entity siriushdl.aximm_cross_bar_1_0
  generic map(
    g_upstream_controllers             => 2,
    g_upstream_controller_ports_to_use => (0=>0,1=>0),
    g_downstream_workers               => 1,
    g_downstream_worker_ports_to_use   => (0=>0),
    g_axi_addr_width                   => 64,
    g_axi_data_width                   => 512,
    g_axi_id_width                     => 4,
    g_linger_cycles                    => 8,
    g_max_burst_log2                   => 3,
    g_worker_address                   => (0=>x"0000000000000000"), 
    g_worker_mask                      => (0=>x"FFFFFFFE00000000"),    
    g_worker_clk_is_async              => "00",
    g_controller_clk_is_async          => "0"
  )
  port map(
    i_worker_clk(0)       => i_ddra_clock,
    i_worker_clk(1)       => i_ddra_clock,
    i_worker_reset(0)     => i_ddra_reset,
    i_worker_reset(1)     => i_ddra_reset,
    i_aximm_c_to_w(0)     => host64_axi_busI_c_to_w,
    i_aximm_c_to_w(1)     => host64_axi_busQ_c_to_w,
    o_aximm_w_to_c(0)     => host64_axi_busI_w_to_c,
    o_aximm_w_to_c(1)     => host64_axi_busQ_w_to_c,
    i_axixb_clk           => i_ddra_clock,
    i_axixb_reset         => i_ddra_reset,
    i_controller_clk(0)   => i_ddra_clock,
    i_controller_reset(0) => i_ddra_reset,
    o_aximm_c_to_w(0)     => ddr_aximm_c_to_w,
    i_aximm_w_to_c(0)     => ddr_aximm_w_to_c
  );


end architecture dbe_proto_top_intel_demo_1_0_arch;