--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- IPv6 protocol package utilizing the protocol_tb_package.vhd framework.
-- Provides a record for easily defining the IPv6 header.
-- The record abstracts the header formatting which is done later by internal functions.
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.protocol_tb_package.all;

package ipv6_tb_package is

  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type ipv6_header_def is record
    version       : std_logic_vector(3 downto 0);
    traffic_class : std_logic_vector(7 downto 0);
    flow_label    : std_logic_vector(19 downto 0);
    playload_len  : std_logic_vector(15 downto 0);
    next_header   : std_logic_vector(7 downto 0);
    hop_limit     : std_logic_vector(7 downto 0);
    ipv6_sa       : std_logic_vector(127 downto 0);
    ipv6_da       : std_logic_vector(127 downto 0);
  end record;

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant ipv6_header_null : ipv6_header_def := (
    version       => std_logic_vector(to_unsigned(6, 4)),
    traffic_class => (others=>'0'),
    flow_label    => (others=>'0'),
    playload_len  => (others=>'0'),
    next_header   => (others=>'0'),
    hop_limit     => (others=>'0'),
    ipv6_sa       => (others=>'0'),
    ipv6_da       => (others=>'0')
  );

  constant ipv6_header_byte_len : natural := 40;

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  function get_ipv6_protocol_wrapper(ipv6_header : ipv6_header_def) return protocol_wrapper_record;
end package;

package body ipv6_tb_package is
  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  function get_ipv6_protocol_wrapper(ipv6_header : ipv6_header_def) return protocol_wrapper_record is
    variable ipv6_protocol_wrapper : protocol_wrapper_record := null_protocol_wrapper;
  begin
    ipv6_protocol_wrapper.header_byte_len := ipv6_header_byte_len;

    ipv6_protocol_wrapper.header_data(0) := ipv6_header.version & ipv6_header.traffic_class(7 downto 4);
    ipv6_protocol_wrapper.header_data(1) := ipv6_header.traffic_class(3 downto 0) & ipv6_header.flow_label(19 downto 16);
    ipv6_protocol_wrapper.header_data(2) := ipv6_header.flow_label(15 downto 8);
    ipv6_protocol_wrapper.header_data(3) := ipv6_header.flow_label(7 downto 0);
    ipv6_protocol_wrapper.header_data(4) := ipv6_header.playload_len(15 downto 8);
    ipv6_protocol_wrapper.header_data(5) := ipv6_header.playload_len(15 downto 8);
    ipv6_protocol_wrapper.header_data(6) := ipv6_header.next_header;
    ipv6_protocol_wrapper.header_data(7) := ipv6_header.hop_limit;
    for octet in 0 to 15 loop
      ipv6_protocol_wrapper.header_data(8+octet)  := ipv6_header.ipv6_sa((16-octet)*8-1 downto (16-octet-1)*8);
      ipv6_protocol_wrapper.header_data(24+octet) := ipv6_header.ipv6_da((16-octet)*8-1 downto (16-octet-1)*8);
    end loop;
    return ipv6_protocol_wrapper;
  end function;
end package body;