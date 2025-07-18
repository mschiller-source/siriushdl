--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Package that defines technology- and target-indepndent constants, types, 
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
    use siriushdl.pkg_sirius_def.slv_array;

package seg_bus_package_common is

  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------

  type seg_bus_if_record is record
    data      : slv_array;
    valid     : std_logic;
    inframe   : std_logic_vector;
    eop_empty : slv_array; 
  end record;

  type seg_bus_if_record_array is array (natural range <>) of seg_bus_if_record;
  type seg_bus_if_record_tensor is array (natural range <>) of seg_bus_if_record_array;
  type seg_bus_if_record_tensor_pipe is array (natural range <>) of seg_bus_if_record_tensor;

  -- Helpful for creating pipelines of only control signals.
  -- Ideal when a reset isn't needed for packet data but IS needed for control lines
  type seg_bus_if_ctrl_record is record
    valid     : std_logic;
    inframe   : std_logic_vector;
    eop_empty : slv_array; 
  end record;

  type seg_bus_if_ctrl_record_array is array (natural range <>) of seg_bus_if_ctrl_record;

  type pkt_attr_record is record
    -- Ingress
    ing_port     : unsigned(7 downto 0);

    -- MAC Addrs
    mac_da       : std_logic_vector(47 downto 0);
    mac_sa       : std_logic_vector(47 downto 0);

    -- VLAN Tag stack
    vlan_tag_cnt : unsigned(1 downto 0);

    vlan1_tpid   : std_logic_vector(15 downto 0);
    vlan1_pbits  : std_logic_vector(2 downto 0);
    vlan1_dei    : std_logic;
    vlan1_vid    : std_logic_vector(11 downto 0);

    vlan2_tpid   : std_logic_vector(15 downto 0);
    vlan2_pbits  : std_logic_vector(2 downto 0);
    vlan2_dei    : std_logic;
    vlan2_vid    : std_logic_vector(11 downto 0);

    -- Ethertype
    ethertype    : std_logic_vector(15 downto 0);

    -- Egress
    stream_id    : unsigned(7 downto 0);
    egr_port     : unsigned(7 downto 0);
    bcast        : std_logic;
    snoop        : std_logic;
    drop         : std_logic;
  end record;

  type pkt_attr_record_array is array (natural range <>) of pkt_attr_record;

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant c_pkt_attr_record_null : pkt_attr_record := (
    -- Ingress
    ing_port     => (others=>'0'),

    -- MAC Addrs
    mac_da       => (others=>'0'),
    mac_sa       => (others=>'0'),

    -- VLAN Tag stack
    vlan_tag_cnt => (others=>'0'),

    vlan1_tpid   => (others=>'0'),
    vlan1_pbits  => (others=>'0'),
    vlan1_dei    => '0',
    vlan1_vid    => (others=>'0'),

    vlan2_tpid   => (others=>'0'),
    vlan2_pbits  => (others=>'0'),
    vlan2_dei    => '0',
    vlan2_vid    => (others=>'0'),

    -- Ethertype
    ethertype    => (others=>'0'),
    
    -- Egress
    stream_id    => (others=>'0'),
    egr_port     => (others=>'0'),
    bcast        => '0',
    snoop        => '0',
    drop         => '0'
  );

  -- Known Ethertypes
  constant c_ethertype_vlan_dtpid : std_logic_vector(15 downto 0) := x"8100";
  constant c_ethertype_vlan_stpid : std_logic_vector(15 downto 0) := x"9100";
  constant c_ethertype_vlan_qtpid : std_logic_vector(15 downto 0) := x"88A8";
  constant c_ethertype_ipv4       : std_logic_vector(15 downto 0) := x"0800";
  constant c_ethertype_ipv6       : std_logic_vector(15 downto 0) := x"86DD";

  -- Start by calculating header locations assuming the all bit locations are 
  -----------------------------------
  -- Ethernet
  -----------------------------------
  constant c_400g_data_width : natural := 1024;

  -- Packet offsets
  -- MAC DA
  constant c_400g_eth_offset_mac_da_start        : natural := c_400g_data_width - 1;
  constant c_400g_eth_offset_mac_da_end          : natural := c_400g_eth_offset_mac_da_start - 48 + 1;

  -- MAC SA
  constant c_400g_eth_offset_mac_sa_start        : natural := c_400g_eth_offset_mac_da_end - 1;
  constant c_400g_eth_offset_mac_sa_end          : natural := c_400g_eth_offset_mac_sa_start - 48 + 1;

  -- Ethertype (no VLANs)
  constant c_400g_eth_offset_0_vlan_etype_start       : natural := c_400g_eth_offset_mac_sa_end - 1;
  constant c_400g_eth_offset_0_vlan_etype_end         : natural := c_400g_eth_offset_0_vlan_etype_start - 16 + 1;

  -- One VLAN
  constant c_400g_eth_offset_vlan1_tpid_start         : natural := c_400g_eth_offset_mac_sa_end - 1;
  constant c_400g_eth_offset_vlan1_tpid_end           : natural := c_400g_eth_offset_vlan1_tpid_start - 16 + 1;
  constant c_400g_eth_offset_vlan1_pbit_start         : natural := c_400g_eth_offset_vlan1_tpid_end - 1;
  constant c_400g_eth_offset_vlan1_pbit_end           : natural := c_400g_eth_offset_vlan1_pbit_start - 3 + 1;
  constant c_400g_eth_offset_vlan1_dei_start          : natural := c_400g_eth_offset_vlan1_pbit_end - 1;
  constant c_400g_eth_offset_vlan1_dei_end            : natural := c_400g_eth_offset_vlan1_dei_start - 1 + 1;
  constant c_400g_eth_offset_vlan1_vid_start          : natural := c_400g_eth_offset_vlan1_dei_end - 1;
  constant c_400g_eth_offset_vlan1_vid_end            : natural := c_400g_eth_offset_vlan1_vid_start - 12 + 1;

  -----------------------------------
  -- IPv4
  -----------------------------------
  -- Packet offsets
  -- Already diverged
  -- Version
  constant c_400g_ipv4_offset_0_vlan_ver_start        : natural := c_400g_eth_offset_0_vlan_etype_end - 1;
  constant c_400g_ipv4_offset_0_vlan_ver_end          : natural := c_400g_ipv4_offset_0_vlan_ver_start - 4 + 1;

  -- IHL c_400g_data_width - we don't support options unless a specific provider (requires them
  constant c_400g_ipv4_offset_0_vlan_ihl_start        : natural := c_400g_ipv4_offset_0_vlan_ver_end - 1;
  constant c_400g_ipv4_offset_0_vlan_ihl_end          : natural := c_400g_ipv4_offset_0_vlan_ihl_start - 4 + 1;

  -- DSCP
  constant c_400g_ipv4_offset_0_vlan_dscp_start       : natural := c_400g_ipv4_offset_0_vlan_ihl_end - 1;
  constant c_400g_ipv4_offset_0_vlan_dscp_end         : natural := c_400g_ipv4_offset_0_vlan_dscp_start - 6 + 1;

  -- ECN
  constant c_400g_ipv4_offset_0_vlan_ecn_start        : natural := c_400g_ipv4_offset_0_vlan_dscp_end - 1;
  constant c_400g_ipv4_offset_0_vlan_ecn_end          : natural := c_400g_ipv4_offset_0_vlan_ecn_start - 2 + 1;

  -- Length
  constant c_400g_ipv4_offset_0_vlan_blen_start       : natural := c_400g_ipv4_offset_0_vlan_ecn_end - 1;
  constant c_400g_ipv4_offset_0_vlan_blen_end         : natural := c_400g_ipv4_offset_0_vlan_blen_start - 16 + 1;

  -- ID
  constant c_400g_ipv4_offset_0_vlan_id_start         : natural := c_400g_ipv4_offset_0_vlan_blen_end - 1;
  constant c_400g_ipv4_offset_0_vlan_id_end           : natural := c_400g_ipv4_offset_0_vlan_id_start - 16 + 1;

  -- Flags
  constant c_400g_ipv4_offset_0_vlan_flags_start      : natural := c_400g_ipv4_offset_0_vlan_id_end - 1;
  constant c_400g_ipv4_offset_0_vlan_flags_end        : natural := c_400g_ipv4_offset_0_vlan_flags_start - 3 + 1;

  -- Fragment Offset
  constant c_400g_ipv4_offset_0_vlan_frag_start       : natural := c_400g_ipv4_offset_0_vlan_flags_end - 1;
  constant c_400g_ipv4_offset_0_vlan_frag_end         : natural := c_400g_ipv4_offset_0_vlan_frag_start - 13 + 1;

  -- TTL
  constant c_400g_ipv4_offset_0_vlan_ttl_start        : natural := c_400g_ipv4_offset_0_vlan_frag_end - 1;
  constant c_400g_ipv4_offset_0_vlan_ttl_end          : natural := c_400g_ipv4_offset_0_vlan_ttl_start - 8 + 1;

  -- Protocol
  constant c_400g_ipv4_offset_0_vlan_prot_start       : natural := c_400g_ipv4_offset_0_vlan_ttl_end - 1;
  constant c_400g_ipv4_offset_0_vlan_prot_end         : natural := c_400g_ipv4_offset_0_vlan_prot_start - 8 + 1;

  -- Checksum
  constant c_400g_ipv4_offset_0_vlan_checksum_start   : natural := c_400g_ipv4_offset_0_vlan_prot_end - 1;
  constant c_400g_ipv4_offset_0_vlan_checksum_end     : natural := c_400g_ipv4_offset_0_vlan_checksum_start - 16 + 1;

  -- SA
  constant c_400g_ipv4_offset_0_vlan_sa_start         : natural := c_400g_ipv4_offset_0_vlan_checksum_end - 1;
  constant c_400g_ipv4_offset_0_vlan_sa_end           : natural := c_400g_ipv4_offset_0_vlan_sa_start - 32 + 1;

  -- DA
  constant c_400g_ipv4_offset_0_vlan_da_start         : natural := c_400g_ipv4_offset_0_vlan_sa_end - 1;
  constant c_400g_ipv4_offset_0_vlan_da_end           : natural := c_400g_ipv4_offset_0_vlan_da_start - 32 + 1;

  -----------------------------------
  -- UDP
  -----------------------------------
  -- Source Port
  constant c_400g_udp_offset_ipv4_0_vlan_sp_start          : natural := c_400g_ipv4_offset_0_vlan_da_end - 1;
  constant c_400g_udp_offset_ipv4_0_vlan_sp_end            : natural := c_400g_udp_offset_ipv4_0_vlan_sp_start - 16 + 1;

  -- Dest Port
  constant c_400g_udp_offset_ipv4_0_vlan_dp_start          : natural := c_400g_udp_offset_ipv4_0_vlan_sp_end - 1;
  constant c_400g_udp_offset_ipv4_0_vlan_dp_end            : natural := c_400g_udp_offset_ipv4_0_vlan_dp_start - 16 + 1;

  -- Length
  constant c_400g_udp_offset_ipv4_0_vlan_blen_start        : natural := c_400g_udp_offset_ipv4_0_vlan_dp_end - 1;
  constant c_400g_udp_offset_ipv4_0_vlan_blen_end          : natural := c_400g_udp_offset_ipv4_0_vlan_blen_start - 16 + 1;

  -- Length
  constant c_400g_udp_offset_ipv4_0_vlan_checksum_start    : natural := c_400g_udp_offset_ipv4_0_vlan_blen_end - 1;
  constant c_400g_udp_offset_ipv4_0_vlan_checksum_end      : natural := c_400g_udp_offset_ipv4_0_vlan_checksum_start - 16 + 1;

  -----------------------------------
  -- Payload
  -----------------------------------
  constant c_400g_payload_offset_udp_ipv4_0_vlan_start     : natural := c_400g_udp_offset_ipv4_0_vlan_checksum_end - 1;
  constant c_400g_payload_offset_udp_ipv4_0_vlan_end       : natural := 0;
  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  -- Returns an unsigned with length of f_log2_ceil(bytes_per_seg) fewer bits than the pkt_bytes unsigned input
  function bytes_to_segs(pkt_bytes : unsigned; bytes_per_seg : natural) return unsigned;
  -- Returns an unsigned with length of f_log2_ceil(bytes_per_seg) more bits than the pkt_segs unsigned input
  -- Note: segs_to_bytes(...) gives the max possible number of bytes represented by the provided segments
  function segs_to_bytes(pkt_segs : unsigned; bytes_per_seg : natural) return unsigned;

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure seg_bus_if_null(signal seg_bus_if : out seg_bus_if_record);
  procedure seg_bus_if_ctrl_null(signal seg_bus_if_ctrl : out seg_bus_if_ctrl_record);


end package seg_bus_package_common;

package body seg_bus_package_common is

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  -- Returns an unsigned with length of f_log2_ceil(bytes_per_seg) fewer bits than the pkt_bytes unsigned input
  function bytes_to_segs(pkt_bytes : unsigned; bytes_per_seg : natural) return unsigned is
    constant bytes_per_seg_log : natural := f_log2_ceil(bytes_per_seg);
    variable pkt_segs          : unsigned(pkt_bytes'left-bytes_per_seg_log downto 0);
  begin
    if(pkt_bytes(bytes_per_seg_log-1 downto 0)/=to_unsigned(0,bytes_per_seg_log))then
        pkt_segs := pkt_bytes(pkt_bytes'left downto bytes_per_seg_log)+1;
    else
        pkt_segs := pkt_bytes(pkt_bytes'left downto bytes_per_seg_log);
    end if;
    return pkt_segs;
  end function;

  -- Returns an unsigned with length of f_log2_ceil(bytes_per_seg) more bits than the pkt_segs unsigned input
  -- Note: segs_to_bytes(...) gives the max possible number of bytes represented by the provided segments
  function segs_to_bytes(pkt_segs : unsigned; bytes_per_seg : natural) return unsigned is
    constant bytes_per_seg_log : natural := f_log2_ceil(bytes_per_seg);
    variable pkt_bytes         : unsigned(pkt_segs'left+bytes_per_seg_log downto 0);
  begin
    pkt_bytes := pkt_segs & resize("0",bytes_per_seg_log);
    return pkt_bytes;
  end function;

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure seg_bus_if_null(signal seg_bus_if : out seg_bus_if_record) is
  begin
    seg_bus_if.data(seg_bus_if.data'range)           <= (seg_bus_if.data'range=>(seg_bus_if.data(0)'range=>'0'));
    seg_bus_if.valid                                 <= '0';
    seg_bus_if.inframe(seg_bus_if.inframe'range)     <= (seg_bus_if.inframe'range=>'0');
    seg_bus_if.eop_empty(seg_bus_if.eop_empty'range) <= (seg_bus_if.eop_empty'range=>(seg_bus_if.eop_empty(0)'range=>'0'));
  end procedure;

  procedure seg_bus_if_ctrl_null(signal seg_bus_if_ctrl : out seg_bus_if_ctrl_record) is
  begin
    seg_bus_if_ctrl.valid                                 <= '0';
    seg_bus_if_ctrl.inframe(seg_bus_if_ctrl.inframe'range)     <= (seg_bus_if_ctrl.inframe'range=>'0');
    seg_bus_if_ctrl.eop_empty(seg_bus_if_ctrl.eop_empty'range) <= (seg_bus_if_ctrl.eop_empty'range=>(seg_bus_if_ctrl.eop_empty(0)'range=>'0'));
  end procedure;

end package body seg_bus_package_common;
