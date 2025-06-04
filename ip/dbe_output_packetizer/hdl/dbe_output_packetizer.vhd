--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- DBE Output Packetizer
--
--  Features:
--    - Interfaces to data queues
--    - Packetizes data per the stream configuration
--    - Transmit packets to the DBE switch
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.unsigned_array;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.seg_bus_package_common.all;

entity dbe_output_packetizer is
  generic (
    g_num_clients                : natural;
    g_num_clients_log            : natural;
    g_num_streams_per_client_log : natural
  );
  port (

    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_axi_clk              : in  std_logic;
    i_axi_reset            : in  std_logic;

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    i_axi_c_to_w           : in  t_axi_mm_lite32_c_to_w;
    o_axi_w_to_c           : in  t_axi_mm_lite32_w_to_c; 
    
    -------------------------
    -- Ethernet Clock/Reset
    -------------------------
    i_eth_clk              : in  std_logic;
    i_eth_rst              : in  std_logic;

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    dest_seg_bus_if        : out seg_bus_if_record;
  );

architecture rtl of dbe_output_packetizer is

  ----------------------
  -- Constants
  ----------------------

  ----------------------
  -- Signals
  ----------------------
  
  -- Regs
  signal eth_axi_c_to_w : t_axi_mm_lite32_c_to_w;
  signal eth_axi_w_to_c : t_axi_mm_lite32_w_to_c; 

  -- Egress Port 0 Config
  -- MACs
  signal egr_port_0_mac_da         : std_logic_vector(47 downto 0);
  signal egr_port_0_mac_sa         : std_logic_vector(47 downto 0);

  -- VLANs
  signal egr_port_0_vlan_tag_cnt   : std_logic_vector(1 downto 0);
  signal egr_port_0_vlan1_tag_type : std_logic_vector(15 downto 0);
  signal egr_port_0_vlan1_pbits    : std_logic_vector(2 downto 0);
  signal egr_port_0_vlan1_dei      : std_logic;
  signal egr_port_0_vlan1_vid      : std_logic_vector(11 downto 0);
  signal egr_port_0_vlan2_tag_type : std_logic_vector(15 downto 0);
  signal egr_port_0_vlan2_pbits    : std_logic_vector(2 downto 0);
  signal egr_port_0_vlan2_dei      : std_logic;
  signal egr_port_0_vlan2_vid      : std_logic_vector(11 downto 0);
      
  -- Ethertype
  signal egr_port_0_ethertype      : std_logic_vector(15 downto 0);

  -- IPv4/IPv6 SA
  signal egr_port_0_ip_sa          : std_logic_vector(127 downto 0);

  -- UDP Ports
  signal egr_port_0_udp_sp         : std_logic_vector(15 downto 0);
  signal egr_port_0_udp_dp         : std_logic_vector(15 downto 0);
  
  -- Max L2 Rate
  signal egr_port_0_max_l2_rate    : std_logic_vector(31 downto 0);

  -- Egress Port 1 Config
  -- MACs
  signal egr_port_1_mac_da         : std_logic_vector(47 downto 0);
  signal egr_port_1_mac_sa         : std_logic_vector(47 downto 0);

  -- VLANs
  signal egr_port_1_vlan_tag_cnt   : std_logic_vector(1 downto 0);
  signal egr_port_1_vlan1_tag_type : std_logic_vector(15 downto 0);
  signal egr_port_1_vlan1_pbits    : std_logic_vector(2 downto 0);
  signal egr_port_1_vlan1_dei      : std_logic;
  signal egr_port_1_vlan1_vid      : std_logic_vector(11 downto 0);
  signal egr_port_1_vlan2_tag_type : std_logic_vector(15 downto 0);
  signal egr_port_1_vlan2_pbits    : std_logic_vector(2 downto 0);
  signal egr_port_1_vlan2_dei      : std_logic;
  signal egr_port_1_vlan2_vid      : std_logic_vector(11 downto 0);
      
  -- Ethertype
  signal egr_port_1_ethertype      : std_logic_vector(15 downto 0);

  -- IPv4/IPv6 SA
  signal egr_port_1_ip_sa          : std_logic_vector(127 downto 0);

  -- UDP Ports
  signal egr_port_1_udp_sp         : std_logic_vector(15 downto 0);
  signal egr_port_1_udp_dp         : std_logic_vector(15 downto 0);
  
  -- Max L2 Rate
  signal egr_port_1_max_l2_rate    : std_logic_vector(31 downto 0);

  -- Stream Config
  signal stream_axi_c_to_w         : t_axi_mm_lite32_c_to_w;
  signal stream_axi_w_to_c         : t_axi_mm_lite32_w_to_c; 


begin
  axi_cc : entity siriushdl.axilmm_cc_1_0
    generic map(
      g_ports_to_use => 0 -- 0=both, 1=write port only, 2=read port only
    )
    port map(
      -- Worker (from controller)
      i_worker_clk           => i_axi_clk,
      i_worker_reset         => i_axi_reset,
      i_worker_aximm_c_to_w  => i_axi_c_to_w, 
      o_worker_aximm_w_to_c  => o_axi_w_to_c, 

      -- Controller (to workers)
      i_ctrl_clk             => i_eth_clk,
      o_ctrl_reset           => eth_axi_reset,
      o_ctrl_aximm_c_to_w    => eth_axi_c_to_w,
      i_ctrl_aximm_w_to_c    => eth_axi_w_to_c
    );

  regs : entity siriushdl.dbe_subband_generator_cheby_1_0
    port map(
      aclk                  => i_eth_clk,
      areset_n              => not(eth_axi_reset),

      awvalid               => eth_axi_c_to_w.awvalid,
      awaddr                => eth_axi_c_to_w.awaddr,
      awprot                => eth_axi_c_to_w.awprot,
      wvalid                => eth_axi_c_to_w.wvalid,
      wdata                 => eth_axi_c_to_w.wdata,
      wstrb                 => eth_axi_c_to_w.wstrb,
      bready                => eth_axi_c_to_w.bready,
      arvalid               => eth_axi_c_to_w.arvalid,
      araddr                => eth_axi_c_to_w.araddr,
      arprot                => eth_axi_c_to_w.arprot,
      rready                => eth_axi_c_to_w.rready,

      awready               => eth_axi_w_to_c.awready,
      wready                => eth_axi_w_to_c.wready,
      bvalid                => eth_axi_w_to_c.bvalid,
      bresp                 => eth_axi_w_to_c.bresp,
      arready               => eth_axi_w_to_c.arready,
      rvalid                => eth_axi_w_to_c.rvalid,
      rdata                 => eth_axi_w_to_c.rdata,
      rresp                 => eth_axi_w_to_c.rresp,

      -- REG mac_da_lo
      egress_ports_0_mac_da_lo_mac_da_lo_o               => egr_port_0_mac_da(31 downto 0),
                                                         
      -- REG mac_da_hi                                   
      egress_ports_0_mac_da_hi_mac_da_hi_o               => egr_port_0_mac_da(47 downto 32),

      -- REG mac_sa_lo
      egress_ports_0_mac_sa_lo_mac_sa_lo_o               => egr_port_0_mac_sa(31 downto 0),
                                                         
      -- REG mac_sa_hi                                   
      egress_ports_0_mac_sa_hi_mac_sa_hi_o               => egr_port_0_mac_sa(47 downto 32),

      -- REG vlan_tag_stack
      egress_ports_0_vlan_tag_stack_vlan_tag_cnt_o       => egr_port_0_vlan_tag_cnt,

      -- REG vlan1_tag
      egress_ports_0_vlan1_tag_vlan1_vid_o               => egr_port_0_vlan1_vid, 
      egress_ports_0_vlan1_tag_vlan1_dei_o               => egr_port_0_vlan1_dei, 
      egress_ports_0_vlan1_tag_vlan1_pbits_o             => egr_port_0_vlan1_pbits, 
      egress_ports_0_vlan1_tag_vlan1_tag_type_o          => egr_port_0_vlan1_tag_type, 

      -- REG vlan2_tag
      egress_ports_0_vlan2_tag_vlan2_vid_o               => egr_port_0_vlan2_vid,
      egress_ports_0_vlan2_tag_vlan2_dei_o               => egr_port_0_vlan2_dei,
      egress_ports_0_vlan2_tag_vlan2_pbits_o             => egr_port_0_vlan2_pbits,
      egress_ports_0_vlan2_tag_vlan2_tag_type_o          => egr_port_0_vlan2_tag_type,

      -- REG ethertype
      egress_ports_0_ethertype_ethertype_o               => egr_port_0_ethertype,

      -- REG ip_sa_0
      egress_ports_0_ip_sa_0_ip_sa_0_o                   => egr_port_0_ip_sa(31 downto 0),

      -- REG ip_sa_1
      egress_ports_0_ip_sa_1_ip_sa_1_o                   => egr_port_0_ip_sa(63 downto 32),

      -- REG ip_sa_2
      egress_ports_0_ip_sa_2_ip_sa_2_o                   => egr_port_0_ip_sa(95 downto 64),

      -- REG ip_sa_3
      egress_ports_0_ip_sa_3_ip_sa_3_o                   => egr_port_0_ip_sa(127 downto 96),

      -- REG udp_ports
      egress_ports_0_udp_ports_udp_dst_port_o            => egr_port_0_udp_dp,
      egress_ports_0_udp_ports_udp_src_port_o            => egr_port_0_udp_sp,

      -- REG port_max_l2_rate
      egress_ports_0_port_max_l2_rate_port_max_l2_rate_o => egr_port_0_max_l2_rate,

      -- REG mac_da_lo
      egress_ports_1_mac_da_lo_mac_da_lo_o               => egr_port_1_mac_da(31 downto 0),
                                                         
      -- REG mac_da_hi                                   
      egress_ports_1_mac_da_hi_mac_da_hi_o               => egr_port_1_mac_da(47 downto 32),
                                                         
      -- REG mac_sa_lo                                   
      egress_ports_1_mac_sa_lo_mac_sa_lo_o               => egr_port_1_mac_sa(31 downto 0),
                                                         
      -- REG mac_sa_hi                                   
      egress_ports_1_mac_sa_hi_mac_sa_hi_o               => egr_port_1_mac_sa(47 downto 32),
                                                         
      -- REG vlan_tag_stack                              
      egress_ports_1_vlan_tag_stack_vlan_tag_cnt_o       => egr_port_1_vlan_tag_cnt,
                                                         
      -- REG vlan1_tag                                   
      egress_ports_1_vlan1_tag_vlan1_vid_o               => egr_port_1_vlan1_vid, 
      egress_ports_1_vlan1_tag_vlan1_dei_o               => egr_port_1_vlan1_dei, 
      egress_ports_1_vlan1_tag_vlan1_pbits_o             => egr_port_1_vlan1_pbits, 
      egress_ports_1_vlan1_tag_vlan1_tag_type_o          => egr_port_1_vlan1_tag_type, 
                                                         
      -- REG vlan2_tag                                   
      egress_ports_1_vlan2_tag_vlan2_vid_o               => egr_port_1_vlan2_vid,
      egress_ports_1_vlan2_tag_vlan2_dei_o               => egr_port_1_vlan2_dei,
      egress_ports_1_vlan2_tag_vlan2_pbits_o             => egr_port_1_vlan2_pbits,
      egress_ports_1_vlan2_tag_vlan2_tag_type_o          => egr_port_1_vlan2_tag_type,
                                                         
      -- REG ethertype                                   
      egress_ports_1_ethertype_ethertype_o               => egr_port_1_ethertype,
                                                         
      -- REG ip_sa_0                                     
      egress_ports_1_ip_sa_0_ip_sa_0_o                   => egr_port_1_ip_sa(31 downto 0),
                                                         
      -- REG ip_sa_1                                     
      egress_ports_1_ip_sa_1_ip_sa_1_o                   => egr_port_1_ip_sa(63 downto 32),
                                                         
      -- REG ip_sa_2                                     
      egress_ports_1_ip_sa_2_ip_sa_2_o                   => egr_port_1_ip_sa(95 downto 64),
                                                         
      -- REG ip_sa_3                                     
      egress_ports_1_ip_sa_3_ip_sa_3_o                   => egr_port_1_ip_sa(127 downto 96),
                                                         
      -- REG udp_ports                                   
      egress_ports_1_udp_ports_udp_dst_port_o            => egr_port_1_udp_dp,
      egress_ports_1_udp_ports_udp_src_port_o            => egr_port_1_udp_sp,
                                                         
      -- REG port_max_l2_rate                            
      egress_ports_1_port_max_l2_rate_port_max_l2_rate_o => egr_port_1_max_l2_rate,

      -- AXI-4 lite bus stream_config
      stream_config_awvalid_o                            : out   std_logic;
      stream_config_awaddr_o                             : out   std_logic_vector(11 downto 2);
      stream_config_awprot_o                             : out   std_logic_vector(2 downto 0);
      stream_config_wvalid_o                             : out   std_logic;
      stream_config_wdata_o                              : out   std_logic_vector(31 downto 0);
      stream_config_wstrb_o                              : out   std_logic_vector(3 downto 0);
      stream_config_bready_o                             : out   std_logic;
      stream_config_arvalid_o                            : out   std_logic;
      stream_config_araddr_o                             : out   std_logic_vector(11 downto 2);
      stream_config_arprot_o                             : out   std_logic_vector(2 downto 0);
      stream_config_rready_o                             : out   std_logic;

      stream_config_awready_i                            : in    std_logic;
      stream_config_wready_i                             : in    std_logic;
      stream_config_bvalid_i                             : in    std_logic;
      stream_config_bresp_i                              : in    std_logic_vector(1 downto 0);
      stream_config_arready_i                            : in    std_logic;
      stream_config_rvalid_i                             : in    std_logic;
      stream_config_rdata_i                              : in    std_logic_vector(31 downto 0);
      stream_config_rresp_i                              : in    std_logic_vector(1 downto 0)
    );


end architecture;
