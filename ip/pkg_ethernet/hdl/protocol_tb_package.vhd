--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- An extensible framework for creating and managing protocols
--
-- The protocol_wrapper_record is a common data structure for housing:
--  1. The header (anything prior to the payload)
--  2. The trailer(anything after the payload)
--
-- Any protocol that intends to use this framework is required to return its header and trailer as a protocol_wrapper_record.
-- See ethernet_tb_package.vhd get_ethernet_protocol_wrapper(...) procedure for an example.
--
-- The protocol_wrapper_record is not responsible for housing the actual payload because
-- the payload may change on a per-packet basis (random payloads) at time of packet generation (not frame definition).
-- Since all protocols using this framework use the protocol_wrapper_record, there is a limitation on the
-- total size of the header stack and trailer stack of 512 bytes each. As the protocols are encapsulated,
-- the headers are concatenated into a yet another protocol_wrapper_record which is still limited to
-- 512 bytes of header and trailer each.
--
--    For each subsequent encapsulation, the size of the header and trailer grow.
--
--      udp_wrapper:      UDP Header      >>> [inner protocol] <<<
--      ipv6_wrapper:     IPv6 Header     >>> [inner protocol] <<<
--      ethernet_wrapper: Ethernet Header >>> [inner protocol] <<< FCS
--
--      1. new_wrapper := encapsulate_protocol(ipv6_wrapper, udp_wrapper);
--          new_wrapper:  IPv6 Header & UDP Header >>> [inner protocol] <<< 
--
--      2. new_wrapper:= encapsulate_protocol(ethernet_wrapper, new_wrapper);
--          Ethernet Header & IPv6 Header & UDP Header >>> [inner protocol] <<< FCS
--      
-- Supporting packages (e.g. seg_bus_if_package.vhd) may convert the protocol_wrapper_record and corresponding payload
-- into a protocol_frame_record which is a raw representation of that frame to be transmitted. Doing so requires
-- attention to RAM utilization since a protocol_frame_record requires a minimum of 16384 bytes per instance.
--
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.random_tb_package.rand_int;

package protocol_tb_package is
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------

  --------------------------------
  -- Data Structures
  --------------------------------
  -- Used by all protocols (Ethernet, IPv6, UDP, etc.) to make a distinction between header and trailer.
  -- Notably does not contain a payload so that payload can easily be inserted at transmission time.
  -- This allows for random payloads while preserving the header/trailer information on a per-flow basis.
  type protocol_wrapper_record is record
    header_byte_len          : natural;
    header_data              : slv_array(0 to 511)(7 downto 0);
    trailer_present          : boolean;
    trailer_byte_len         : natural;
    trailer_data             : slv_array(0 to 511)(7 downto 0);
  end record;

  -- Used to represent a raw frame containing header + payload + trailer
  -- A transmission interface can use the record to blindly transmit
  -- the contents of the record
  type protocol_frame_record is record
    frame_byte_len  : natural;
    frame_data      : slv_array(0 to 16383)(7 downto 0);
  end record;

  type protocol_frame_record_array is array (natural range <>) of protocol_frame_record;

  --------------------------------
  -- Config/State Structures
  --------------------------------
  -- Record for containing all relevant options for how to generate payload
  type payload_config_record is record
    payload_byte_len : natural;
    payload_fill_mode : natural;
    payload_byte      : std_logic_vector(7 downto 0);
  end record;

  -- Record to keep track of important state information needed to generate certain types of payloads
  type payload_state_record is record
    seed1        : natural;
    seed2        : natural;
    payload_byte : unsigned(7 downto 0);
  end record;


  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant null_protocol_wrapper : protocol_wrapper_record := (
    header_byte_len  => 0,
    header_data      => (others=>(others=>'0')),
    trailer_present  => false,
    trailer_byte_len => 0,
    trailer_data     => (others=>(others=>'0'))
  );

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  function encapsulate_protocol(outer_protocol, inner_protocol: protocol_wrapper_record) return protocol_wrapper_record;

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure get_payload_byte(         payload_config    : in    payload_config_record;
                             variable payload_state     : inout payload_state_record);

  procedure generate_protocol_frame(         protocol_wrapper : in    protocol_wrapper_record;
                                             payload_config   : in    payload_config_record;
                                    variable payload_state    : inout payload_state_record;
                                    variable protocol_frame   : out   protocol_frame_record);
end package;

package body protocol_tb_package is

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  function encapsulate_protocol(outer_protocol, inner_protocol: protocol_wrapper_record) return protocol_wrapper_record is
    variable encapsulated_protocol   : protocol_wrapper_record := null_protocol_wrapper;
    variable encapsulated_byte_index : natural;
  begin
    -------------
    -- Headers
    -------------
    encapsulated_protocol.header_byte_len := outer_protocol.header_byte_len + inner_protocol.header_byte_len;

    encapsulated_byte_index := 0;
    if (outer_protocol.header_byte_len/=0) then
      for protocol_byte_index in 0 to outer_protocol.header_byte_len-1 loop
        encapsulated_protocol.header_data(encapsulated_byte_index) := outer_protocol.header_data(protocol_byte_index);
        encapsulated_byte_index := encapsulated_byte_index + 1;
      end loop;
    end if;

    if (inner_protocol.header_byte_len/=0) then
      for protocol_byte_index in 0 to inner_protocol.header_byte_len-1 loop
        encapsulated_protocol.header_data(encapsulated_byte_index) := inner_protocol.header_data(protocol_byte_index);
        encapsulated_byte_index := encapsulated_byte_index + 1;
      end loop;
    end if;

    -------------
    -- Trailers
    -------------
    encapsulated_protocol.trailer_byte_len := outer_protocol.trailer_byte_len + inner_protocol.trailer_byte_len;

    -- Reuse (and reset) the byte index to do the trailer data
    -- Reverse order so the inner protocol's trailer is bookended by the out protocol's trailer
    encapsulated_byte_index := 0;
    if (inner_protocol.trailer_byte_len/=0) then
      for protocol_byte_index in 0 to inner_protocol.trailer_byte_len-1 loop
        encapsulated_protocol.trailer_data(encapsulated_byte_index) := inner_protocol.trailer_data(protocol_byte_index);
        encapsulated_byte_index := encapsulated_byte_index + 1;
      end loop;
    end if;

    if (outer_protocol.trailer_byte_len/=0) then
      for protocol_byte_index in 0 to outer_protocol.trailer_byte_len-1 loop
        encapsulated_protocol.trailer_data(encapsulated_byte_index) := outer_protocol.trailer_data(protocol_byte_index);
        encapsulated_byte_index := encapsulated_byte_index + 1;
      end loop;
    end if;

    return encapsulated_protocol;

  end function;

  --------------------------------------------
  --------------------------------------------
  -- Procedures
  --------------------------------------------
  --------------------------------------------
  procedure get_payload_byte(         payload_config : in    payload_config_record;
                             variable payload_state  : inout payload_state_record) is
    variable payload_byte_int : natural;
  begin
    if(payload_config.payload_fill_mode=0) then
      -- Fixed payload
      payload_state.payload_byte := unsigned(payload_config.payload_byte);
    elsif(payload_config.payload_fill_mode=1) then
      -- Incrementing payload
      payload_state.payload_byte := payload_state.payload_byte+1;
    else -- payload_fill_mode=2
      -- Random payload
      rand_int(0, 255, payload_state.seed1, payload_state.seed2, payload_byte_int);
      payload_state.payload_byte := to_unsigned(payload_byte_int,8);
    end if;
  end procedure;

  procedure generate_protocol_frame(         protocol_wrapper : in    protocol_wrapper_record;
                                             payload_config   : in    payload_config_record;
                                    variable payload_state    : inout payload_state_record;
                                    variable protocol_frame   : out   protocol_frame_record) is
     variable frame_byte_index : natural;
  begin
    
    protocol_frame.frame_byte_len := protocol_wrapper.header_byte_len + payload_config.payload_byte_len + protocol_wrapper.trailer_byte_len;

    frame_byte_index := 0;
    if(protocol_wrapper.header_byte_len/=0) then
      for wrapper_byte_index in 0 to protocol_wrapper.header_byte_len-1 loop
        protocol_frame.frame_data(frame_byte_index) := protocol_wrapper.header_data(wrapper_byte_index);
        frame_byte_index := frame_byte_index + 1;
      end loop;
    end if;

    if(payload_config.payload_byte_len/=0) then
      for payload_byte_index in 0 to payload_config.payload_byte_len-1 loop
        get_payload_byte(payload_config, payload_state);
        protocol_frame.frame_data(frame_byte_index) := std_logic_vector(payload_state.payload_byte);
        frame_byte_index := frame_byte_index + 1;
      end loop; 
    end if;

    if(protocol_wrapper.trailer_byte_len/=0) then
      for wrapper_byte_index in 0 to protocol_wrapper.trailer_byte_len-1 loop
        protocol_frame.frame_data(frame_byte_index) := protocol_wrapper.trailer_data(wrapper_byte_index);
        frame_byte_index := frame_byte_index + 1;
      end loop;
    end if;
  end procedure;
end package body;