--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- DBE Output Packetizer Generator
-- 
-- Uses inputs from the port config, stream config RAM, and scheduling FIFO to 
-- generator Ethernet frames of the specified length with the specified packet content.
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
  use siriushdl.seg_bus_package_common.seg_bus_if_record;
  use siriushdl.dbe_output_packetizer_package.all;
  use siriushdl.stream_config_cheby_1_0_consts_pkg.all;

entity dbe_output_packetizer_generator is
  generic (
    g_num_streams_log : natural
  );
  port (
    i_clk                        : in  std_logic;
    i_rst                        : in  std_logic;

    -------------------------
    -- Port 0 Config
    -------------------------
    -- MACs
    i_egr_port_0_mac_da          : in  std_logic_vector(47 downto 0);
    i_egr_port_0_mac_sa          : in  std_logic_vector(47 downto 0);
    
    -- VLANs
    i_egr_port_0_vlan_tag_cnt    : in  std_logic_vector(1 downto 0);
    i_egr_port_0_vlan1_vid       : in  std_logic_vector(11 downto 0);
    i_egr_port_0_vlan1_dei       : in  std_logic;
    i_egr_port_0_vlan1_pbits     : in  std_logic_vector(2 downto 0);
    i_egr_port_0_vlan1_tpid      : in  std_logic_vector(15 downto 0);
    i_egr_port_0_vlan2_vid       : in  std_logic_vector(11 downto 0);
    i_egr_port_0_vlan2_dei       : in  std_logic;
    i_egr_port_0_vlan2_pbits     : in  std_logic_vector(2 downto 0);
    i_egr_port_0_vlan2_tpid      : in  std_logic_vector(15 downto 0);

    -- Ethertype
    i_egr_port_0_ethertype       : in  std_logic_vector(15 downto 0);

    -- IPv4/v6
    i_egr_port_0_ip_sa           : in  std_logic_vector(127 downto 0);

    -- UDP Ports
    i_egr_port_0_udp_dst_port    : in  std_logic_vector(15 downto 0);
    i_egr_port_0_udp_src_port    : in  std_logic_vector(15 downto 0);

    -------------------------
    -- Port 1 Config
    -------------------------
    -- MACs
    i_egr_port_1_mac_da          : in  std_logic_vector(47 downto 0);
    i_egr_port_1_mac_sa          : in  std_logic_vector(47 downto 0);
    
    -- VLANs
    i_egr_port_1_vlan_tag_cnt    : in  std_logic_vector(1 downto 0);
    i_egr_port_1_vlan1_vid       : in  std_logic_vector(11 downto 0);
    i_egr_port_1_vlan1_dei       : in  std_logic;
    i_egr_port_1_vlan1_pbits     : in  std_logic_vector(2 downto 0);
    i_egr_port_1_vlan1_tpid      : in  std_logic_vector(15 downto 0);
    i_egr_port_1_vlan2_vid       : in  std_logic_vector(11 downto 0);
    i_egr_port_1_vlan2_dei       : in  std_logic;
    i_egr_port_1_vlan2_pbits     : in  std_logic_vector(2 downto 0);
    i_egr_port_1_vlan2_tpid      : in  std_logic_vector(15 downto 0);

    -- Ethertype
    i_egr_port_1_ethertype       : in  std_logic_vector(15 downto 0);

    -- IPv4/v6
    i_egr_port_1_ip_sa           : in  std_logic_vector(127 downto 0);

    -- UDP Ports
    i_egr_port_1_udp_dst_port    : in  std_logic_vector(15 downto 0);
    i_egr_port_1_udp_src_port    : in  std_logic_vector(15 downto 0);

    -------------------------
    -- Stream Config RAM
    -------------------------
    o_stream_config_ram_rd_en    : out std_logic;
    o_stream_config_ram_addr     : out unsigned(g_num_streams_log-1 downto 0);
    i_stream_config_ram_rd_valid : in  std_logic;
    i_stream_config_ram_rd_data  : in  std_logic_vector(c_stream_config_ram_width-1 downto 0);

    -------------------------
    -- Sched FIFO Interface
    -------------------------
    i_sched_fifo_cnt             : in  unsigned(g_num_streams_log downto 0);
    o_sched_fifo_rd_en           : out std_logic;
    i_sched_fifo_rd_valid        : in  std_logic;
    i_sched_fifo_stream_id       : in  std_logic_vector(g_num_streams_log-1 downto 0);

    -------------------------
    -- Segmented Bus Output
    -------------------------
    o_seg_bus_tx_if              : out seg_bus_if_record(
                                          data(15 downto 0)(63 downto 0),
                                          inframe(15 downto 0),
                                          eop_empty(15 downto 0)(2 downto 0)
                                       );

    -------------------------
    -- Status
    -------------------------
    o_ethertype_config_err       : out std_logic

  );
end entity;

architecture rtl of dbe_output_packetizer_generator is
  ----------------------
  -- Constants
  ----------------------

  ----------------------
  -- Types
  ----------------------
  type t_eth_frame_gen_state is (
    idle,
    sched_fifo_rd_wait,
    stream_config_rd_wait,
    gen
  );

  ----------------------
  -- Signals
  ----------------------
  signal eth_frame_gen_state        : t_eth_frame_gen_state;
  signal eth_frame_seg_bus_tx_if    : seg_bus_if_record(
                                         data(15 downto 0)(63 downto 0),
                                         inframe(15 downto 0),
                                         eop_empty(15 downto 0)(2 downto 0)
                                      );
  signal stream_config_ram_ip_da    : std_logic_vector(127 downto 0);
  signal stream_config_ram_pkt_size : std_logic_vector(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_4_PKT_SIZE_WIDTH-1 downto 0);
  signal stream_config_ram_egr_port : std_logic;
  signal stream_config_ram_bcast    : std_logic;
  signal stream_config_ram_snoop    : std_logic;
  signal ipv4_req                   : std_logic;
  signal ipv6_req                   : std_logic;
begin

  -- Process Description:
  --  - Monitors for scheduled packets and uses the stream ID to grab the stream config
  --  - In conjunction with the egress port from the stream config, the port config 
  --    is selected to form the Ethernet packet.
  process(i_clk)
    procedure reset is
    begin
      -- Ethernet Frame Header Engine
      eth_frame_gen_state        <= idle;
      o_sched_fifo_rd_en         <= '0';
      o_stream_config_ram_rd_en  <= '0';
      o_stream_config_ram_addr   <= (others=>'0');
      eth_frame_seg_bus_tx_if.data(eth_frame_seg_bus_tx_if.data'range)           <= (eth_frame_seg_bus_tx_if.data'range=>(eth_frame_seg_bus_tx_if.data(0)'range=>'0'));
      eth_frame_seg_bus_tx_if.valid                                              <= '0';
      eth_frame_seg_bus_tx_if.inframe(eth_frame_seg_bus_tx_if.inframe'range)     <= (eth_frame_seg_bus_tx_if.inframe'range=>'0');
      eth_frame_seg_bus_tx_if.eop_empty(eth_frame_seg_bus_tx_if.eop_empty'range) <= (eth_frame_seg_bus_tx_if.eop_empty'range=>(eth_frame_seg_bus_tx_if.eop_empty(0)'range=>'0'));
    end procedure;
  begin
    if(i_clk'event and i_clk='1') then
      if(i_rst='1') then
        reset;
      else
        -- Pipelines

        ---------------------------------------------
        -- Ethernet Frame Header Engine
        ---------------------------------------------
        -- - This state machine is responsible for generating the Ethernet frame header and passing it
        --   to one of the engines for the higher layers (IPv4 vs. IPv6).
        --
        -- - Tracks offset into the packet and notifies the next engine where to take over.
        --   Offset system currently implemented as a "select" instead of a byte/segment offset index.
        --   Engines define fixed offsets they know how to work with and the preceding engine can select one to call.
        --   This prevents coding a generic solution that can support any byte-offset into the next word.
        case(eth_frame_gen_state) is
          when idle =>
            o_sched_fifo_rd_en <= '0'; -- DEFAULT
            if(i_sched_fifo_cnt>0) then
              o_sched_fifo_rd_en <= '1';
              eth_frame_gen_state <= sched_fifo_rd_wait;
            end if;

          when sched_fifo_rd_wait =>
            o_sched_fifo_rd_en <= '0';
            o_stream_config_ram_rd_en <= i_sched_fifo_rd_valid;
            o_stream_config_ram_addr  <= unsigned(i_sched_fifo_stream_id);
            if(i_sched_fifo_rd_valid='1') then
              eth_frame_gen_state <= stream_config_rd_wait;
            end if;

          when stream_config_rd_wait =>
            o_stream_config_ram_rd_en <= '0';
            if(i_stream_config_ram_rd_valid='1') then
              stream_config_ram_ip_da(31 downto 0)   <= i_stream_config_ram_rd_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_0_IP_DA_0_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_0_IP_DA_0_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_0_IP_DA_0_OFFSET);
              stream_config_ram_ip_da(63 downto 32)  <= i_stream_config_ram_rd_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_1_IP_DA_1_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_1_IP_DA_1_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_1_IP_DA_1_OFFSET);
              stream_config_ram_ip_da(95 downto 64)  <= i_stream_config_ram_rd_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_2_IP_DA_2_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_2_IP_DA_2_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_2_IP_DA_2_OFFSET);
              stream_config_ram_ip_da(127 downto 96) <= i_stream_config_ram_rd_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_3_IP_DA_3_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_3_IP_DA_3_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_3_IP_DA_3_OFFSET);
              stream_config_ram_pkt_size <= i_stream_config_ram_rd_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_4_PKT_SIZE_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_4_PKT_SIZE_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_4_PKT_SIZE_OFFSET);
              stream_config_ram_egr_port <= i_stream_config_ram_rd_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_6_EGR_PORT_OFFSET);
              stream_config_ram_bcast    <= i_stream_config_ram_rd_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_6_BROADCAST_OFFSET);
              stream_config_ram_snoop    <= i_stream_config_ram_rd_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_6_SNOOP_OFFSET);
              eth_frame_gen_state <= gen;
            end if;

          when gen =>
            -- This state must produce up to 3 unique initial words
            -- Packet 1 - No VLAN tags
            --  1. MAC DA (48 bits)
            --  2. MAC SA (48 bits)
            --  3. Ethertype (16 bits)
            -- Packet 2 - One VLAN tag
            --  1. MAC DA (48 bits)
            --  2. MAC SA (48 bits)
            --  3. VLAN1 Tag (32 bits)
            --  3. Ethertype (16 bits)
            -- Packet 3 - Two VLAN tags
            --  1. MAC DA (48 bits)
            --  2. MAC SA (48 bits)
            --  3. VLAN1 Tag (32 bits)
            --  4. VLAN2 Tag (32 bits)
            --  5. Ethertype (16 bits)
            --eth_frame_seg_bus_tx_if.valid   <= '1';
            --eth_frame_seg_bus_tx_if.inframe <= (others=>'1');
            
            if(stream_config_ram_egr_port='0') then
              -- MAC Addresses
              --eth_frame_seg_bus_tx_if.data(c_eth_offset_mac_da_start downto c_eth_offset_mac_da_end) <= i_egr_port_0_mac_da;
              --eth_frame_seg_bus_tx_if.data(c_eth_offset_mac_sa_start downto c_eth_offset_mac_sa_end) <= i_egr_port_0_mac_sa;

              -- Optional VLANs
              if(i_egr_port_0_vlan_tag_cnt="00") then
                -- Packet 1 - No VLAN tags
                -- Start inner protocol immediately
                --eth_frame_seg_bus_tx_if.data(c_eth_offset_0_vlan_etype_start downto c_eth_offset_0_vlan_etype_end) <= i_egr_port_0_ethertype;

                -- Use Ethertype to determine which engine to make a request to
                ipv4_req <= '0'; -- DEFAULT
                ipv6_req <= '0'; -- DEFAULT
                o_ethertype_config_err <= '0'; -- DEFAULT
                if(i_egr_port_0_ethertype=c_ethertype_ipv4) then
                  -- IPv4
                  ipv4_req <= '1';
                else
                  -- Do IPv6 for anything else
                  if(i_egr_port_0_ethertype/=c_ethertype_ipv6) then
                    o_ethertype_config_err <= '1';
                  end if;
                end if;


              elsif(i_egr_port_0_vlan_tag_cnt="01") then
                -- Packet 2 - One VLAN tag
              else -- i_egr_port_0_vlan_tag_cnt="10" and catch-all
                -- Packet 3 - Two VLAN tags
              end if;
            else
              null;
            end if;

            --

        end case;
      end if;
    end if;
  end process;

end architecture;