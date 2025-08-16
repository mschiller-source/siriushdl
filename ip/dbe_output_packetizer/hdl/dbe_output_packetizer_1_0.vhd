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

entity dbe_output_packetizer_1_0 is
  generic (
    g_use_internal_client  : boolean;
    g_num_clients          : natural range 1 to 2;
    g_num_streams_log      : natural range 1 to 8
  );
  port (

    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_axi_clk                : in  std_logic;
    i_axi_reset              : in  std_logic;

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    i_axi_c_to_w             : in  t_axi_mm_lite32_c_to_w;
    o_axi_w_to_c             : out t_axi_mm_lite32_w_to_c;

    -------------------------
    -- Ethernet Clock/Reset
    -------------------------
    i_eth_clk                : in  std_logic;
    i_eth_rst                : in  std_logic;

    -------------------------
    -- Stream Queue Status Interface
    -------------------------
    i_client_req             : in  std_logic_vector(g_num_clients-1 downto 0);
    i_client_stream_id       : in  slv_array(g_num_clients-1 downto 0)(g_num_streams_log-1 downto 0);
    i_client_bytes_avail     : in  unsigned_array(g_num_clients-1 downto 0)(15 downto 0);

    -------------------------
    -- Output (Eth clock domain)
    -------------------------
    i_dest_port_ready        : in  std_logic;
    o_gen_seg_bus_if         : out seg_bus_if_record;
    o_gen_pkt_meta_valid     : out std_logic;
    o_gen_pkt_meta_stream_id : out std_logic_vector(c_stream_config_null.stream_id'range)
  );
end entity;

architecture rtl of dbe_output_packetizer_1_0 is

  ----------------------
  -- Constants
  ----------------------
  -- Stream Config RAM
  constant c_stream_config_ram_rd_lat       : natural := 4;
  constant c_stream_config_ram_rd_lat_log   : natural := f_log2_ceil(c_stream_config_ram_rd_lat);
  constant c_stream_config_ram_num_word     : natural := 8;
  constant c_stream_config_ram_num_word_log : natural := f_log2_ceil(c_stream_config_ram_num_word);

  constant c_max_internal_clients : natural := 2;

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
  signal eth_axi_reset                         : std_logic;
  signal eth_axi_c_to_w                        : t_axi_mm_lite32_c_to_w;
  signal eth_axi_w_to_c                        : t_axi_mm_lite32_w_to_c;
  signal stream_config_axi_c_to_w              : t_axi_mm_lite32_c_to_w;
  signal stream_config_axi_w_to_c              : t_axi_mm_lite32_w_to_c;

  -- Gen ctrl/stats
  signal internal_client_enable                : std_logic_vector(c_max_internal_clients-1 downto 0);
  signal internal_client_included              : std_logic_vector(c_max_internal_clients-1 downto 0);
  signal internal_client_running               : std_logic_vector(c_max_internal_clients-1 downto 0);
  signal sched_enable                          : std_logic;
  signal sched_running                         : std_logic;
  signal gen_enable                            : std_logic;
  signal gen_running                           : std_logic;

  signal internal_client_gen_mode              : slv_array(c_max_internal_clients-1 downto 0)(1 downto 0);
  signal internal_client_gen_limit             : slv_array(c_max_internal_clients-1 downto 0)(31 downto 0);
  signal internal_client_gen_num_streams_max   : slv_array(c_max_internal_clients-1 downto 0)(7 downto 0);
  signal internal_client_start_stream_id_max   : slv_array(c_max_internal_clients-1 downto 0)(7 downto 0);
  signal internal_client_gen_num_streams       : slv_array(c_max_internal_clients-1 downto 0)(g_num_streams_log-1 downto 0);
  signal internal_client_start_stream_id       : slv_array(c_max_internal_clients-1 downto 0)(g_num_streams_log-1 downto 0);
  signal internal_client_queue_update_cycles   : slv_array(c_max_internal_clients-1 downto 0)(7 downto 0);
  signal internal_client_queue_update_bytes    : slv_array(c_max_internal_clients-1 downto 0)(15 downto 0);

  signal sched_gen_mode                        : std_logic_vector(1 downto 0);
  signal sched_gen_limit                       : std_logic_vector(31 downto 0);

  -- Egress Port Config
  signal egr_port_0_config                     : egr_port_config_t;
  signal egr_port_1_config                     : egr_port_config_t;

  -- Stream Config RAM Arbitration
  signal stream_config_ram_state               : t_stream_config_ram_state;
  signal axi_rd_cnt                            : unsigned(c_stream_config_ram_rd_lat_log-1 downto 0);
  signal stream_config_axi_wr_addr_valid       : std_logic;
  signal stream_config_axi_wr_addr             : unsigned(g_num_streams_log-1 downto 0);
  signal stream_config_axi_wr_word_sel         : unsigned(c_stream_config_ram_num_word_log-1 downto 0);
  signal stream_config_axi_wr_data_valid       : std_logic;
  signal stream_config_axi_wr_data             : std_logic_vector(31 downto 0);
  signal stream_config_axi_rd_addr_valid       : std_logic;
  signal stream_config_axi_rd_addr             : unsigned(g_num_streams_log-1 downto 0);
  signal stream_config_axi_rd_word_sel         : unsigned(c_stream_config_ram_num_word_log-1 downto 0);
  signal pkt_gen_stream_config_ram_rd_en       : std_logic;
  signal pkt_gen_stream_config_ram_rd_addr     : unsigned(g_num_streams_log-1 downto 0);
  signal pkt_gen_stream_config_ram_rd_valid    : std_logic_vector(c_stream_config_ram_rd_lat-1 downto 0);
  signal pkt_gen_stream_config_stream_id       : slv_array(c_stream_config_ram_rd_lat-1 downto 0)(c_stream_config_null.stream_id'range);
  signal sched_stream_config_ram_rd_valid      : std_logic_vector(c_stream_config_ram_rd_lat-1 downto 0);

  -- Stream Config RAM
  signal arb_stream_config_ram_wr_en           : std_logic;
  signal arb_stream_config_ram_addr            : unsigned(g_num_streams_log-1 downto 0);
  signal arb_stream_config_ram_wr_data         : std_logic_vector(c_stream_config_ram_width-1 downto 0);
  signal arb_stream_config_ram_rd_data         : std_logic_vector(c_stream_config_ram_width-1 downto 0);

  signal sched_stream_config_ram_rd_en         : std_logic;
  signal sched_stream_config_ram_addr          : unsigned(g_num_streams_log-1 downto 0);
  signal sched_stream_config_ram_rd_data       : std_logic_vector(c_stream_config_ram_width-1 downto 0);

  -- Sched FIFO
  signal sched_fifo_wr_data                    : std_logic_vector(g_num_streams_log-1 downto 0);
  signal sched_fifo_wr_en                      : std_logic;
  signal sched_fifo_rd_en                      : std_logic;
  signal sched_fifo_rd_data                    : std_logic_vector(g_num_streams_log-1 downto 0);
  signal sched_fifo_rd_valid                   : std_logic;
  signal sched_fifo_empty                      : std_logic;
  signal sched_fifo_full                       : std_logic;
  signal sched_fifo_cnt                        : unsigned(g_num_streams_log downto 0);
  signal sched_fifo_overflow                   : std_logic;
  signal sched_fifo_underflow                  : std_logic;

  -- Client connections
  signal client_req_src                     : std_logic_vector(g_num_clients-1 downto 0);
  signal client_stream_id_src               : slv_array(g_num_clients-1 downto 0)(g_num_streams_log-1 downto 0);
  signal client_bytes_avail_src             : unsigned_array(g_num_clients-1 downto 0)(15 downto 0);

  -- Scheduler
  signal client_event_miss                  : std_logic_vector(g_num_clients-1 downto 0);
  signal queue_status_sched_event_miss      : std_logic;
  signal shaper_fifo_recirc_event_miss      : std_logic;
  signal shaper_fifo_overflow               : std_logic;
  signal shaper_fifo_underflow              : std_logic;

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

      -- REG packetizer_ctrl
      packetizer_ctrl_internal_client_0_enable_o                       => internal_client_enable(0),
      packetizer_ctrl_internal_client_1_enable_o                       => internal_client_enable(1),
      packetizer_ctrl_sched_enable_o                                   => sched_enable,
      packetizer_ctrl_gen_enable_o                                     => gen_enable,

      -- REG packetizer_status
      packetizer_status_internal_client_0_included_i                   => internal_client_included(0),
      packetizer_status_internal_client_0_running_i                    => internal_client_running(0),
      packetizer_status_internal_client_1_included_i                   => internal_client_included(1),
      packetizer_status_internal_client_1_running_i                    => internal_client_running(1),
      packetizer_status_sched_running_i                                => sched_running,
      packetizer_status_gen_running_i                                  => gen_running,

      -- REG internal_client_config0
      internal_clients_0_internal_client_config0_gen_num_streams_o     => internal_client_gen_num_streams_max(0),
      internal_clients_0_internal_client_config0_starting_stream_id_o  => internal_client_start_stream_id_max(0),
      internal_clients_0_internal_client_config0_gen_mode_o            => internal_client_gen_mode(0),
                                                                                          
      -- REG internal_client_config1                                                      
      internal_clients_0_internal_client_config1_queue_update_cycles_o => internal_client_queue_update_cycles(0),
      internal_clients_0_internal_client_config1_queue_update_bytes_o  => internal_client_queue_update_bytes(0),
                                                                                          
      -- REG internal_client_config2                                                      
      internal_clients_0_internal_client_config2_gen_limit_o           => internal_client_gen_limit(0),

      -- REG internal_client_config0
      internal_clients_1_internal_client_config0_gen_num_streams_o     => internal_client_gen_num_streams_max(1),
      internal_clients_1_internal_client_config0_starting_stream_id_o  => internal_client_start_stream_id_max(1),
      internal_clients_1_internal_client_config0_gen_mode_o            => internal_client_gen_mode(1),
                                                                                          
      -- REG internal_client_config1                                                      
      internal_clients_1_internal_client_config1_queue_update_cycles_o => internal_client_queue_update_cycles(1),
      internal_clients_1_internal_client_config1_queue_update_bytes_o  => internal_client_queue_update_bytes(1),
                                                                                          
      -- REG internal_client_config2                                                      
      internal_clients_1_internal_client_config2_gen_limit_o           => internal_client_gen_limit(1),

      -- REG sched_config0
      sched_config0_gen_mode_o                                         => sched_gen_mode,

      -- REG sched_config1
      sched_config1_gen_limit_o                                        => sched_gen_limit,

      -- REG packetizer_errors
      packetizer_errors_client0_event_miss_i                    => client_event_miss(0),
      packetizer_errors_client1_event_miss_i                    => client_event_miss(1),
      packetizer_errors_queue_status_event_miss_i               => queue_status_sched_event_miss,
      packetizer_errors_shaper_fifo_recirc_event_miss_i         => shaper_fifo_recirc_event_miss,
      packetizer_errors_shaper_fifo_overflow_i                  => shaper_fifo_overflow ,
      packetizer_errors_shaper_fifo_underflow_i                 => shaper_fifo_underflow,
      packetizer_errors_sched_fifo_overflow_i                   => sched_fifo_overflow,
      packetizer_errors_sched_fifo_underflow_i                  => sched_fifo_underflow,

      -- REG mac_da_lo
      egress_ports_0_mac_da_lo_o                         => egr_port_0_config.mac_da(31 downto 0),

      -- REG mac_da_hi
      egress_ports_0_mac_da_hi_mac_da_hi_o               => egr_port_0_config.mac_da(47 downto 32),

      -- REG mac_sa_lo
      egress_ports_0_mac_sa_lo_o                         => egr_port_0_config.mac_sa(31 downto 0),

      -- REG mac_sa_hi
      egress_ports_0_mac_sa_hi_mac_sa_hi_o               => egr_port_0_config.mac_sa(47 downto 32),

      -- REG vlan_tag_stack
      egress_ports_0_vlan_tag_stack_vlan_tag_cnt_o       => egr_port_0_config.vlan_tag_cnt,

      -- REG vlan1_tag
      egress_ports_0_vlan1_tag_vlan1_vid_o               => egr_port_0_config.vlan1_vid,
      egress_ports_0_vlan1_tag_vlan1_dei_o               => egr_port_0_config.vlan1_dei,
      egress_ports_0_vlan1_tag_vlan1_pbits_o             => egr_port_0_config.vlan1_pbits,
      egress_ports_0_vlan1_tag_vlan1_tag_type_o          => egr_port_0_config.vlan1_tpid,

      -- REG vlan2_tag
      egress_ports_0_vlan2_tag_vlan2_vid_o               => egr_port_0_config.vlan2_vid,
      egress_ports_0_vlan2_tag_vlan2_dei_o               => egr_port_0_config.vlan2_dei,
      egress_ports_0_vlan2_tag_vlan2_pbits_o             => egr_port_0_config.vlan2_pbits,
      egress_ports_0_vlan2_tag_vlan2_tag_type_o          => egr_port_0_config.vlan2_tpid,

      -- REG ethertype
      egress_ports_0_ethertype_ethertype_o               => egr_port_0_config.ethertype,

      -- REG ipv4_dscp
      egress_ports_0_ipv4_dscp_dscp_o                    => egr_port_0_config.ipv4_dscp,

      -- REG ip_sa_0
      egress_ports_0_ip_sa_0_o                           => egr_port_0_config.ip_sa(31 downto 0),

      -- REG ip_sa_1
      egress_ports_0_ip_sa_1_o                           => egr_port_0_config.ip_sa(63 downto 32),

      -- REG ip_sa_2
      egress_ports_0_ip_sa_2_o                           => egr_port_0_config.ip_sa(95 downto 64),

      -- REG ip_sa_3
      egress_ports_0_ip_sa_3_o                           => egr_port_0_config.ip_sa(127 downto 96),

      -- REG udp_ports
      egress_ports_0_udp_ports_udp_dst_port_o            => egr_port_0_config.udp_dst_port,
      egress_ports_0_udp_ports_udp_src_port_o            => egr_port_0_config.udp_src_port,

      -- REG port_max_l2_rate
      egress_ports_0_port_max_l2_rate_o                  => egr_port_0_config.max_l2_rate,

      -- REG mac_da_lo
      egress_ports_1_mac_da_lo_o                         => egr_port_1_config.mac_da(31 downto 0),

      -- REG mac_da_hi
      egress_ports_1_mac_da_hi_mac_da_hi_o               => egr_port_1_config.mac_da(47 downto 32),

      -- REG mac_sa_lo
      egress_ports_1_mac_sa_lo_o                         => egr_port_1_config.mac_sa(31 downto 0),

      -- REG mac_sa_hi
      egress_ports_1_mac_sa_hi_mac_sa_hi_o               => egr_port_1_config.mac_sa(47 downto 32),

      -- REG vlan_tag_stack
      egress_ports_1_vlan_tag_stack_vlan_tag_cnt_o       => egr_port_1_config.vlan_tag_cnt,

      -- REG vlan1_tag
      egress_ports_1_vlan1_tag_vlan1_vid_o               => egr_port_1_config.vlan1_vid,
      egress_ports_1_vlan1_tag_vlan1_dei_o               => egr_port_1_config.vlan1_dei,
      egress_ports_1_vlan1_tag_vlan1_pbits_o             => egr_port_1_config.vlan1_pbits,
      egress_ports_1_vlan1_tag_vlan1_tag_type_o          => egr_port_1_config.vlan1_tpid,

      -- REG vlan2_tag
      egress_ports_1_vlan2_tag_vlan2_vid_o               => egr_port_1_config.vlan2_vid,
      egress_ports_1_vlan2_tag_vlan2_dei_o               => egr_port_1_config.vlan2_dei,
      egress_ports_1_vlan2_tag_vlan2_pbits_o             => egr_port_1_config.vlan2_pbits,
      egress_ports_1_vlan2_tag_vlan2_tag_type_o          => egr_port_1_config.vlan2_tpid,

      -- REG ethertype
      egress_ports_1_ethertype_ethertype_o               => egr_port_1_config.ethertype,

      -- REG ipv4_dscp
      egress_ports_1_ipv4_dscp_dscp_o                    => egr_port_1_config.ipv4_dscp,

      -- REG ip_sa_0
      egress_ports_1_ip_sa_0_o                           => egr_port_1_config.ip_sa(31 downto 0),

      -- REG ip_sa_1
      egress_ports_1_ip_sa_1_o                           => egr_port_1_config.ip_sa(63 downto 32),

      -- REG ip_sa_2
      egress_ports_1_ip_sa_2_o                           => egr_port_1_config.ip_sa(95 downto 64),

      -- REG ip_sa_3
      egress_ports_1_ip_sa_3_o                           => egr_port_1_config.ip_sa(127 downto 96),

      -- REG udp_ports
      egress_ports_1_udp_ports_udp_dst_port_o            => egr_port_1_config.udp_dst_port,
      egress_ports_1_udp_ports_udp_src_port_o            => egr_port_1_config.udp_src_port,

      -- REG port_max_l2_rate
      egress_ports_1_port_max_l2_rate_o                  => egr_port_1_config.max_l2_rate,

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
      pkt_gen_stream_config_stream_id    <= (others=>(others=>'0'));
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
        pkt_gen_stream_config_ram_rd_valid <= pkt_gen_stream_config_ram_rd_valid(c_stream_config_ram_rd_lat-2 downto 0) & sched_fifo_rd_valid;
        pkt_gen_stream_config_stream_id <= pkt_gen_stream_config_stream_id(c_stream_config_ram_rd_lat-2 downto 0) & std_logic_vector(resize(unsigned(sched_fifo_rd_data),c_stream_config_null.stream_id'length));
        sched_stream_config_ram_rd_valid <= sched_stream_config_ram_rd_valid(c_stream_config_ram_rd_lat-2 downto 0) & sched_stream_config_ram_rd_en;
        arb_stream_config_ram_wr_en   <= '0'; -- DEFAULT
        arb_stream_config_ram_wr_data <= (others=>'0');
        arb_stream_config_ram_addr    <= unsigned(sched_fifo_rd_data); -- DEFAULT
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
            if(sched_fifo_rd_valid='1') then
              -- Op only takes one cycle to multiplex
              arb_stream_config_ram_wr_en   <= '0';
              arb_stream_config_ram_addr    <= unsigned(sched_fifo_rd_data);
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
              if(sched_fifo_rd_valid='0') then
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

  gen_client_src : if(g_use_internal_client) generate
  begin
    assert (g_num_clients<=c_max_internal_clients) report "dbe_output_packetizer_1_0.vhd: Max number of supported internal clients exceeded" severity failure;
    gen_clients : for client in c_max_internal_clients-1 downto 0 generate
      gen_reqd_client : if(client<g_num_clients) generate
      begin
        internal_client_included(client) <= '1' when (g_use_internal_client=true and g_num_clients>=1) else '0';
        internal_client_gen_num_streams(client) <= internal_client_gen_num_streams_max(client)(g_num_streams_log-1 downto 0);
        internal_client_start_stream_id(client) <= internal_client_start_stream_id_max(client)(g_num_streams_log-1 downto 0);
        simple_client : entity siriushdl.dbe_output_packetizer_simple_client_1_0
          generic map(
            g_num_streams_log     => g_num_streams_log
          )
          port map(
            i_clk                        => i_eth_clk,
            i_rst                        => i_eth_rst,
          
            -------------------------
            -- Config/Status
            -------------------------
            i_enabled                    => internal_client_enable(client),
            o_running                    => internal_client_running(client),
            i_gen_mode                   => internal_client_gen_mode(client),
            i_gen_limit                  => unsigned(internal_client_gen_limit(client)),
            i_gen_num_streams            => unsigned(internal_client_gen_num_streams(client)),
            i_start_stream_id            => unsigned(internal_client_start_stream_id(client)),
            i_queue_update_cycles        => unsigned(internal_client_queue_update_cycles(client)),
            i_queue_update_bytes         => unsigned(internal_client_queue_update_bytes(client)),
          
            -------------------------
            -- Stream Queue Status Interface
            -------------------------
            o_client_req                 => client_req_src(client),
            o_client_stream_id           => client_stream_id_src(client),
            o_client_bytes_avail         => client_bytes_avail_src(client)
          );
      else generate
      begin
        internal_client_included(client) <= '0';
        internal_client_running(client) <= '0';
      end generate;
    end generate;
  else generate
  begin
    internal_client_included <= (others=>'0');
    internal_client_running  <= (others=>'0');
    client_req_src           <= i_client_req;
    client_stream_id_src     <= i_client_stream_id;
    client_bytes_avail_src   <= i_client_bytes_avail;
  end generate;

  pkt_gen : entity siriushdl.dbe_output_packetizer_generator_1_0
    generic map(
      g_num_streams_log => g_num_streams_log
    )
    port map(
      i_clk                            => i_eth_clk,
      i_rst                            => i_eth_rst,

      -------------------------
      -- Control/Stats
      -------------------------
      i_enabled                        => gen_enable,
      o_running                        => gen_running,
    
      -------------------------
      -- Egress Port Config
      -------------------------
      i_egr_port_0_config              => egr_port_0_config,
      i_egr_port_1_config              => egr_port_1_config,

      -------------------------
      -- Stream Config RAM
      -------------------------
      i_stream_config_ram_rd_valid     => pkt_gen_stream_config_ram_rd_valid(c_stream_config_ram_rd_lat-1),
      i_stream_config_ram_rd_stream_id => pkt_gen_stream_config_stream_id(c_stream_config_ram_rd_lat-1),
      i_stream_config_ram_rd_data      => arb_stream_config_ram_rd_data,

      -------------------------
      -- Sched FIFO Interface
      -------------------------
      i_sched_fifo_cnt                 => sched_fifo_cnt,
      o_sched_fifo_rd_en               => sched_fifo_rd_en,
    
      -------------------------
      -- Segmented Bus Output
      -------------------------
      i_port_ready                     => i_dest_port_ready,
      o_gen_seg_bus_if                 => o_gen_seg_bus_if,
      o_gen_pkt_meta_valid             => o_gen_pkt_meta_valid,
      o_gen_pkt_meta_stream_id         => o_gen_pkt_meta_stream_id,
    
      -------------------------
      -- Status
      -------------------------
      o_ethertype_config_err           => open
    
    );

  -- Stores the local stream ID of a stream with enough data to form a packet of appropriate size
  sched_fifo : entity siriushdl.sched_fifo_1_0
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

      wr_data              => sched_fifo_wr_data,
      wr_en                => sched_fifo_wr_en,

      rd_en                => sched_fifo_rd_en,
      rd_data              => sched_fifo_rd_data,
      rd_valid             => sched_fifo_rd_valid,

      -- Status Flags
      empty                => sched_fifo_empty,
      full                 => sched_fifo_full,
      count                => sched_fifo_cnt,

      -- Error Flags
      overflow             => sched_fifo_overflow,
      underflow            => sched_fifo_underflow
    );

  sched : entity siriushdl.dbe_output_packetizer_scheduler_1_0
    generic map(
      g_include_shaper   => false,
      g_num_clients      => g_num_clients,
      g_num_streams_log  => g_num_streams_log
    )
    port map(
      i_clk                           => i_eth_clk,
      i_rst                           => i_eth_rst,

      -- Sched Configuration
      i_enabled                       => sched_enable,
      o_running                       => sched_running,
      i_gen_mode                      => sched_gen_mode,
      i_gen_limit                     => unsigned(sched_gen_limit),

      -- Egress Port Config
      i_egr_port_0_tx_rate            => egr_port_0_config.max_l2_rate,
      i_egr_port_1_tx_rate            => egr_port_1_config.max_l2_rate,

      -- Stream Queue Status Interface
      i_client_req                    => client_req_src,
      i_client_stream_id              => client_stream_id_src,
      i_client_bytes_avail            => client_bytes_avail_src,

      -- Stream Config RAM
      o_stream_config_ram_rd_en       => sched_stream_config_ram_rd_en,
      o_stream_config_ram_addr        => sched_stream_config_ram_addr,
      i_stream_config_ram_rd_valid    => sched_stream_config_ram_rd_valid(c_stream_config_ram_rd_lat-1),
      i_stream_config_ram_rd_data     => sched_stream_config_ram_rd_data,

      -- Generator Requests
      i_sched_fifo_full               => sched_fifo_full,
      o_sched_fifo_wr_en              => sched_fifo_wr_en,
      o_sched_fifo_wr_data            => sched_fifo_wr_data,

      -- Status
      o_client_event_miss             => client_event_miss,
      o_queue_status_sched_event_miss => queue_status_sched_event_miss,
      o_shaper_fifo_recirc_event_miss => shaper_fifo_recirc_event_miss,
      o_shaper_fifo_overflow          => shaper_fifo_overflow,
      o_shaper_fifo_underflow         => shaper_fifo_underflow
    );

end architecture;
