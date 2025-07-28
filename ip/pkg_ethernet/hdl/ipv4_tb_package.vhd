--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- ipv4 protocol package utilizing the protocol_tb_package.vhd framework.
-- Provides a record for easily defining the ipv4 header.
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
  use siriushdl.pkg_sirius_def.slv_array;

package ipv4_tb_package is

  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type ipv4_header_def is record
    version      : std_logic_vector(3 downto 0);
    ihl          : std_logic_vector(3 downto 0);
    dscp         : std_logic_vector(5 downto 0);
    ecn          : std_logic_vector(1 downto 0);
    total_len    : std_logic_vector(15 downto 0);
    id           : std_logic_vector(15 downto 0);
    flags        : std_logic_vector(2 downto 0);
    frag_offset  : std_logic_vector(12 downto 0);
    ttl          : std_logic_vector(7 downto 0);
    prot         : std_logic_vector(7 downto 0);
    hdr_checksum : std_logic_vector(15 downto 0);
    ipv4_sa      : std_logic_vector(31 downto 0);
    ipv4_da      : std_logic_vector(31 downto 0);
  end record;

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant ipv4_header_null : ipv4_header_def := (
    version      => std_logic_vector(to_unsigned(4, 4)),
    ihl          => std_logic_vector(to_unsigned(5, 4)),
    dscp         => (others=>'0'),
    ecn          => (others=>'0'),
    total_len    => (others=>'0'),
    id           => (others=>'0'),
    flags        => (others=>'0'),
    frag_offset  => (others=>'0'),
    ttl          => (others=>'0'),
    prot         => (others=>'0'),
    hdr_checksum => (others=>'0'),
    ipv4_sa      => (others=>'0'),
    ipv4_da      => (others=>'0')
  );

  constant ipv4_header_byte_len : natural := 20;

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  function get_ipv4_protocol_wrapper(ipv4_header : ipv4_header_def) return protocol_wrapper_record;
  function is_ipv4_hdr_valid(ipv4_frame : protocol_frame_record) return boolean;

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure parse_ipv4_frame(         ipv4_frame            : in  protocol_frame_record;
                             variable parsed_ipv4_hdr       : out ipv4_header_def;
                             variable inner_protocol        : out protocol_frame_record;
                             variable ipv4_hdr_checksum_err : out boolean);
end package;

package body ipv4_tb_package is
  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  function get_ipv4_protocol_wrapper(ipv4_header : ipv4_header_def) return protocol_wrapper_record is
    variable v_ipv4_protocol_wrapper : protocol_wrapper_record := null_protocol_wrapper;
  begin
    v_ipv4_protocol_wrapper.header_byte_len := ipv4_header_byte_len;
    v_ipv4_protocol_wrapper.header_data(0)  := ipv4_header.version & ipv4_header.ihl;
    v_ipv4_protocol_wrapper.header_data(1)  := ipv4_header.dscp & ipv4_header.ecn;
    v_ipv4_protocol_wrapper.header_data(2)  := ipv4_header.total_len(15 downto 8);
    v_ipv4_protocol_wrapper.header_data(3)  := ipv4_header.total_len(7 downto 0);
    v_ipv4_protocol_wrapper.header_data(4)  := ipv4_header.id(15 downto 8);
    v_ipv4_protocol_wrapper.header_data(5)  := ipv4_header.id(7 downto 0);
    v_ipv4_protocol_wrapper.header_data(6)  := ipv4_header.flags & ipv4_header.frag_offset(12 downto 8);
    v_ipv4_protocol_wrapper.header_data(7)  := ipv4_header.frag_offset(7 downto 0);
    v_ipv4_protocol_wrapper.header_data(8)  := ipv4_header.ttl;
    v_ipv4_protocol_wrapper.header_data(9)  := ipv4_header.prot;
    v_ipv4_protocol_wrapper.header_data(10) := ipv4_header.hdr_checksum(15 downto 8);
    v_ipv4_protocol_wrapper.header_data(11) := ipv4_header.hdr_checksum(7 downto 0);
    for octet in 0 to 3 loop
      v_ipv4_protocol_wrapper.header_data(12+octet) := ipv4_header.ipv4_sa((4-octet)*8-1 downto (4-octet-1)*8);
      v_ipv4_protocol_wrapper.header_data(16+octet) := ipv4_header.ipv4_da((4-octet)*8-1 downto (4-octet-1)*8);
    end loop;
    return v_ipv4_protocol_wrapper;
  end function;

  -- One's complement addition of the IPv4 header over all 16-bit words in the header
  function is_ipv4_hdr_valid(ipv4_frame : protocol_frame_record) return boolean is
    variable v_checksum : unsigned(18 downto 0);
    variable v_carry    : unsigned(18 downto 0);
    variable v_slv_word : std_logic_vector(15 downto 0);
  begin
    -- Start with 0
    v_checksum := (others=>'0');
    
    -- Unsigned add all 16-bit words
    for word in 0 to (ipv4_header_byte_len*8/16)-1 loop
      v_slv_word := ipv4_frame.frame_data(word*2+0) & ipv4_frame.frame_data(word*2+1);
      v_checksum := v_checksum + unsigned(v_slv_word);
    end loop;
    
    -- For each carry, add 1 to the checksum
    -- First grab the number of carries
    v_carry := resize(v_checksum(18 downto 16),v_carry'length);
    while v_carry/=to_unsigned(0,v_carry'length) loop
      -- Reset the carries to 0 in case we carry again in the process of 
      v_checksum(18 downto 16) := "000";
      v_checksum := v_checksum + v_carry;

      -- Grab the number of carries in case the sum overflowed again
      v_carry := resize(v_checksum(18 downto 16),v_carry'length);
    end loop;

    -- Invert computation
    v_checksum := not v_checksum;

    -- Ignore extra carry bits at this point
    if(v_checksum(15 downto 0)=to_unsigned(0,16)) then
      return true;
    else
      return false;
    end if;

  end function;

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure parse_ipv4_frame(         ipv4_frame            : in  protocol_frame_record;
                             variable parsed_ipv4_hdr       : out ipv4_header_def;
                             variable inner_protocol        : out protocol_frame_record;
                             variable ipv4_hdr_checksum_err : out boolean) is
  begin
    parsed_ipv4_hdr := ipv4_header_null;

    -- Simple parsing for the IPv4 header (for now)
    parsed_ipv4_hdr.version                   := ipv4_frame.frame_data(0)(7 downto 4);
    parsed_ipv4_hdr.ihl                       := ipv4_frame.frame_data(0)(3 downto 0);
    parsed_ipv4_hdr.dscp                      := ipv4_frame.frame_data(1)(7 downto 2);
    parsed_ipv4_hdr.ecn                       := ipv4_frame.frame_data(1)(1 downto 0);
    parsed_ipv4_hdr.total_len(15 downto 8)    := ipv4_frame.frame_data(2);
    parsed_ipv4_hdr.total_len(7 downto 0)     := ipv4_frame.frame_data(3);
    parsed_ipv4_hdr.id(15 downto 8)           := ipv4_frame.frame_data(4);
    parsed_ipv4_hdr.id(7 downto 0)            := ipv4_frame.frame_data(5);
    parsed_ipv4_hdr.flags                     := ipv4_frame.frame_data(6)(7 downto 5);
    parsed_ipv4_hdr.frag_offset               := ipv4_frame.frame_data(6)(4 downto 0) & ipv4_frame.frame_data(7);
    parsed_ipv4_hdr.ttl                       := ipv4_frame.frame_data(8);
    parsed_ipv4_hdr.prot                      := ipv4_frame.frame_data(9);
    parsed_ipv4_hdr.hdr_checksum(15 downto 8) := ipv4_frame.frame_data(10);
    parsed_ipv4_hdr.hdr_checksum(7 downto 0)  := ipv4_frame.frame_data(11);
    for octet in 0 to 3 loop
      parsed_ipv4_hdr.ipv4_sa((4-octet)*8-1 downto (4-octet-1)*8) := ipv4_frame.frame_data(12+octet);
      parsed_ipv4_hdr.ipv4_da((4-octet)*8-1 downto (4-octet-1)*8) := ipv4_frame.frame_data(16+octet);
    end loop;
    
    -- Done parsing IPv4 Header
    inner_protocol.frame_byte_len := ipv4_frame.frame_byte_len - ipv4_header_byte_len;
    inner_protocol.frame_data(0 to ipv4_frame.frame_byte_len-ipv4_header_byte_len-1):= ipv4_frame.frame_data(ipv4_header_byte_len to ipv4_frame.frame_byte_len-1);
  
    ipv4_hdr_checksum_err := not is_ipv4_hdr_valid(ipv4_frame);

  end procedure;
end package body;