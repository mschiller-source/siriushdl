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

library siriushdl;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.stream_config_cheby_1_0_consts_pkg.all;

package dbe_output_packetizer_package is
  ----------------------
  -- Constants
  ----------------------
  constant c_data_width : natural := 1024;

  -- Known Ethertypes
  constant c_ethertype_ipv4 : std_logic_vector(15 downto 0) := x"0800";
  constant c_ethertype_ipv6 : std_logic_vector(15 downto 0) := x"86DD";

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

  -- Start by calculating header locations assuming the all bit locations are 
  -----------------------------------
  -- Ethernet Frame Header Engine
  -----------------------------------
  -- Packet offsets
  -- MAC DA
  constant c_eth_offset_mac_da_start             : natural := c_data_width - 0;
  constant c_eth_offset_mac_da_end               : natural := c_data_width - (c_eth_offset_mac_da_start + 48) mod c_data_width;

  -- MAC SA
  constant c_eth_offset_mac_sa_start             : natural := c_data_width - (c_eth_offset_mac_da_end + 1) mod c_data_width;
  constant c_eth_offset_mac_sa_end               : natural := c_data_width - (c_eth_offset_mac_sa_start + 48 - 1) mod c_data_width;

  -- Divergence
  -- No VLANs
  constant c_eth_offset_0_vlan_etype_start       : natural := c_data_width - (c_eth_offset_mac_sa_end + 1) mod c_data_width;
  constant c_eth_offset_0_vlan_etype_end         : natural := c_data_width - (c_eth_offset_0_vlan_etype_start + 16 - 1) mod c_data_width;
  constant c_eth_offset_0_vlan_next_hdr_start    : natural := c_data_width - (c_eth_offset_0_vlan_etype_end + 1) mod c_data_width;

  -- One VLAN
  constant c_eth_offset_vlan1_start              : natural := c_data_width - (c_eth_offset_mac_sa_end + 1) mod c_data_width;
  constant c_eth_offset_vlan1_end                : natural := c_data_width - (c_eth_offset_vlan1_start + 32 - 1) mod c_data_width;
  constant c_eth_offset_1_vlan_etype_start       : natural := c_data_width - (c_eth_offset_vlan1_end + 1) mod c_data_width;
  constant c_eth_offset_1_vlan_etype_end         : natural := c_data_width - (c_eth_offset_1_vlan_etype_start + 16 - 1) mod c_data_width;
  constant c_eth_offset_1_vlan_next_hdr_start    : natural := c_data_width - (c_eth_offset_1_vlan_etype_end + 1) mod c_data_width;

  -- Two VLANs
  constant c_eth_offset_vlan2_start              : natural := c_data_width - (c_eth_offset_vlan1_end + 1) mod c_data_width;
  constant c_eth_offset_vlan2_end                : natural := c_data_width - (c_eth_offset_vlan2_start + 32 - 1) mod c_data_width;
  constant c_eth_offset_2_vlan_etype_start       : natural := c_data_width - (c_eth_offset_vlan2_end + 1) mod c_data_width;
  constant c_eth_offset_2_vlan_etype_end         : natural := c_data_width - (c_eth_offset_2_vlan_etype_start + 16 - 1) mod c_data_width;
  constant c_eth_offset_2_vlan_next_hdr_start    : natural := c_data_width - (c_eth_offset_2_vlan_etype_end + 1) mod c_data_width;

  -----------------------------------
  -- IPv4 Engine
  -----------------------------------
  -- Packet offsets
  -- Already diverged
  -- Version
  constant c_ipv4_offset_0_vlan_ver_start        : natural := c_data_width - c_eth_offset_0_vlan_next_hdr_start;
  constant c_ipv4_offset_0_vlan_ver_end          : natural := c_data_width - (c_ipv4_offset_0_vlan_ver_start + 4 - 1) mod c_data_width;

  -- IHL c_data_width - we don't support options unless a specific provider (requires them)
  constant c_ipv4_offset_0_vlan_ihl_start        : natural := c_data_width - (c_ipv4_offset_0_vlan_ver_end + 1) mod c_data_width;
  constant c_ipv4_offset_0_vlan_ihl_end          : natural := c_data_width - (c_ipv4_offset_0_vlan_ihl_start + 4 - 1) mod c_data_width;

  -- DSCP
  constant c_ipv4_offset_0_vlan_dscp_start       : natural := c_data_width - (c_ipv4_offset_0_vlan_ihl_end + 1) mod c_data_width;
  constant c_ipv4_offset_0_vlan_dscp_end         : natural := c_data_width - (c_ipv4_offset_0_vlan_dscp_start + 6 - 1) mod c_data_width;

  -- ECN
  constant c_ipv4_offset_0_vlan_ecn_start        : natural := c_data_width - (c_ipv4_offset_0_vlan_dscp_end + 1) mod c_data_width;
  constant c_ipv4_offset_0_vlan_ecn_end          : natural := c_data_width - (c_ipv4_offset_0_vlan_ecn_start + 2 - 1) mod c_data_width;

  -- Length
  constant c_ipv4_offset_0_vlan_blen_start       : natural := c_data_width - (c_ipv4_offset_0_vlan_ecn_end + 1) mod c_data_width;
  constant c_ipv4_offset_0_vlan_blen_end         : natural := c_data_width - (c_ipv4_offset_0_vlan_blen_start + 16 - 1) mod c_data_width;

  -- ID
  constant c_ipv4_offset_0_vlan_id_start         : natural := c_data_width - (c_ipv4_offset_0_vlan_blen_end + 1) mod c_data_width;
  constant c_ipv4_offset_0_vlan_id_end           : natural := c_data_width - (c_ipv4_offset_0_vlan_id_start + 16 - 1) mod c_data_width;

  -- Flags
  constant c_ipv4_offset_0_vlan_flags_start      : natural := c_data_width - (c_ipv4_offset_0_vlan_id_end + 1) mod c_data_width;
  constant c_ipv4_offset_0_vlan_flags_end        : natural := c_data_width - (c_ipv4_offset_0_vlan_flags_start + 3 - 1) mod c_data_width;

  -- Fragment Offset
  constant c_ipv4_offset_0_vlan_frag_start       : natural := c_data_width - (c_ipv4_offset_0_vlan_flags_end + 1) mod c_data_width;
  constant c_ipv4_offset_0_vlan_frag_end         : natural := c_data_width - (c_ipv4_offset_0_vlan_frag_start + 13 - 1) mod c_data_width;

  -- TTL
  constant c_ipv4_offset_0_vlan_ttl_start        : natural := c_data_width - (c_ipv4_offset_0_vlan_frag_end + 1) mod c_data_width;
  constant c_ipv4_offset_0_vlan_ttl_end          : natural := c_data_width - (c_ipv4_offset_0_vlan_ttl_start + 8 - 1) mod c_data_width;

  -- Protocol
  constant c_ipv4_offset_0_vlan_prot_start       : natural := c_data_width - (c_ipv4_offset_0_vlan_ttl_end + 1) mod c_data_width;
  constant c_ipv4_offset_0_vlan_prot_end         : natural := c_data_width - (c_ipv4_offset_0_vlan_prot_start + 8 - 1) mod c_data_width;

  -- Checksum
  constant c_ipv4_offset_0_vlan_checksum_start   : natural := c_data_width - (c_ipv4_offset_0_vlan_prot_end + 1) mod c_data_width;
  constant c_ipv4_offset_0_vlan_checksum_end     : natural := c_data_width - (c_ipv4_offset_0_vlan_checksum_start + 16 - 1) mod c_data_width;

  -- SA
  constant c_ipv4_offset_0_vlan_sa_start         : natural := c_data_width - (c_ipv4_offset_0_vlan_checksum_end + 1) mod c_data_width;
  constant c_ipv4_offset_0_vlan_sa_end           : natural := c_data_width - (c_ipv4_offset_0_vlan_sa_start + 32 - 1) mod c_data_width;

  -- DA
  constant c_ipv4_offset_0_vlan_da_start         : natural := c_data_width - (c_ipv4_offset_0_vlan_sa_end + 1) mod c_data_width;
  constant c_ipv4_offset_0_vlan_da_end           : natural := c_data_width - (c_ipv4_offset_0_vlan_da_start + 32 - 1) mod c_data_width;
end package;

package body dbe_output_packetizer_package is
end package body;