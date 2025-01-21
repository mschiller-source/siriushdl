library ieee;
  use ieee.std_logic_1164.all;
  use ieee.math_real.uniform;
  use ieee.math_real.floor;

library siriushdl;
  use siriushdl.pkg_sirius_def.slv_array;

library work;
  use work.protocol_package.all;

package ethernet_package is
    --------------------------------------------
    --------------------------------------------
    -- Constants
    --------------------------------------------
    --------------------------------------------
    constant max_frame_bytes : natural := 9600;
    constant min_frame_bytes : natural := 64;

    constant ethernet_header_2_vlan_tags_byte_len : natural := 6 + -- MAC DA
                                                               6 + -- MAC SA
                                                               4 + -- VLAN1 Tag
                                                               4 + -- VLAN2 Tag
                                                               2;  -- Ethertype

    constant ethernet_header_1_vlan_tags_byte_len : natural := 6 + -- MAC DA
                                                               6 + -- MAC SA
                                                               4 + -- VLAN1 Tag
                                                               2;  -- Ethertype

    constant ethernet_header_0_vlan_tags_byte_len : natural := 6 + -- MAC DA
                                                               6 + -- MAC SA
                                                               2;  -- Ethertype

    --------------------------------------------
    --------------------------------------------
    -- Types
    --------------------------------------------
    --------------------------------------------

    ----------------------------------------------------------------------------------
    -- Ethernet Definitions
    ----------------------------------------------------------------------------------
    type vlan_tag_def is record
      tpid : std_logic_vector(15 downto 0);
      prio : std_logic_vector(2 downto 0);
      dei  : std_logic_vector(0 downto 0);
      vid  : std_logic_vector(11 downto 0);
    end record;

    type ethernet_frame_header_def is record
      mac_da          : std_logic_vector(47 downto 0);
      mac_sa          : std_logic_vector(47 downto 0);
      vlan1_tag_valid : std_logic;
      vlan1_tag       : vlan_tag_def;
      vlan2_tag_valid : std_logic;
      vlan2_tag       : vlan_tag_def;
      ether_type      : std_logic_vector(15 downto 0);
    end record;

    subtype fcs_def is std_logic_vector(31 downto 0);

    type ethernet_frame_def is record
      ethernet_frame_header : ethernet_frame_header_def;
      use_provided_fcs      : boolean;
      fcs                   : fcs_def;
    end record;

    --------------------------------------------
    --------------------------------------------
    -- (more) Constants
    --------------------------------------------
    --------------------------------------------
    constant vlan_tag_null : vlan_tag_def := (
      tpid => (others=>'0'), 
      prio => (others=>'0'), 
      dei  => "0",
      vid  => (others=>'0') 
    );

    constant ethernet_frame_header_null : ethernet_frame_header_def := (
      mac_da         => (others=>'0'), 
      mac_sa         => (others=>'0'), 
      vlan1_tag_valid=> '0',
      vlan1_tag      => vlan_tag_null,
      vlan2_tag_valid=> '0',
      vlan2_tag      => vlan_tag_null,
      ether_type     => (others=>'0') 
    );

    constant ethernet_frame_def_null : ethernet_frame_def := (
      ethernet_frame_header => ethernet_frame_header_null,
      use_provided_fcs      => false,
      fcs                   => (others=>'0')
    );

    --------------------------------------------
    --------------------------------------------
    -- Functions
    --------------------------------------------
    --------------------------------------------
    function get_vlan_tag_as_bytes(vlan_tag : vlan_tag_def) return slv_array;
    function get_ethernet_header_as_bytes(ethernet_frame_header : ethernet_frame_header_def) return slv_array;
    function get_fcs_as_bytes(fcs : fcs_def) return slv_array;
    function get_ethernet_protocol_wrapper(frame_config : ethernet_frame_def) return protocol_wrapper_record;
    function add_fcs_to_frame(protocol_frame_no_fcs : protocol_frame_record) return protocol_frame_record;

end package;

package body ethernet_package is
    --------------------------------------------
    --------------------------------------------
    -- Functions
    --------------------------------------------
    --------------------------------------------
    function get_vlan_tag_as_bytes(vlan_tag : vlan_tag_def) return slv_array is
      variable vlan_tag_bytes : slv_array(0 to 3)(7 downto 0) := (others=>(others=>'0'));
    begin
      vlan_tag_bytes(0) := vlan_tag.tpid(15 downto 8);
      vlan_tag_bytes(1) := vlan_tag.tpid(7 downto 0);
      vlan_tag_bytes(2) := vlan_tag.prio(2 downto 0) & vlan_tag.dei & vlan_tag.vid(11 downto 8);
      vlan_tag_bytes(3) := vlan_tag.vid(7 downto 0);
      return vlan_tag_bytes;
    end function;

    function get_ethernet_header_as_bytes(ethernet_frame_header : ethernet_frame_header_def) return slv_array is
      -- Start with a slv_array that is the largest necessary and return ranges of those
      variable ethernet_header_bytes : slv_array(0 to ethernet_header_2_vlan_tags_byte_len-1)(7 downto 0) := (others=>(others=>'0'));
    begin
      -- MAC DA
      ethernet_header_bytes(0)  := ethernet_frame_header.mac_da(47 downto 40);
      ethernet_header_bytes(1)  := ethernet_frame_header.mac_da(39 downto 32);
      ethernet_header_bytes(2)  := ethernet_frame_header.mac_da(31 downto 24);
      ethernet_header_bytes(3)  := ethernet_frame_header.mac_da(23 downto 16);
      ethernet_header_bytes(4)  := ethernet_frame_header.mac_da(15 downto 8);
      ethernet_header_bytes(5)  := ethernet_frame_header.mac_da(7 downto 0);
      
      -- MAC SA
      ethernet_header_bytes(6)  := ethernet_frame_header.mac_sa(47 downto 40);
      ethernet_header_bytes(7)  := ethernet_frame_header.mac_sa(39 downto 32);
      ethernet_header_bytes(8)  := ethernet_frame_header.mac_sa(31 downto 24);
      ethernet_header_bytes(9)  := ethernet_frame_header.mac_sa(23 downto 16);
      ethernet_header_bytes(10) := ethernet_frame_header.mac_sa(15 downto 8);
      ethernet_header_bytes(11) := ethernet_frame_header.mac_sa(7 downto 0);
    
      if(ethernet_frame_header.vlan1_tag_valid='0') then
        assert (ethernet_frame_header.vlan2_tag_valid='0') report "ethernet_package.vhd: vlan2_tag_valid is ignored since vlan1_tag_valid='0'." severity warning;
        ethernet_header_bytes(12) := ethernet_frame_header.ether_type(15 downto 8);
        ethernet_header_bytes(13) := ethernet_frame_header.ether_type(7 downto 0);
        return ethernet_header_bytes(0 to ethernet_header_0_vlan_tags_byte_len-1);
      else -- ethernet_frame_header.vlan1_tag_valid='1'
        ethernet_header_bytes(12 to 15) := get_vlan_tag_as_bytes(ethernet_frame_header.vlan1_tag);

        if(ethernet_frame_header.vlan2_tag_valid='0') then
          ethernet_header_bytes(16) := ethernet_frame_header.ether_type(15 downto 8);
          ethernet_header_bytes(17) := ethernet_frame_header.ether_type(7 downto 0);
          return ethernet_header_bytes(0 to ethernet_header_1_vlan_tags_byte_len-1);

        else -- ethernet_frame_header.vlan2_tag_valid='1'
          ethernet_header_bytes(16 to 19) := get_vlan_tag_as_bytes(ethernet_frame_header.vlan2_tag);
          ethernet_header_bytes(20) := ethernet_frame_header.ether_type(15 downto 8);
          ethernet_header_bytes(21) := ethernet_frame_header.ether_type(7 downto 0);
          return ethernet_header_bytes(0 to ethernet_header_2_vlan_tags_byte_len-1);
        end if;
      end if;
    end function;


    function get_fcs_as_bytes(fcs : fcs_def) return slv_array is
      variable fcs_bytes : slv_array(0 to 3)(7 downto 0) := (others=>(others=>'0'));
    begin
      fcs_bytes(0) := fcs(31 downto 24);
      fcs_bytes(1) := fcs(23 downto 16);
      fcs_bytes(2) := fcs(15 downto 8);
      fcs_bytes(3) := fcs(7 downto 0);
      return fcs_bytes;
    end function;

    function get_ethernet_protocol_wrapper(frame_config : ethernet_frame_def) return protocol_wrapper_record is
      variable protocol_wrapper : protocol_wrapper_record := null_protocol_wrapper;
      variable byte_index       : natural := 0;
    begin
      byte_index := 0;
      -- Get the Ethernet header first
      if(frame_config.ethernet_frame_header.vlan1_tag_valid='0') then
        assert (frame_config.ethernet_frame_header.vlan2_tag_valid='0') report "ethernet_package.vhd: Ignoring VLAN2 since vlan1_tag_valid=0" severity warning;
        protocol_wrapper.header_data(byte_index to byte_index+ethernet_header_0_vlan_tags_byte_len-1) := get_ethernet_header_as_bytes(frame_config.ethernet_frame_header);
        byte_index := byte_index + ethernet_header_0_vlan_tags_byte_len;
      else
        if(frame_config.ethernet_frame_header.vlan2_tag_valid='0') then
          protocol_wrapper.header_data(byte_index to byte_index+ethernet_header_1_vlan_tags_byte_len-1) := get_ethernet_header_as_bytes(frame_config.ethernet_frame_header);
          byte_index := byte_index + ethernet_header_1_vlan_tags_byte_len;
        else
          protocol_wrapper.header_data(byte_index to byte_index+ethernet_header_2_vlan_tags_byte_len-1) := get_ethernet_header_as_bytes(frame_config.ethernet_frame_header);
          byte_index := byte_index + ethernet_header_2_vlan_tags_byte_len;
        end if;
      end if;

      protocol_wrapper.header_byte_len := byte_index + 1;

      -- Finally add the FCS
      if(frame_config.use_provided_fcs) then
        protocol_wrapper.trailer_byte_len := 4;
        protocol_wrapper.trailer_data(0 to 3):= get_fcs_as_bytes(frame_config.fcs);
      else
        protocol_wrapper.trailer_byte_len := 0;
        protocol_wrapper.trailer_data(0 to 3):= (others=>(others=>'0'));
      end if;
      
      return protocol_wrapper;
    end function;

    function add_fcs_to_frame(protocol_frame_no_fcs : protocol_frame_record) return protocol_frame_record is
      constant ethernet_fcs_poly       : std_logic_vector(32 downto 0) := b"1" & x"04C11DB7";
      variable remainder               : std_logic_vector(32 downto 0);
      constant frame_byte_len_no_fcs   : natural := protocol_frame_no_fcs.frame_byte_len;
      constant frame_bit_len_no_fcs    : natural := frame_byte_len_no_fcs*8;
      variable byte_index              : natural;
      variable bit_index               : natural range 7 downto 0;
      variable protocol_frame_with_fcs : protocol_frame_record;
    begin
      -- Prepare the frame with FCS
      -- The n bits of the message M(x) are considered a coefficient of the polynomial of degree n-1
      -- For a 32-bit CRC, multiply the 32-bits from the message by x^32
      -- M(x) * x^32
      -- Multiplication by x^32 is equivalent to padding by 32 bits
      protocol_frame_with_fcs.frame_byte_len := protocol_frame_no_fcs.frame_byte_len + 4;

      protocol_frame_with_fcs.frame_data     := protocol_frame_no_fcs.frame_data;

      protocol_frame_with_fcs.frame_data(protocol_frame_with_fcs.frame_byte_len-4 to protocol_frame_with_fcs.frame_byte_len-1) := (others=>(others=>'0'));
      
      -- Ethernet complements the first 32-bit round during CRC calc (see IEEE 802.3 Section 3.2.9)
      remainder(32 downto 25) := not(protocol_frame_with_fcs.frame_data(0));
      remainder(24 downto 17) := not(protocol_frame_with_fcs.frame_data(1));
      remainder(16 downto  9) := not(protocol_frame_with_fcs.frame_data(2));
      remainder( 8 downto  1) := not(protocol_frame_with_fcs.frame_data(3));
      remainder(           0) := protocol_frame_with_fcs.frame_data(4)(7);

      -- The very next bit used in the CRC calculation will be the most significant unused bit in the active byte
      -- Just grabbed the first 4+ bytes to form the first 33-bit word of the CRC computation
      -- byte_index should reference the byte of the frame to pull the next bit in the next round 
      -- bit_index should reference the bit in the byte_index to pull next for the next round 
      byte_index := 4;
      bit_index := 6;

      -- For each bit of the message (i.e. without FCS) run polynomial long division with polynomial as the divisor
      for i in 0 to frame_bit_len_no_fcs-1 loop

        if(remainder(32)='1') then
          -- Multiply the polynomial by '1' and subtract from the 32-bit slice of the message
          remainder := remainder xor ethernet_fcs_poly;
        else
          -- Multiply the polynomial by '0' and subtract from the 32-bit slice of the message
          remainder := remainder;
        end if;

        -- The remainder is computed by left-shifting and adding the next bit of the message as the least significant bit
        remainder(32 downto 1) := remainder(31 downto 0);
        remainder(0) := protocol_frame_with_fcs.frame_data(byte_index)(bit_index);

        -- Update the indices for next round
        if(bit_index=0) then
          -- Just used the last bit of the current byte
          -- Point to the next byte and most significant unused bit
          byte_index := byte_index + 1;
          bit_index := 7;
        else
          -- Only update the bit index until the last bit of the byte is used (bit_index=0)
          bit_index := bit_index - 1;
        end if;
      end loop;

      -- Ethernet complements the remainder after the last round of CRC calc (see IEEE 802.3 Section 3.2.9)
      remainder := not(remainder);

      -- Add the FCS
      protocol_frame_with_fcs.frame_data(protocol_frame_with_fcs.frame_byte_len-4 to protocol_frame_with_fcs.frame_byte_len-1) := get_fcs_as_bytes(remainder(32 downto 1));

      return protocol_frame_with_fcs;
    end function;



end package body;