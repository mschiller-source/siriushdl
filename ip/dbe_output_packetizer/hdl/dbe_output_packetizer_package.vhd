--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Package that defines field locations within a packet word
-- procedures, and functions for the DBE datapath
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.f_div_ceil;
  use siriushdl.stream_config_cheby_1_0_consts_pkg.all;

package dbe_output_packetizer_package is
  ----------------------
  -- Constants
  ----------------------
  -- Segmeneted Bus
  constant c_data_width        : natural := 1024;
  constant c_num_segs          : natural := 16;
  constant c_num_segs_log      : natural := f_log2_ceil(c_num_segs);
  constant c_bytes_per_seg     : natural := c_data_width/8/c_num_segs;
  constant c_bytes_per_seg_log : natural := f_log2_ceil(c_bytes_per_seg);
  constant c_segs_per_word     : natural := c_data_width/c_num_segs;

  -- Stream Config RAM
  constant c_stream_config_ram_ip_da_0_lsb      : natural := 0;
  constant c_stream_config_ram_ip_da_0_msb      : natural := c_stream_config_ram_ip_da_0_lsb + c_STREAM_CONFIG_STREAMS_0_STREAM_CON_0_IP_DA_0_WIDTH - 1;
  constant c_stream_config_ram_ip_da_1_lsb      : natural := c_stream_config_ram_ip_da_0_msb + 1;
  constant c_stream_config_ram_ip_da_1_msb      : natural := c_stream_config_ram_ip_da_1_lsb + c_STREAM_CONFIG_STREAMS_0_STREAM_CON_1_IP_DA_1_WIDTH - 1;
  constant c_stream_config_ram_ip_da_2_lsb      : natural := c_stream_config_ram_ip_da_1_msb + 1;
  constant c_stream_config_ram_ip_da_2_msb      : natural := c_stream_config_ram_ip_da_2_lsb + c_STREAM_CONFIG_STREAMS_0_STREAM_CON_2_IP_DA_2_WIDTH - 1;
  constant c_stream_config_ram_ip_da_3_lsb      : natural := c_stream_config_ram_ip_da_2_msb + 1;
  constant c_stream_config_ram_ip_da_3_msb      : natural := c_stream_config_ram_ip_da_3_lsb + c_STREAM_CONFIG_STREAMS_0_STREAM_CON_3_IP_DA_3_WIDTH - 1;
  constant c_stream_config_ram_pkt_size_lsb     : natural := c_stream_config_ram_ip_da_3_msb + 1;
  constant c_stream_config_ram_pkt_size_msb     : natural := c_stream_config_ram_pkt_size_lsb + c_STREAM_CONFIG_STREAMS_0_STREAM_CON_4_PKT_SIZE_WIDTH- 1;
  constant c_stream_config_ram_tx_rate_lsb      : natural := c_stream_config_ram_pkt_size_msb + 1;
  constant c_stream_config_ram_tx_rate_msb      : natural := c_stream_config_ram_tx_rate_lsb + c_STREAM_CONFIG_STREAMS_0_STREAM_CON_5_TX_RATE_WIDTH- 1;
  constant c_stream_config_ram_stream_valid_lsb : natural := c_stream_config_ram_tx_rate_msb + 1;
  constant c_stream_config_ram_stream_valid_msb : natural := c_stream_config_ram_stream_valid_lsb; -- 1 bit
  constant c_stream_config_ram_egr_port_lsb     : natural := c_stream_config_ram_stream_valid_msb + 1;
  constant c_stream_config_ram_egr_port_msb     : natural := c_stream_config_ram_egr_port_lsb; -- 1 bit
  constant c_stream_config_ram_bcast_lsb        : natural := c_stream_config_ram_egr_port_msb + 1;
  constant c_stream_config_ram_bcast_msb        : natural := c_stream_config_ram_bcast_lsb; -- 1 bit
  constant c_stream_config_ram_snoop_lsb        : natural := c_stream_config_ram_bcast_msb + 1;
  constant c_stream_config_ram_snoop_msb        : natural := c_stream_config_ram_snoop_lsb; -- 1 bit
  constant c_stream_config_ram_width            : natural := c_stream_config_ram_snoop_msb+1;
  constant c_stream_config_ram_width_log        : natural := f_log2_ceil(c_stream_config_ram_width);

  -- Generator
  constant c_max_pkt_size_bytes     : natural := 2**(c_stream_config_ram_pkt_size_msb-c_stream_config_ram_pkt_size_lsb+1)-1;
  constant c_max_pkt_size_bytes_log : natural := f_log2_ceil(c_max_pkt_size_bytes);
  constant c_max_pkt_size_segs      : natural := f_div_ceil(c_max_pkt_size_bytes,c_bytes_per_seg);
  constant c_max_pkt_size_segs_log  : natural := f_log2_ceil(c_max_pkt_size_segs);
  constant c_max_pkt_size_segs_repr : natural := c_max_pkt_size_segs_log+1;

  -- Known Ethertypes
  constant c_ethertype_ipv4 : std_logic_vector(15 downto 0) := x"0800";
  constant c_ethertype_ipv6 : std_logic_vector(15 downto 0) := x"86DD";

  -- Start by calculating header locations assuming the all bit locations are 
  -----------------------------------
  -- Ethernet
  -----------------------------------
  -- Packet offsets
  -- MAC DA
  constant c_eth_offset_mac_da_start             : natural := c_data_width - 1;
  constant c_eth_offset_mac_da_end               : natural := c_eth_offset_mac_da_start - 48 + 1;

  -- MAC SA
  constant c_eth_offset_mac_sa_start             : natural := c_eth_offset_mac_da_end - 1;
  constant c_eth_offset_mac_sa_end               : natural := c_eth_offset_mac_sa_start - 48 + 1;

  -- Ethertype (no VLANs)
  constant c_eth_offset_0_vlan_etype_start       : natural := c_eth_offset_mac_sa_end - 1;
  constant c_eth_offset_0_vlan_etype_end         : natural := c_eth_offset_0_vlan_etype_start - 16 + 1;

  -- One VLAN
  constant c_eth_offset_vlan1_tpid_start         : natural := c_eth_offset_mac_sa_end - 1;
  constant c_eth_offset_vlan1_tpid_end           : natural := c_eth_offset_vlan1_tpid_start - 16 + 1;
  constant c_eth_offset_vlan1_pbit_start         : natural := c_eth_offset_vlan1_tpid_end - 1;
  constant c_eth_offset_vlan1_pbit_end           : natural := c_eth_offset_vlan1_pbit_start - 3 + 1;
  constant c_eth_offset_vlan1_dei_start          : natural := c_eth_offset_vlan1_pbit_end - 1;
  constant c_eth_offset_vlan1_dei_end            : natural := c_eth_offset_vlan1_dei_start - 1 + 1;
  constant c_eth_offset_vlan1_vid_start          : natural := c_eth_offset_vlan1_dei_end - 1;
  constant c_eth_offset_vlan1_vid_end            : natural := c_eth_offset_vlan1_vid_start - 12 + 1;

  -----------------------------------
  -- IPv4
  -----------------------------------
  -- Packet offsets
  -- Already diverged
  -- Version
  constant c_ipv4_offset_0_vlan_ver_start        : natural := c_eth_offset_0_vlan_etype_end - 1;
  constant c_ipv4_offset_0_vlan_ver_end          : natural := c_ipv4_offset_0_vlan_ver_start - 4 + 1;

  -- IHL c_data_width - we don't support options unless a specific provider (requires them
  constant c_ipv4_offset_0_vlan_ihl_start        : natural := c_ipv4_offset_0_vlan_ver_end - 1;
  constant c_ipv4_offset_0_vlan_ihl_end          : natural := c_ipv4_offset_0_vlan_ihl_start - 4 + 1;

  -- DSCP
  constant c_ipv4_offset_0_vlan_dscp_start       : natural := c_ipv4_offset_0_vlan_ihl_end - 1;
  constant c_ipv4_offset_0_vlan_dscp_end         : natural := c_ipv4_offset_0_vlan_dscp_start - 6 + 1;

  -- ECN
  constant c_ipv4_offset_0_vlan_ecn_start        : natural := c_ipv4_offset_0_vlan_dscp_end - 1;
  constant c_ipv4_offset_0_vlan_ecn_end          : natural := c_ipv4_offset_0_vlan_ecn_start - 2 + 1;

  -- Length
  constant c_ipv4_offset_0_vlan_blen_start       : natural := c_ipv4_offset_0_vlan_ecn_end - 1;
  constant c_ipv4_offset_0_vlan_blen_end         : natural := c_ipv4_offset_0_vlan_blen_start - 16 + 1;

  -- ID
  constant c_ipv4_offset_0_vlan_id_start         : natural := c_ipv4_offset_0_vlan_blen_end - 1;
  constant c_ipv4_offset_0_vlan_id_end           : natural := c_ipv4_offset_0_vlan_id_start - 16 + 1;

  -- Flags
  constant c_ipv4_offset_0_vlan_flags_start      : natural := c_ipv4_offset_0_vlan_id_end - 1;
  constant c_ipv4_offset_0_vlan_flags_end        : natural := c_ipv4_offset_0_vlan_flags_start - 3 + 1;

  -- Fragment Offset
  constant c_ipv4_offset_0_vlan_frag_start       : natural := c_ipv4_offset_0_vlan_flags_end - 1;
  constant c_ipv4_offset_0_vlan_frag_end         : natural := c_ipv4_offset_0_vlan_frag_start - 13 + 1;

  -- TTL
  constant c_ipv4_offset_0_vlan_ttl_start        : natural := c_ipv4_offset_0_vlan_frag_end - 1;
  constant c_ipv4_offset_0_vlan_ttl_end          : natural := c_ipv4_offset_0_vlan_ttl_start - 8 + 1;

  -- Protocol
  constant c_ipv4_offset_0_vlan_prot_start       : natural := c_ipv4_offset_0_vlan_ttl_end - 1;
  constant c_ipv4_offset_0_vlan_prot_end         : natural := c_ipv4_offset_0_vlan_prot_start - 8 + 1;

  -- Checksum
  constant c_ipv4_offset_0_vlan_checksum_start   : natural := c_ipv4_offset_0_vlan_prot_end - 1;
  constant c_ipv4_offset_0_vlan_checksum_end     : natural := c_ipv4_offset_0_vlan_checksum_start - 16 + 1;

  -- SA
  constant c_ipv4_offset_0_vlan_sa_start         : natural := c_ipv4_offset_0_vlan_checksum_end - 1;
  constant c_ipv4_offset_0_vlan_sa_end           : natural := c_ipv4_offset_0_vlan_sa_start - 32 + 1;

  -- DA
  constant c_ipv4_offset_0_vlan_da_start         : natural := c_ipv4_offset_0_vlan_sa_end - 1;
  constant c_ipv4_offset_0_vlan_da_end           : natural := c_ipv4_offset_0_vlan_da_start - 32 + 1;

  -----------------------------------
  -- UDP
  -----------------------------------
  -- Source Port
  constant c_udp_offset_ipv4_0_vlan_sp_start          : natural := c_ipv4_offset_0_vlan_da_end - 1;
  constant c_udp_offset_ipv4_0_vlan_sp_end            : natural := c_udp_offset_ipv4_0_vlan_sp_start - 16 + 1;

  -- Dest Port
  constant c_udp_offset_ipv4_0_vlan_dp_start          : natural := c_udp_offset_ipv4_0_vlan_sp_end - 1;
  constant c_udp_offset_ipv4_0_vlan_dp_end            : natural := c_udp_offset_ipv4_0_vlan_dp_start - 16 + 1;

  -- Length
  constant c_udp_offset_ipv4_0_vlan_blen_start        : natural := c_udp_offset_ipv4_0_vlan_dp_end - 1;
  constant c_udp_offset_ipv4_0_vlan_blen_end          : natural := c_udp_offset_ipv4_0_vlan_blen_start - 16 + 1;

  -- Length
  constant c_udp_offset_ipv4_0_vlan_checksum_start    : natural := c_udp_offset_ipv4_0_vlan_blen_end - 1;
  constant c_udp_offset_ipv4_0_vlan_checksum_end      : natural := c_udp_offset_ipv4_0_vlan_checksum_start - 16 + 1;

  -----------------------------------
  -- Payload
  -----------------------------------
  constant c_payload_offset_udp_ipv4_0_vlan_start     : natural := c_udp_offset_ipv4_0_vlan_checksum_end - 1;
  constant c_payload_offset_udp_ipv4_0_vlan_end       : natural := 0;

  ----------------------
  -- Types
  ----------------------
  type egr_port_config_t is record
    -- MACs
    mac_da          : std_logic_vector(47 downto 0);
    mac_sa          : std_logic_vector(47 downto 0);
    -- VLANs
    vlan_tag_cnt    : std_logic_vector(1 downto 0);
    vlan1_vid       : std_logic_vector(11 downto 0);
    vlan1_dei       : std_logic;
    vlan1_pbits     : std_logic_vector(2 downto 0);
    vlan1_tpid      : std_logic_vector(15 downto 0);
    vlan2_vid       : std_logic_vector(11 downto 0);
    vlan2_dei       : std_logic;
    vlan2_pbits     : std_logic_vector(2 downto 0);
    vlan2_tpid      : std_logic_vector(15 downto 0);
    -- Ethertype
    ethertype       : std_logic_vector(15 downto 0);
    -- IPv4/v6
    ipv4_dscp       : std_logic_vector(5 downto 0);
    ip_sa           : std_logic_vector(127 downto 0);
    -- UDP Ports
    udp_dst_port    : std_logic_vector(15 downto 0);
    udp_src_port    : std_logic_vector(15 downto 0);
    -- Egress Rate
    max_l2_rate     : std_logic_vector(31 downto 0);
  end record;

  type stream_config_t is record
    ip_da    : std_logic_vector(127 downto 0);
    blen     : unsigned(c_max_pkt_size_bytes_log downto 0);
    slen     : unsigned(c_max_pkt_size_segs_log downto 0);
    egr_port : std_logic;
    bcast    : std_logic;
    snoop    : std_logic;
  end record;

  constant c_stream_config_null : stream_config_t := (
    ip_da    => (others=>'0'),
    blen     => (others=>'0'),
    slen     => (others=>'0'),
    egr_port => '0',
    bcast    => '0',
    snoop    => '0'
  );

  type stream_config_array_t is array(natural range <>) of stream_config_t;

end package;

package body dbe_output_packetizer_package is
end package body;