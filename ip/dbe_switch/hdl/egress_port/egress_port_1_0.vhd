--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Egress Port Features:
--  - Async/Sync modes of operations
--
--  - Configurable bus width and number of segments
--    - Number of segments must be a power-of-2
--    - bus width must be evenly divisible by the number of segments
--    - Note that the seg_bus_if signaling format does not support a packet smaller than 2 segments;
--      It is impossible to delineate SOP/EOP using this format with only 1 segment.
--      If g_num_segs=1, this increases the minimum packet size to 2 words.
--
--  - Segmented bus for improved throughput at a given bus width and clock frequency
--    - SOP and EOP can occur on any segment (including non-optimally packed packets) on the write side
--    - SOP and EOP are optimally packed on the read side as packet availbility allows
--    - Packet length conveyed through segmented bus signaling + eop_empty
--
--  - Error (e.g. FCS, byte length out of spec., etc.) filtration via abort signal
--    - Errored packets are transported to the read side and supressed instead of
--      resetting buffer state upon reception of an error
--
-- Limitations:
--  - Does not support the following packets:
--    - Single-cycle packets (i.e. packets with a seg_len <= g_num_segs)
--    - 2 SOPs on the same clock cycle (first packet dropped)
--    - 2 EOPs on the same clock cycle (second packet dropped)
--
--  - Unsupported scenarios and packets with an abort request are
--    dropped and accounted for on the src_drop_event/cnt interface.
--    The remaining src_droc_* ports only exist to classify the reason for the src_drop_event/cnt;
--    these additional ports are not additional counts of dropped packets.
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.f_sum_slv;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.unsigned_array;
  use siriushdl.seg_bus_package_common.all;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_c_to_w;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_w_to_c;

entity egress_port_1_0 is
  generic (
    g_arst0_srst1          : std_logic;
    g_rst_act_lvl          : std_logic;
    g_port_id              : natural;
    g_allow_ing            : std_logic_vector;
    g_allow_hairpin        : std_logic;
    g_num_srcs             : natural;
    g_seg_bus_width        : natural;
    g_num_segs             : natural;
    g_buffer_depth_bytes   : natural;
    g_max_frame_size_bytes : natural;
    g_min_frame_size_bytes : natural;
    g_stats_bits           : natural;
    g_tod_bits             : natural;
    g_async                : boolean
  );
  port (
    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_aximm_clk                      : in  std_logic;
    i_aximm_reset                    : in  std_logic;

    -- AXI IF (AXI clock domain)
    i_aximm_c_to_w                   : in  t_axi_mm_lite32_c_to_w;
    o_aximm_w_to_c                   : out t_axi_mm_lite32_w_to_c;

    ----------------------
    -- Source Interfaces
    ----------------------
    i_src_clk                        : in  std_logic_vector(g_num_srcs-1 downto 0);
    i_src_arst                       : in  std_logic_vector(g_num_srcs-1 downto 0);
    i_src_srst                       : in  std_logic_vector(g_num_srcs-1 downto 0);
    
    -- Source Segmented Buses
    i_src_seg_bus_if                 : in  seg_bus_if_record_array(g_num_srcs-1 downto 0);
    i_src_pkt_abort                  : in  slv_array(g_num_srcs-1 downto 0)(g_num_segs-1 downto 0);

    ----------------------
    -- Destination Interface
    ----------------------
    i_dest_clk                       : in  std_logic;
    i_dest_arst                      : in  std_logic;
    i_dest_srst                      : in  std_logic;

    -- Destination Segmented Bus
    i_dest_port_ready                : in  std_logic;
    o_dest_seg_bus_if                : out seg_bus_if_record

  );
end entity;

architecture rtl of egress_port_1_0 is
  --------------------------------------------
  -- Constants
  --------------------------------------------
  constant c_seg_width_bits  : natural := g_seg_bus_width/g_num_segs;
  constant c_seg_width_bytes : natural := c_seg_width_bits/8;
  -- +1 to make sure there are enough bits to actually represent the number
  -- E.g. Representing 8 takes 4 bits but f_log2_ceil(8) = 3
  constant c_eop_empty_bits  : natural := f_log2_ceil((c_seg_width_bytes-1)+1);

  constant c_max_frame_size_bytes_log : natural := f_log2_ceil(g_max_frame_size_bytes);
  constant c_max_srcs                 : natural := 4;
  constant c_num_srcs_log             : natural := f_log2_ceil(g_num_srcs);

  --------------------------------------------
  -- Types
  --------------------------------------------
  type t_drop_accum_state is (
    accum,
    xfer
  );

  --------------------------------------------
  -- Signals
  --------------------------------------------
  ----------------------------
  -- Packet Filter
  ----------------------------
  signal pkt_filt_seg_bus_if  : seg_bus_if_record_array(g_num_srcs-1 downto 0)(
                                  data(g_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                  inframe(g_num_segs-1 downto 0),
                                  eop_empty(g_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                );
  signal pkt_filt_abort       : slv_array(g_num_srcs-1 downto 0)(g_num_segs-1 downto 0);
  signal filt_drop_event      : std_logic_vector(g_num_srcs-1 downto 0);
  signal filt_drop_cnt        : slv_array(g_num_srcs-1 downto 0)(1 downto 0);

  ----------------------------
  -- Packet Buffer
  ----------------------------
  signal pb_wr_ready          : std_logic_vector(g_num_srcs-1 downto 0);
  signal pb_drop_event        : std_logic_vector(g_num_srcs-1 downto 0);
  signal pb_drop_cnt          : slv_array(g_num_srcs-1 downto 0)(1 downto 0);

  signal rd_seg_bus_if        : seg_bus_if_record_array(g_num_srcs-1 downto 0)(
                                  data(g_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                  inframe(g_num_segs-1 downto 0),
                                  eop_empty(g_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                );
  signal rd_sop               : slv_array(g_num_srcs-1 downto 0)(g_num_segs-1 downto 0); -- @suppress "Signal rd_sop is never read"
  signal rd_seg_en            : slv_array(g_num_srcs-1 downto 0)(g_num_segs-1 downto 0);
  signal rd_eop               : slv_array(g_num_srcs-1 downto 0)(g_num_segs-1 downto 0); -- @suppress "Signal rd_eop is never read"

  ----------------------------
  -- Egress Scheduler
  ----------------------------
  signal rd_pkt_avail         : std_logic_vector(g_num_srcs-1 downto 0);
  signal rd_pkt_abort         : std_logic_vector(g_num_srcs-1 downto 0);
  signal rd_pkt_blen          : slv_array(g_num_srcs-1 downto 0)(c_max_frame_size_bytes_log downto 0);
  signal rd_req               : std_logic_vector(g_num_srcs-1 downto 0);
  signal rd_abort             : std_logic;
  signal rd_short             : std_logic;
  signal rd_opp               : std_logic_vector(g_num_srcs-1 downto 0);
  signal rd_byte_length       : std_logic_vector(c_max_frame_size_bytes_log downto 0);
  signal rd_sop_loc           : std_logic_vector(f_log2_ceil(g_num_segs)-1 downto 0);
  signal dest_src_sched_fifo_overflow   : std_logic_vector(g_num_srcs-1 downto 0);
  signal dest_src_sched_fifo_underflow  : std_logic_vector(g_num_srcs-1 downto 0);
  signal dest_port_sched_fifo_overflow  : std_logic;
  signal dest_port_sched_fifo_underflow : std_logic;
  
  ----------------------------
  -- Destination Output Mux
  ----------------------------
  signal dest_mux_err_segs    : std_logic_vector(g_num_segs-1 downto 0);
  signal dest_mux_err         : std_logic;
  signal dest_seg_bus_if_ctrl : seg_bus_if_ctrl_record(
                                  inframe(g_num_segs-1 downto 0),
                                  eop_empty(g_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                );
  signal dest_seg_bus_if_data : slv_array(g_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0);
  signal seg_bus_output       : seg_bus_if_record(
                                  inframe(g_num_segs-1 downto 0),
                                  eop_empty(g_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0),
                                  data(g_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0)
                                );

  ----------------------------
  -- Status/Errors/Eth Stats
  ----------------------------
  -- TOD
  signal tod_dest                                   : unsigned(g_tod_bits-1 downto 0);

  -- Egress Port Cheby Regs (AXI clock domain)
  -- Packet Filter Drops
  signal pkt_filt_drop_2_sops_axi                   : std_logic_vector(c_max_srcs-1 downto 0);
  signal pkt_filt_drop_2_eops_axi                   : std_logic_vector(c_max_srcs-1 downto 0);
  signal pkt_filt_drop_congestion_axi               : std_logic_vector(c_max_srcs-1 downto 0);
  signal pkt_filt_drop_short_axi                    : std_logic_vector(c_max_srcs-1 downto 0);
  signal pkt_filt_drop_prev_pad_axi                 : std_logic_vector(c_max_srcs-1 downto 0);
  signal pkt_filt_drop_abort_axi                    : std_logic_vector(c_max_srcs-1 downto 0);
  -- Packet Buffer Errors
  signal pb_status_pb_src_sop_err_axi               : std_logic_vector(c_max_srcs-1 downto 0);
  signal pb_status_pb_src_eop_err_axi               : std_logic_vector(c_max_srcs-1 downto 0);
  signal pb_status_pb_src_pkt_ram_overflow_axi      : std_logic_vector(c_max_srcs-1 downto 0);
  signal pb_status_pb_src_meta_fifo_overflow_axi    : std_logic_vector(c_max_srcs-1 downto 0);
  signal pb_status_pb_rd_req_err_axi                : std_logic_vector(c_max_srcs-1 downto 0);
  signal pb_status_pb_pkt_ram_underflow_axi         : std_logic_vector(c_max_srcs-1 downto 0);
  signal pb_status_pb_meta_fifo_underflow_axi       : std_logic_vector(c_max_srcs-1 downto 0);
  -- Egress Scheduler Errors
  signal sched_status_src_sched_fifo_overflow_axi   : std_logic_vector(c_max_srcs-1 downto 0);
  signal sched_status_src_sched_fifo_underflow_axi  : std_logic_vector(c_max_srcs-1 downto 0);
  signal sched_status_port_sched_fifo_overflow_axi  : std_logic;
  signal sched_status_port_sched_fifo_underflow_axi : std_logic;
  signal sched_status_dest_mux_err_axi              : std_logic;

  -------------------------
  -- Eth Stats (AXI clock domain)
  -------------------------
  signal eth_stats_axi_c_to_w                       : t_axi_mm_lite32_c_to_w;
  signal eth_stats_axi_w_to_c                       : t_axi_mm_lite32_w_to_c;
  signal xfer_drop_cnt_dest                         : unsigned_array(g_num_srcs-1 downto 0)(5 downto 0);
  signal xfer_drop_cnt_valid                        : std_logic_vector(g_num_srcs-1 downto 0);
  signal all_drop_cnts_valid                        : std_logic;
  signal all_drop_cnts                              : unsigned(xfer_drop_cnt_dest(0)'length+c_num_srcs_log-1 downto 0);


begin
  egr_port_regs : entity siriushdl.dbe_switch_egress_port_cheby_1_0
    port map(
      aclk                                     => i_aximm_clk,
      areset_n                                 => not(i_aximm_reset),

      awvalid                                  => i_aximm_c_to_w.awvalid,
      awaddr                                   => std_logic_vector(i_aximm_c_to_w.awaddr(6 downto 2)),
      awprot                                   => i_aximm_c_to_w.awprot,
      wvalid                                   => i_aximm_c_to_w.wvalid,
      wdata                                    => i_aximm_c_to_w.wdata ,
      wstrb                                    => i_aximm_c_to_w.wstrb ,
      bready                                   => i_aximm_c_to_w.bready,
      arvalid                                  => i_aximm_c_to_w.arvalid,
      araddr                                   => std_logic_vector(i_aximm_c_to_w.araddr(6 downto 2)),
      arprot                                   => i_aximm_c_to_w.arprot,
      rready                                   => i_aximm_c_to_w.rready,

      awready                                  => o_aximm_w_to_c.awready,
      wready                                   => o_aximm_w_to_c.wready,
      bvalid                                   => o_aximm_w_to_c.bvalid,
      bresp                                    => o_aximm_w_to_c.bresp ,
      arready                                  => o_aximm_w_to_c.arready,
      rvalid                                   => o_aximm_w_to_c.rvalid,
      rdata                                    => o_aximm_w_to_c.rdata ,
      rresp                                    => o_aximm_w_to_c.rresp ,

      -- REG drops                      
      drops_pkt_filt_drop_2_sops_i             => pkt_filt_drop_2_sops_axi,
      drops_pkt_filt_drop_2_eops_i             => pkt_filt_drop_2_eops_axi,
      drops_pkt_filt_drop_congestion_i         => pkt_filt_drop_congestion_axi,
      drops_pkt_filt_drop_short_i              => pkt_filt_drop_short_axi,
      drops_pkt_filt_drop_prev_pad_i           => pkt_filt_drop_prev_pad_axi,

      -- REG pb_status
      pb_status_pb_sop_err_i                   => pb_status_pb_src_sop_err_axi,
      pb_status_pb_eop_err_i                   => pb_status_pb_src_eop_err_axi,
      pb_status_pb_pkt_ram_overflow_i          => pb_status_pb_src_pkt_ram_overflow_axi,
      pb_status_pb_meta_fifo_overflow_i        => pb_status_pb_src_meta_fifo_overflow_axi,
      pb_status_pb_rd_req_err_i                => pb_status_pb_rd_req_err_axi,
      pb_status_pb_pkt_ram_underflow_i         => pb_status_pb_pkt_ram_underflow_axi,
      pb_status_pb_meta_fifo_underflow_i       => pb_status_pb_meta_fifo_underflow_axi,

      -- REG sched_status
      sched_status_sched_src_fifo_overflow_i   => sched_status_src_sched_fifo_overflow_axi,
      sched_status_sched_src_fifo_underflow_i  => sched_status_src_sched_fifo_underflow_axi,
      sched_status_sched_port_fifo_overflow_i  => sched_status_port_sched_fifo_overflow_axi,
      sched_status_sched_port_fifo_underflow_i => sched_status_port_sched_fifo_underflow_axi,
      sched_status_dest_mux_err_i              => sched_status_dest_mux_err_axi,

      -- AXI-4 lite bus eth_stats
      eth_stats_awvalid_o                      => eth_stats_axi_c_to_w.awvalid,
      unsigned(eth_stats_awaddr_o)             => eth_stats_axi_c_to_w.awaddr(5 downto 2),
      eth_stats_awprot_o                       => eth_stats_axi_c_to_w.awprot,
      eth_stats_wvalid_o                       => eth_stats_axi_c_to_w.wvalid,
      eth_stats_wdata_o                        => eth_stats_axi_c_to_w.wdata ,
      eth_stats_wstrb_o                        => eth_stats_axi_c_to_w.wstrb ,
      eth_stats_bready_o                       => eth_stats_axi_c_to_w.bready,
      eth_stats_arvalid_o                      => eth_stats_axi_c_to_w.arvalid,
      unsigned(eth_stats_araddr_o)             => eth_stats_axi_c_to_w.araddr(5 downto 2),
      eth_stats_arprot_o                       => eth_stats_axi_c_to_w.arprot,
      eth_stats_rready_o                       => eth_stats_axi_c_to_w.rready,

      eth_stats_awready_i                      => eth_stats_axi_w_to_c.awready,
      eth_stats_wready_i                       => eth_stats_axi_w_to_c.wready,
      eth_stats_bvalid_i                       => eth_stats_axi_w_to_c.bvalid,
      eth_stats_bresp_i                        => eth_stats_axi_w_to_c.bresp ,
      eth_stats_arready_i                      => eth_stats_axi_w_to_c.arready,
      eth_stats_rvalid_i                       => eth_stats_axi_w_to_c.rvalid,
      eth_stats_rdata_i                        => eth_stats_axi_w_to_c.rdata ,
      eth_stats_rresp_i                        => eth_stats_axi_w_to_c.rresp
  );


  gen_max_src : for src in c_max_srcs-1 downto 0 generate
  begin
    -- Only generate buffers for the requested number of srcs up to the max allowed number of srcs.
    -- Some ports may be asymmetric (e.g. ingress/egress-only) so limit buffer instantiation if ingressing is now allowed for the source port.
    -- Additionally, structurally disallow port-based hairpinning based on g_allow_hairpin generic.
    gen_reqd_src : if (src <= g_num_srcs-1 and (src/=g_port_id or g_allow_hairpin='1') and g_allow_ing(src)='1') generate
      signal src_drop_event                 : std_logic;
      signal src_drop_cnt                   : std_logic_vector(2 downto 0);
      signal drop_accum_state               : t_drop_accum_state; 
      signal drop_cnt_xfer_ready            : std_logic;
      signal drop_cnt_xfer_req              : std_logic;
      signal drop_accum_cnt                 : unsigned(xfer_drop_cnt_dest(0)'range);
      signal drop_cnt_src                   : unsigned(xfer_drop_cnt_dest(0)'range);
      -- Src Eth to AXI crossing
      signal src_drop_2_sops                : std_logic;
      signal src_drop_2_eops                : std_logic;
      signal src_drop_congestion            : std_logic;
      signal src_drop_short                 : std_logic;
      signal src_drop_prev_pad              : std_logic;
      signal src_drop_abort                 : std_logic;
      signal src_sop_err                    : std_logic;
      signal src_eop_err                    : std_logic;
      signal src_pkt_ram_overflow           : std_logic;
      signal src_meta_fifo_overflow         : std_logic;
      signal src_pulse_slv                  : std_logic_vector(9 downto 0); -- Sized to included all src to axi pulses above
      signal src_axi_pulse_slv              : std_logic_vector(9 downto 0); -- Sized to included all src to axi pulses above
      -- Dest Eth to AXI crossing
      signal dest_rd_req_err                : std_logic;
      signal dest_pkt_ram_underflow         : std_logic;
      signal dest_meta_fifo_underflow       : std_logic;
      signal dest_pulse_slv                 : std_logic_vector(4 downto 0); -- Sized to included all dest to axi pulses above
      signal dest_axi_pulse_slv             : std_logic_vector(4 downto 0); -- Sized to included all dest to axi pulses above
    begin
      p_drop_cnt : process(i_src_clk(src),i_src_arst(src))
        procedure reset is
        begin
          src_drop_event       <= '0';
          src_drop_cnt         <= (others=>'0');
          drop_accum_state     <= accum;
          drop_cnt_xfer_req    <= '0';
          drop_accum_cnt       <= (others=>'0');
          drop_cnt_src         <= (others=>'0');
        end procedure;
      begin
        if(g_arst0_srst1='0' and i_src_arst(src)=g_rst_act_lvl) then
          reset;
        elsif(i_src_clk(src)'event and i_src_clk(src)='1') then
          if(g_arst0_srst1='1' and i_src_srst(src)=g_rst_act_lvl) then
            reset;
          else
            src_drop_event <= '0'; -- DEFAULT
            src_drop_cnt   <= (others=>'0'); -- DEFAULT
            if(filt_drop_event(src)='1' and pb_drop_event(src)='1') then
              src_drop_event <= '1';
              src_drop_cnt   <= std_logic_vector(resize(unsigned(filt_drop_cnt(src)),src_drop_cnt'length) + resize(unsigned(pb_drop_cnt(src)),src_drop_cnt'length));
            elsif(filt_drop_event(src)='1') then
              src_drop_event <= '1';
              src_drop_cnt   <= "0" & filt_drop_cnt(src);
            elsif(pb_drop_event(src)='1') then
              src_drop_event <= '1';
              src_drop_cnt   <= "0" & pb_drop_cnt(src);
            end if;

            -- Aggregate drops until they are transferred to the dest_clk domain
            case(drop_accum_state) is
              when accum =>
                drop_cnt_xfer_req <= '0'; -- DEFAULT
                if(drop_cnt_xfer_ready='1') then
                  drop_accum_state <= xfer;
                  drop_accum_cnt <= (others=>'0');
                  drop_cnt_xfer_req <= '1';
                  if(src_drop_event='1') then
                    -- Drop right before an xfer
                    -- Pass over directly along with drop_accum_cnt
                    if(drop_accum_cnt<=2**drop_accum_cnt'length-1-2**src_drop_cnt'length-1) then -- saturate
                      drop_cnt_src <= drop_accum_cnt + unsigned(src_drop_cnt);
                    end if;
                  else
                    drop_cnt_src <= drop_accum_cnt;
                  end if;
                else
                  -- Accumulate until the ready
                  if(src_drop_event='1') then
                    if(drop_accum_cnt<=2**drop_accum_cnt'length-1-2**src_drop_cnt'length-1) then -- saturate
                      drop_accum_cnt <= drop_accum_cnt + unsigned(src_drop_cnt);
                    end if;
                  end if;
                end if;

              when xfer =>
                -- Wait until request is accepted but keep accumulating
                drop_cnt_xfer_req <= '0';
                if(src_drop_event='1') then
                  if(drop_accum_cnt<=2**drop_accum_cnt'length-1-2**src_drop_cnt'length-1) then -- saturate
                    drop_accum_cnt <= drop_accum_cnt + unsigned(src_drop_cnt);
                  end if;
                end if;

                if(drop_cnt_xfer_ready='0') then
                  drop_accum_state <= accum;
                end if;
            end case;
          end if;
        end if;

      end process;

      -- Need to migrate drops that are reported on the src_clk domain to the eth_stats block on the dest_clk domain
      drop_cnt_src_to_dest : entity siriushdl.cc_bus_ack_sync_1_0
        generic map(
          g_delay_valid_clkb_cycles     => 2,
          g_extra_pipe_regs             => 0,
          g_data_width                  => drop_cnt_src'length
        )
        port map(
          i_clkA                        => i_src_clk(src),
          i_reset_clkA                  => i_src_srst(src),
          i_data_clkA                   => std_logic_vector(drop_cnt_src),
          i_data_valid_clkA             => drop_cnt_xfer_req,
          o_data_ready_clkA             => drop_cnt_xfer_ready,
          o_data_ack_clkA               => open,
          
          i_clkB                        => i_dest_clk,
          i_reset_clkB                  => i_dest_srst,
          unsigned(o_data)              => xfer_drop_cnt_dest(src),
          o_data_valid                  => xfer_drop_cnt_valid(src)
        );

      src_filt : entity siriushdl.packet_filter_1_0(rtl)
        generic map(
          arst0_srst1           => g_arst0_srst1,
          rst_act_lvl           => g_rst_act_lvl,
          seg_bus_width         => g_seg_bus_width,
          num_segs              => g_num_segs,
          max_frame_size_bytes  => g_max_frame_size_bytes,
          min_frame_size_bytes  => g_min_frame_size_bytes
        )
        port map(
          ----------------------
          -- Source Interface
          ----------------------
          src_clk                  => i_src_clk(src),
          src_arst                 => i_src_arst(src),
          src_srst                 => i_src_srst(src),

          -- Source Segmented Buses
          src_seg_bus_if            => i_src_seg_bus_if(src),
          src_pkt_abort             => i_src_pkt_abort(src),

          src_pad_event             => open,
          -- Source Status
          src_drop_event            => filt_drop_event(src),
          src_drop_cnt              => filt_drop_cnt(src),
          src_drop_2_sops           => src_drop_2_sops,
          src_drop_2_eops           => src_drop_2_eops,
          src_drop_congestion       => src_drop_congestion,
          src_drop_short            => src_drop_short,
          src_drop_prev_pad         => src_drop_prev_pad,
        
          ----------------------
          -- Filtered Interface
          ----------------------
          -- Destination Segmented Bus
          dest_port_ready           => pb_wr_ready(src),
          dest_seg_bus_if           => pkt_filt_seg_bus_if(src),
          dest_pkt_abort            => pkt_filt_abort(src),
          dest_sop                  => open,
          dest_eop                  => open
        );

      src_pb : entity siriushdl.packet_buffer_1_0(rtl)
        generic map(
          arst0_srst1          => g_arst0_srst1,
          rst_act_lvl          => g_rst_act_lvl,
          seg_bus_width        => g_seg_bus_width,
          num_segs             => g_num_segs,
          depth_bytes          => g_buffer_depth_bytes,
          max_frame_size_bytes => g_max_frame_size_bytes,
          min_frame_size_bytes => g_min_frame_size_bytes,
          async                => g_async
        )
        port map(
          ----------------------
          -- Write Interface
          ----------------------
          wr_clk                => i_src_clk(src),
          wr_arst               => i_src_arst(src),
          wr_srst               => i_src_srst(src),

          -- Wr Segmented Bus
          wr_ready              => pb_wr_ready(src),
          wr_seg_bus_if         => pkt_filt_seg_bus_if(src),
          wr_pkt_abort          => pkt_filt_abort(src),

          -- Wr Status
          wr_buf_depth_max_clr  => '0',
          wr_buf_depth_max      => open,
          wr_drop_event         => pb_drop_event(src),
          wr_drop_cnt           => pb_drop_cnt(src),
          wr_sop_err            => src_sop_err,
          wr_eop_err            => src_eop_err,
          wr_pkt_ram_overflow   => src_pkt_ram_overflow,
          wr_meta_fifo_overflow => src_meta_fifo_overflow,

          ----------------------
          -- Read Interface
          ----------------------
          rd_clk                => i_dest_clk,
          rd_arst               => i_dest_arst,
          rd_srst               => i_dest_srst,

          -- Packets Available
          rd_pkt_avail          => rd_pkt_avail(src),
          rd_pkt_abort          => rd_pkt_abort(src),
          rd_pkt_blen           => rd_pkt_blen(src),
                                
          -- Rd Requests
          rd_req                => rd_req(src),
          rd_abort              => rd_abort,
          rd_short              => rd_short,
          rd_sop_loc            => rd_sop_loc,
          rd_byte_length        => rd_byte_length,
                                
          -- Rd Segmented Bus   
          rd_opp                => rd_opp(src),
          rd_seg_bus_if         => rd_seg_bus_if(src),
          rd_sop                => rd_sop(src),
          rd_seg_en             => rd_seg_en(src),
          rd_eop                => rd_eop(src),

          -- Rd Status
          rd_req_err             => dest_rd_req_err,
          rd_pkt_ram_underflow   => dest_pkt_ram_underflow,
          rd_meta_fifo_underflow => dest_meta_fifo_underflow
        );

      -------------------------------------
      -- Status/Errors -  Src Clk to AXI
      -------------------------------------
      src_pulse_slv(0) <= src_drop_2_sops;
      src_pulse_slv(1) <= src_drop_2_eops;
      src_pulse_slv(2) <= src_drop_congestion;
      src_pulse_slv(3) <= src_drop_short;
      src_pulse_slv(4) <= src_drop_prev_pad;
      src_pulse_slv(5) <= '0';
      src_pulse_slv(6) <= src_sop_err;
      src_pulse_slv(7) <= src_eop_err;
      src_pulse_slv(8) <= src_pkt_ram_overflow;
      src_pulse_slv(9) <= src_meta_fifo_overflow;

      gen_src_pulse_syncs : for pulse in src_pulse_slv'range generate
        src_pulse_sync : entity siriushdl.cc_pulse_sync_1_0(cc_pulse_sync_1_0_arch)
          port map(
            i_clkA                   => i_src_clk(src),
            i_clkA_reset             => i_src_srst(src),
            i_input_pulse_clkA       => src_pulse_slv(pulse),
            o_ready_for_pulse_clkA   => open,
            o_pulse_ack_clkA         => open,

            i_clkB                   => i_aximm_clk,
            i_clkB_reset             => i_aximm_reset,
            o_output_pulse_clkB      => src_axi_pulse_slv(pulse)
          );
      end generate;

      pkt_filt_drop_2_sops_axi(src)                <= src_axi_pulse_slv(0);
      pkt_filt_drop_2_eops_axi(src)                <= src_axi_pulse_slv(1);
      pkt_filt_drop_congestion_axi(src)            <= src_axi_pulse_slv(2);
      pkt_filt_drop_short_axi(src)                 <= src_axi_pulse_slv(3);
      pkt_filt_drop_prev_pad_axi(src)              <= src_axi_pulse_slv(4);
      pkt_filt_drop_abort_axi(src)                 <= src_axi_pulse_slv(5);
      pb_status_pb_src_sop_err_axi(src)            <= src_axi_pulse_slv(6);
      pb_status_pb_src_eop_err_axi(src)            <= src_axi_pulse_slv(7);
      pb_status_pb_src_pkt_ram_overflow_axi(src)   <= src_axi_pulse_slv(8);
      pb_status_pb_src_meta_fifo_overflow_axi(src) <= src_axi_pulse_slv(9);

      -------------------------------------
      -- Status/Errors -  Dest Clk to AXI
      -------------------------------------

      dest_pulse_slv(0) <= dest_src_sched_fifo_overflow(src);
      dest_pulse_slv(1) <= dest_src_sched_fifo_underflow(src);
      dest_pulse_slv(2) <= dest_rd_req_err;
      dest_pulse_slv(3) <= dest_pkt_ram_underflow;
      dest_pulse_slv(4) <= dest_meta_fifo_underflow;

      gen_dest_pulse_syncs : for pulse in dest_pulse_slv'range generate
        dest_pulse_sync : entity siriushdl.cc_pulse_sync_1_0(cc_pulse_sync_1_0_arch)
          port map(
            i_clkA                   => i_dest_clk,
            i_clkA_reset             => i_dest_srst,
            i_input_pulse_clkA       => dest_pulse_slv(pulse),
            o_ready_for_pulse_clkA   => open,
            o_pulse_ack_clkA         => open,

            i_clkB                   => i_aximm_clk,
            i_clkB_reset             => i_aximm_reset,
            o_output_pulse_clkB      => dest_axi_pulse_slv(pulse)
          );
      end generate;

      sched_status_src_sched_fifo_overflow_axi(src)   <= dest_axi_pulse_slv(0);
      sched_status_src_sched_fifo_underflow_axi(src)  <= dest_axi_pulse_slv(1);
      pb_status_pb_rd_req_err_axi(src)                <= dest_axi_pulse_slv(2);
      pb_status_pb_pkt_ram_underflow_axi(src)         <= dest_axi_pulse_slv(3);
      pb_status_pb_meta_fifo_underflow_axi(src)       <= dest_axi_pulse_slv(4);

    else generate
    begin
      -- Don't send any drops from this port
      xfer_drop_cnt_dest(src)  <= (others=>'0');
      xfer_drop_cnt_valid(src) <= '0';

      -- Don't send anything to the scheduler from this port
      rd_pkt_avail(src) <= '0';
      rd_pkt_abort(src) <= '0';
      rd_pkt_blen(src)  <= (others=>'0');

      -- Don't send anything to the output mux from this port
      rd_seg_bus_if(src).valid     <= '0';
      rd_seg_bus_if(src).data      <= (others=>(others=>'0'));
      rd_seg_bus_if(src).inframe   <= (others=>'0');
      rd_seg_bus_if(src).eop_empty <= (others=>(others=>'0'));
      rd_sop(src)                  <= (others=>'0');
      rd_seg_en(src)               <= (others=>'0');
      rd_eop(src)                  <= (others=>'0');

      -- Cheby regs contain hard-coded max number of srcs for all stats
      -- Assign to '0' if unused
      -- Src to AXI signals
      pkt_filt_drop_2_sops_axi(src)                <= '0';
      pkt_filt_drop_2_eops_axi(src)                <= '0';
      pkt_filt_drop_congestion_axi(src)            <= '0';
      pkt_filt_drop_short_axi(src)                 <= '0';
      pkt_filt_drop_prev_pad_axi(src)              <= '0';
      pkt_filt_drop_abort_axi(src)                 <= '0';
      pb_status_pb_src_sop_err_axi(src)            <= '0';
      pb_status_pb_src_eop_err_axi(src)            <= '0';
      pb_status_pb_src_pkt_ram_overflow_axi(src)   <= '0';
      pb_status_pb_src_meta_fifo_overflow_axi(src) <= '0';

      -- Dest to AXI signals
      sched_status_src_sched_fifo_overflow_axi(src)   <= '0';
      sched_status_src_sched_fifo_underflow_axi(src)  <= '0';
      pb_status_pb_rd_req_err_axi(src)                <= '0';
      pb_status_pb_pkt_ram_underflow_axi(src)         <= '0';
      pb_status_pb_meta_fifo_underflow_axi(src)       <= '0';
    end generate;
  end generate;

  -- Process Description:
  -- - Muxes the output from each packet buffer read port onto the same segmented bus.
  -- - Requires coordination from packet buffers via egress scheduler to not collide
  --   output data onto the same segment.
  -- - This process is for seg bus control signals that require reset
  p_src_rd_mux_ctrl : process(i_dest_clk, i_dest_arst)
    procedure reset is
    begin
      dest_mux_err_segs <= (others=>'0');
      dest_mux_err <= '0';
      seg_bus_if_ctrl_null(dest_seg_bus_if_ctrl);
    end procedure;
    variable v_src_segs             : std_logic_vector(g_num_srcs-1 downto 0);
    variable v_seg_valid_or         : std_logic;
    variable v_seg_inframe_or       : std_logic;
    variable v_seg_eop_empty_bit_or : std_logic;
  begin
    if(g_arst0_srst1='0' and i_dest_arst=g_rst_act_lvl) then
      reset;
    elsif(i_dest_clk'event and i_dest_clk='1') then
      if(g_arst0_srst1='1' and i_dest_srst=g_rst_act_lvl) then
        reset;
      else
        -- Error detection logic
        for seg in g_num_segs-1 downto 0 loop
          for src in g_num_srcs-1 downto 0 loop
            v_src_segs(src) := rd_seg_en(src)(seg);
          end loop;
          if(f_sum_slv(v_src_segs)>1) then
            dest_mux_err_segs(seg) <= '1';
            assert (false) report "egress_port.vhd: More than one source read interface has the same segment enabled at the same time." severity error;
          else
            dest_mux_err_segs(seg) <= '0';
          end if;
        end loop;

        dest_mux_err <= or(dest_mux_err_segs);

        -- Mux the source packet buffers' seg buses together
        v_seg_valid_or := '0';
        for src in g_num_srcs-1 downto 0 loop
          v_seg_valid_or := v_seg_valid_or or rd_seg_bus_if(src).valid;
        end loop;
        dest_seg_bus_if_ctrl.valid <= v_seg_valid_or;

        for seg in g_num_segs-1 downto 0 loop
          -- Or-reduce every valid of each rd source within a given segment
          v_seg_inframe_or := '0'; -- DEFAULT
          for src in g_num_srcs-1 downto 0 loop
            v_seg_inframe_or := v_seg_inframe_or OR rd_seg_bus_if(src).inframe(seg);
          end loop;
          dest_seg_bus_if_ctrl.inframe(seg) <= v_seg_inframe_or;

          -- Or-reduce every bit of each rd source within a given segment
          -- Safe to mux eop_empty this way because...
          -- packet_buffer.vhd outputs '0's on eop_empty segments that have not be requested
          -- and during periods of inactivity (no requests to process)
          for seg_eop_empty_bit in c_eop_empty_bits-1 downto 0 loop
            v_seg_eop_empty_bit_or := '0';
            for src in g_num_srcs-1 downto 0 loop
              v_seg_eop_empty_bit_or := v_seg_eop_empty_bit_or OR rd_seg_bus_if(src).eop_empty(seg)(seg_eop_empty_bit);
            end loop;
            dest_seg_bus_if_ctrl.eop_empty(seg)(seg_eop_empty_bit) <= v_seg_eop_empty_bit_or;
          end loop;
        end loop;
      end if;
    end if;
  end process;

  dest_mux_err_pulse_sync : entity siriushdl.cc_pulse_sync_1_0(cc_pulse_sync_1_0_arch)
    port map(
      i_clkA                   => i_dest_clk,
      i_clkA_reset             => i_dest_srst,
      i_input_pulse_clkA       => dest_mux_err,
      o_ready_for_pulse_clkA   => open,
      o_pulse_ack_clkA         => open,

      i_clkB                   => i_aximm_clk,
      i_clkB_reset             => i_aximm_reset,
      o_output_pulse_clkB      => sched_status_dest_mux_err_axi
    );

  -- Process Description:
  -- - Muxes the output from each packet buffer read port onto the same segmented bus.
  -- - Requires coordination from packet buffers via egress scheduler to not collide
  --   output data onto the same segment.
  -- - Don't apply resets to data since they are qualified by control signals that are reset
  p_src_rd_mux_data : process(i_dest_clk)
    variable v_seg_data_bit_or      : std_logic;
  begin
    if(i_dest_clk'event and i_dest_clk='1') then
      -- Or-reduce every bit of each rd source within a given segment
      -- Safe to mux data this way because...
      -- packet_buffer.vhd outputs '0's on data segments that have not be requested
      -- and during periods of inactivity (no requests to process)
      for seg in g_num_segs-1 downto 0 loop
        for seg_data_bit in c_seg_width_bits-1 downto 0 loop
          v_seg_data_bit_or := '0';
          for src in g_num_srcs-1 downto 0 loop
            v_seg_data_bit_or := v_seg_data_bit_or OR rd_seg_bus_if(src).data(seg)(seg_data_bit);
          end loop;
          dest_seg_bus_if_data(seg)(seg_data_bit) <= v_seg_data_bit_or;
        end loop;
      end loop;
    end if;
  end process;

  -- Assign outputs from the end of the pipeline
  seg_bus_output.valid     <= dest_seg_bus_if_ctrl.valid;
  seg_bus_output.inframe   <= dest_seg_bus_if_ctrl.inframe;
  seg_bus_output.eop_empty <= dest_seg_bus_if_ctrl.eop_empty;
  seg_bus_output.data      <= dest_seg_bus_if_data;

  -- Assign outputs from the end of the pipeline
  o_dest_seg_bus_if.valid     <= seg_bus_output.valid;
  o_dest_seg_bus_if.inframe   <= seg_bus_output.inframe;
  o_dest_seg_bus_if.eop_empty <= seg_bus_output.eop_empty;
  o_dest_seg_bus_if.data      <= seg_bus_output.data;

  sched : entity siriushdl.egress_scheduler_1_0(rtl)
    generic map(
      arst0_srst1           => g_arst0_srst1,
      rst_act_lvl           => g_rst_act_lvl,
      num_srcs              => g_num_srcs,
      seg_bus_width         => g_seg_bus_width,
      num_segs              => g_num_segs,
      buffer_depth_bytes    => g_buffer_depth_bytes,
      max_frame_size_bytes  => g_max_frame_size_bytes,
      min_frame_size_bytes  => g_min_frame_size_bytes
    )
    port map(
      clk                       => i_dest_clk,
      arst                      => i_dest_arst,
      srst                      => i_dest_srst,
    
      -- Port Status
      port_ready                => i_dest_port_ready,
      
      -- Source Buffer Status
      src_rd_pkt_avail          => rd_pkt_avail,
      src_rd_pkt_abort          => rd_pkt_abort,
      src_rd_pkt_blen           => rd_pkt_blen,
                                
      -- Rd Requests
      src_rd_req                => rd_req,
      src_rd_abort              => rd_abort,
      src_rd_short              => rd_short,
      src_rd_sop_loc            => rd_sop_loc,
      src_rd_byte_length        => rd_byte_length,

      -- Rd Segmented Bus
      src_rd_opp                => rd_opp,
                                
      -- Status
      src_sched_fifo_overflow   => dest_src_sched_fifo_overflow,
      src_sched_fifo_underflow  => dest_src_sched_fifo_underflow,
      port_sched_fifo_overflow  => dest_port_sched_fifo_overflow,
      port_sched_fifo_underflow => dest_port_sched_fifo_underflow

    );

  port_sched_fifo_overflow_pulse_sync : entity siriushdl.cc_pulse_sync_1_0(cc_pulse_sync_1_0_arch)
    port map(
      i_clkA                   => i_dest_clk,
      i_clkA_reset             => i_dest_srst,
      i_input_pulse_clkA       => dest_port_sched_fifo_overflow,
      o_ready_for_pulse_clkA   => open,
      o_pulse_ack_clkA         => open,

      i_clkB                   => i_aximm_clk,
      i_clkB_reset             => i_aximm_reset,
      o_output_pulse_clkB      => sched_status_port_sched_fifo_overflow_axi
    );

  port_sched_fifo_underflow_pulse_sync : entity siriushdl.cc_pulse_sync_1_0(cc_pulse_sync_1_0_arch)
    port map(
      i_clkA                   => i_dest_clk,
      i_clkA_reset             => i_dest_srst,
      i_input_pulse_clkA       => dest_port_sched_fifo_underflow,
      o_ready_for_pulse_clkA   => open,
      o_pulse_ack_clkA         => open,

      i_clkB                   => i_aximm_clk,
      i_clkB_reset             => i_aximm_reset,
      o_output_pulse_clkB      => sched_status_port_sched_fifo_underflow_axi
    );

  -------------------------------------
  -- Egress Port Eth Stats
  -------------------------------------
  -- Process Description:
  --  - Misc. logic for eth_stats
  --  - Free-running counter based on the destination eth clock to provide rudimentary TOD
  --  - Summarizes drops for entire egress port
  p_tod_dest : process(i_dest_clk)
    procedure reset is
    begin
      tod_dest <= (others=>'0');
    end procedure;
    variable v_all_drop_cnts : unsigned(all_drop_cnts'range);
  begin
    if(i_dest_clk'event and i_dest_clk='1') then
      if(i_dest_srst='1') then
        reset;
      else
        tod_dest <= tod_dest + 1;
        v_all_drop_cnts := (others=>'0');
        for src in g_num_srcs-1 downto 0 loop
          if(xfer_drop_cnt_valid(src)='1') then
            v_all_drop_cnts := v_all_drop_cnts + xfer_drop_cnt_dest(src);
          end if;
        end loop;
        all_drop_cnts_valid <= or(xfer_drop_cnt_valid);
        all_drop_cnts <= v_all_drop_cnts;
      end if;
    end if;
  end process;

  egr_port_stats : entity siriushdl.eth_stats_1_0
    generic map(
      g_include_pkts  => true,
      g_include_bytes => true,
      g_include_drops => true,
      g_include_tod   => true,
      g_stats_bits    => g_stats_bits,
      g_drop_bits     => all_drop_cnts'length,
      g_tod_bits      => g_tod_bits
    )
    port map(
      -------------------------
      -- AXI Clock/Reset
      -------------------------
      i_aximm_clk             => i_aximm_clk,
      i_aximm_reset           => i_aximm_reset,

      -------------------------
      -- AXI IF (AXI clock domain)
      -------------------------
      i_aximm_c_to_w          => eth_stats_axi_c_to_w,
      o_aximm_w_to_c          => eth_stats_axi_w_to_c,

      -------------------------
      -- Ethernet Clock/Reset
      -------------------------
      i_eth_clk               => i_dest_clk,
      i_eth_rst               => i_dest_srst,

      -- Source
      i_src_seg_bus_if        => seg_bus_output,

      -- Drops
      i_drop_event            => all_drop_cnts_valid,
      i_drop_cnt              => all_drop_cnts,

      -- TOD
      i_tod                   => std_logic_vector(tod_dest)

    );

end architecture;