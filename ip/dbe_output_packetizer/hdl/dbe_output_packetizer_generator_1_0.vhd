--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- DBE Output Packetizer Generator
-- 
-- Uses inputs from the port config, stream config RAM, and scheduling FIFO to 
-- generator Ethernet frames of the specified length with the specified packet content.
--
-- Currently only supports VLBI Data Interchange Format (Release 1.1.1) over UDP over IPV4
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
  use siriushdl.seg_bus_package_common.seg_bus_if_record_array;
  use siriushdl.seg_bus_package_common.bytes_to_segs;
  use siriushdl.dbe_output_packetizer_package.all;

entity dbe_output_packetizer_generator_1_0 is
  generic (
    g_num_streams_log : natural
  );
  port (
    i_clk                            : in  std_logic;
    i_rst                            : in  std_logic;

    -------------------------
    -- Control/Stats
    -------------------------
    i_enabled                        : in  std_logic;
    o_running                        : out std_logic;

    -------------------------
    -- Egress Port Config
    -------------------------
    i_egr_port_0_config              : in  egr_port_config_t;
    i_egr_port_1_config              : in  egr_port_config_t;

    -------------------------
    -- Stream Config RAM
    -------------------------
    i_stream_config_ram_rd_valid     : in  std_logic;
    i_stream_config_ram_rd_stream_id : in  std_logic_vector(c_stream_config_null.stream_id'range);
    i_stream_config_ram_rd_data      : in  std_logic_vector(c_stream_config_ram_width-1 downto 0);

    -------------------------
    -- Sched FIFO Interface
    -------------------------
    i_sched_fifo_cnt                 : in  unsigned(g_num_streams_log downto 0);
    o_sched_fifo_rd_en               : out std_logic;

    -------------------------
    -- Segmented Bus Output
    -------------------------
    i_port_ready                     : in  std_logic;
    o_gen_seg_bus_if                 : out seg_bus_if_record(
                                              data(c_num_segs-1 downto 0)(c_bytes_per_seg*8-1 downto 0),
                                              inframe(c_num_segs-1 downto 0),
                                              eop_empty(c_num_segs-1 downto 0)(2 downto 0)
                                           );
    o_gen_pkt_meta_valid             : out std_logic;
    o_gen_pkt_meta_stream_id         : out std_logic_vector(c_stream_config_null.stream_id'range);

    -------------------------
    -- Status
    -------------------------
    o_ethertype_config_err       : out std_logic -- @suppress "Unused port: o_ethertype_config_err is not used in siriushdl.dbe_output_packetizer_generator_1_0(rtl)"

  );
end entity;

architecture rtl of dbe_output_packetizer_generator_1_0 is
  ----------------------
  -- Constants
  ----------------------
  constant c_gen_fifo_rd_lat     : natural := 5;

  -- Requester
  constant c_req_queue_depth     : natural := 4;
  constant c_req_queue_depth_log : natural := f_log2_ceil(c_req_queue_depth);

  -- Protocol Engines
  constant c_num_prot_engines    : natural := 2;
  constant c_num_prot_engines_log: natural := f_log2_ceil(c_num_prot_engines);

  ----------------------
  -- Types
  ----------------------

  type bus_state_t is (
    idle,
    in_pkt
  );

  ----------------------
  -- Signals
  ----------------------
  -- Request Pipeline
  signal gen_fifo_rd_en_pipe         : std_logic_vector(c_gen_fifo_rd_lat-1 downto 0);
  signal wr_req_id_req               : unsigned(c_req_queue_depth_log downto 0);
  signal wr_req_id_valid             : unsigned(c_req_queue_depth_log downto 0);
  signal gen_req_queue               : stream_config_array_t(c_req_queue_depth-1 downto 0);

  -- Stream Config rd_data
  signal stream_config_ram_blen      : std_logic_vector(c_stream_config_ram_pkt_size_msb-c_stream_config_ram_pkt_size_lsb+1 downto 0);

  -- Bus Packer
  signal bus_state                   : bus_state_t;
  signal rd_req_id                   : unsigned(c_req_queue_depth_log downto 0);
  signal sop_word                    : std_logic; -- @suppress "Signal sop_word is never read"
  signal next_wr_offset              : unsigned(c_num_segs_log-1 downto 0);
  signal next_sop_segs               : unsigned(c_num_segs_log downto 0);
  signal seg_cnt                     : unsigned(c_max_pkt_size_segs_log downto 0);
  signal next_sop_index              : unsigned(c_num_segs_log-1 downto 0);
  signal gen_sop_loc                 : unsigned(c_num_segs_log-1 downto 0);
  signal gen_eop_loc                 : unsigned(c_num_segs_log-1 downto 0);
  signal eng_running                 : std_logic_vector(c_num_prot_engines-1 downto 0);
  signal eth_frame_gen_start         : std_logic_vector(c_num_prot_engines-1 downto 0);
  signal eth_frame_gen_en            : std_logic_vector(c_num_prot_engines-1 downto 0);
  signal eth_frame_gen_end           : std_logic_vector(c_num_prot_engines-1 downto 0);
  signal prot_eng_sel                : unsigned(c_num_prot_engines_log-1 downto 0);
  signal eth_frame_gen_stream_config : stream_config_array_t(c_num_prot_engines-1 downto 0);

  -- Payload Generator
  signal payload_gen_eng             : std_logic_vector(c_num_prot_engines-1 downto 0);
  signal payload_gen                 : std_logic;
  signal payload_valid               : std_logic;
  signal payload                     : std_logic_vector(c_bytes_per_seg*8-1 downto 0);
  signal eth_frame_gen_seg_bus_if    : seg_bus_if_record_array(c_num_prot_engines-1 downto 0)(
                                          data(c_num_segs-1 downto 0)(c_bytes_per_seg*8-1 downto 0),
                                          inframe(c_num_segs-1 downto 0),
                                          eop_empty(c_num_segs-1 downto 0)(c_bytes_per_seg_log-1 downto 0)
                                       );
  signal eth_frame_gen_pkt_meta_valid     : std_logic_vector(c_num_prot_engines-1 downto 0);
  signal eth_frame_gen_pkt_meta_stream_id : slv_array(c_num_prot_engines-1 downto 0)(c_stream_config_null.stream_id'range);

begin
  -- Process Description:
  --  - Responsible for generating requests to the appropriate protocol engine
  --    subject to packet availability from the scheduler.
  p_bus_packing : process(i_clk)
    procedure reset is
    begin
      o_running                   <= '0';
      -- Port Scheduler
      gen_fifo_rd_en_pipe         <= (others=>'0');
      -- Request Pipeline
      wr_req_id_req               <= (others=>'0');
      wr_req_id_valid             <= (others=>'0');
      gen_req_queue               <= (others=>c_stream_config_null);
      -- Bus Packer
      bus_state                   <= idle;
      rd_req_id                   <= (others=>'0');
      sop_word                    <= '0';
      gen_sop_loc                 <= (others=>'0');
      gen_eop_loc                 <= (others=>'0');
      next_wr_offset              <= (others=>'0');
      next_sop_segs               <= to_unsigned(c_num_segs,next_sop_segs'length);
      seg_cnt                     <= (others=>'0');
      next_sop_index              <= (others=> '0');
      prot_eng_sel                <= (others=>'0');
      eth_frame_gen_start         <= (others=>'0');
      eth_frame_gen_en            <= (others=>'0');
      eth_frame_gen_end           <= (others=>'0');
      eth_frame_gen_stream_config <= (others=>c_stream_config_null);
      o_gen_seg_bus_if.valid      <= '0';
      o_gen_seg_bus_if.inframe    <= (others=>'0');
      o_gen_seg_bus_if.data       <= (others=>(others=>'0'));
      o_gen_seg_bus_if.eop_empty  <= (others=>(others=>'0'));
      o_gen_pkt_meta_valid        <= '0';
      o_gen_pkt_meta_stream_id    <= (others=>'0');
    end procedure;
    variable v_c_req_queue_depth : unsigned(wr_req_id_req'range);
    variable v_next_sop_index    : unsigned(c_num_segs_log-1 downto 0);
    variable v_valid             : std_logic;
    variable v_inframe           : std_logic_vector(c_num_segs-1 downto 0);
    variable v_data              : slv_array(c_num_segs-1 downto 0)(c_bytes_per_seg*8-1 downto 0);
    variable v_eop_empty         : slv_array(c_num_segs-1 downto 0)(c_bytes_per_seg_log-1 downto 0);
    variable v_meta_valid        : std_logic;
    variable v_meta_stream_id    : std_logic_vector(c_stream_config_null.stream_id'range);
  begin
    if(i_clk'event and i_clk='1') then
      if(i_rst='1') then
        reset;
      else
        -------------------
        -- Gen Requests
        -------------------
        -- Limit number of outstanding rd_ens to min(current valid FIFO depth, depth of request queue)
        gen_fifo_rd_en_pipe(gen_fifo_rd_en_pipe'left downto 1) <= gen_fifo_rd_en_pipe(gen_fifo_rd_en_pipe'left-1 downto 0);
        v_c_req_queue_depth := wr_req_id_req - rd_req_id;
        if(i_sched_fifo_cnt>to_unsigned(f_sum_slv(gen_fifo_rd_en_pipe),i_sched_fifo_cnt'length) and
           v_c_req_queue_depth<to_unsigned(c_req_queue_depth,v_c_req_queue_depth'length)) then
          wr_req_id_req <= wr_req_id_req + 1;
          gen_fifo_rd_en_pipe(0) <= '1';
        else
          gen_fifo_rd_en_pipe(0) <= '0';
        end if;

        -------------------
        -- Request Queue
        -------------------
        -- Store off the requests as they come back
        -- The sched_fifo requester limits the number
        -- of results based on current request queue depth
        if(i_stream_config_ram_rd_valid='1') then
          -- Store the results in flops for easy access
          wr_req_id_valid <= wr_req_id_valid + 1;
          for req in c_req_queue_depth-1 downto 0 loop
            if(wr_req_id_valid(c_req_queue_depth_log-1 downto 0)=req) then
              gen_req_queue(req).stream_id<= i_stream_config_ram_rd_stream_id;
              gen_req_queue(req).ip_da    <= i_stream_config_ram_rd_data(c_stream_config_ram_ip_da_3_msb downto c_stream_config_ram_ip_da_0_lsb);
              gen_req_queue(req).blen     <= unsigned(stream_config_ram_blen); -- @suppress "Incorrect array size in assignment: expected (<c_max_pkt_size_bytes_log + 1>) but was (<17>)"
              gen_req_queue(req).slen     <= bytes_to_segs(unsigned(stream_config_ram_blen),c_bytes_per_seg);
              gen_req_queue(req).egr_port <= i_stream_config_ram_rd_data(c_stream_config_ram_egr_port_lsb);
              gen_req_queue(req).bcast    <= i_stream_config_ram_rd_data(c_stream_config_ram_bcast_lsb);
              gen_req_queue(req).snoop    <= i_stream_config_ram_rd_data(c_stream_config_ram_snoop_lsb);
            end if;
          end loop;
        end if;

        -------------------
        -- Bus Packer
        -------------------
        case(bus_state) is
          when idle =>
            -- When coming from idle always use the optimal SOP location on the bus
            sop_word   <= '1';
            gen_sop_loc <= to_unsigned(c_num_segs-1,gen_sop_loc'length);

            -- Wait for a packet to become available
            eth_frame_gen_start <= (others=>'0'); -- DEFAULT
            eth_frame_gen_en    <= (others=>'0'); -- DEFAULT
            eth_frame_gen_end   <= (others=>'0'); -- DEFAULT
            if(rd_req_id/=wr_req_id_valid) then
              -- Set the request parameters and prepare to read
              for req in c_req_queue_depth-1 downto 0 loop
                if(rd_req_id(c_req_queue_depth_log-1 downto 0)=req) then
                  -- Subtract off the segments read the first cycle
                  -- Note: When starting in idle, always able to read c_num_segs since the packet can be scheduled for the optimal starting location
                  seg_cnt <= gen_req_queue(req).slen - to_unsigned(c_num_segs,seg_cnt'length);

                  -- seg_cnt % c_num_segs --> number of remaining segments on the last cycle
                  -- Note: next_wr_offset not taken into account here because the optimal SOP location is always used when starting from idle
                  v_next_sop_index := (c_num_segs-1)-gen_req_queue(req).slen(c_num_segs_log-1 downto 0);
                  next_sop_index   <= v_next_sop_index;
                  next_sop_segs    <= (resize("0",next_sop_segs'length-v_next_sop_index'length) & (v_next_sop_index)) + 1;

                  -- Current wr_offset is always 0 when starting in idle
                  -- Update next_wr_offset in case a back-to-back packet can be scheduled
                  next_wr_offset <= gen_req_queue(req).slen(c_num_segs_log-1 downto 0); -- Effectively 0 + (slen % c_num_segs)

                  -- Respect backpressure from the port
                  if(i_port_ready='1') then
                    rd_req_id <= rd_req_id + 1;
                    -- Make the request
                    eth_frame_gen_start(req mod c_num_prot_engines) <= '1';
                    eth_frame_gen_en(req mod c_num_prot_engines)  <= '1';
                    eth_frame_gen_end(req mod c_num_prot_engines) <= '0';
                    prot_eng_sel <= to_unsigned(req mod c_num_prot_engines,c_num_prot_engines_log);
                    eth_frame_gen_stream_config(req mod c_num_prot_engines) <= gen_req_queue(req);
                    bus_state <= in_pkt;
                  end if;
                end if;
              end loop;
            end if;

          when in_pkt =>
            eth_frame_gen_start <= (others=>'0'); -- DEFAULT
            eth_frame_gen_en  <= (others=>'0'); -- DEFAULT
            eth_frame_gen_end <= (others=>'0');
            if(i_port_ready='1') then
              for eng in c_num_prot_engines-1 downto 0 loop
                if(prot_eng_sel = eng) then
                  eth_frame_gen_en(eng) <= '1';
                end if;
              end loop;
              if(seg_cnt<=c_num_segs) then
                gen_eop_loc <= next_sop_index+1;
                for eng in c_num_prot_engines-1 downto 0 loop
                  if(prot_eng_sel = eng) then
                    eth_frame_gen_end(eng) <= '1';
                  end if;
                end loop;
                -- See if the next request is available
                if(rd_req_id/=wr_req_id_valid and seg_cnt/=c_num_segs) then
                  for req in c_req_queue_depth-1 downto 0 loop
                    if(rd_req_id(c_req_queue_depth_log-1 downto 0)=req) then
                      -- Pull the request data from the request queue
                      rd_req_id <= rd_req_id + 1;
                      -- Set the request parameters and prepare to read
                      gen_sop_loc     <= next_sop_index;

                      -- Subtract off the segments read the first cycle
                      -- Note: When starting in idle, always able to read c_num_segs since the packet can be scheduled for the optimal starting location
                      seg_cnt <= gen_req_queue(req).slen - (resize("0",seg_cnt'length-next_sop_segs'length) & next_sop_segs);

                      -- seg_cnt % c_num_segs --> number of remaining segments on the last cycle
                      v_next_sop_index := (c_num_segs-1)-next_wr_offset-gen_req_queue(req).slen(c_num_segs_log-1 downto 0);
                      next_sop_index   <= v_next_sop_index;
                      next_sop_segs    <= (resize("0",next_sop_segs'length-v_next_sop_index'length) & (v_next_sop_index)) + 1;

                      -- Update next_wr_offset in case a back-to-back packet can be scheduled
                      next_wr_offset  <= next_wr_offset + gen_req_queue(req).slen(c_num_segs_log-1 downto 0);
                      
                      -- Start the next frame
                      eth_frame_gen_start(req mod c_num_prot_engines) <= '1';
                      eth_frame_gen_en(req mod c_num_prot_engines)  <= '1';
                      eth_frame_gen_stream_config(req mod c_num_prot_engines) <= gen_req_queue(req);
                      prot_eng_sel <= to_unsigned(req mod c_num_prot_engines,c_num_prot_engines_log);
                      bus_state <= in_pkt;
                    end if;
                  end loop;
                else
                  bus_state <= idle;
                end if;
              else
                seg_cnt <= seg_cnt - c_num_segs;
              end if;
            end if;
        end case;

        -- Combine outputs from the two protocol engines
        o_running <= or(eng_running);

        v_valid := '0';
        v_meta_valid := '0';
        for eng in c_num_prot_engines-1 downto 0 loop
          v_valid := v_valid or eth_frame_gen_seg_bus_if(eng).valid;
          v_meta_valid := v_meta_valid or eth_frame_gen_pkt_meta_valid(eng);
        end loop;
        o_gen_seg_bus_if.valid <= v_valid;
        o_gen_pkt_meta_valid <= v_meta_valid;

        v_meta_stream_id := (others=>'0');
        for stream_id_bit in v_meta_stream_id'range loop
          for eng in c_num_prot_engines-1 downto 0 loop
            v_meta_stream_id(stream_id_bit) := v_meta_stream_id(stream_id_bit) or eth_frame_gen_pkt_meta_stream_id(eng)(stream_id_bit);
          end loop;
        end loop;
        o_gen_pkt_meta_stream_id <= v_meta_stream_id;

        v_inframe   := (others=>'0'); -- DEFAULT
        v_data      := (others=>(others=>'0')); -- DEFAULT
        v_eop_empty := (others=>(others=>'0')); -- DEFAULT
        for seg in c_num_segs-1 downto 0 loop
          for eng in c_num_prot_engines-1 downto 0 loop
            v_inframe(seg) := v_inframe(seg) or eth_frame_gen_seg_bus_if(eng).inframe(seg);
            v_data(seg) := v_data(seg) or eth_frame_gen_seg_bus_if(eng).data(seg);
            v_eop_empty(seg) := v_eop_empty(seg) or eth_frame_gen_seg_bus_if(eng).eop_empty(seg);
          end loop;
          o_gen_seg_bus_if.inframe(seg)   <= v_inframe(seg);
          o_gen_seg_bus_if.data(seg)      <= v_data(seg);
          o_gen_seg_bus_if.eop_empty(seg) <= v_eop_empty(seg); -- @suppress "Incorrect array size in assignment: expected (<3>) but was (<c_bytes_per_seg_log>)"
        end loop;

      end if;
    end if;
  end process;

  o_sched_fifo_rd_en <= gen_fifo_rd_en_pipe(0);

  -- Need an extra bit to make sure the result of bytes_to_segs has enough bits to actually represent the number of segments
  stream_config_ram_blen <= "0" & i_stream_config_ram_rd_data(c_stream_config_ram_pkt_size_msb downto c_stream_config_ram_pkt_size_lsb);

  gen_prot_engines : for eng in c_num_prot_engines-1 downto 0 generate
  begin
    prot_eng : entity siriushdl.dbe_output_packetizer_protocol_engine_1_0
      port map(
        i_clk                        => i_clk,
        i_rst                        => i_rst,
      
        -------------------------
        -- Config
        -------------------------
        i_enabled                    => i_enabled,
        o_running                    => eng_running(eng),
        o_ipv4_checksum_err          => open,
      
        -------------------------
        -- Bus Control IF
        -------------------------
        i_eth_gen_start              => eth_frame_gen_start(eng),
        i_eth_gen_sop_loc            => gen_sop_loc,
        i_eth_gen_en                 => eth_frame_gen_en(eng),
        i_eth_gen_end                => eth_frame_gen_end(eng),
        i_eth_gen_eop_loc            => gen_eop_loc,
        i_eth_gen_stream_config      => eth_frame_gen_stream_config(eng),
      
        -------------------------
        -- Egress Port Config
        -------------------------
        i_egr_port_0_config          => i_egr_port_0_config,
        i_egr_port_1_config          => i_egr_port_1_config,

        o_gen_config_err             => open,
        -------------------------
        -- Payload IF
        -------------------------
        o_prng_req                   => payload_gen_eng(eng),
        i_prng_valid                 => payload_valid,
        i_prng_data                  => payload,

        -------------------------
        -- Engine Output
        -------------------------
        o_gen_seg_bus_if             => eth_frame_gen_seg_bus_if(eng), -- @suppress "Incorrect array size in assignment: expected (data((<16>)(<64>)), inframe((<16>)), eop_empty((<16>)(<3>))) but was (data((<16>)(<64>)), inframe((<16>)), eop_empty((<16>)(<c_bytes_per_seg_log>)))"
        o_gen_pkt_meta_valid         => eth_frame_gen_pkt_meta_valid(eng),
        o_gen_pkt_meta_stream_id     => eth_frame_gen_pkt_meta_stream_id(eng)
      );
  end generate;

  -- Either engine can request payload
  payload_gen <= or(payload_gen_eng);

  -- Use a 65-bit polynomial here to minimize the number of taps in the LFSR and still get a 64-bit output
  pseudo_random_payload : entity siriushdl.pseudo_random_gen_1_0
    generic map(
      g_poly        => b"1" & x"0000_0000_0004_0001", -- x^65 + x^18 + 1
      g_init_state  => x"5555_5555_5555_5555",
      g_output_bits => c_bytes_per_seg*8
    )
    port map(
      -- Clock+Reset
      i_clk            => i_clk,
      i_srst           => i_rst,

      -- Config IF
      i_load_state     => '0',
      i_state          => (others=>'0'),

      -- Random IF
      i_rand_req       => payload_gen,
      o_rand_valid     => payload_valid,
      o_rand           => payload,
      o_next_state     => open,

      -- Status
      o_lfsr_state_err => open
    );
end architecture;