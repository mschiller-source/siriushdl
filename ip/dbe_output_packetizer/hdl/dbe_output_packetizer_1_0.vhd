--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- DBE Output Packetizer
--
--  Features:
--    - Interfaces to data queues
--    - Packetizes data per the stream configuration
--    - Transmit packets to the DBE switch
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA.
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_axi_def.all;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.unsigned_array;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.f_div_ceil;
  use siriushdl.seg_bus_package_common.all;
  use siriushdl.dbe_output_packetizer_package.all;
  use siriushdl.stream_config_cheby_1_0_consts_pkg.all;

entity dbe_output_packetizer is
  generic (
    g_num_clients          : natural;
    g_num_clients_log      : natural;
    g_num_streams_log      : natural
  );
  port (

    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_axi_clk              : in  std_logic;
    i_axi_reset            : in  std_logic;

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    i_axi_c_to_w           : in  t_axi_mm_lite32_c_to_w;
    o_axi_w_to_c           : out t_axi_mm_lite32_w_to_c;

    -------------------------
    -- Ethernet Clock/Reset
    -------------------------
    i_eth_clk              : in  std_logic;
    i_eth_rst              : in  std_logic;

    -------------------------
    -- Stream Queue Status Interface
    -------------------------
    i_client_req           : in  std_logic_vector(g_num_clients-1 downto 0);
    i_client_stream_id     : in  slv_array(g_num_clients-1 downto 0)(g_num_streams_log-1 downto 0);
    i_client_bytes_avail   : in  unsigned_array(g_num_clients-1 downto 0)(15 downto 0);

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    dest_seg_bus_if        : out seg_bus_if_record
  );
end entity;

architecture rtl of dbe_output_packetizer is

  ----------------------
  -- Constants
  ----------------------
  -- Stream Config RAM
  constant c_stream_config_ram_rd_lat       : natural := 4;
  constant c_stream_config_ram_rd_lat_log   : natural := f_log2_ceil(c_stream_config_ram_rd_lat);
  constant c_stream_config_ram_num_word     : natural := 8;
  constant c_stream_config_ram_num_word_log : natural := f_log2_ceil(c_stream_config_ram_num_word);

  ----------------------
  -- Types
  ----------------------
  type t_stream_config_ram_state is (
    idle,
    axi_wr,
    axi_wr_ack,
    axi_rd,
    axi_rd_ack
  );

  ----------------------
  -- Signals
  ----------------------

  -- Regs
  signal eth_axi_reset                      : std_logic;
  signal eth_axi_c_to_w                     : t_axi_mm_lite32_c_to_w;
  signal eth_axi_w_to_c                     : t_axi_mm_lite32_w_to_c;
  signal stream_config_axi_c_to_w           : t_axi_mm_lite32_c_to_w;
  signal stream_config_axi_w_to_c           : t_axi_mm_lite32_w_to_c;

  -- Egress Port 0 Config
  -- MACs
  signal egr_port_0_mac_da                  : std_logic_vector(47 downto 0);
  signal egr_port_0_mac_sa                  : std_logic_vector(47 downto 0);

  -- VLANs
  signal egr_port_0_vlan_tag_cnt            : std_logic_vector(1 downto 0);
  signal egr_port_0_vlan1_tag_type          : std_logic_vector(15 downto 0);
  signal egr_port_0_vlan1_pbits             : std_logic_vector(2 downto 0);
  signal egr_port_0_vlan1_dei               : std_logic;
  signal egr_port_0_vlan1_vid               : std_logic_vector(11 downto 0);
  signal egr_port_0_vlan2_tag_type          : std_logic_vector(15 downto 0);
  signal egr_port_0_vlan2_pbits             : std_logic_vector(2 downto 0);
  signal egr_port_0_vlan2_dei               : std_logic;
  signal egr_port_0_vlan2_vid               : std_logic_vector(11 downto 0);

  -- Ethertype
  signal egr_port_0_ethertype               : std_logic_vector(15 downto 0);

  -- IPv4/IPv6 SA
  signal egr_port_0_ipv4_dscp               : std_logic_vector(5 downto 0);
  signal egr_port_0_ip_sa                   : std_logic_vector(127 downto 0);

  -- UDP Ports
  signal egr_port_0_udp_sp                  : std_logic_vector(15 downto 0);
  signal egr_port_0_udp_dp                  : std_logic_vector(15 downto 0);

  -- Max L2 Rate
  signal egr_port_0_max_l2_rate             : std_logic_vector(31 downto 0);

  -- Egress Port 1 Config
  -- MACs
  signal egr_port_1_mac_da                  : std_logic_vector(47 downto 0);
  signal egr_port_1_mac_sa                  : std_logic_vector(47 downto 0);

  -- VLANs
  signal egr_port_1_vlan_tag_cnt            : std_logic_vector(1 downto 0);
  signal egr_port_1_vlan1_tag_type          : std_logic_vector(15 downto 0);
  signal egr_port_1_vlan1_pbits             : std_logic_vector(2 downto 0);
  signal egr_port_1_vlan1_dei               : std_logic;
  signal egr_port_1_vlan1_vid               : std_logic_vector(11 downto 0);
  signal egr_port_1_vlan2_tag_type          : std_logic_vector(15 downto 0);
  signal egr_port_1_vlan2_pbits             : std_logic_vector(2 downto 0);
  signal egr_port_1_vlan2_dei               : std_logic;
  signal egr_port_1_vlan2_vid               : std_logic_vector(11 downto 0);

  -- Ethertype
  signal egr_port_1_ethertype               : std_logic_vector(15 downto 0);

  -- IPv4/IPv6 SA
  signal egr_port_1_ipv4_dscp               : std_logic_vector(5 downto 0);
  signal egr_port_1_ip_sa                   : std_logic_vector(127 downto 0);

  -- UDP Ports
  signal egr_port_1_udp_sp                  : std_logic_vector(15 downto 0);
  signal egr_port_1_udp_dp                  : std_logic_vector(15 downto 0);

  -- Max L2 Rate
  signal egr_port_1_max_l2_rate             : std_logic_vector(31 downto 0);

  -- Stream Config RAM Arbitration
  signal stream_config_ram_state            : t_stream_config_ram_state;
  signal axi_rd_cnt                         : unsigned(c_stream_config_ram_rd_lat_log-1 downto 0);
  signal stream_config_axi_wr_addr_valid    : std_logic;
  signal stream_config_axi_wr_addr          : unsigned(g_num_streams_log-1 downto 0);
  signal stream_config_axi_wr_word_sel      : unsigned(c_stream_config_ram_num_word_log-1 downto 0);
  signal stream_config_axi_wr_data_valid    : std_logic;
  signal stream_config_axi_wr_data          : std_logic_vector(31 downto 0);
  signal stream_config_axi_rd_addr_valid    : std_logic;
  signal stream_config_axi_rd_addr          : unsigned(g_num_streams_log-1 downto 0);
  signal stream_config_axi_rd_word_sel      : unsigned(c_stream_config_ram_num_word_log-1 downto 0);
  signal pkt_gen_stream_config_ram_rd_en    : std_logic;
  signal pkt_gen_stream_config_ram_rd_addr  : unsigned(g_num_streams_log-1 downto 0);
  signal pkt_gen_stream_config_ram_rd_valid : std_logic_vector(c_stream_config_ram_rd_lat-1 downto 0);
  signal sched_stream_config_ram_rd_valid   : std_logic_vector(c_stream_config_ram_rd_lat-1 downto 0);

  -- Stream Config RAM
  signal arb_stream_config_ram_wr_en        : std_logic;
  signal arb_stream_config_ram_addr         : unsigned(g_num_streams_log-1 downto 0);
  signal arb_stream_config_ram_wr_data      : std_logic_vector(c_stream_config_ram_width-1 downto 0);
  signal arb_stream_config_ram_rd_data      : std_logic_vector(c_stream_config_ram_width-1 downto 0);

  signal sched_stream_config_ram_rd_en      : std_logic;
  signal sched_stream_config_ram_addr       : unsigned(g_num_streams_log-1 downto 0);
  signal sched_stream_config_ram_rd_data    : std_logic_vector(c_stream_config_ram_width-1 downto 0);

  -- Sched to Gen FIFO
  signal sched_to_gen_fifo_wr_data          : std_logic_vector(g_num_streams_log-1 downto 0);
  signal sched_to_gen_fifo_wr_en            : std_logic;
  signal sched_to_gen_fifo_rd_en            : std_logic;
  signal sched_to_gen_fifo_rd_data          : std_logic_vector(g_num_streams_log-1 downto 0);
  signal sched_to_gen_fifo_rd_valid         : std_logic;
  signal sched_to_gen_fifo_empty            : std_logic;
  signal sched_to_gen_fifo_full             : std_logic;
  signal sched_to_gen_fifo_cnt              : unsigned(g_num_streams_log downto 0);

begin
  axi_cc : entity siriushdl.axilmm_cc_1_0
    generic map(
      g_ports_to_use => 0 -- 0=both, 1=write port only, 2=read port only
    )
    port map(
      -- Worker (from controller)
      i_worker_clk           => i_axi_clk,
      i_worker_reset         => i_axi_reset,
      i_worker_aximm_c_to_w  => i_axi_c_to_w,
      o_worker_aximm_w_to_c  => o_axi_w_to_c,

      -- Controller (to workers)
      i_ctrl_clk             => i_eth_clk,
      o_ctrl_reset           => eth_axi_reset,
      o_ctrl_aximm_c_to_w    => eth_axi_c_to_w,
      i_ctrl_aximm_w_to_c    => eth_axi_w_to_c
    );

  regs : entity siriushdl.dbe_output_packetizer_cheby_1_0
    port map(
      aclk                                               => i_eth_clk,
      areset_n                                           => not(eth_axi_reset),

      awvalid                                            => eth_axi_c_to_w.awvalid,
      awaddr                                             => std_logic_vector(eth_axi_c_to_w.awaddr(12 downto 2)),
      awprot                                             => eth_axi_c_to_w.awprot,
      wvalid                                             => eth_axi_c_to_w.wvalid,
      wdata                                              => eth_axi_c_to_w.wdata,
      wstrb                                              => eth_axi_c_to_w.wstrb,
      bready                                             => eth_axi_c_to_w.bready,
      arvalid                                            => eth_axi_c_to_w.arvalid,
      araddr                                             => std_logic_vector(eth_axi_c_to_w.araddr(12 downto 2)),
      arprot                                             => eth_axi_c_to_w.arprot,
      rready                                             => eth_axi_c_to_w.rready,

      awready                                            => eth_axi_w_to_c.awready,
      wready                                             => eth_axi_w_to_c.wready,
      bvalid                                             => eth_axi_w_to_c.bvalid,
      bresp                                              => eth_axi_w_to_c.bresp,
      arready                                            => eth_axi_w_to_c.arready,
      rvalid                                             => eth_axi_w_to_c.rvalid,
      rdata                                              => eth_axi_w_to_c.rdata,
      rresp                                              => eth_axi_w_to_c.rresp,

      -- REG mac_da_lo
      egress_ports_0_mac_da_lo_o                         => egr_port_0_mac_da(31 downto 0),

      -- REG mac_da_hi
      egress_ports_0_mac_da_hi_mac_da_hi_o               => egr_port_0_mac_da(47 downto 32),

      -- REG mac_sa_lo
      egress_ports_0_mac_sa_lo_o                         => egr_port_0_mac_sa(31 downto 0),

      -- REG mac_sa_hi
      egress_ports_0_mac_sa_hi_mac_sa_hi_o               => egr_port_0_mac_sa(47 downto 32),

      -- REG vlan_tag_stack
      egress_ports_0_vlan_tag_stack_vlan_tag_cnt_o       => egr_port_0_vlan_tag_cnt,

      -- REG vlan1_tag
      egress_ports_0_vlan1_tag_vlan1_vid_o               => egr_port_0_vlan1_vid,
      egress_ports_0_vlan1_tag_vlan1_dei_o               => egr_port_0_vlan1_dei,
      egress_ports_0_vlan1_tag_vlan1_pbits_o             => egr_port_0_vlan1_pbits,
      egress_ports_0_vlan1_tag_vlan1_tag_type_o          => egr_port_0_vlan1_tag_type,

      -- REG vlan2_tag
      egress_ports_0_vlan2_tag_vlan2_vid_o               => egr_port_0_vlan2_vid,
      egress_ports_0_vlan2_tag_vlan2_dei_o               => egr_port_0_vlan2_dei,
      egress_ports_0_vlan2_tag_vlan2_pbits_o             => egr_port_0_vlan2_pbits,
      egress_ports_0_vlan2_tag_vlan2_tag_type_o          => egr_port_0_vlan2_tag_type,

      -- REG ethertype
      egress_ports_0_ethertype_ethertype_o               => egr_port_0_ethertype,

      -- REG ipv4_dscp
      egress_ports_0_ipv4_dscp_dscp_o                    => egr_port_0_ipv4_dscp,

      -- REG ip_sa_0
      egress_ports_0_ip_sa_0_o                           => egr_port_0_ip_sa(31 downto 0),

      -- REG ip_sa_1
      egress_ports_0_ip_sa_1_o                           => egr_port_0_ip_sa(63 downto 32),

      -- REG ip_sa_2
      egress_ports_0_ip_sa_2_o                           => egr_port_0_ip_sa(95 downto 64),

      -- REG ip_sa_3
      egress_ports_0_ip_sa_3_o                           => egr_port_0_ip_sa(127 downto 96),

      -- REG udp_ports
      egress_ports_0_udp_ports_udp_dst_port_o            => egr_port_0_udp_dp,
      egress_ports_0_udp_ports_udp_src_port_o            => egr_port_0_udp_sp,

      -- REG port_max_l2_rate
      egress_ports_0_port_max_l2_rate_o                  => egr_port_0_max_l2_rate,

      -- REG mac_da_lo
      egress_ports_1_mac_da_lo_o                         => egr_port_1_mac_da(31 downto 0),

      -- REG mac_da_hi
      egress_ports_1_mac_da_hi_mac_da_hi_o               => egr_port_1_mac_da(47 downto 32),

      -- REG mac_sa_lo
      egress_ports_1_mac_sa_lo_o                         => egr_port_1_mac_sa(31 downto 0),

      -- REG mac_sa_hi
      egress_ports_1_mac_sa_hi_mac_sa_hi_o               => egr_port_1_mac_sa(47 downto 32),

      -- REG vlan_tag_stack
      egress_ports_1_vlan_tag_stack_vlan_tag_cnt_o       => egr_port_1_vlan_tag_cnt,

      -- REG vlan1_tag
      egress_ports_1_vlan1_tag_vlan1_vid_o               => egr_port_1_vlan1_vid,
      egress_ports_1_vlan1_tag_vlan1_dei_o               => egr_port_1_vlan1_dei,
      egress_ports_1_vlan1_tag_vlan1_pbits_o             => egr_port_1_vlan1_pbits,
      egress_ports_1_vlan1_tag_vlan1_tag_type_o          => egr_port_1_vlan1_tag_type,

      -- REG vlan2_tag
      egress_ports_1_vlan2_tag_vlan2_vid_o               => egr_port_1_vlan2_vid,
      egress_ports_1_vlan2_tag_vlan2_dei_o               => egr_port_1_vlan2_dei,
      egress_ports_1_vlan2_tag_vlan2_pbits_o             => egr_port_1_vlan2_pbits,
      egress_ports_1_vlan2_tag_vlan2_tag_type_o          => egr_port_1_vlan2_tag_type,

      -- REG ethertype
      egress_ports_1_ethertype_ethertype_o               => egr_port_1_ethertype,

      -- REG ipv4_dscp
      egress_ports_1_ipv4_dscp_dscp_o                    => egr_port_1_ipv4_dscp,

      -- REG ip_sa_0
      egress_ports_1_ip_sa_0_o                           => egr_port_1_ip_sa(31 downto 0),

      -- REG ip_sa_1
      egress_ports_1_ip_sa_1_o                           => egr_port_1_ip_sa(63 downto 32),

      -- REG ip_sa_2
      egress_ports_1_ip_sa_2_o                           => egr_port_1_ip_sa(95 downto 64),

      -- REG ip_sa_3
      egress_ports_1_ip_sa_3_o                           => egr_port_1_ip_sa(127 downto 96),

      -- REG udp_ports
      egress_ports_1_udp_ports_udp_dst_port_o            => egr_port_1_udp_dp,
      egress_ports_1_udp_ports_udp_src_port_o            => egr_port_1_udp_sp,

      -- REG port_max_l2_rate
      egress_ports_1_port_max_l2_rate_o                  => egr_port_1_max_l2_rate,

      -- AXI-4 lite bus stream_config
      stream_config_awvalid_o                            => stream_config_axi_c_to_w.awvalid,
      unsigned(stream_config_awaddr_o)                   => stream_config_axi_c_to_w.awaddr(11 downto 2),
      stream_config_awprot_o                             => stream_config_axi_c_to_w.awprot,
      stream_config_wvalid_o                             => stream_config_axi_c_to_w.wvalid,
      stream_config_wdata_o                              => stream_config_axi_c_to_w.wdata,
      stream_config_wstrb_o                              => stream_config_axi_c_to_w.wstrb,
      stream_config_bready_o                             => stream_config_axi_c_to_w.bready,
      stream_config_arvalid_o                            => stream_config_axi_c_to_w.arvalid,
      unsigned(stream_config_araddr_o)                   => stream_config_axi_c_to_w.araddr(11 downto 2),
      stream_config_arprot_o                             => stream_config_axi_c_to_w.arprot,
      stream_config_rready_o                             => stream_config_axi_c_to_w.rready,

      stream_config_awready_i                            => stream_config_axi_w_to_c.awready,
      stream_config_wready_i                             => stream_config_axi_w_to_c.wready,
      stream_config_bvalid_i                             => stream_config_axi_w_to_c.bvalid,
      stream_config_bresp_i                              => stream_config_axi_w_to_c.bresp,
      stream_config_arready_i                            => stream_config_axi_w_to_c.arready,
      stream_config_rvalid_i                             => stream_config_axi_w_to_c.rvalid,
      stream_config_rdata_i                              => stream_config_axi_w_to_c.rdata,
      stream_config_rresp_i                              => stream_config_axi_w_to_c.rresp
    );

  -- Process Description:
  --  - Arbitrates access to the stream config RAM between the low-priority cheby interface
  --    and the high-priority generator interface.
  --  - Converts from AXI to RAM control signals
  --  - Generates stream_config_axi_w_to_c
  --  - The scheduler gets its own dedicate interface to the RAM so doesn't need arbitration
  process(i_eth_clk)
    procedure reset is
    begin
      pkt_gen_stream_config_ram_rd_valid <= (others=>'0');
      sched_stream_config_ram_rd_valid   <= (others=>'0');
      arb_stream_config_ram_wr_en        <= '0';
      arb_stream_config_ram_addr         <= (others=>'0');
      arb_stream_config_ram_wr_data      <= (others=>'0');
      stream_config_axi_w_to_c.awready   <= '0';
      stream_config_axi_w_to_c.wready    <= '0';
      stream_config_axi_w_to_c.bvalid    <= '0';
      stream_config_axi_w_to_c.bresp     <= "00";
      stream_config_axi_w_to_c.arready   <= '0';
      stream_config_axi_w_to_c.rvalid    <= '0';
      stream_config_axi_w_to_c.rdata     <= (others=>'0');
      stream_config_axi_w_to_c.rresp     <= "00";
      stream_config_axi_wr_addr_valid    <= '0';
      stream_config_axi_wr_addr          <= (others=>'0');
      stream_config_axi_wr_word_sel      <= (others=>'0');
      stream_config_axi_wr_data_valid    <= '0';
      stream_config_axi_wr_data          <= (others=>'0');
      stream_config_axi_rd_addr_valid    <= '0';
      stream_config_axi_rd_addr          <= (others=>'0');
      stream_config_axi_rd_word_sel      <= (others=>'0');
      axi_rd_cnt                         <= (others=>'0');
    end procedure;
  begin
    if(i_eth_clk'event and i_eth_clk='1') then
      if(i_eth_rst='1') then
        reset;
      else
        pkt_gen_stream_config_ram_rd_valid <= pkt_gen_stream_config_ram_rd_valid(c_stream_config_ram_rd_lat-2 downto 0) & pkt_gen_stream_config_ram_rd_en;
        sched_stream_config_ram_rd_valid <= sched_stream_config_ram_rd_valid(c_stream_config_ram_rd_lat-2 downto 0) & sched_stream_config_ram_rd_en;
        arb_stream_config_ram_wr_en   <= '0'; -- DEFAULT
        arb_stream_config_ram_wr_data <= (others=>'0');
        arb_stream_config_ram_addr    <= pkt_gen_stream_config_ram_rd_addr; -- DEFAULT
        case(stream_config_ram_state) is
          when idle =>
            axi_rd_cnt <= to_unsigned(0, axi_rd_cnt'length);
            stream_config_axi_w_to_c.bvalid  <= '0';
            stream_config_axi_w_to_c.bresp   <= "00";
            stream_config_axi_w_to_c.rvalid  <= '0';
            stream_config_axi_w_to_c.rdata   <= (others=>'0');
            stream_config_axi_w_to_c.rresp   <= "00";

            -- Capture the wr address
            if(stream_config_axi_c_to_w.awvalid='1') then
              -- Convert from 32-bit regs to 256-bit regs (which requires read/modify/write on writes)
              stream_config_axi_wr_addr       <= stream_config_axi_c_to_w.awaddr(g_num_streams_log+2+c_stream_config_ram_num_word_log-1 downto 2+c_stream_config_ram_num_word_log);
              stream_config_axi_wr_word_sel   <= stream_config_axi_c_to_w.awaddr(2+c_stream_config_ram_num_word_log-1 downto 2);
              stream_config_axi_wr_addr_valid <= '1';
            end if;

            -- Hold-off on accepting more wr addresses until the current op is completed
            if(stream_config_axi_c_to_w.awvalid='1' or
               stream_config_axi_wr_addr_valid='1') then
              stream_config_axi_w_to_c.awready <= '0';
            else
              stream_config_axi_w_to_c.awready <= '1';
            end if;

            -- Capture the wr data
            if(stream_config_axi_c_to_w.wvalid='1') then
              -- Convert from 32-bit regs to 256-bit regs (which requires read/modify/write on writes)
              stream_config_axi_wr_data       <= stream_config_axi_c_to_w.wdata;
              stream_config_axi_wr_data_valid <= '1';
            end if;

            -- Hold-off on accepting more wr data until the current op is completed
            if(stream_config_axi_c_to_w.wvalid='1' or
               stream_config_axi_wr_data_valid='1') then
              stream_config_axi_w_to_c.wready <= '0';
            else
              stream_config_axi_w_to_c.wready  <= '1';
            end if;

            -- Capture the rd address
            if(stream_config_axi_c_to_w.arvalid='1') then
              -- Convert from 32-bit regs to 256-bit regs
              stream_config_axi_rd_addr       <= stream_config_axi_c_to_w.araddr(g_num_streams_log+2+c_stream_config_ram_num_word_log-1 downto 2+c_stream_config_ram_num_word_log);
              stream_config_axi_rd_word_sel   <= stream_config_axi_c_to_w.araddr(2+c_stream_config_ram_num_word_log-1 downto 2);
              stream_config_axi_rd_addr_valid <= '1';
            end if;

            -- Hold-off on accepting more rd addresses until the current op is completed
            if(stream_config_axi_c_to_w.arvalid='1' or
               stream_config_axi_rd_addr_valid = '1') then
              stream_config_axi_w_to_c.arready <= '0';
            else
              stream_config_axi_w_to_c.arready <= '1';
            end if;

            -- Give packet generator highest prio on reading from the stream config RAM
            if(pkt_gen_stream_config_ram_rd_en='1') then
              -- Op only takes one cycle to multiplex
              arb_stream_config_ram_wr_en   <= '0';
              arb_stream_config_ram_addr    <= pkt_gen_stream_config_ram_rd_addr;
            elsif(stream_config_axi_rd_addr_valid='1') then
              -- Op only takes one cycle to multiplex
              arb_stream_config_ram_wr_en   <= '0';
              arb_stream_config_ram_addr    <= stream_config_axi_rd_addr;
              stream_config_ram_state <= axi_rd;
            elsif(stream_config_axi_wr_addr_valid='1' and stream_config_axi_wr_data_valid='1') then
              -- Need to read/modify/write to adjust to 256-bit width
              arb_stream_config_ram_wr_en   <= '0';
              arb_stream_config_ram_addr    <= stream_config_axi_wr_addr;
              stream_config_ram_state <= axi_wr;
            end if;

          when axi_rd =>
            -- Wait for read to come back
            if(axi_rd_cnt=c_stream_config_ram_rd_lat-1) then
              -- Read data now back
              stream_config_ram_state <= axi_rd_ack;
              stream_config_axi_w_to_c.rvalid <= '1'; -- DEFAULT
              if(stream_config_axi_wr_word_sel = 0) then
                stream_config_axi_w_to_c.rdata(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_0_IP_DA_0_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_0_IP_DA_0_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_0_IP_DA_0_OFFSET) <= arb_stream_config_ram_rd_data(c_stream_config_ram_ip_da_0_msb downto c_stream_config_ram_ip_da_0_lsb);
              elsif(stream_config_axi_wr_word_sel = 1) then
                stream_config_axi_w_to_c.rdata(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_1_IP_DA_1_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_1_IP_DA_1_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_1_IP_DA_1_OFFSET) <= arb_stream_config_ram_rd_data(c_stream_config_ram_ip_da_1_msb downto c_stream_config_ram_ip_da_1_lsb);
              elsif(stream_config_axi_wr_word_sel = 2) then
                stream_config_axi_w_to_c.rdata(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_2_IP_DA_2_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_2_IP_DA_2_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_2_IP_DA_2_OFFSET) <= arb_stream_config_ram_rd_data(c_stream_config_ram_ip_da_2_msb downto c_stream_config_ram_ip_da_2_lsb);
              elsif(stream_config_axi_wr_word_sel = 3) then
                stream_config_axi_w_to_c.rdata(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_3_IP_DA_3_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_3_IP_DA_3_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_3_IP_DA_3_OFFSET) <= arb_stream_config_ram_rd_data(c_stream_config_ram_ip_da_3_msb downto c_stream_config_ram_ip_da_3_lsb);
              elsif(stream_config_axi_wr_word_sel = 4) then
                stream_config_axi_w_to_c.rdata(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_4_PKT_SIZE_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_4_PKT_SIZE_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_4_PKT_SIZE_OFFSET) <= arb_stream_config_ram_rd_data(c_stream_config_ram_pkt_size_msb downto c_stream_config_ram_pkt_size_lsb);
              elsif(stream_config_axi_wr_word_sel = 5) then
                stream_config_axi_w_to_c.rdata(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_5_TX_RATE_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_5_TX_RATE_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_5_TX_RATE_OFFSET) <= arb_stream_config_ram_rd_data(c_stream_config_ram_tx_rate_msb downto c_stream_config_ram_tx_rate_lsb);
              elsif(stream_config_axi_wr_word_sel = 6) then
                stream_config_axi_w_to_c.rdata(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_6_STREAM_VALID_OFFSET) <= arb_stream_config_ram_rd_data(c_stream_config_ram_stream_valid_lsb);
                stream_config_axi_w_to_c.rdata(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_6_EGR_PORT_OFFSET) <= arb_stream_config_ram_rd_data(c_stream_config_ram_egr_port_lsb);
                stream_config_axi_w_to_c.rdata(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_6_BROADCAST_OFFSET) <= arb_stream_config_ram_rd_data(c_stream_config_ram_bcast_lsb);
                stream_config_axi_w_to_c.rdata(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_6_SNOOP_OFFSET) <= arb_stream_config_ram_rd_data(c_stream_config_ram_snoop_lsb);
              end if;
            else
              axi_rd_cnt <= axi_rd_cnt + 1;
            end if;

          when axi_rd_ack =>
            -- Clean up from the last read
            axi_rd_cnt <= to_unsigned(0, axi_rd_cnt'length);
            stream_config_axi_rd_addr_valid <= '0';
            -- Wait until controller is ready to receive rd data
            if(stream_config_axi_c_to_w.rready='1') then
              -- rvalid was accepted
              stream_config_axi_w_to_c.rvalid <= '0';
              stream_config_ram_state <= idle;
            end if;

          when axi_wr =>
            -- Need a read/modify/write to manage larger word size of RAM
            -- Wait for read to come back first then modify relevant portion of word
            if(axi_rd_cnt=c_stream_config_ram_rd_lat-1) then
              -- Read data now back
              -- Need to make sure the generator isn't accessing the RAM right now
              -- Only execute the write when the interface is free
              if(pkt_gen_stream_config_ram_rd_en='0') then
                stream_config_ram_state <= axi_wr_ack;
                arb_stream_config_ram_wr_en   <= '1';
                arb_stream_config_ram_addr    <= stream_config_axi_wr_addr;
                arb_stream_config_ram_wr_data <= arb_stream_config_ram_rd_data; -- DEFAULT
                stream_config_axi_w_to_c.bvalid <= '1'; -- DEFAULT
                if(stream_config_axi_wr_word_sel = 0) then
                  arb_stream_config_ram_wr_data(c_stream_config_ram_ip_da_0_msb downto c_stream_config_ram_ip_da_0_lsb) <= stream_config_axi_wr_data;
                elsif(stream_config_axi_wr_word_sel = 1) then
                  arb_stream_config_ram_wr_data(c_stream_config_ram_ip_da_1_msb downto c_stream_config_ram_ip_da_1_lsb) <= stream_config_axi_wr_data;
                elsif(stream_config_axi_wr_word_sel = 2) then
                  arb_stream_config_ram_wr_data(c_stream_config_ram_ip_da_2_msb downto c_stream_config_ram_ip_da_2_lsb) <= stream_config_axi_wr_data;
                elsif(stream_config_axi_wr_word_sel = 3) then
                  arb_stream_config_ram_wr_data(c_stream_config_ram_ip_da_3_msb downto c_stream_config_ram_ip_da_3_lsb) <= stream_config_axi_wr_data;
                elsif(stream_config_axi_wr_word_sel = 4) then
                  arb_stream_config_ram_wr_data(c_stream_config_ram_pkt_size_msb downto c_stream_config_ram_pkt_size_lsb) <= stream_config_axi_wr_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_4_PKT_SIZE_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_4_PKT_SIZE_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_4_PKT_SIZE_OFFSET);
                elsif(stream_config_axi_wr_word_sel = 5) then
                  arb_stream_config_ram_wr_data(c_stream_config_ram_tx_rate_msb downto c_stream_config_ram_tx_rate_lsb) <= stream_config_axi_wr_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_5_TX_RATE_OFFSET+c_STREAM_CONFIG_STREAMS_0_STREAM_CON_5_TX_RATE_WIDTH-1 downto c_STREAM_CONFIG_STREAMS_0_STREAM_CON_5_TX_RATE_OFFSET);
                elsif(stream_config_axi_wr_word_sel = 6) then
                  arb_stream_config_ram_wr_data(c_stream_config_ram_stream_valid_lsb) <= stream_config_axi_wr_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_6_STREAM_VALID_OFFSET);
                  arb_stream_config_ram_wr_data(c_stream_config_ram_egr_port_lsb) <= stream_config_axi_wr_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_6_EGR_PORT_OFFSET);
                  arb_stream_config_ram_wr_data(c_stream_config_ram_bcast_lsb) <= stream_config_axi_wr_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_6_BROADCAST_OFFSET);
                  arb_stream_config_ram_wr_data(c_stream_config_ram_snoop_lsb) <= stream_config_axi_wr_data(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_6_SNOOP_OFFSET);
                end if;
              end if;
            else
              axi_rd_cnt <= axi_rd_cnt + 1;
            end if;

          when axi_wr_ack =>
            -- Clean up from the last write
            axi_rd_cnt <= to_unsigned(0, axi_rd_cnt'length);
            stream_config_axi_wr_data_valid <= '0';
            stream_config_axi_wr_addr_valid <= '0';
            -- Wait until controller is ready to receive wr ACK
            -- bresp is always "00"
            if(stream_config_axi_c_to_w.bready='1') then
              -- bvalid was accepted
              stream_config_axi_w_to_c.bvalid <= '0';
              stream_config_ram_state <= idle;
            end if;
        end case;
      end if;
    end if;
  end process;

  stream_config_ram : entity siriushdl.dual_port_memory_1_0(dual_port_memory_1_0_arch)
    generic map(
      -- standard parameters
      g_data_width                => arb_stream_config_ram_wr_data'length,
      g_size                      => 2**g_num_streams_log,
      g_reg_inputs_clka           => true,
      g_reg_outputs_clka          => true,
      g_reg_inputs_clkb           => true,
      g_reg_outputs_clkb          => true,
      g_with_byte_enable          => false,
      g_addr_conflict_resolution  => "read_first",
      g_init_file                 => "",
      g_dual_clock                => false,
      g_fail_if_file_not_found    => false
    )
    port map(
      -- Port A
      i_clkA                      => i_eth_clk,
      i_resetA                    => '0',
      i_byte_write_enable_clkA    => (others=>'1'),
      i_write_enable_clkA         => arb_stream_config_ram_wr_en,
      i_address_clkA              => arb_stream_config_ram_addr,
      i_wr_data_clkA              => arb_stream_config_ram_wr_data,
      o_rd_data_clkA              => arb_stream_config_ram_rd_data,

      -- Port B is Read only
      i_clkB                      => i_eth_clk,
      i_resetB                    => '0',
      i_byte_write_enable_clkB    => (others=>'0'),
      i_write_enable_clkB         => '0',
      i_address_clkB              => sched_stream_config_ram_addr,
      i_wr_data_clkB              => (others=>'0'),
      o_rd_data_clkB              => sched_stream_config_ram_rd_data
    );

  gen : entity siriushdl.dbe_output_packetizer_generator
    generic map(
      g_num_streams_log => g_num_streams_log
    )
    port map(
      i_clk                        => i_eth_clk,
      i_rst                        => i_eth_rst,
    
      -------------------------
      -- Port 0 Config
      -------------------------
      -- MACs
      i_egr_port_0_mac_da           => egr_port_0_mac_da,
      i_egr_port_0_mac_sa           => egr_port_0_mac_sa,

      -- VLANs
      i_egr_port_0_vlan_tag_cnt     => egr_port_0_vlan_tag_cnt,
      i_egr_port_0_vlan1_vid        => egr_port_0_vlan1_vid,
      i_egr_port_0_vlan1_dei        => egr_port_0_vlan1_dei,
      i_egr_port_0_vlan1_pbits      => egr_port_0_vlan1_pbits,
      i_egr_port_0_vlan1_tpid       => egr_port_0_vlan1_tag_type,
      i_egr_port_0_vlan2_vid        => egr_port_0_vlan2_vid,
      i_egr_port_0_vlan2_dei        => egr_port_0_vlan2_dei,
      i_egr_port_0_vlan2_pbits      => egr_port_0_vlan2_pbits,
      i_egr_port_0_vlan2_tpid       => egr_port_0_vlan2_tag_type,

      -- Ethertype
      i_egr_port_0_ethertype        => egr_port_0_ethertype,

      -- IPv4/v6
      i_egr_port_0_ip_sa            => egr_port_0_ip_sa,

      -- UDP Ports
      i_egr_port_0_udp_dst_port     => egr_port_0_udp_dp,
      i_egr_port_0_udp_src_port     => egr_port_0_udp_sp,
    
      -------------------------
      -- Port 1 Config
      -------------------------
      -- MACs
      i_egr_port_1_mac_da          => egr_port_1_mac_da,
      i_egr_port_1_mac_sa          => egr_port_1_mac_sa,

      -- VLANs
      i_egr_port_1_vlan_tag_cnt    => egr_port_1_vlan_tag_cnt,
      i_egr_port_1_vlan1_vid       => egr_port_1_vlan1_vid,
      i_egr_port_1_vlan1_dei       => egr_port_1_vlan1_dei,
      i_egr_port_1_vlan1_pbits     => egr_port_1_vlan1_pbits,
      i_egr_port_1_vlan1_tpid      => egr_port_1_vlan1_tag_type,
      i_egr_port_1_vlan2_vid       => egr_port_1_vlan2_vid,
      i_egr_port_1_vlan2_dei       => egr_port_1_vlan2_dei,
      i_egr_port_1_vlan2_pbits     => egr_port_1_vlan2_pbits,
      i_egr_port_1_vlan2_tpid      => egr_port_1_vlan2_tag_type,

      -- Ethertype
      i_egr_port_1_ethertype       => egr_port_1_ethertype,

      -- IPv4/v6
      i_egr_port_1_ip_sa           => egr_port_1_ip_sa,

      -- UDP Ports
      i_egr_port_1_udp_dst_port    => egr_port_1_udp_dp,
      i_egr_port_1_udp_src_port    => egr_port_1_udp_sp,

      -------------------------
      -- Stream Config RAM
      -------------------------
      o_stream_config_ram_rd_en     => pkt_gen_stream_config_ram_rd_en,
      o_stream_config_ram_addr      => pkt_gen_stream_config_ram_rd_addr,
      i_stream_config_ram_rd_valid  => pkt_gen_stream_config_ram_rd_valid(c_stream_config_ram_rd_lat-1),
      i_stream_config_ram_rd_data   => arb_stream_config_ram_rd_data,

      -------------------------
      -- Sched FIFO Interface
      -------------------------
      i_sched_fifo_cnt              => sched_to_gen_fifo_cnt,
      o_sched_fifo_rd_en            => sched_to_gen_fifo_rd_en,
      i_sched_fifo_rd_valid         => sched_to_gen_fifo_rd_valid,
      i_sched_fifo_stream_id        => sched_to_gen_fifo_rd_data,
    
      -------------------------
      -- Segmented Bus Output
      -------------------------
      o_seg_bus_tx_if               => open,
    
      -------------------------
      -- Status
      -------------------------
      o_ethertype_config_err       => open
    
    );

  -- Stores the local stream ID of a stream with enough data to form a packet of appropriate size
  sched_to_gen_fifo : entity siriushdl.sched_fifo_1_0
    generic map(
      arst0_srst1         => '1',
      rst_act_lvl         => '1',
      data_width          => g_num_streams_log,
      depth               => 2**g_num_streams_log
    )
    port map(
      clk                  => i_eth_clk,
      arst                 => '0',
      srst                 => i_eth_rst,

      wr_data              => sched_to_gen_fifo_wr_data,
      wr_en                => sched_to_gen_fifo_wr_en,

      rd_en                => sched_to_gen_fifo_rd_en,
      rd_data              => sched_to_gen_fifo_rd_data,
      rd_valid             => sched_to_gen_fifo_rd_valid,

      -- Status Flags
      empty                => sched_to_gen_fifo_empty,
      full                 => sched_to_gen_fifo_full,
      count                => sched_to_gen_fifo_cnt,

      -- Error Flags
      overflow             => open,
      underflow            => open
    );

  sched : entity siriushdl.dbe_output_packetizer_scheduler
    generic map(
      g_num_clients      => g_num_clients,
      g_num_streams_log  => g_num_streams_log
    )
    port map(
      i_clk                        => i_eth_clk,
      i_rst                        => i_eth_rst,

      -- Egress Port Config
      i_egr_port_0_tx_rate         => egr_port_0_max_l2_rate,
      i_egr_port_1_tx_rate         => egr_port_1_max_l2_rate,

      -- Stream Queue Status Interface
      i_client_req                 => i_client_req,
      i_client_stream_id           => i_client_stream_id,
      i_client_bytes_avail         => i_client_bytes_avail,

      -- Stream Config RAM
      o_stream_config_ram_rd_en    => sched_stream_config_ram_rd_en,
      o_stream_config_ram_addr     => sched_stream_config_ram_addr,
      i_stream_config_ram_rd_valid => sched_stream_config_ram_rd_valid(c_stream_config_ram_rd_lat-1),
      i_stream_config_ram_rd_data  => sched_stream_config_ram_rd_data,

      -- Generator Requests
      i_gen_fifo_full              => sched_to_gen_fifo_full,
      o_gen_fifo_wr_en             => sched_to_gen_fifo_wr_en,
      o_gen_fifo_wr_data           => sched_to_gen_fifo_wr_data,

      -- Status
      o_client_event_miss             => open,
      o_queue_status_sched_event_miss => open,
      o_sched_fifo_recirc_event_miss  => open,
      o_sched_fifo_overflow           => open,
      o_sched_fifo_underflow          => open
    );

end architecture;
