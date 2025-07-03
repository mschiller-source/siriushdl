--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Ethernet Protocol Engine
--
-- - Produces Ethernet data up to an including the Ethertype
-- - Produces signals to alert downstream engines of the need to start generation of their headers/data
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
  use siriushdl.pkg_sirius_def.unsigned_array;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.f_sum_slv;
  use siriushdl.seg_bus_package_common.seg_bus_if_record;
  use siriushdl.seg_bus_package_common.bytes_to_segs;
  use siriushdl.seg_bus_package_common.segs_to_bytes;
  use siriushdl.dbe_output_packetizer_package.all;

entity dbe_output_packetizer_protocol_engine_1_0 is
  port (
    i_clk                        : in  std_logic;
    i_rst                        : in  std_logic;

    -------------------------
    -- Config
    -------------------------
    i_enabled                    : in  std_logic;
    o_running                    : out std_logic;

    -------------------------
    -- Bus Control IF
    -------------------------
    i_eth_gen_start              : in  std_logic;
    i_eth_gen_sop_loc            : in  unsigned(c_num_segs_log-1 downto 0);
    i_eth_gen_en                 : in  std_logic;
    i_eth_gen_end                : in  std_logic;
    i_eth_gen_eop_loc            : in  unsigned(c_num_segs_log-1 downto 0);
    i_eth_gen_stream_config      : in  stream_config_t;

    -------------------------
    -- Egress Port Config
    -------------------------
    i_egr_port_0_config          : in  egr_port_config_t;
    i_egr_port_1_config          : in  egr_port_config_t;
    o_gen_config_err             : out std_logic;

    -------------------------
    -- Payload IF
    -------------------------
    o_prng_req                   : out std_logic;
    i_prng_valid                 : in  std_logic;
    i_prng_data                  : in  std_logic_vector(c_bytes_per_seg*8-1 downto 0);
    
    -------------------------
    -- Engine Output
    -------------------------
    o_gen_seg_bus_if             : out seg_bus_if_record(
                                          data(c_num_segs-1 downto 0)(c_bytes_per_seg*8-1 downto 0),
                                          inframe(c_num_segs-1 downto 0),
                                          eop_empty(c_num_segs-1 downto 0)(2 downto 0)
                                       )
  );
end entity;

architecture rtl of dbe_output_packetizer_protocol_engine_1_0 is
  ----------------------
  -- Types
  ----------------------

  type t_eth_frame_gen_state is (
    disabled,
    idle,
    gen_headers,
    payload
  );

  ----------------------
  -- Functions
  ----------------------
  function get_udp_hdr_blen(egr_port_config : egr_port_config_t; stream_config : stream_config_t) return natural is
    variable v_udp_hdr_blen : natural := 0;
  begin
    -- Share components
    v_udp_hdr_blen := to_integer(stream_config.blen) - 6; -- MAC DA
    v_udp_hdr_blen := v_udp_hdr_blen - 6; -- MAC SA
    v_udp_hdr_blen := v_udp_hdr_blen - 2; -- Ethertype
    if(egr_port_config.vlan_tag_cnt="00") then
      v_udp_hdr_blen := v_udp_hdr_blen - 0;
    elsif(egr_port_config.vlan_tag_cnt="01") then
      v_udp_hdr_blen := v_udp_hdr_blen - 4;
    else -- fall back to 2 VLAN tags for anything else
      v_udp_hdr_blen := v_udp_hdr_blen - 8;
    end if;
    if(egr_port_config.ethertype=c_ethertype_ipv4) then
      v_udp_hdr_blen := v_udp_hdr_blen - 20; -- Ipv4
    else
      report "dbe_output_packetizer_protocol_engine_1_0.vhd: Ethertype unsupported" severity failure;
    end if;
    return v_udp_hdr_blen;
  end function;

  function get_udp_header(egr_port_config : egr_port_config_t; stream_config : stream_config_t) return std_logic_vector is
    variable v_protocol_header : std_logic_vector(c_udp_offset_ipv4_0_vlan_sp_start  downto c_udp_offset_ipv4_0_vlan_checksum_end);
  begin
    v_protocol_header(c_udp_offset_ipv4_0_vlan_sp_start downto c_udp_offset_ipv4_0_vlan_sp_end)             := egr_port_config.udp_src_port;
    v_protocol_header(c_udp_offset_ipv4_0_vlan_dp_start downto c_udp_offset_ipv4_0_vlan_dp_end)             := egr_port_config.udp_dst_port;
    v_protocol_header(c_udp_offset_ipv4_0_vlan_blen_start downto c_udp_offset_ipv4_0_vlan_blen_end)         := std_logic_vector(to_unsigned(get_udp_hdr_blen(egr_port_config, stream_config),16));
    v_protocol_header(c_udp_offset_ipv4_0_vlan_checksum_start downto c_udp_offset_ipv4_0_vlan_checksum_end) := (others=>'0');
    return v_protocol_header;
  end function;

  function get_ipv4_hdr_blen(egr_port_config : egr_port_config_t; stream_config : stream_config_t) return natural is
    variable v_ipv4_hdr_blen : natural := 0;
  begin
    -- Share components
    v_ipv4_hdr_blen := to_integer(stream_config.blen) - 6; -- MAC DA
    v_ipv4_hdr_blen := v_ipv4_hdr_blen - 6; -- MAC SA
    v_ipv4_hdr_blen := v_ipv4_hdr_blen - 2; -- Ethertype
    if(egr_port_config.vlan_tag_cnt="00") then
      v_ipv4_hdr_blen := v_ipv4_hdr_blen - 0;
    elsif(egr_port_config.vlan_tag_cnt="01") then
      v_ipv4_hdr_blen := v_ipv4_hdr_blen - 4;
    else -- fall back to 2 VLAN tags for anything else
      v_ipv4_hdr_blen := v_ipv4_hdr_blen - 8;
    end if;
    return v_ipv4_hdr_blen;
  end function;

  function get_ipv4_header(egr_port_config : egr_port_config_t; stream_config : stream_config_t) return std_logic_vector is
    variable v_protocol_header : std_logic_vector(c_ipv4_offset_0_vlan_ver_start  downto c_ipv4_offset_0_vlan_da_end);
  begin
    v_protocol_header(c_ipv4_offset_0_vlan_ver_start downto c_ipv4_offset_0_vlan_ver_end)           := x"4";
    v_protocol_header(c_ipv4_offset_0_vlan_ihl_start downto c_ipv4_offset_0_vlan_ihl_end)           := x"5";
    v_protocol_header(c_ipv4_offset_0_vlan_dscp_start downto c_ipv4_offset_0_vlan_dscp_end)         := egr_port_config.ipv4_dscp;
    v_protocol_header(c_ipv4_offset_0_vlan_ecn_start downto c_ipv4_offset_0_vlan_ecn_end)           := "00";
    v_protocol_header(c_ipv4_offset_0_vlan_blen_start downto c_ipv4_offset_0_vlan_blen_end)         := std_logic_vector(to_unsigned(get_ipv4_hdr_blen(egr_port_config, stream_config),16));
    v_protocol_header(c_ipv4_offset_0_vlan_id_start downto c_ipv4_offset_0_vlan_id_end)             := x"0000";
    v_protocol_header(c_ipv4_offset_0_vlan_flags_start downto c_ipv4_offset_0_vlan_flags_end)       := "000";
    v_protocol_header(c_ipv4_offset_0_vlan_frag_start downto c_ipv4_offset_0_vlan_frag_end)         := "0000000000000";
    v_protocol_header(c_ipv4_offset_0_vlan_ttl_start downto c_ipv4_offset_0_vlan_ttl_end)           := x"FF";
    v_protocol_header(c_ipv4_offset_0_vlan_prot_start downto c_ipv4_offset_0_vlan_prot_end)         := x"11"; -- UDP
    v_protocol_header(c_ipv4_offset_0_vlan_checksum_start downto c_ipv4_offset_0_vlan_checksum_end) := x"0000";
    v_protocol_header(c_ipv4_offset_0_vlan_sa_start downto c_ipv4_offset_0_vlan_sa_end)             := egr_port_config.ip_sa(31 downto 0);
    v_protocol_header(c_ipv4_offset_0_vlan_da_start downto c_ipv4_offset_0_vlan_da_end)             := stream_config.ip_da(31 downto 0);
    return v_protocol_header;
  end function;

  function get_vlan1_tag(egr_port_config : egr_port_config_t) return std_logic_vector is
    variable v_protocol_header : std_logic_vector(c_eth_offset_vlan1_tpid_start downto c_eth_offset_vlan1_vid_end);
  begin
    v_protocol_header(c_eth_offset_vlan1_tpid_start downto c_eth_offset_vlan1_tpid_end) := egr_port_config.vlan1_tpid;
    v_protocol_header(c_eth_offset_vlan1_pbit_start downto c_eth_offset_vlan1_pbit_end) := egr_port_config.vlan1_pbits;
    v_protocol_header(c_eth_offset_vlan1_dei_end)                                       := egr_port_config.vlan1_dei; -- 1 bit std_logic
    v_protocol_header(c_eth_offset_vlan1_vid_start downto c_eth_offset_vlan1_vid_end)   := egr_port_config.vlan1_vid;
    return v_protocol_header;
  end function;

  -- Reuse the sizing from VLAN1 but offset it later on when pulling the whole protocol header together
  function get_vlan2_tag(egr_port_config : egr_port_config_t) return std_logic_vector is
    variable v_protocol_header : std_logic_vector(c_eth_offset_vlan1_tpid_start downto c_eth_offset_vlan1_vid_end);
  begin
    v_protocol_header(c_eth_offset_vlan1_tpid_start downto c_eth_offset_vlan1_tpid_end) := egr_port_config.vlan2_tpid;
    v_protocol_header(c_eth_offset_vlan1_pbit_start downto c_eth_offset_vlan1_pbit_end) := egr_port_config.vlan2_pbits;
    v_protocol_header(c_eth_offset_vlan1_dei_end)                                       := egr_port_config.vlan2_dei; -- 1 bit std_logic
    v_protocol_header(c_eth_offset_vlan1_vid_start downto c_eth_offset_vlan1_vid_end)   := egr_port_config.vlan2_vid;
    return v_protocol_header;
  end function;

  function get_eth_header(egr_port_config : egr_port_config_t) return std_logic_vector is
    -- Return an SLV assuming the Ethernet header has 2 VLAN tags
    variable v_protocol_header : std_logic_vector(c_eth_offset_mac_da_start downto c_eth_offset_0_vlan_etype_end-64):=(others=>'0');
  begin
    -- MAC Addresses
    v_protocol_header(c_eth_offset_mac_da_start downto c_eth_offset_mac_da_end) := egr_port_config.mac_da;
    v_protocol_header(c_eth_offset_mac_sa_start downto c_eth_offset_mac_sa_end) := egr_port_config.mac_sa;
    -- Optional VLANs
    if(egr_port_config.vlan_tag_cnt="00") then
      -- No VLAN tags
      -- Straight to Ethertype and inner protocol
      v_protocol_header(c_eth_offset_0_vlan_etype_start downto c_eth_offset_0_vlan_etype_end) := egr_port_config.ethertype;

    elsif(egr_port_config.vlan_tag_cnt="01") then
      -- 1 VLAN tag
      v_protocol_header(c_eth_offset_vlan1_tpid_start downto c_eth_offset_vlan1_vid_end) := get_vlan1_tag(egr_port_config);
      -- Now, all offsets which are in reference to Ethernet w/ 0 VLAN tags using IPv4 are offset by 32 bits due to insertion of 1 VLAN tag
      v_protocol_header(c_eth_offset_0_vlan_etype_start-32 downto c_eth_offset_0_vlan_etype_end-32) := egr_port_config.ethertype;
    else -- fallback to using 2 tags for any other case
      -- 2 VLAN tags
      v_protocol_header(c_eth_offset_vlan1_tpid_start downto c_eth_offset_vlan1_vid_end) := get_vlan1_tag(egr_port_config);
      -- Now, VLAN1 offsets can be reused for VLAN2 by offseting it by 32-bits due to insertion of first VLAN tag
      v_protocol_header(c_eth_offset_vlan1_tpid_start-32 downto c_eth_offset_vlan1_vid_end-32) := get_vlan2_tag(egr_port_config);
      -- Now, all remaining offsets which are in reference to Ethernet w/ 0 VLAN tags using IPv4 are offset by 64 bits due to insertion of 2 VLAN tags
      v_protocol_header(c_eth_offset_0_vlan_etype_start-64 downto c_eth_offset_0_vlan_etype_end-64) := egr_port_config.ethertype;
    end if;
    return v_protocol_header;
  end function;


  function get_protocol_headers(egr_port_config : egr_port_config_t; stream_config : stream_config_t) return std_logic_vector is
    variable v_data_word     : std_logic_vector(c_data_width-1 downto 0);
    variable ipv4_header     : std_logic_vector(c_ipv4_offset_0_vlan_ver_start downto c_ipv4_offset_0_vlan_da_end);
    variable udp_header      : std_logic_vector(c_udp_offset_ipv4_0_vlan_sp_start  downto c_udp_offset_ipv4_0_vlan_checksum_end);
  begin
    ipv4_header := get_ipv4_header(egr_port_config, stream_config);
    udp_header  := get_udp_header(egr_port_config, stream_config);

    if(egr_port_config.vlan_tag_cnt="00") then
      v_data_word(c_eth_offset_mac_da_start downto c_eth_offset_0_vlan_etype_end) := get_eth_header(egr_port_config)(c_eth_offset_mac_da_start downto c_eth_offset_0_vlan_etype_end);
      if(egr_port_config.ethertype=c_ethertype_ipv4) then
        v_data_word(c_ipv4_offset_0_vlan_ver_start downto c_ipv4_offset_0_vlan_da_end) := ipv4_header;
        v_data_word(c_udp_offset_ipv4_0_vlan_sp_start  downto c_udp_offset_ipv4_0_vlan_checksum_end) := udp_header;
      else
        report "dbe_output_packetizer_protocol_engine_1_0.vhd: Ethertype unsupported" severity failure;
      end if;
    elsif(egr_port_config.vlan_tag_cnt="01") then
      v_data_word(c_eth_offset_mac_da_start downto c_eth_offset_0_vlan_etype_end-32) := get_eth_header(egr_port_config)(c_eth_offset_mac_da_start downto c_eth_offset_0_vlan_etype_end-32);
      -- Now, all offsets which are in reference to Ethernet w/ 0 VLAN tags using IPv4 are offset by 32 bits due to insertion of 1 VLAN tag
      if(egr_port_config.ethertype=c_ethertype_ipv4) then
        v_data_word(c_ipv4_offset_0_vlan_ver_start-32 downto c_ipv4_offset_0_vlan_da_end-32) := ipv4_header;
        v_data_word(c_udp_offset_ipv4_0_vlan_sp_start-32  downto c_udp_offset_ipv4_0_vlan_checksum_end-32) := udp_header;
      else
        report "dbe_output_packetizer_protocol_engine_1_0.vhd: Ethertype unsupported" severity failure;
      end if;
    else
      v_data_word(c_eth_offset_mac_da_start downto c_eth_offset_0_vlan_etype_end-64) := get_eth_header(egr_port_config)(c_eth_offset_mac_da_start downto c_eth_offset_0_vlan_etype_end-64);
      -- Now, all remaining offsets which are in reference to Ethernet w/ 0 VLAN tags using IPv4 are offset by 64 bits due to insertion of 2 VLAN tags
      if(egr_port_config.ethertype=c_ethertype_ipv4) then
        v_data_word(c_ipv4_offset_0_vlan_ver_start-64 downto c_ipv4_offset_0_vlan_da_end-64) := ipv4_header;
        v_data_word(c_udp_offset_ipv4_0_vlan_sp_start-64  downto c_udp_offset_ipv4_0_vlan_checksum_end-64) := udp_header;
      else
        report "dbe_output_packetizer_protocol_engine_1_0.vhd: Ethertype unsupported" severity failure;
      end if;
    end if;
    return v_data_word;
  end function;

  ----------------------
  -- Signals
  ----------------------
  signal eth_gen_en_d        : std_logic;
  signal eth_gen_end_d       : std_logic;
  signal eth_frame_gen_state : t_eth_frame_gen_state;
  signal data_valid          : std_logic;
  signal sop                 : std_logic;
  signal eop                 : std_logic;
  signal raw_data_map        : std_logic_vector(c_num_segs-1 downto 0);
  signal raw_data            : slv_array(c_num_segs-1 downto 0)(c_bytes_per_seg*8-1 downto 0);
  signal raw_data_d_map      : std_logic_vector(c_num_segs-1 downto 0);
  signal raw_data_d          : slv_array(c_num_segs-1 downto 0)(c_bytes_per_seg*8-1 downto 0);
  signal lane_en             : std_logic_vector(c_num_segs-1 downto 0);
  signal shift_index         : unsigned_array(c_num_segs-1 downto 0)(c_num_segs_log-1 downto 0);
  signal eop_empty_bytes     : unsigned(c_max_pkt_size_bytes_log downto 0);
  signal eop_map             : std_logic_vector(c_num_segs-1 downto 0);
begin

  -- Process Description:
  --  - Ethernet Engine
  --  - Generates Ethernet Data on command
  process(i_clk)
    procedure reset is
    begin
      -- Ethernet Frame Header Engine
      o_running                    <= '0';
      eth_gen_en_d                 <= '0';
      eth_gen_end_d                <= '0';
      eth_frame_gen_state          <= disabled;
      data_valid                   <= '0';
      sop                          <= '0';
      eop                          <= '0';
      raw_data_map                 <= (others=>'0');
      raw_data_d_map               <= (others=>'0');
      raw_data                     <= (others=>(others=>'0'));
      raw_data_d                   <= (others=>(others=>'0'));
      lane_en                      <= (others=>'0'); 
      eop_map                      <= (others=>'0');
      o_prng_req                   <= '0';
      o_gen_seg_bus_if.valid       <= '0';
      o_gen_seg_bus_if.inframe     <= (others=>'0');
      o_gen_seg_bus_if.data        <= (others=>(others=>'0'));
      o_gen_seg_bus_if.eop_empty   <= (others=>(others=>'0'));
    end procedure;
    variable v_data_word        : std_logic_vector(c_data_width-1 downto 0);
  begin
    if(i_clk'event and i_clk='1') then
      if(i_rst='1') then
        reset;
      else
        eth_gen_en_d <= i_eth_gen_en;
        eth_gen_end_d <= i_eth_gen_end;
        case(eth_frame_gen_state) is
          when disabled =>
            data_valid <= '0';
            o_running <= '0'; -- DEFAULT
            o_prng_req <= '1'; -- DEFAULT
            if(i_enabled='1') then
              -- Need to prime the pump such that valid random data is available
              -- when the generate is received
              o_prng_req <= '1';
              o_running <= '1';
              eth_frame_gen_state <= idle;
            end if;

          when idle =>
            data_valid <= '0';
            sop <= '0';
            eop <= '0';
            eop_map <= (others=>'0');
            o_prng_req <= '0'; -- DEFAULT
            raw_data_map <= (others=>'0'); -- DEFAULT
            lane_en <= (others=>'0'); -- DEFAULT
            -- Monitor raw i_eth_gen_en and i_eth_gen_start from here. Packet doesn't start until next state.
            -- This adds a delay to when the packet actually starts relative to i_eth_gen_en and i_eth_gen_end
            -- so monitor the delayed version from the payload state.
            if(i_enabled='0') then
              eth_frame_gen_state <= disabled;
            elsif(i_eth_gen_en='1' and i_eth_gen_start='1') then
              eth_frame_gen_state <= gen_headers;
              o_prng_req <= '1';
              eop_empty_bytes <= segs_to_bytes(i_eth_gen_stream_config.slen, c_bytes_per_seg) - i_eth_gen_stream_config.blen;
              for seg in c_num_segs-1 downto 0 loop
                if(seg<=i_eth_gen_sop_loc) then
                  raw_data_map(seg) <= '1';
                  lane_en(seg) <= '1';
                else
                  raw_data_map(seg) <= '0';
                  lane_en(seg) <= '0';
                end if;
                -- For each "destination" segment of the segmented bus, generate source segments indices.
                -- The contents of shift_index(seg) refers to which segment of raw_data (which always starts on the MS segement) needs to be applied to the real output bus.
                -- For example if shift_index(13)=3, o_gen_seg_bus_if.data(13) <= raw_data(3);
                shift_index(seg) <= seg + (c_num_segs-1-i_eth_gen_sop_loc);
              end loop;
            end if;

          when gen_headers =>
            sop <= '1';
            data_valid <= '1';
            eth_frame_gen_state <= payload;

            -- This state produces headers for protocol headers for up to 12 different packets
            --  Packets 1-3:   VDIF over UDP over IPv4 w/ {0,1,2} VLAN tags (only these are supported initially)
            --  Packets 4-6:   VDIF over UDP over IPv6 w/ {0,1,2} VLAN tags
            --  Packets 7-9:   VRT  over UDP over IPv4 w/ {0,1,2} VLAN tags
            --  Packets 10-12: VRT  over UDP over IPv6 w/ {0,1,2} VLAN tags
            o_gen_config_err <= '0'; -- DEFAULT
            if(i_eth_gen_stream_config.egr_port='0') then
              if(i_egr_port_0_config.vlan_tag_cnt="00") then
                if(i_egr_port_0_config.ethertype=c_ethertype_ipv4) then
                  -- Get protocol headers
                  v_data_word(c_eth_offset_mac_da_start downto c_udp_offset_ipv4_0_vlan_checksum_end) := get_protocol_headers(i_egr_port_0_config, i_eth_gen_stream_config)(c_eth_offset_mac_da_start downto c_udp_offset_ipv4_0_vlan_checksum_end);
                  -- Remaining Payload
                  for seg in c_num_segs-1 downto 0 loop
                    if((seg+1)*c_bytes_per_seg*8-1>=c_payload_offset_udp_ipv4_0_vlan_start and seg*c_bytes_per_seg*8<= c_payload_offset_udp_ipv4_0_vlan_start) then
                      -- Need to partially fill a segment with payload
                      v_data_word(c_udp_offset_ipv4_0_vlan_checksum_end-1 downto seg*c_bytes_per_seg*8) := i_prng_data(((c_udp_offset_ipv4_0_vlan_checksum_end-1)-(seg*c_bytes_per_seg*8)+1)-1 downto 0);
                    elsif((seg+1)*c_bytes_per_seg*8-1<=c_payload_offset_udp_ipv4_0_vlan_start) then
                      -- Segment starts completely below where the payload does
                      -- Fill the full segment
                      v_data_word((seg+1)*c_bytes_per_seg*8-1 downto seg*c_bytes_per_seg*8) := i_prng_data;
                    end if;
                  end loop;
                else
                  o_gen_config_err <= '1';
                end if;
              elsif(i_egr_port_0_config.vlan_tag_cnt="01") then
                if(i_egr_port_0_config.ethertype=c_ethertype_ipv4) then
                  -- Get protocol headers
                  v_data_word(c_eth_offset_mac_da_start downto c_udp_offset_ipv4_0_vlan_checksum_end-32) := get_protocol_headers(i_egr_port_0_config, i_eth_gen_stream_config)(c_eth_offset_mac_da_start downto c_udp_offset_ipv4_0_vlan_checksum_end);
                  -- Remaining Payload
                  for seg in c_num_segs-1 downto 0 loop
                    if((seg+1)*c_bytes_per_seg*8-1>=c_payload_offset_udp_ipv4_0_vlan_start-32 and seg*c_bytes_per_seg*8<= c_payload_offset_udp_ipv4_0_vlan_start-32) then
                      -- Need to partially fill a segment with payload
                      v_data_word(c_udp_offset_ipv4_0_vlan_checksum_end-32-1 downto seg*c_bytes_per_seg*8) := i_prng_data(((c_udp_offset_ipv4_0_vlan_checksum_end-32-1)-(seg*c_bytes_per_seg*8)+1)-1 downto 0);
                    elsif((seg+1)*c_bytes_per_seg*8-1<=c_payload_offset_udp_ipv4_0_vlan_start-32) then
                      -- Segment starts completely below where the payload does
                      -- Fill the full segment
                      v_data_word((seg+1)*c_bytes_per_seg*8-1 downto seg*c_bytes_per_seg*8) := i_prng_data;
                    end if;
                  end loop;
                else
                  o_gen_config_err <= '1';
                end if;
              else -- fall back to using 2 VLANs for all other cases
                if(i_egr_port_0_config.ethertype=c_ethertype_ipv4) then
                  -- Get protocol headers
                  v_data_word(c_eth_offset_mac_da_start downto c_udp_offset_ipv4_0_vlan_checksum_end-64) := get_protocol_headers(i_egr_port_0_config, i_eth_gen_stream_config)(c_eth_offset_mac_da_start downto c_udp_offset_ipv4_0_vlan_checksum_end);
                  -- Remaining Payload
                  for seg in c_num_segs-1 downto 0 loop
                    if((seg+1)*c_bytes_per_seg*8-1>=c_payload_offset_udp_ipv4_0_vlan_start-64 and seg*c_bytes_per_seg*8<= c_payload_offset_udp_ipv4_0_vlan_start-64) then
                      -- Need to partially fill a segment with payload
                      v_data_word(c_udp_offset_ipv4_0_vlan_checksum_end-64-1 downto seg*c_bytes_per_seg*8) := i_prng_data(((c_udp_offset_ipv4_0_vlan_checksum_end-64-1)-(seg*c_bytes_per_seg*8)+1)-1 downto 0);
                    elsif((seg+1)*c_bytes_per_seg*8-1<=c_payload_offset_udp_ipv4_0_vlan_start-64) then
                      -- Segment starts completely below where the payload does
                      -- Fill the full segment
                      v_data_word((seg+1)*c_bytes_per_seg*8-1 downto seg*c_bytes_per_seg*8) := i_prng_data;
                    end if;
                  end loop;
                else
                  o_gen_config_err <= '1';
                end if;
              end if;
            else
              if(i_egr_port_1_config.vlan_tag_cnt="00") then
                if(i_egr_port_1_config.ethertype=c_ethertype_ipv4) then
                  -- Get protocol headers
                  v_data_word(c_eth_offset_mac_da_start downto c_udp_offset_ipv4_0_vlan_checksum_end) := get_protocol_headers(i_egr_port_1_config, i_eth_gen_stream_config)(c_eth_offset_mac_da_start downto c_udp_offset_ipv4_0_vlan_checksum_end);
                  -- Remaining Payload
                  for seg in c_num_segs-1 downto 0 loop
                    if((seg+1)*c_bytes_per_seg*8-1>=c_payload_offset_udp_ipv4_0_vlan_start and seg*c_bytes_per_seg*8<= c_payload_offset_udp_ipv4_0_vlan_start) then
                      -- Need to partially fill a segment with payload
                      v_data_word(c_udp_offset_ipv4_0_vlan_checksum_end-1 downto seg*c_bytes_per_seg*8) := i_prng_data(((c_udp_offset_ipv4_0_vlan_checksum_end-1)-(seg*c_bytes_per_seg*8)+1)-1 downto 0);
                    elsif((seg+1)*c_bytes_per_seg*8-1<=c_payload_offset_udp_ipv4_0_vlan_start) then
                      -- Segment starts completely below where the payload does
                      -- Fill the full segment
                      v_data_word((seg+1)*c_bytes_per_seg*8-1 downto seg*c_bytes_per_seg*8) := i_prng_data;
                    end if;
                  end loop;
                else
                  o_gen_config_err <= '1';
                end if;
              elsif(i_egr_port_1_config.vlan_tag_cnt="01") then
                if(i_egr_port_1_config.ethertype=c_ethertype_ipv4) then
                  -- Get protocol headers
                  v_data_word(c_eth_offset_mac_da_start downto c_udp_offset_ipv4_0_vlan_checksum_end-32) := get_protocol_headers(i_egr_port_1_config, i_eth_gen_stream_config)(c_eth_offset_mac_da_start downto c_udp_offset_ipv4_0_vlan_checksum_end);
                  -- Remaining Payload
                  for seg in c_num_segs-1 downto 0 loop
                    if((seg+1)*c_bytes_per_seg*8-1>=c_payload_offset_udp_ipv4_0_vlan_start-32 and seg*c_bytes_per_seg*8<= c_payload_offset_udp_ipv4_0_vlan_start-32) then
                      -- Need to partially fill a segment with payload
                      v_data_word(c_udp_offset_ipv4_0_vlan_checksum_end-32-1 downto seg*c_bytes_per_seg*8) := i_prng_data(((c_udp_offset_ipv4_0_vlan_checksum_end-32-1)-(seg*c_bytes_per_seg*8)+1)-1 downto 0);
                    elsif((seg+1)*c_bytes_per_seg*8-1<=c_payload_offset_udp_ipv4_0_vlan_start-32) then
                      -- Segment starts completely below where the payload does
                      -- Fill the full segment
                      v_data_word((seg+1)*c_bytes_per_seg*8-1 downto seg*c_bytes_per_seg*8) := i_prng_data;
                    end if;
                  end loop;
                else
                  o_gen_config_err <= '1';
                end if;
              else -- fall back to using 2 VLANs for all other cases
                if(i_egr_port_1_config.ethertype=c_ethertype_ipv4) then
                  -- Get protocol headers
                  v_data_word(c_eth_offset_mac_da_start downto c_udp_offset_ipv4_0_vlan_checksum_end-64) := get_protocol_headers(i_egr_port_1_config, i_eth_gen_stream_config)(c_eth_offset_mac_da_start downto c_udp_offset_ipv4_0_vlan_checksum_end);
                  -- Remaining Payload
                  for seg in c_num_segs-1 downto 0 loop
                    if((seg+1)*c_bytes_per_seg*8-1>=c_payload_offset_udp_ipv4_0_vlan_start-64 and seg*c_bytes_per_seg*8<= c_payload_offset_udp_ipv4_0_vlan_start-64) then
                      -- Need to partially fill a segment with payload
                      v_data_word(c_udp_offset_ipv4_0_vlan_checksum_end-64-1 downto seg*c_bytes_per_seg*8) := i_prng_data(((c_udp_offset_ipv4_0_vlan_checksum_end-64-1)-(seg*c_bytes_per_seg*8)+1)-1 downto 0);
                    elsif((seg+1)*c_bytes_per_seg*8-1<=c_payload_offset_udp_ipv4_0_vlan_start-64) then
                      -- Segment starts completely below where the payload does
                      -- Fill the full segment
                      v_data_word((seg+1)*c_bytes_per_seg*8-1 downto seg*c_bytes_per_seg*8) := i_prng_data;
                    end if;
                  end loop;
                else
                  o_gen_config_err <= '1';
                end if;
              end if;
            end if;

            for seg in c_num_segs-1 downto 0 loop
              raw_data(seg) <= v_data_word((seg+1)*c_bytes_per_seg*8-1 downto seg*c_bytes_per_seg*8);
            end loop;

          when payload =>
            sop <= '0';
            for seg in c_num_segs-1 downto 0 loop
              raw_data(seg) <= i_prng_data;
            end loop;

            o_prng_req <= '1'; -- DEFAULT
            -- Packet was kicked off from idle using i_eth_gen_en and i_eth_gen_start directly but the packet didn't start until until the next state.
            -- This added a delay to when the packet actually starts relative to i_eth_gen_en and i_eth_gen_end
            -- so monitor the delayed version from the payload state.
            eop <= '0'; -- DEFAULT
            eop_map <= (others=>'0'); -- DEFAULT
            lane_en <= (others=>'1'); -- DEFAULT
            if(eth_gen_en_d='1' and eth_gen_end_d='1') then
              eth_frame_gen_state <= idle;
              eop <= '1';
              o_prng_req <= '0';
              raw_data_map <= (others=>'0'); -- DEFAULT
              for seg in c_num_segs-1 downto 0 loop
                if(i_eth_gen_eop_loc=seg) then
                  eop_map(seg) <= '1';
                end if;
                if(seg>=i_eth_gen_eop_loc) then
                  raw_data_map(seg) <= '1';
                end if;
                if(seg<i_eth_gen_eop_loc) then
                  lane_en(seg) <= '0';
                end if;
              end loop;
            end if;

        end case;

        o_gen_seg_bus_if.valid <= data_valid;
        o_gen_seg_bus_if.inframe <= (others=>'0'); -- DEFAULT
        o_gen_seg_bus_if.data <= (others=>(others=>'0')); -- DEFAULT
        if(data_valid='1') then
          raw_data_d <= raw_data;
          
          -- Create the delayed version of the data map to generate the correct split of data
          -- based on the requested starting location of the packet
          if(sop='1') then
            raw_data_d_map  <= not(raw_data_map);
          end if;

          -- Assign inframe
          if(sop='1') then
            -- On SOP, the number of enabled lanes may be more selective than all lanes
            o_gen_seg_bus_if.inframe <= raw_data_map;
          elsif(eop='1') then
            -- On EOP, the number of enabled lanes may be more selective than all lanes
            -- Also, in for the EOP segment must be '0'
            o_gen_seg_bus_if.inframe <= raw_data_map; -- DEFAULT
            for seg in c_num_segs-1 downto 0 loop
              if(eop_map(seg)='1') then
                o_gen_seg_bus_if.inframe(seg) <= '0';
              end if;
            end loop;
          else
            -- In the middle of a packet, all lanes are enabled
            o_gen_seg_bus_if.inframe <= (others=>'1');
          end if;

          -- Assign data and eop_empty
          for dest_seg in c_num_segs-1 downto 0 loop
            -- Assign data based on the data maps
            if(lane_en(dest_seg)='1') then
              if(raw_data_map(dest_seg)='1') then
                for src_seg in c_num_segs-1 downto 0 loop
                  if(shift_index(dest_seg)=src_seg) then
                    o_gen_seg_bus_if.data(dest_seg) <= raw_data(src_seg);
                  end if;
                end loop;
              elsif(raw_data_d_map(dest_seg)='1') then
                for src_seg in c_num_segs-1 downto 0 loop
                  if(shift_index(dest_seg)=src_seg) then
                    o_gen_seg_bus_if.data(dest_seg) <= raw_data_d(src_seg);
                  end if;
                end loop;
              end if;
            else
              o_gen_seg_bus_if.data(dest_seg) <= (others=>'0');
            end if;

            -- Assign empty bytes based on the eop map
            if(eop_map(dest_seg)='1') then
              o_gen_seg_bus_if.eop_empty(dest_seg) <= std_logic_vector(eop_empty_bytes(c_bytes_per_seg_log-1 downto 0));
            else
              o_gen_seg_bus_if.eop_empty(dest_seg) <= (others=>'0');
            end if;
          end loop;
        end if;
      end if;
    end if;
  end process;

end architecture;