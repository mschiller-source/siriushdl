--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- UDP protocol package utilizing the protocol_tb_package.vhd framework.
-- Provides a record for easily defining the UDP header.
-- The record abstracts the header formatting which is done later by internal functions.
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;

library siriushdl;
  use siriushdl.protocol_tb_package.all;

package udp_package is
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type udp_header_def is record
    src_port  : std_logic_vector(15 downto 0);
    dest_port : std_logic_vector(15 downto 0);
    length    : std_logic_vector(15 downto 0);
    checksum  : std_logic_vector(15 downto 0);
  end record;

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant udp_header_null : udp_header_def := (
    src_port  => (others=>'0'),
    dest_port => (others=>'0'),
    length    => (others=>'0'),
    checksum  => (others=>'0')
  );

  constant udp_header_byte_len : natural := 8;
  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  function get_udp_protocol_wrapper(udp_header : udp_header_def) return protocol_wrapper_record;
end package;

package body udp_package is
  function get_udp_protocol_wrapper(udp_header : udp_header_def) return protocol_wrapper_record is
    variable udp_protocol_wrapper : protocol_wrapper_record := null_protocol_wrapper;
  begin
    udp_protocol_wrapper.header_byte_len := udp_header_byte_len;

    udp_protocol_wrapper.header_data(0)  := udp_header.src_port(15 downto 8);
    udp_protocol_wrapper.header_data(1)  := udp_header.src_port(7 downto 0);
    udp_protocol_wrapper.header_data(2)  := udp_header.dest_port(15 downto 8);
    udp_protocol_wrapper.header_data(3)  := udp_header.dest_port(7 downto 0);
    udp_protocol_wrapper.header_data(4)  := udp_header.length(15 downto 8);
    udp_protocol_wrapper.header_data(5)  := udp_header.length(7 downto 0);
    udp_protocol_wrapper.header_data(6)  := udp_header.checksum(15 downto 8);
    udp_protocol_wrapper.header_data(7)  := udp_header.checksum(7 downto 0);

    udp_protocol_wrapper.trailer_present := false;

    udp_protocol_wrapper.trailer_data    := (others=>(others=>'0'));
    return udp_protocol_wrapper;
  end function;
end package body;