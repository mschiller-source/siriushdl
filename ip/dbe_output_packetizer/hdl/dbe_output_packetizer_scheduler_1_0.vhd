--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- DBE Output Packetizer Scheduler
--
--  Features:
--    - Hierarchical shaping (stream->port)
--    - Per-stream shaping from 1G to 400G
--    - Per-port shaping from 1G to 400G
--    - Per-stream minimum scheduling threshold (bytes)
--    - Flushing of queue state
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
  use siriushdl.stream_config_cheby_1_0_consts_pkg.all;
  use siriushdl.dbe_output_packetizer_package.all;

entity dbe_output_packetizer_scheduler_1_0 is
  generic (
    g_include_shaper             : boolean;
    g_num_clients                : natural;
    g_num_streams_log            : natural
  );
  port (
    i_clk                           : in  std_logic;
    i_rst                           : in  std_logic;

    -- Sched Configuration
    i_enabled                       : in  std_logic;
    o_running                       : out std_logic;
    i_gen_mode                      : in  std_logic_vector(1 downto 0);
    i_gen_limit                     : in  unsigned(31 downto 0);
    
    -- Egress Port Config
    i_egr_port_0_tx_rate            : in  std_logic_vector(31 downto 0);
    i_egr_port_1_tx_rate            : in  std_logic_vector(31 downto 0);

    -- Stream Queue Status Interface
    i_client_req                    : in  std_logic_vector(g_num_clients-1 downto 0);
    i_client_stream_id              : in  slv_array(g_num_clients-1 downto 0)(g_num_streams_log-1 downto 0);
    i_client_bytes_avail            : in  unsigned_array(g_num_clients-1 downto 0)(15 downto 0);

    -- Stream Config RAM
    o_stream_config_ram_rd_en       : out std_logic;
    o_stream_config_ram_addr        : out unsigned(g_num_streams_log-1 downto 0);
    i_stream_config_ram_rd_valid    : in  std_logic;
    i_stream_config_ram_rd_data     : in  std_logic_vector(c_stream_config_ram_width-1 downto 0);

    -- Generator Requests
    i_sched_fifo_full                 : in  std_logic;
    o_sched_fifo_wr_en                : out std_logic;
    o_sched_fifo_wr_data              : out std_logic_vector(g_num_streams_log-1 downto 0);

    -- Status
    o_client_event_miss             : out std_logic_vector(g_num_clients-1 downto 0);
    o_queue_status_sched_event_miss : out std_logic;
    o_shaper_fifo_recirc_event_miss : out std_logic; -- @suppress "Unused port: o_shaper_fifo_recirc_event_miss is not used in siriushdl.dbe_output_packetizer_scheduler_1_0(rtl)"
    o_shaper_fifo_overflow          : out std_logic;
    o_shaper_fifo_underflow         : out std_logic

  );
end entity;

architecture rtl of dbe_output_packetizer_scheduler_1_0 is
  ----------------------
  -- Constants
  ----------------------
  constant c_queue_status_ram_lat     : natural := 3;
  constant c_queue_status_ram_lat_log : natural := f_log2_ceil(c_queue_status_ram_lat); -- @suppress "Unused declaration"

  constant c_shaper_fifo_rd_lat        : natural := 3;
  constant c_shaper_fifo_egr_port_lsb  : natural := 0;
  constant c_shaper_fifo_egr_port_msb  : natural := c_shaper_fifo_egr_port_lsb; -- 1 bit
  constant c_shaper_fifo_tx_rate_lsb   : natural := c_shaper_fifo_egr_port_msb + 1;
  constant c_shaper_fifo_tx_rate_msb   : natural := c_shaper_fifo_tx_rate_lsb + (c_STREAM_CONFIG_STREAMS_0_STREAM_CON_5_TX_RATE_WIDTH) - 1;
  constant c_shaper_fifo_stream_id_lsb : natural := c_shaper_fifo_tx_rate_msb + 1;
  constant c_shaper_fifo_stream_id_msb : natural := c_shaper_fifo_stream_id_lsb + g_num_streams_log - 1;
  constant c_shaper_fifo_data_width    : natural := c_shaper_fifo_stream_id_msb + 1;

  constant c_stream_ndt_ram_lat       : natural := 3;
  constant c_stream_ndt_ram_lat_log   : natural := f_log2_ceil(c_stream_ndt_ram_lat); -- @suppress "Unused declaration"

  constant c_shaper_pipe_lat          : natural := c_stream_ndt_ram_lat+2;

  ----------------------
  -- Types
  ----------------------
  type t_stream_sched_state is (
    disabled,
    idle,
    sched_rd_wait,
    sched_decision,
    shaper_fifo_wait
  );

  type t_shaper_state is ( -- @suppress "Unused declaration"
    idle,
    shape_rd_wait,
    shape_decision,
    shaper_fifo_wait
  );


  ----------------------
  -- Signals
  ----------------------
  -- Queue Status Update Arbitration
  signal client_reqs                          : std_logic_vector(g_num_clients-1 downto 0);
  signal client_acks                          : std_logic_vector(g_num_clients-1 downto 0);
  signal client_stream_id_reg                 : unsigned_array(g_num_clients-1 downto 0)(i_client_stream_id(0)'range);
  signal client_bytes_avail_reg               : unsigned_array(g_num_clients-1 downto 0)(i_client_bytes_avail(0)'range);

  -- Queue Status Update Processing
  signal gen_cnt                              : unsigned(i_gen_limit'range);
  signal queue_status_ram_rd_en               : std_logic;
  signal queue_status_ram_rd_valid            : std_logic_vector(c_queue_status_ram_lat-1 downto 0);
  signal stream_sched_state                   : t_stream_sched_state;
  signal queue_status_rd_done                 : std_logic;
  signal queue_status_stream_id_reg           : unsigned(i_client_stream_id(0)'range);
  signal queue_status_client_bytes_avail_reg  : unsigned(i_client_bytes_avail(0)'range);
  signal queue_status_queue_bytes_avail_reg   : unsigned(i_client_bytes_avail(0)'range);
  signal stream_config_rd_done                : std_logic;
  signal stream_config_ram_stream_valid       : std_logic;
  signal stream_config_ram_egr_port           : std_logic;
  signal stream_config_ram_pkt_size           : unsigned(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_4_PKT_SIZE_WIDTH-1 downto 0);
  signal stream_config_ram_tx_rate            : unsigned(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_5_TX_RATE_WIDTH-1 downto 0);
  signal next_queue_bytes_avail               : unsigned(15 downto 0);
  signal queue_status_sched_req               : std_logic;
  signal queue_status_sched_data              : std_logic_vector(c_shaper_fifo_data_width-1 downto 0);
  
  -- Queue Status RAM
  signal queue_status_ram_client_wr_en        : std_logic;
  signal queue_status_ram_client_addr         : unsigned(g_num_streams_log-1 downto 0);
  signal queue_status_ram_client_wr_data      : std_logic_vector(15 downto 0);
  signal queue_status_ram_client_rd_data      : std_logic_vector(15 downto 0);
  signal current_queue_bytes_avail            : unsigned(15 downto 0);

  -- Sched FIFO Arbitration
  signal queue_status_sched_req_pending       : std_logic;
  signal queue_status_sched_ack               : std_logic;

  -- Shaper FIFO
  signal shaper_fifo_wr_data                  : std_logic_vector(queue_status_sched_data'range);
  signal shaper_fifo_wr_en                    : std_logic;
  signal shaper_fifo_rd_data                  : std_logic_vector(queue_status_sched_data'range);
  signal shaper_fifo_rd_valid                 : std_logic;
  signal shaper_fifo_empty                    : std_logic; -- @suppress "Signal shaper_fifo_empty is never read"
  signal shaper_fifo_full                     : std_logic;
  signal shaper_fifo_cnt                      : unsigned(g_num_streams_log downto 0);
  signal shaper_fifo_recirc_req               : std_logic;
  signal shaper_fifo_recirc_data              : std_logic_vector(c_shaper_fifo_data_width-1 downto 0);

begin

   -- Process Description:
   --  - Receives queue update requests from the input data queues and prior scheduling decisions (in the form of ACKs)
   --  - Arbitrates access to queue status process from the different clients
   --  - Manages queue states and scheduling decisions
   --  - Requests a read from the Stream Config RAM
   --  - Compares all available data to determine if enough data is present to schedule a packet
  p_sched : process(i_clk)
    procedure reset is
    begin
      -- Request Arbitration
      client_reqs                         <= (others=>'0');
      client_stream_id_reg                <= (others=>(others=>'0'));
      client_bytes_avail_reg              <= (others=>(others=>'0'));
      o_client_event_miss                 <= (others=>'0');
      -- Queue Status Updates
      o_running                           <= '0';
      gen_cnt                             <= (others=>'0');
      queue_status_ram_rd_en              <= '0';
      queue_status_ram_rd_valid           <= (others=>'0');
      stream_sched_state                  <= idle;
      client_acks                         <= (others=>'0');
      o_stream_config_ram_rd_en           <= '0';
      o_stream_config_ram_addr            <= (others=>'0');
      queue_status_rd_done                <= '0';
      queue_status_stream_id_reg          <= (others=>'0');
      queue_status_client_bytes_avail_reg <= (others=>'0');
      queue_status_queue_bytes_avail_reg  <= (others=>'0');
      stream_config_rd_done               <= '0';
      stream_config_ram_stream_valid      <= '0';
      stream_config_ram_egr_port          <= '0';
      stream_config_ram_pkt_size          <= (others=>'0');
      stream_config_ram_tx_rate           <= (others=>'0');
      next_queue_bytes_avail              <= (others=>'0');
      queue_status_ram_client_wr_en       <= '0';
      queue_status_ram_client_addr        <= (others=>'0');
      queue_status_sched_req              <= '0';
      queue_status_sched_data             <= (others=>'0');
      o_queue_status_sched_event_miss     <= '0';
      -- Shaper FIFO Arbitration
      queue_status_sched_req_pending      <= '0';
      queue_status_sched_ack              <= '0';
      shaper_fifo_wr_en                   <= '0';
      shaper_fifo_wr_data                 <= (others=>'0');
    end procedure;
  begin
    if(i_clk'event and i_clk='1') then
      if(i_rst='1') then
        reset;
      else
        ----------------------------
        -- Client Arbitration
        ----------------------------
        -- Capture client requests
        for client in 0 to g_num_clients-1 loop
          o_client_event_miss(client) <= '0'; -- DEFAULT
          if(i_client_req(client)='1') then
            if(client_reqs(client)='0' or (client_reqs(client)='1' and client_acks(client)='1')) then
              client_reqs(client) <= '1';
              client_stream_id_reg(client) <= unsigned(i_client_stream_id(client));
              client_bytes_avail_reg(client) <= i_client_bytes_avail(client);
            else
              report "dbe_output_packetizer_scheduler.vhd: Missed a scheduling event from a client!" severity error;
              o_client_event_miss(client) <= '1';
            end if;
          elsif(client_acks(client)='1') then
            client_reqs(client) <= '0';
          end if;
        end loop;

        ----------------------------
        -- Stream Scheduling
        ----------------------------
        -- Process outstanding client requests
        queue_status_ram_rd_valid <= queue_status_ram_rd_valid(c_queue_status_ram_lat-2 downto 0) & queue_status_ram_rd_en;
        case(stream_sched_state) is
          when disabled =>
            o_running <= '0';
            if(i_enabled='0') then
              queue_status_ram_client_addr <= (others=>'0');
              gen_cnt <= (others=>'0');
            else
              -- Clear out the queue_status_ram by writing all 0's
              -- Note: Writes start at addr=1 but wrap back to addr=0 for the very last write.
              queue_status_ram_client_wr_en <= '1';
              queue_status_ram_client_addr <= queue_status_ram_client_addr + 1;
              next_queue_bytes_avail <= (others=>'0');
              if(queue_status_ram_client_addr=to_unsigned(2**g_num_streams_log-1,queue_status_ram_client_addr'length))then
                stream_sched_state <= idle;
              end if;
            end if;

          when idle =>
            o_running                       <= '1';
            queue_status_sched_req          <= '0';
            queue_status_rd_done            <= '0';
            stream_config_rd_done           <= '0';
            queue_status_ram_client_wr_en   <= '0';

            -- Select a client with an ctive request
            queue_status_ram_rd_en <= '0'; -- DEFAULT
            o_stream_config_ram_rd_en <= '0'; -- DEFAULT
            client_acks <= (others=>'0'); -- DEFAULT
            if(i_enabled='0') then
              stream_sched_state <= disabled;
            else
              for client in 0 to g_num_clients-1 loop
                if(client_reqs(client)='1') then
                  -- Ack arbiter
                  client_acks         <= (others=>'0'); -- Only let one client ACK
                  client_acks(client) <= '1';
                  -- Register data from arbiter
                  queue_status_stream_id_reg <= client_stream_id_reg(client);
                  queue_status_client_bytes_avail_reg <= client_bytes_avail_reg(client);
                  -- Read from the queue status RAM
                  queue_status_ram_rd_en       <= '1';
                  queue_status_ram_client_addr <= client_stream_id_reg(client);
                  -- Read from the stream config RAM
                  o_stream_config_ram_rd_en   <= '1';
                  o_stream_config_ram_addr    <= client_stream_id_reg(client);
                  stream_sched_state <= sched_rd_wait;
                end if;
              end loop;
            end if;

          when sched_rd_wait =>
            queue_status_ram_rd_en <= '0';
            o_stream_config_ram_rd_en <= '0';
            client_acks <= (others=>'0');

            -- Wait for queue status RAM rd_data to be valid
            queue_status_rd_done <= '0'; -- DEFAULT
            if(queue_status_ram_rd_valid(c_queue_status_ram_lat-1)='1') then
              queue_status_rd_done <= '1';
              queue_status_queue_bytes_avail_reg <= current_queue_bytes_avail;
            end if;

            -- Wait for stream config RAM rd_data to be valid
            stream_config_rd_done <= '0'; -- DEFAULT
            if(i_stream_config_ram_rd_valid='1') then
              stream_config_rd_done          <= '1';
              stream_config_ram_stream_valid <= i_stream_config_ram_rd_data(c_stream_config_ram_stream_valid_lsb);
              stream_config_ram_egr_port     <= i_stream_config_ram_rd_data(c_stream_config_ram_egr_port_lsb);
              stream_config_ram_pkt_size     <= unsigned(i_stream_config_ram_rd_data(c_stream_config_ram_pkt_size_msb downto c_stream_config_ram_pkt_size_lsb));
              stream_config_ram_tx_rate      <= unsigned(i_stream_config_ram_rd_data(c_stream_config_ram_tx_rate_msb downto c_stream_config_ram_tx_rate_lsb));
            end if;

            -- Decide that both rd_data are valid as quickly as possible
            -- No need to wait for both rd_dones to assert before moving on
            if((queue_status_rd_done='1' and i_stream_config_ram_rd_valid='1') or -- Returned at the same time
               (queue_status_ram_rd_valid(c_queue_status_ram_lat-1)='1' and stream_config_rd_done='1') or -- stream config RAM returned first
               (queue_status_ram_rd_valid(c_queue_status_ram_lat-1)='1' and i_stream_config_ram_rd_valid='1')) then -- queue status RAM returned first
              stream_sched_state <= sched_decision;
            end if;

          when sched_decision =>
            -- Clean up done status
            queue_status_rd_done <= '0';
            stream_config_rd_done <= '0';
            -- Always update the queue status RAM regardless of scheduling decision
            queue_status_ram_client_wr_en <= '1';

            queue_status_sched_req <= '0'; -- DEFAULT
            if(stream_config_ram_stream_valid='0') then
              -- Stream is disabled, don't accumlate data for the queue
              next_queue_bytes_avail <= (others=>'0');
              stream_sched_state <= idle;
            elsif((queue_status_queue_bytes_avail_reg + queue_status_client_bytes_avail_reg)>=unsigned(stream_config_ram_pkt_size)) then
              -- Enough data to schedule a packet for the stream
              next_queue_bytes_avail <= queue_status_queue_bytes_avail_reg + queue_status_client_bytes_avail_reg - stream_config_ram_pkt_size;
              if(queue_status_sched_req_pending='0') then
                -- Make the request and go back to idle
                if(i_gen_mode="01") then
                  -- Packet-based Generation
                  -- As long as the number of sched events is less than requested, generate another sched event.
                  -- Otherwise, keep processing but don't actually generate a sched event
                  if(gen_cnt<i_gen_limit) then
                    queue_status_sched_req <= '1';
                    gen_cnt <= gen_cnt + 1;
                  else
                    queue_status_sched_req <= '0';
                  end if;
                else
                  -- The scheduler doesn't participate in any other generation modes so act normal
                  queue_status_sched_req <= '1';
                end if;
                stream_sched_state <= idle;
              else
                stream_sched_state <= shaper_fifo_wait;
              end if;
            else
              -- Can't schedule the stream
              next_queue_bytes_avail <= queue_status_queue_bytes_avail_reg + queue_status_client_bytes_avail_reg;
              stream_sched_state <= idle;
            end if;

          when shaper_fifo_wait =>
            -- Waiting on the sched FIFO arbiter
            queue_status_ram_client_wr_en <= '0';

            queue_status_sched_req <= '0'; -- DEFAULT
            if(queue_status_sched_req_pending='0') then
              -- Make the request and go back to idle
              if(i_gen_mode="01") then
                -- Packet-based Generation
                -- As long as the number of sched events is less than requested, generate another sched event.
                -- Otherwise, keep processing but don't actually generate a sched event
                if(gen_cnt<i_gen_limit) then
                  queue_status_sched_req <= '1';
                  gen_cnt <= gen_cnt + 1;
                else
                  queue_status_sched_req <= '0';
                end if;
              else
                -- The scheduler doesn't participate in any other generation modes so act normal
                queue_status_sched_req <= '1';
              end if;
              stream_sched_state <= idle;
            end if;

        end case;

        ----------------------------
        -- Shaper FIFO Arbitration
        ----------------------------
        -- Capture sched requests
        o_queue_status_sched_event_miss <= '0'; -- DEFAULT
        if(queue_status_sched_req = '1') then
          if(queue_status_sched_req_pending='0' or (queue_status_sched_req_pending='1' and queue_status_sched_ack='1')) then
            queue_status_sched_req_pending <= '1';
            queue_status_sched_data(c_shaper_fifo_egr_port_lsb)                                    <= stream_config_ram_egr_port;
            queue_status_sched_data(c_shaper_fifo_tx_rate_msb downto c_shaper_fifo_tx_rate_lsb)     <= std_logic_vector(stream_config_ram_tx_rate);
            queue_status_sched_data(c_shaper_fifo_stream_id_msb downto c_shaper_fifo_stream_id_lsb) <= std_logic_vector(queue_status_stream_id_reg);
          else
            report "dbe_output_packetizer_scheduler.vhd: Missed a queue status scheduling event from a queue status update state machine!" severity error;
            o_queue_status_sched_event_miss <= '1';
          end if;
        elsif(queue_status_sched_ack='1') then
          queue_status_sched_req_pending <= '0';
        end if;

        -- Note: *_pending must respond to *_ack on first available clock cycle
        --       or another sched request will be inserted into the sched FIFO
        queue_status_sched_ack <= '0'; -- DEFAULT
        shaper_fifo_wr_en      <= shaper_fifo_recirc_req; -- DEFAULT
        shaper_fifo_wr_data    <= shaper_fifo_recirc_data; -- DEFAULT
        if(queue_status_sched_req_pending= '1' and queue_status_sched_ack='0' and shaper_fifo_full='0' and shaper_fifo_recirc_req='0') then
          queue_status_sched_ack <= '1';
          shaper_fifo_wr_en   <= '1';
          shaper_fifo_wr_data <= queue_status_sched_data;
        end if;
      end if;
    end if;
  end process;

  -- Try using as a single port RAM
  -- Hopefully the tools figure this out
  queue_status_ram : entity siriushdl.dual_port_memory_1_0(dual_port_memory_1_0_arch)
    generic map(
      -- standard parameters
      g_data_width                => queue_status_ram_client_wr_data'length,
      g_size                      => 2**g_num_streams_log,
      g_reg_inputs_clka           => true,
      g_reg_outputs_clka          => true,
      g_reg_inputs_clkb           => false,
      g_reg_outputs_clkb          => false,
      g_with_byte_enable          => false,
      g_addr_conflict_resolution  => "read_first",
      g_init_file                 => "",
      g_dual_clock                => false,
      g_fail_if_file_not_found    => false
    )
    port map(
      -- Port A
      i_clkA                      => i_clk,
      i_resetA                    => '0',
      i_byte_write_enable_clkA    => (others=>'1'),
      i_write_enable_clkA         => queue_status_ram_client_wr_en,
      i_address_clkA              => queue_status_ram_client_addr,
      i_wr_data_clkA              => queue_status_ram_client_wr_data,
      o_rd_data_clkA              => queue_status_ram_client_rd_data,

      -- Port B is Read only
      i_clkB                      => i_clk,
      i_resetB                    => '0',
      i_byte_write_enable_clkB    => (others=>'0'),
      i_write_enable_clkB         => '0',
      i_address_clkB              => (others=>'0'),
      i_wr_data_clkB              => (others=>'0'),
      o_rd_data_clkB              => open
    );

  -- Queue status RAM wr_data formation
  queue_status_ram_client_wr_data <= std_logic_vector(next_queue_bytes_avail);

  -- Queue status RAM rd_data break-outs
  current_queue_bytes_avail <= unsigned(queue_status_ram_client_rd_data);

  g_shaper : if(g_include_shaper) generate
    -- Shaper
    signal current_tod                          : unsigned(35 downto 0);
    signal shaper_fifo_rd_en_pipe               : std_logic_vector(c_shaper_fifo_rd_lat-1 downto 0);
    signal shaper_req_pipe                      : std_logic_vector(c_shaper_pipe_lat-1 downto 0);
    signal shaper_egr_port_pipe                 : std_logic_vector(c_shaper_pipe_lat-1  downto 0);
    signal shaper_tx_rate_pipe                  : unsigned_array(c_shaper_pipe_lat-1  downto 0)(c_STREAM_CONFIG_STREAMS_0_STREAM_CON_5_TX_RATE_WIDTH-1 downto 0);
    signal shaper_stream_id_pipe                : slv_array(c_shaper_pipe_lat-1  downto 0)(g_num_streams_log-1 downto 0);
    signal egr_port_0_ndt                       : unsigned(current_tod'range);
    signal egr_port_1_ndt                       : unsigned(current_tod'range);
    signal stream_ndt                           : unsigned(current_tod'range);
    -- Note: The latency wrt to valid stream NDT data is based on the first read to the when the value is updated in RAM
    --       which means the actual latency is longer the shaper pipeline.
    signal stream_ndt_ram_wr_valid_lookback     : std_logic_vector(c_shaper_pipe_lat+1 downto 0);
    signal stream_ndt_ram_wr_stream_id_lookback : slv_array(c_shaper_pipe_lat+1 downto 0)(g_num_streams_log-1 downto 0);
    signal stream_ndt_ram_wr_data_lookback      : unsigned_array(c_shaper_pipe_lat+1 downto 0)(current_tod'range);

    -- Stream Next Departure Time (NDT) RAM
    signal stream_ndt_ram_rd_addr               : unsigned(g_num_streams_log-1 downto 0);
    signal stream_ndt_ram_rd_data               : std_logic_vector(current_tod'range);
  begin
    -- Stores the local stream ID of a stream with enough data to form a packet of appropriate size
    shaper_fifo : entity siriushdl.sched_fifo_1_0
      generic map(
        arst0_srst1         => '1',
        rst_act_lvl         => '1',
        data_width          => shaper_fifo_wr_data'length,
        depth               => 2**g_num_streams_log
      )
      port map(
        clk                  => i_clk,
        arst                 => '0',
        srst                 => i_rst,

        wr_data              => shaper_fifo_wr_data,
        wr_en                => shaper_fifo_wr_en,

        rd_en                => shaper_fifo_rd_en_pipe(0),
        rd_data              => shaper_fifo_rd_data,
        rd_valid             => shaper_fifo_rd_valid,

        -- Status Flags
        empty                => shaper_fifo_empty,
        full                 => shaper_fifo_full,
        count                => shaper_fifo_cnt,

        -- Error Flags
        overflow             => o_shaper_fifo_overflow,
        underflow            => o_shaper_fifo_underflow
      );

    -- Process Description:
    --  - Uses sched events from the Shaper FIFO and stream metadata to make a final decision on when a packet should be generated
    --  -
    p_shaper : process(i_clk)
      procedure reset is
      begin
        current_tod                          <= (others=>'0');
        egr_port_0_ndt                       <= (others=>'0');
        egr_port_1_ndt                       <= (others=>'0');
        shaper_fifo_rd_en_pipe                <= (others=>'0');
        shaper_req_pipe                      <= (others=>'0');
        shaper_egr_port_pipe                 <= (others=>'0');
        shaper_tx_rate_pipe                  <= (others=>(others=>'0'));
        shaper_stream_id_pipe                <= (others=>(others=>'0'));
        stream_ndt                           <= (others=>'0');
        stream_ndt_ram_wr_valid_lookback     <= (others=>'0');
        stream_ndt_ram_wr_stream_id_lookback <= (others=>(others=>'0'));
        stream_ndt_ram_wr_data_lookback      <= (others=>(others=>'0'));
        stream_ndt_ram_rd_addr               <= (others=>'0');
        shaper_fifo_recirc_req                <= '0';
        shaper_fifo_recirc_data               <= (others=>'0');
        o_sched_fifo_wr_en                     <= '0';
        o_sched_fifo_wr_data                   <= (others=>'0');
      end procedure;
    begin
      if(i_clk'event and i_clk='1') then
        if(i_rst='1') then
          reset;
        else

          -- TOD is always incrementing
          current_tod <= current_tod + 1;

          -- Limit number of outstand rd_ens to current valid FIFO depth
          shaper_fifo_rd_en_pipe(shaper_fifo_rd_en_pipe'left downto 1) <= shaper_fifo_rd_en_pipe(shaper_fifo_rd_en_pipe'left-1 downto 0);
          if(shaper_fifo_cnt>to_unsigned(f_sum_slv(shaper_fifo_rd_en_pipe),shaper_fifo_cnt'length)) then
            shaper_fifo_rd_en_pipe(0) <= '1';
          else
            shaper_fifo_rd_en_pipe(0) <= '0';
          end if;

          -- Pipelines
          shaper_req_pipe(shaper_req_pipe'left downto 1) <= shaper_req_pipe(shaper_req_pipe'left-1 downto 0);
          shaper_egr_port_pipe(shaper_egr_port_pipe'left downto 1) <= shaper_egr_port_pipe(shaper_egr_port_pipe'left-1 downto 0);
          shaper_tx_rate_pipe(shaper_tx_rate_pipe'left downto 1) <= shaper_tx_rate_pipe(shaper_tx_rate_pipe'left-1 downto 0);
          shaper_stream_id_pipe(shaper_stream_id_pipe'left downto 1) <= shaper_stream_id_pipe(shaper_stream_id_pipe'left-1 downto 0);

          -- Insert into pipeline
          shaper_req_pipe(0) <= shaper_fifo_rd_valid;
          if(shaper_fifo_rd_valid='1') then
            -- Put the sched FIFO data into a pipeline and wait for the stream NDT RAM data to return
            shaper_egr_port_pipe(0)  <= shaper_fifo_rd_data(c_shaper_fifo_egr_port_lsb);
            shaper_tx_rate_pipe(0)   <= unsigned(shaper_fifo_rd_data(c_shaper_fifo_tx_rate_msb downto c_shaper_fifo_tx_rate_lsb));
            shaper_stream_id_pipe(0) <= shaper_fifo_rd_data(c_shaper_fifo_stream_id_msb downto c_shaper_fifo_stream_id_lsb);

            -- Read from the Stream NDT RAM
            stream_ndt_ram_rd_addr <= unsigned(shaper_fifo_rd_data(c_shaper_fifo_stream_id_msb downto c_shaper_fifo_stream_id_lsb));
          end if;

          -----------------------------------
          -- Stage c_stream_ndt_ram_lat-1
          -----------------------------------
          if(shaper_req_pipe(c_stream_ndt_ram_lat-1)='1') then
            -- Validate RAM data before using it.
            -- The write latency into the stream NDT RAM is large enough
            -- that a previous write may not be committed before the updated NDT data is needed.
            -- In that case, use the yet-to-be-committed version instead of the RAM rd data
            stream_ndt <= unsigned(stream_ndt_ram_rd_data);
            for delay in c_shaper_pipe_lat-1 downto 0 loop
              if(stream_ndt_ram_wr_valid_lookback(delay)='1' and
                 stream_ndt_ram_wr_stream_id_lookback(delay)=shaper_stream_id_pipe(c_stream_ndt_ram_lat-1)) then
                stream_ndt <= stream_ndt_ram_wr_data_lookback(delay);
              end if;
            end loop;
          end if;

          -----------------------------------
          -- Stage c_stream_ndt_ram_lat
          -----------------------------------
          -- Pipelines
          stream_ndt_ram_wr_valid_lookback(stream_ndt_ram_wr_data_lookback'left downto 1) <= stream_ndt_ram_wr_valid_lookback(stream_ndt_ram_wr_valid_lookback'left-1 downto 0);
          stream_ndt_ram_wr_stream_id_lookback(stream_ndt_ram_wr_data_lookback'left downto 1) <= stream_ndt_ram_wr_stream_id_lookback(stream_ndt_ram_wr_stream_id_lookback'left-1 downto 0);
          stream_ndt_ram_wr_data_lookback(stream_ndt_ram_wr_data_lookback'left downto 1) <= stream_ndt_ram_wr_data_lookback(stream_ndt_ram_wr_data_lookback'left-1 downto 0);

          o_sched_fifo_wr_en                        <= '0'; -- DEFAULT
          shaper_fifo_recirc_req                   <= '0'; -- DEFAULT
          stream_ndt_ram_wr_valid_lookback(0)     <= '0'; -- DEFAULT
          stream_ndt_ram_wr_stream_id_lookback(0) <= (others=>'0'); -- DEFAULT
          stream_ndt_ram_wr_data_lookback(0)      <= (others=>'0'); -- DEFAULT
          if(shaper_req_pipe(c_stream_ndt_ram_lat)='1') then
            -- Shaping decision
            if(shaper_egr_port_pipe(c_stream_ndt_ram_lat)='0') then
              if(current_tod >= stream_ndt and
                 current_tod >= egr_port_0_ndt and
                 i_sched_fifo_full='0') then
                -- Can be generated!
                o_sched_fifo_wr_en <= '1';
                o_sched_fifo_wr_data <= shaper_stream_id_pipe(c_stream_ndt_ram_lat);
                -- Update stream NDT
                stream_ndt_ram_wr_valid_lookback(0) <= '1';
                stream_ndt_ram_wr_stream_id_lookback(0) <= shaper_stream_id_pipe(c_stream_ndt_ram_lat);
                stream_ndt_ram_wr_data_lookback(0) <= current_tod + shaper_tx_rate_pipe(c_stream_ndt_ram_lat);
                egr_port_0_ndt <= current_tod + unsigned(i_egr_port_0_tx_rate);
              else
                -- Recirculate until tx rate is sufficiently limited (or there is room in the gen FIFO)
                shaper_fifo_recirc_req  <= '1';
                shaper_fifo_recirc_data(c_shaper_fifo_egr_port_lsb)                                    <= shaper_egr_port_pipe(c_stream_ndt_ram_lat);
                shaper_fifo_recirc_data(c_shaper_fifo_tx_rate_msb downto c_shaper_fifo_tx_rate_lsb)     <= std_logic_vector(shaper_tx_rate_pipe(c_stream_ndt_ram_lat));
                shaper_fifo_recirc_data(c_shaper_fifo_stream_id_msb downto c_shaper_fifo_stream_id_lsb) <= shaper_stream_id_pipe(c_stream_ndt_ram_lat);
              end if;
            else
              if(current_tod >= stream_ndt and
                 current_tod >= egr_port_1_ndt and
                 i_sched_fifo_full='0') then
                -- Can be generated!
                o_sched_fifo_wr_en <= '1';
                o_sched_fifo_wr_data <= shaper_stream_id_pipe(c_stream_ndt_ram_lat);
                -- Update stream NDT
                stream_ndt_ram_wr_valid_lookback(0) <= '1';
                stream_ndt_ram_wr_stream_id_lookback(0) <= shaper_stream_id_pipe(c_stream_ndt_ram_lat);
                stream_ndt_ram_wr_data_lookback(0) <= current_tod + shaper_tx_rate_pipe(c_stream_ndt_ram_lat);
                egr_port_1_ndt <= current_tod + unsigned(i_egr_port_1_tx_rate);
              else
                -- Recirculate until tx rate is sufficiently limited (or there is room in the gen FIFO)
                shaper_fifo_recirc_req  <= '1';
                shaper_fifo_recirc_data(c_shaper_fifo_egr_port_lsb)                                    <= shaper_egr_port_pipe(c_stream_ndt_ram_lat);
                shaper_fifo_recirc_data(c_shaper_fifo_tx_rate_msb downto c_shaper_fifo_tx_rate_lsb)     <= std_logic_vector(shaper_tx_rate_pipe(c_stream_ndt_ram_lat));
                shaper_fifo_recirc_data(c_shaper_fifo_stream_id_msb downto c_shaper_fifo_stream_id_lsb) <= shaper_stream_id_pipe(c_stream_ndt_ram_lat);
              end if;
            end if;
          end if;
        end if;
      end if;
    end process; 

    stream_ndt_ram : entity siriushdl.dual_port_memory_1_0(dual_port_memory_1_0_arch)
      generic map(
        -- standard parameters
        g_data_width                => current_tod'length,
        g_size                      => 2**g_num_streams_log,
        g_reg_inputs_clka           => true,
        g_reg_outputs_clka          => true,
        g_reg_inputs_clkb           => false,
        g_reg_outputs_clkb          => false,
        g_with_byte_enable          => false,
        g_addr_conflict_resolution  => "read_first",
        g_init_file                 => "",
        g_dual_clock                => false,
        g_fail_if_file_not_found    => false
      )
      port map(
        -- Port A
        i_clkA                      => i_clk,
        i_resetA                    => '0',
        i_byte_write_enable_clkA    => (others=>'1'),
        i_write_enable_clkA         => stream_ndt_ram_wr_valid_lookback(0),
        i_address_clkA              => unsigned(stream_ndt_ram_wr_stream_id_lookback(0)),
        i_wr_data_clkA              => std_logic_vector(stream_ndt_ram_wr_data_lookback(0)),
        o_rd_data_clkA              => open,

        -- Port B is Read only
        i_clkB                      => i_clk,
        i_resetB                    => '0',
        i_byte_write_enable_clkB    => (others=>'0'),
        i_write_enable_clkB         => '0',
        i_address_clkB              => stream_ndt_ram_rd_addr,
        i_wr_data_clkB              => (others=>'0'),
        o_rd_data_clkB              => stream_ndt_ram_rd_data
      );
  else generate
  begin
    -- Bypass the shaping FIFO
    o_sched_fifo_wr_en        <= shaper_fifo_wr_en;
    o_sched_fifo_wr_data      <= shaper_fifo_wr_data(c_shaper_fifo_stream_id_msb downto c_shaper_fifo_stream_id_lsb);
    -- No shaper FIFO
    o_shaper_fifo_overflow  <= '0';
    o_shaper_fifo_underflow <= '0';
    shaper_fifo_empty       <= '1';
    shaper_fifo_full        <= '0';
    -- Don't recirculate events since there isn't a shaper
    shaper_fifo_recirc_req  <= '0';
    shaper_fifo_recirc_data <= (others=>'0');
  end generate;
end architecture;