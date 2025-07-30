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
  use siriushdl.seg_bus_package_common.all;

entity egress_port_1_0 is
  generic (
    g_arst0_srst1          : std_logic;
    g_rst_act_lvl          : std_logic;
    g_num_srcs             : natural;
    g_seg_bus_width        : natural;
    g_num_segs             : natural;
    g_buffer_depth_bytes   : natural;
    g_max_frame_size_bytes : natural;
    g_min_frame_size_bytes : natural;
    g_async                : boolean
  );
  port (
    ----------------------
    -- Source Interfaces
    ----------------------
    i_src_clk                  : in  std_logic_vector(g_num_srcs-1 downto 0);
    i_src_arst                 : in  std_logic_vector(g_num_srcs-1 downto 0);
    i_src_srst                 : in  std_logic_vector(g_num_srcs-1 downto 0);
    
    -- Source Segmented Buses
    i_src_seg_bus_if           : in  seg_bus_if_record_array(g_num_srcs-1 downto 0);
    i_src_pkt_abort            : in  slv_array(g_num_srcs-1 downto 0)(g_num_segs-1 downto 0);

    -- Source Status
    i_src_buf_depth_max_clr    : in  std_logic_vector(g_num_srcs-1 downto 0); -- @suppress "Signal src_buf_depth_max_clr is never written"
    o_src_buf_depth_max        : out slv_array(g_num_srcs-1 downto 0)(15 downto 0);
    o_src_drop_event           : out std_logic_vector(g_num_srcs-1 downto 0);
    o_src_drop_cnt             : out slv_array(g_num_srcs-1 downto 0)(2 downto 0);
    o_src_drop_2_sops          : out std_logic_vector(g_num_srcs-1 downto 0);
    o_src_drop_2_eops          : out std_logic_vector(g_num_srcs-1 downto 0);
    o_src_drop_congestion      : out std_logic_vector(g_num_srcs-1 downto 0);
    o_src_drop_abort           : out std_logic_vector(g_num_srcs-1 downto 0);
    o_src_sop_err              : out std_logic_vector(g_num_srcs-1 downto 0);
    o_src_eop_err              : out std_logic_vector(g_num_srcs-1 downto 0);
    o_src_req_overflow         : out std_logic_vector(g_num_srcs-1 downto 0);
    o_src_pkt_ram_overflow     : out std_logic_vector(g_num_srcs-1 downto 0);
    o_src_pkt_ram_underflow    : out std_logic_vector(g_num_srcs-1 downto 0);
    o_src_meta_fifo_overflow   : out std_logic_vector(g_num_srcs-1 downto 0);
    o_src_meta_fifo_underflow  : out std_logic_vector(g_num_srcs-1 downto 0);

    ----------------------
    -- Destination Interface
    ----------------------
    i_dest_clk                 : in  std_logic;
    i_dest_arst                : in  std_logic;
    i_dest_srst                : in  std_logic;

    -- Destination Segmented Bus
    i_dest_port_ready          : in  std_logic;
    o_dest_seg_bus_if          : out seg_bus_if_record;

    -- Destination Status
    o_dest_mux_err             : out std_logic_vector(g_num_segs-1 downto 0)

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

  --------------------------------------------
  -- Signals
  --------------------------------------------
  signal pkt_filt_seg_bus_if  : seg_bus_if_record_array(g_num_srcs-1 downto 0)(
                                  data(g_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                  inframe(g_num_segs-1 downto 0),
                                  eop_empty(g_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                );
  signal pkt_filt_abort       : slv_array(g_num_srcs-1 downto 0)(g_num_segs-1 downto 0);
  signal filt_drop_event      : std_logic_vector(g_num_srcs-1 downto 0);
  signal filt_drop_cnt        : slv_array(g_num_srcs-1 downto 0)(1 downto 0);

  signal pb_wr_ready          : std_logic_vector(g_num_srcs-1 downto 0);
  signal pb_drop_event        : std_logic_vector(g_num_srcs-1 downto 0);
  signal pb_drop_cnt          : slv_array(g_num_srcs-1 downto 0)(1 downto 0);

  signal rd_pkt_avail         : std_logic_vector(g_num_srcs-1 downto 0);
  signal rd_pkt_abort         : std_logic_vector(g_num_srcs-1 downto 0);
  signal rd_pkt_blen          : slv_array(g_num_srcs-1 downto 0)(c_max_frame_size_bytes_log downto 0);
  signal rd_req               : std_logic_vector(g_num_srcs-1 downto 0);
  signal rd_abort             : std_logic;
  signal rd_short             : std_logic;
  signal rd_en                : std_logic_vector(g_num_srcs-1 downto 0);
  signal rd_byte_length       : std_logic_vector(c_max_frame_size_bytes_log downto 0);
  signal rd_sop_loc           : std_logic_vector(f_log2_ceil(g_num_segs)-1 downto 0);
  signal rd_seg_bus_if        : seg_bus_if_record_array(g_num_srcs-1 downto 0)(
                                  data(g_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                  inframe(g_num_segs-1 downto 0),
                                  eop_empty(g_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                );
  signal rd_sop               : slv_array(g_num_srcs-1 downto 0)(g_num_segs-1 downto 0); -- @suppress "Signal rd_sop is never read"
  signal rd_seg_en            : slv_array(g_num_srcs-1 downto 0)(g_num_segs-1 downto 0);
  signal rd_eop               : slv_array(g_num_srcs-1 downto 0)(g_num_segs-1 downto 0); -- @suppress "Signal rd_eop is never read"

  signal dest_seg_bus_if_ctrl : seg_bus_if_ctrl_record(
                                  inframe(g_num_segs-1 downto 0),
                                  eop_empty(g_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                );
  signal dest_seg_bus_if_data : slv_array(g_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0);
begin

  g_packet_buffers : for src in g_num_srcs-1 downto 0 generate
    signal src_drop_event           : std_logic;
    signal src_drop_cnt             : std_logic_vector(2 downto 0);
    signal rd_req_err_i             : std_logic;
    signal rd_pkt_ram_underflow_i   : std_logic;
    signal rd_meta_fifo_underflow_i : std_logic;
  begin
    p_drop_cnt : process(i_src_clk(src),i_src_arst(src))
      procedure reset is
      begin
        src_drop_event <= '0';
        src_drop_cnt   <= (others=>'0');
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
        end if;
      end if;

      o_src_drop_event(src) <= src_drop_event;
      o_src_drop_cnt(src)   <= src_drop_cnt;
    end process;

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
        src_drop_2_sops           => o_src_drop_2_sops(src),
        src_drop_2_eops           => o_src_drop_2_eops(src),
        src_drop_congestion       => o_src_drop_congestion(src),
        src_drop_short            => open,
        src_drop_prev_pad         => open,
      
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
        wr_buf_depth_max_clr  => i_src_buf_depth_max_clr(src),
        wr_buf_depth_max      => o_src_buf_depth_max(src),
        wr_drop_event         => pb_drop_event(src),
        wr_drop_cnt           => pb_drop_cnt(src),
        wr_sop_err            => o_src_sop_err(src),
        wr_eop_err            => o_src_eop_err(src),
        wr_pkt_ram_overflow   => o_src_pkt_ram_overflow(src),
        wr_meta_fifo_overflow => o_src_meta_fifo_overflow(src),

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
        rd_en                 => rd_en(src),
        rd_seg_bus_if         => rd_seg_bus_if(src),
        rd_sop                => rd_sop(src),
        rd_seg_en             => rd_seg_en(src),
        rd_eop                => rd_eop(src),

        -- Rd Status
        rd_req_err             => rd_req_err_i,
        rd_pkt_ram_underflow   => rd_pkt_ram_underflow_i,
        rd_meta_fifo_underflow => rd_meta_fifo_underflow_i
      );

      o_src_drop_abort(src) <= pb_drop_event(src);

      g_src_stats_async : if(g_async) generate
        signal rd_req_err_lat                   : std_logic;
        signal rd_pkt_ram_underflow_lat         : std_logic;
        signal rd_meta_fifo_underflow_lat       : std_logic;
        signal rd_req_err_pulse_ack             : std_logic;
        signal rd_pkt_ram_underflow_pulse_ack   : std_logic;
        signal rd_meta_fifo_underflow_pulse_ack : std_logic;
      begin
        p_stats_latch : process(i_dest_clk, i_dest_arst)
          procedure reset is
          begin
            rd_req_err_lat                   <= '0';
            rd_pkt_ram_underflow_lat         <= '0';
            rd_meta_fifo_underflow_lat       <= '0';
          end procedure;
        begin
          if(g_arst0_srst1='0' and i_dest_arst=g_rst_act_lvl) then
            reset;
          elsif(i_dest_clk'event and i_dest_clk='1') then
            if(g_arst0_srst1='1' and i_dest_srst=g_rst_act_lvl) then
              reset;
            else
              if(rd_req_err_pulse_ack='1') then
                rd_req_err_lat <= rd_req_err_i;
              end if;

              if(rd_pkt_ram_underflow_pulse_ack='1') then
                rd_pkt_ram_underflow_lat <= rd_pkt_ram_underflow_i;
              end if;

              if(rd_meta_fifo_underflow_pulse_ack='1') then
                rd_meta_fifo_underflow_lat <= rd_meta_fifo_underflow_i;
              end if;

            end if;
          end if;
        end process;

        req_overflow_pulse_sync : entity siriushdl.cc_pulse_sync_1_0(cc_pulse_sync_1_0_arch)
          port map(
            i_clkA                   => i_dest_clk,
            i_clkA_reset             => i_dest_srst,
            i_input_pulse_clkA       => rd_req_err_lat,
            o_ready_for_pulse_clkA   => open,
            o_pulse_ack_clkA         => rd_req_err_pulse_ack,

            i_clkB                   => i_src_clk(src),
            i_clkB_reset             => i_src_srst(src),
            o_output_pulse_clkB      => o_src_req_overflow(src)
          );

        pkt_ram_underflow_pulse_sync : entity siriushdl.cc_pulse_sync_1_0(cc_pulse_sync_1_0_arch)
          port map(
            i_clkA                   => i_dest_clk,
            i_clkA_reset             => i_dest_srst,
            i_input_pulse_clkA       => rd_pkt_ram_underflow_lat,
            o_ready_for_pulse_clkA   => open,
            o_pulse_ack_clkA         => rd_pkt_ram_underflow_pulse_ack,

            i_clkB                   => i_src_clk(src),
            i_clkB_reset             => i_src_srst(src),
            o_output_pulse_clkB      => o_src_pkt_ram_underflow(src)
          );

        meta_fifo_underflow_pulse_sync : entity siriushdl.cc_pulse_sync_1_0(cc_pulse_sync_1_0_arch)
          port map(
            i_clkA                   => i_dest_clk,
            i_clkA_reset             => i_dest_srst,
            i_input_pulse_clkA       => rd_meta_fifo_underflow_lat,
            o_ready_for_pulse_clkA   => open,
            o_pulse_ack_clkA         => rd_meta_fifo_underflow_pulse_ack,

            i_clkB                   => i_src_clk(src),
            i_clkB_reset             => i_src_srst(src),
            o_output_pulse_clkB      => o_src_meta_fifo_underflow(src)
          );
      end generate;

      g_src_stats_sync : if(not g_async) generate
      begin
        o_src_pkt_ram_underflow(src) <= rd_pkt_ram_underflow_i;
        o_src_meta_fifo_underflow(src) <= rd_meta_fifo_underflow_i;
      end generate;
  end generate;

  p_src_rd_mux_ctrl : process(i_dest_clk, i_dest_arst)
    procedure reset is
    begin
      o_dest_mux_err <= (others=>'0');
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
            o_dest_mux_err(seg) <= '1';
            assert (false) report "egress_port.vhd: More than one source read interface has the same segment enabled at the same time." severity error;
          else
            o_dest_mux_err(seg) <= '0';
          end if;
        end loop;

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

  -- Don't apply resets to data since they are qualified by control signals that are reset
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
  o_dest_seg_bus_if.valid     <= dest_seg_bus_if_ctrl.valid;
  o_dest_seg_bus_if.inframe   <= dest_seg_bus_if_ctrl.inframe;
  o_dest_seg_bus_if.eop_empty <= dest_seg_bus_if_ctrl.eop_empty;
  o_dest_seg_bus_if.data      <= dest_seg_bus_if_data;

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
      src_rd_en                 => rd_en,
                                
      -- Status
      src_sched_fifo_overflow   => open,
      src_sched_fifo_underflow  => open,
      port_sched_fifo_overflow  => open,
      port_sched_fifo_underflow => open

    );
end architecture;