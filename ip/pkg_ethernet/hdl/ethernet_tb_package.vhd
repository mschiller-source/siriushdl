--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Ethernet protocol package utilizing the protocol_tb_package.vhd framework.
-- Provides a record for easily defining the Ethernet header.
-- The record abstracts the header formatting which is done later by internal functions.
--
-- Also provides functions for generating FCS using two different methods:
--
--  1. update_fcs(...) will update the remainder via polynomial long division for
--     a single byte of an Ethernet frame. Note: that this leaves other portions
--     of the FCS algorithm up to implementers. Ethernet requires the first 32 bits
--     of the frame to be complemented. Additionally, Ethernet requires the final
--     remainder (32 bits) to be complemented prior to use as the FCS. This function
--     notably does NOT implement this functionality.
--
--  2. add_fcs_to_frame(...) will append a valid FCS to a protocol_frame_record making
--     use of updatea_fcs(...) to accomplish this. This function complements the first
--     32 bits of the message and 32 bits of the final remainder prior to appending
--     the remainder as the FCS.
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.math_real.uniform;
  use ieee.math_real.floor;
  use ieee.numeric_std.all;

use std.textio.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.protocol_tb_package.all;

package ethernet_tb_package is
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

    -- List of common TPIDs
    constant c_vlan_tpid1 : std_logic_vector(15 downto 0) := x"8100";
    constant c_vlan_tpid2 : std_logic_vector(15 downto 0) := x"9100";
    constant c_vlan_tpid3 : std_logic_vector(15 downto 0) := x"88A8";

    constant byte_in_fcs_rem_rom : slv_array(0 to 255)(31 downto 0) := (
      0   => x"00000000",
      1   => x"04C11DB7",
      2   => x"09823B6E",
      3   => x"0D4326D9",
      4   => x"130476DC",
      5   => x"17C56B6B",
      6   => x"1A864DB2",
      7   => x"1E475005",
      8   => x"2608EDB8",
      9   => x"22C9F00F",
      10  => x"2F8AD6D6",
      11  => x"2B4BCB61",
      12  => x"350C9B64",
      13  => x"31CD86D3",
      14  => x"3C8EA00A",
      15  => x"384FBDBD",
      16  => x"4C11DB70",
      17  => x"48D0C6C7",
      18  => x"4593E01E",
      19  => x"4152FDA9",
      20  => x"5F15ADAC",
      21  => x"5BD4B01B",
      22  => x"569796C2",
      23  => x"52568B75",
      24  => x"6A1936C8",
      25  => x"6ED82B7F",
      26  => x"639B0DA6",
      27  => x"675A1011",
      28  => x"791D4014",
      29  => x"7DDC5DA3",
      30  => x"709F7B7A",
      31  => x"745E66CD",
      32  => x"9823B6E0",
      33  => x"9CE2AB57",
      34  => x"91A18D8E",
      35  => x"95609039",
      36  => x"8B27C03C",
      37  => x"8FE6DD8B",
      38  => x"82A5FB52",
      39  => x"8664E6E5",
      40  => x"BE2B5B58",
      41  => x"BAEA46EF",
      42  => x"B7A96036",
      43  => x"B3687D81",
      44  => x"AD2F2D84",
      45  => x"A9EE3033",
      46  => x"A4AD16EA",
      47  => x"A06C0B5D",
      48  => x"D4326D90",
      49  => x"D0F37027",
      50  => x"DDB056FE",
      51  => x"D9714B49",
      52  => x"C7361B4C",
      53  => x"C3F706FB",
      54  => x"CEB42022",
      55  => x"CA753D95",
      56  => x"F23A8028",
      57  => x"F6FB9D9F",
      58  => x"FBB8BB46",
      59  => x"FF79A6F1",
      60  => x"E13EF6F4",
      61  => x"E5FFEB43",
      62  => x"E8BCCD9A",
      63  => x"EC7DD02D",
      64  => x"34867077",
      65  => x"30476DC0",
      66  => x"3D044B19",
      67  => x"39C556AE",
      68  => x"278206AB",
      69  => x"23431B1C",
      70  => x"2E003DC5",
      71  => x"2AC12072",
      72  => x"128E9DCF",
      73  => x"164F8078",
      74  => x"1B0CA6A1",
      75  => x"1FCDBB16",
      76  => x"018AEB13",
      77  => x"054BF6A4",
      78  => x"0808D07D",
      79  => x"0CC9CDCA",
      80  => x"7897AB07",
      81  => x"7C56B6B0",
      82  => x"71159069",
      83  => x"75D48DDE",
      84  => x"6B93DDDB",
      85  => x"6F52C06C",
      86  => x"6211E6B5",
      87  => x"66D0FB02",
      88  => x"5E9F46BF",
      89  => x"5A5E5B08",
      90  => x"571D7DD1",
      91  => x"53DC6066",
      92  => x"4D9B3063",
      93  => x"495A2DD4",
      94  => x"44190B0D",
      95  => x"40D816BA",
      96  => x"ACA5C697",
      97  => x"A864DB20",
      98  => x"A527FDF9",
      99  => x"A1E6E04E",
      100 => x"BFA1B04B",
      101 => x"BB60ADFC",
      102 => x"B6238B25",
      103 => x"B2E29692",
      104 => x"8AAD2B2F",
      105 => x"8E6C3698",
      106 => x"832F1041",
      107 => x"87EE0DF6",
      108 => x"99A95DF3",
      109 => x"9D684044",
      110 => x"902B669D",
      111 => x"94EA7B2A",
      112 => x"E0B41DE7",
      113 => x"E4750050",
      114 => x"E9362689",
      115 => x"EDF73B3E",
      116 => x"F3B06B3B",
      117 => x"F771768C",
      118 => x"FA325055",
      119 => x"FEF34DE2",
      120 => x"C6BCF05F",
      121 => x"C27DEDE8",
      122 => x"CF3ECB31",
      123 => x"CBFFD686",
      124 => x"D5B88683",
      125 => x"D1799B34",
      126 => x"DC3ABDED",
      127 => x"D8FBA05A",
      128 => x"690CE0EE",
      129 => x"6DCDFD59",
      130 => x"608EDB80",
      131 => x"644FC637",
      132 => x"7A089632",
      133 => x"7EC98B85",
      134 => x"738AAD5C",
      135 => x"774BB0EB",
      136 => x"4F040D56",
      137 => x"4BC510E1",
      138 => x"46863638",
      139 => x"42472B8F",
      140 => x"5C007B8A",
      141 => x"58C1663D",
      142 => x"558240E4",
      143 => x"51435D53",
      144 => x"251D3B9E",
      145 => x"21DC2629",
      146 => x"2C9F00F0",
      147 => x"285E1D47",
      148 => x"36194D42",
      149 => x"32D850F5",
      150 => x"3F9B762C",
      151 => x"3B5A6B9B",
      152 => x"0315D626",
      153 => x"07D4CB91",
      154 => x"0A97ED48",
      155 => x"0E56F0FF",
      156 => x"1011A0FA",
      157 => x"14D0BD4D",
      158 => x"19939B94",
      159 => x"1D528623",
      160 => x"F12F560E",
      161 => x"F5EE4BB9",
      162 => x"F8AD6D60",
      163 => x"FC6C70D7",
      164 => x"E22B20D2",
      165 => x"E6EA3D65",
      166 => x"EBA91BBC",
      167 => x"EF68060B",
      168 => x"D727BBB6",
      169 => x"D3E6A601",
      170 => x"DEA580D8",
      171 => x"DA649D6F",
      172 => x"C423CD6A",
      173 => x"C0E2D0DD",
      174 => x"CDA1F604",
      175 => x"C960EBB3",
      176 => x"BD3E8D7E",
      177 => x"B9FF90C9",
      178 => x"B4BCB610",
      179 => x"B07DABA7",
      180 => x"AE3AFBA2",
      181 => x"AAFBE615",
      182 => x"A7B8C0CC",
      183 => x"A379DD7B",
      184 => x"9B3660C6",
      185 => x"9FF77D71",
      186 => x"92B45BA8",
      187 => x"9675461F",
      188 => x"8832161A",
      189 => x"8CF30BAD",
      190 => x"81B02D74",
      191 => x"857130C3",
      192 => x"5D8A9099",
      193 => x"594B8D2E",
      194 => x"5408ABF7",
      195 => x"50C9B640",
      196 => x"4E8EE645",
      197 => x"4A4FFBF2",
      198 => x"470CDD2B",
      199 => x"43CDC09C",
      200 => x"7B827D21",
      201 => x"7F436096",
      202 => x"7200464F",
      203 => x"76C15BF8",
      204 => x"68860BFD",
      205 => x"6C47164A",
      206 => x"61043093",
      207 => x"65C52D24",
      208 => x"119B4BE9",
      209 => x"155A565E",
      210 => x"18197087",
      211 => x"1CD86D30",
      212 => x"029F3D35",
      213 => x"065E2082",
      214 => x"0B1D065B",
      215 => x"0FDC1BEC",
      216 => x"3793A651",
      217 => x"3352BBE6",
      218 => x"3E119D3F",
      219 => x"3AD08088",
      220 => x"2497D08D",
      221 => x"2056CD3A",
      222 => x"2D15EBE3",
      223 => x"29D4F654",
      224 => x"C5A92679",
      225 => x"C1683BCE",
      226 => x"CC2B1D17",
      227 => x"C8EA00A0",
      228 => x"D6AD50A5",
      229 => x"D26C4D12",
      230 => x"DF2F6BCB",
      231 => x"DBEE767C",
      232 => x"E3A1CBC1",
      233 => x"E760D676",
      234 => x"EA23F0AF",
      235 => x"EEE2ED18",
      236 => x"F0A5BD1D",
      237 => x"F464A0AA",
      238 => x"F9278673",
      239 => x"FDE69BC4",
      240 => x"89B8FD09",
      241 => x"8D79E0BE",
      242 => x"803AC667",
      243 => x"84FBDBD0",
      244 => x"9ABC8BD5",
      245 => x"9E7D9662",
      246 => x"933EB0BB",
      247 => x"97FFAD0C",
      248 => x"AFB010B1",
      249 => x"AB710D06",
      250 => x"A6322BDF",
      251 => x"A2F33668",
      252 => x"BCB4666D",
      253 => x"B8757BDA",
      254 => x"B5365D03",
      255 => x"B1F740B4"
    );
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
    -- Generating Ethernet Frames
    function get_vlan_tag_as_bytes(vlan_tag : vlan_tag_def) return slv_array;
    function get_ethernet_header_as_bytes(ethernet_frame_header : ethernet_frame_header_def) return slv_array;
    function get_fcs_as_bytes(fcs : fcs_def) return slv_array;
    function get_ethernet_protocol_wrapper(frame_config : ethernet_frame_def) return protocol_wrapper_record;
    function add_fcs_to_frame(protocol_frame_no_fcs : protocol_frame_record) return protocol_frame_record;
    function update_fcs(prev_remainder : std_logic_vector; byte : std_logic_vector) return std_logic_vector;



    --------------------------------------------
    --------------------------------------------
    -- Procedures
    --------------------------------------------
    --------------------------------------------
    procedure gen_fcs_rom;
    procedure parse_ethernet_header(constant fcs_included      : in  boolean;
                                             frame             : in  protocol_frame_record;
                                    variable parsed_eth_header : out ethernet_frame_def;
                                    variable inner_protocol    : out protocol_frame_record);

end package;

package body ethernet_tb_package is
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
        assert (ethernet_frame_header.vlan2_tag_valid='0') report "ethernet_tb_package.vhd: vlan2_tag_valid is ignored since vlan1_tag_valid='0'." severity warning;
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
        assert (frame_config.ethernet_frame_header.vlan2_tag_valid='0') report "ethernet_tb_package.vhd: Ignoring VLAN2 since vlan1_tag_valid=0" severity warning;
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
      --constant ethernet_fcs_poly       : std_logic_vector(32 downto 0) := b"1" & x"04C11DB7";
      --constant frame_byte_len_no_fcs   : natural := protocol_frame_no_fcs.frame_byte_len;
      --constant frame_bit_len_no_fcs    : natural := frame_byte_len_no_fcs*8;
      variable protocol_frame_byte     : protocol_frame_record;
      variable remainder               : std_logic_vector(31 downto 0);
      --variable byte_index              : natural;
      --variable bit_index               : natural range 7 downto 0;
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
      
      -- Initialize to 1's to invert that first 32-bits of the message as required by Ethernet
      remainder := (others=>'1');

      protocol_frame_byte.frame_byte_len := 1;
      for byte in 0 to protocol_frame_no_fcs.frame_byte_len-1 loop
        protocol_frame_byte.frame_data(0) := protocol_frame_no_fcs.frame_data(byte);
        remainder := update_fcs(remainder, protocol_frame_byte.frame_data(0));
      end loop;

      -- Ethernet complements the remainder after the last round of CRC calc (see IEEE 802.3 Section 3.2.9)
      remainder := not(remainder);

      -- Add the FCS
      protocol_frame_with_fcs.frame_data(protocol_frame_with_fcs.frame_byte_len-4 to protocol_frame_with_fcs.frame_byte_len-1) := get_fcs_as_bytes(remainder);

      return protocol_frame_with_fcs;
    end function;

    function update_fcs(prev_remainder : std_logic_vector; byte : std_logic_vector) return std_logic_vector is
      variable next_data  : std_logic_vector(7 downto 0);
      variable unused_rem : std_logic_vector(31 downto 0);
      variable remainder  : std_logic_vector(31 downto 0);
    begin
      -- The FCS ROM calculates the remainder after polynomial division (by the Ethernet CRC-32 polynomial) given a certain input byte
      -- Add (XOR) the relevant bits of the prev_remainder to the data bytes to make sure the polynomial division is done correctly
      next_data := byte XOR prev_remainder(31 downto 24);

      -- The LS 3 bytes of the prev_remainder were not used in the polynomial division but must be accounted for
      -- After the next remainder computation, the unused portion of prev_remainder must be shifted to match the
      -- power of the output polynomial
      unused_rem(31 downto 8) := prev_remainder(23 downto 0);
      unused_rem(7 downto 0)  := (others=>'0');

      -- Get the remainder from the provided byte in isolation
      remainder := byte_in_fcs_rem_rom(to_integer(unsigned(next_data)));

      -- XOR the unused portion of the remainder with the new remainder
      remainder := remainder xor unused_rem;

      return remainder;
    end function;

    --------------------------------------------
    --------------------------------------------
    -- Procedures
    --------------------------------------------
    --------------------------------------------
    procedure gen_fcs_rom is
      file     fcs_rom_file            : text;
      variable fcs_rem_line            : line;
      constant ethernet_fcs_poly       : std_logic_vector(32 downto 0) := b"1" & x"04C11DB7";
      variable byte_array_mult         : slv_array(0 to 5)(7 downto 0);
      variable remainder               : std_logic_vector(32 downto 0);
      variable byte_index              : natural;
      variable bit_index               : natural range 7 downto 0;
    begin
      file_open(fcs_rom_file,"fcs_rom.txt",WRITE_MODE);

      -- Generate the remainder for each input byte using polynomial long division assuming there was no previous remainder
      -- The previous remainder can be handled externally in conjuction with the generated lookups
      for input_byte in 0 to 255 loop
        -- Prepare the frame with 4 bytes of pad for the remainder
        -- The n bits of the message M(x) are considered a coefficient of the polynomial of degree n-1
        -- For a 32-bit CRC, multiply the 32-bits from the message by x^32
        -- M(x) * x^32
        -- Multiplication by x^32 is equivalent to padding by 32 bits
        -- Multiply each slice of the message passed
        byte_array_mult(0) := std_logic_vector(to_unsigned(input_byte,8));
        byte_array_mult(1 to 5) := (others=>(others=>'0'));

        -- XOR the previous remainder with the new slice of data
        remainder(32 downto 25) := byte_array_mult(0);
        remainder(24 downto 17) := byte_array_mult(1);
        remainder(16 downto  9) := byte_array_mult(2);
        remainder( 8 downto  1) := byte_array_mult(3);
        remainder(           0) := byte_array_mult(4)(7);

        -- The very next bit used in the CRC calculation will be the most significant unused bit in the active byte
        -- Just grabbed the first 4+ bytes to form the first 33-bit word of the CRC computation
        -- byte_index should reference the byte of the frame to pull the next bit in the next round 
        -- bit_index should reference the bit in the byte_index to pull next for the next round 
        byte_index := 4;
        bit_index := 6;

        -- For each bit of the message (i.e. without FCS) run polynomial long division with polynomial as the divisor
        for i in 0 to 7 loop

          if(remainder(32)='1') then
            -- Multiply the polynomial by '1' and subtract from the 32-bit slice of the message
            remainder := remainder xor ethernet_fcs_poly;
          else
            -- Multiply the polynomial by '0' and subtract from the 32-bit slice of the message
            remainder := remainder;
          end if;

          remainder(32 downto 1) := remainder(31 downto 0);
          remainder(0) := byte_array_mult(byte_index)(bit_index);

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

        hwrite(fcs_rem_line, remainder(32 downto 1), RIGHT, 8);
        writeline(fcs_rom_file, fcs_rem_line);
      end loop;

      file_close(fcs_rom_file);
    end procedure;

    procedure parse_ethernet_header(constant fcs_included      : in  boolean;
                                             frame             : in  protocol_frame_record;
                                    variable parsed_eth_header : out ethernet_frame_def;
                                    variable inner_protocol    : out protocol_frame_record) is
      variable v_etype : std_logic_vector(15 downto 0);
    begin
      parsed_eth_header := ethernet_frame_def_null;
      parsed_eth_header.ethernet_frame_header.mac_da := frame.frame_data(0) &  frame.frame_data(1) &  frame.frame_data(2) &  frame.frame_data(3) &  frame.frame_data(4) &  frame.frame_data(5);
      parsed_eth_header.ethernet_frame_header.mac_sa := frame.frame_data(6) &  frame.frame_data(7) &  frame.frame_data(8) &  frame.frame_data(9) &  frame.frame_data(10) &  frame.frame_data(11);
      parsed_eth_header.ethernet_frame_header.mac_sa := frame.frame_data(6) &  frame.frame_data(7) &  frame.frame_data(8) &  frame.frame_data(9) &  frame.frame_data(10) &  frame.frame_data(11);

      -- Grab what is either the Ethertype or the VLAN1 TPID
      v_etype := frame.frame_data(12) & frame.frame_data(13);
      if(v_etype = c_vlan_tpid1 or 
         v_etype = c_vlan_tpid2 or 
         v_etype = c_vlan_tpid3) then
        -- This is a VLAN tag
        parsed_eth_header.ethernet_frame_header.vlan1_tag_valid := '1';
        parsed_eth_header.ethernet_frame_header.vlan1_tag.tpid := v_etype;
        parsed_eth_header.ethernet_frame_header.vlan1_tag.prio := frame.frame_data(14)(7 downto 5);
        parsed_eth_header.ethernet_frame_header.vlan1_tag.dei(0) := frame.frame_data(14)(4);
        parsed_eth_header.ethernet_frame_header.vlan1_tag.vid  := frame.frame_data(14)(3 downto 0) & frame.frame_data(15);
        
        -- Try for a second VLAN
        -- Grab what is either the Ethertype or the VLAN2 TPID
        v_etype := frame.frame_data(16) & frame.frame_data(17);
        if(v_etype = c_vlan_tpid1 or 
           v_etype = c_vlan_tpid2 or 
           v_etype = c_vlan_tpid3) then
          -- This is a VLAN tag
          parsed_eth_header.ethernet_frame_header.vlan2_tag_valid := '1';
          parsed_eth_header.ethernet_frame_header.vlan2_tag.tpid := v_etype;
          parsed_eth_header.ethernet_frame_header.vlan2_tag.prio := frame.frame_data(18)(7 downto 5);
          parsed_eth_header.ethernet_frame_header.vlan2_tag.dei(0) := frame.frame_data(18)(4);
          parsed_eth_header.ethernet_frame_header.vlan2_tag.vid  := frame.frame_data(18)(3 downto 0) & frame.frame_data(19);

          -- Stop parsing VLAN tags and assign next as ethertype
          parsed_eth_header.ethernet_frame_header.ether_type := frame.frame_data(20) &  frame.frame_data(21);

          -- Done parsing Ethernet Header
          if(fcs_included) then
            inner_protocol.frame_byte_len := frame.frame_byte_len - 22 - 4;
            inner_protocol.frame_data(0 to frame.frame_byte_len-22-4-1):= frame.frame_data(22 to frame.frame_byte_len-4-1);
          else
            inner_protocol.frame_byte_len := frame.frame_byte_len - 22;
            inner_protocol.frame_data(0 to frame.frame_byte_len-22-1):= frame.frame_data(22 to frame.frame_byte_len-1);
          end if;
        else
          -- Only one VLAN tag
          parsed_eth_header.ethernet_frame_header.ether_type := v_etype;

          -- Done parsing Ethernet Header
          if(fcs_included) then
            inner_protocol.frame_byte_len := frame.frame_byte_len - 18 - 4;
            inner_protocol.frame_data(0 to frame.frame_byte_len-18-4-1):= frame.frame_data(18 to frame.frame_byte_len-4-1);
          else
            inner_protocol.frame_byte_len := frame.frame_byte_len - 18;
            inner_protocol.frame_data(0 to frame.frame_byte_len-18-1):= frame.frame_data(18 to frame.frame_byte_len-1);
          end if;
        end if;
      else
        -- No VLAN tags
        parsed_eth_header.ethernet_frame_header.ether_type := v_etype;

        -- Done parsing Ethernet Header
        if(fcs_included) then
          inner_protocol.frame_byte_len := frame.frame_byte_len - 14 - 4;
          inner_protocol.frame_data(0 to frame.frame_byte_len-14-4-1):= frame.frame_data(14 to frame.frame_byte_len-4-1);
        else
          inner_protocol.frame_byte_len := frame.frame_byte_len - 14;
          inner_protocol.frame_data(0 to frame.frame_byte_len-14-1):= frame.frame_data(14 to frame.frame_byte_len-1);
        end if;
      end if;

      -- Now grab the FCS
      if(fcs_included) then
        parsed_eth_header.use_provided_fcs := true;
        parsed_eth_header.fcs(31 downto 24) := frame.frame_data(frame.frame_byte_len-3-1);
        parsed_eth_header.fcs(23 downto 16) := frame.frame_data(frame.frame_byte_len-2-1);
        parsed_eth_header.fcs(15 downto  8) := frame.frame_data(frame.frame_byte_len-1-1);
        parsed_eth_header.fcs(7  downto  0) := frame.frame_data(frame.frame_byte_len-0-1);
      end if;
    end procedure;

end package body;