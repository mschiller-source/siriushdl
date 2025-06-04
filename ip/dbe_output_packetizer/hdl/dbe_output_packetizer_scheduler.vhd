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

entity dbe_output_packetizer_scheduler is
  generic (
    g_num_clients                : natural;
    g_num_clients_log            : natural;
    g_num_streams_per_client_log : natural
  );
  port (
    i_clk                        : in  std_logic;
    i_rst                        : in  std_logic;
    
    -- Stream Queue Status Interface
    i_client_req              : in  std_logic_vector(g_num_clients-1 downto 0);
    i_client_stream_id        : in  slv_array(g_num_clients-1 downto 0)(g_num_streams_per_client_log-1 downto 0);
    i_client_bytes_avail      : in  unsigned_array(g_num_clients-1 downto 0)(15 downto 0);

    -- Stream Config RAM
    o_stream_config_ram_addr     : out unsigned(g_num_clients_log+g_num_streams_per_client_log-1 downto 0);
    i_stream_config_ram_rd_data  : in  std_logic_vector(255 downto 0);

    -- Generator Requests
    i_gen_fifo_wr_rdy            : in  std_logic;
    o_gen_fifo_wr_en             : out std_logic;
    o_gen_fifo_wr_data           : out std_logic_vector((num_streams_log+16)-1 downto 0)

    -- Status
    sched_client_event_miss      : out std_logic_vector(g_num_clients-1 downto 0);
    sched_ack_event_miss         : out std_logic_vector(g_num_clients-1 downto 0)
  );
end entity;

architecture rtl of dbe_output_packetizer_scheduler is
  ----------------------
  -- Constants
  ----------------------

  ----------------------
  -- Signals
  ----------------------
begin

    gen_stream_sched : for client in (0 to num_clients-1) generate
      ----------------------
      -- Constants
      ----------------------
      constant c_queue_status_ram_lat     : natural := 3;
      constant c_queue_status_ram_lat_log : natural := f_log2_ceil(c_queue_status_ram_lat);

      ----------------------
      -- Types
      ----------------------
      type t_stream_sched_state is (
        idle,
        rd_wait,
        rd_valid
      );

      ----------------------
      -- Signals
      ----------------------
      -- State Machine
      signal stream_sched_state              : t_stream_sched_state;
      signal client_op_valid                 : std_logic;
      signal client_op_stream_id_reg         : std_logic_vector(i_client_stream_id(client)'range);
      signal client_op_bytes_avail_reg       : unsigned(i_client_bytes_avail(client)'range);
      signal sched_ack_op_valid              : std_logic;
      signal sched_ack_op_stream_id_reg      : std_logic_vector(i_client_stream_id(client)'range);
      signal sched_ack_op_bytes_avail_reg    : unsigned(i_client_bytes_avail(client)'range);
      signal rd_wait_cnt                     : unsigned(c_queue_status_ram_lat_log-1 downto 0);
      
      -- RAM
      signal queue_status_ram_client_wr_en   : std_logic;
      signal queue_status_ram_client_addr    : unsigned(g_num_streams_per_client_log-1 downto 0);
      signal queue_status_ram_client_wr_data : std_logic_vector((g_num_streams_per_client_log+16)-1 downto 0);
      signal queue_status_ram_client_rd_data : std_logic_vector((g_num_streams_per_client_log+16)-1 downto 0);
    begin
      -- Manages queue states and scheduling decisions
      --  - Receives queue update requests from the input data queues and prior scheduling decisions (in the form of ACKs)
      --  - Arbitrates access to queue status RAM from the different sources to read/modify/write stream queue depths as needed
      --  - Requests a read from the Stream Config RAM
      --  - Compares all available data to determine if enough data is present to schedule a packet
      p_stream_sched : process(clk)
        procedure reset is
          stream_sched_state               <= idle;
          client_op_valid                  <= '0';
          client_op_stream_id_reg          <= (others=>'0');
          client_op_bytes_avail_reg        <= (others=>'0');
          sched_ack_op_valid               <= '0';
          sched_ack_op_stream_id_reg       <= (others=>'0');
          sched_ack_op_bytes_avail_reg     <= (others=>'0');
          rd_wait_cnt                      <= (others=>'0');
          queue_status_ram_client_wr_en    <= '0';
          queue_status_ram_client_addr     <= (others=>'0');
          queue_status_ram_client_wr_data  <= (others=>'0');
          queue_status_ram_client_rd_data  <= (others=>'0');
        end procedure;
      begin
        if(clk'event and clk='1') then
          if(i_rst='1') then
            reset;
          else
            -- Track events that need access to the RAM
            sched_client_event_miss(client) <= '0'; -- DEFAULT
            if(i_client_req(client)='1') then
              if(client_op_valid='0' or (client_op_valid='1' and client_op_ack='1')) then
                client_op_valid <= '1';
                client_op_stream_id_reg <= i_client_stream_id(client);
                client_op_bytes_avail_reg <= i_client_bytes_avail(client);
              else
                report "dbe_output_packetizer_scheduler.vhd: Missed a scheduling event from a client!" severity failure;
                sched_client_event_miss(client) <= '1';
              end if;
            elsif(client_op_ack='1') then
              client_op_valid <= '0';
            end if;

            case(stream_sched_state) is
              when idle =>
                queue_status_ram_client_wr_en   <= '0';
                queue_status_ram_client_wr_data <= (others=>'0');
                rd_wait_cnt <= (others=>'0');
                if(client_op_valid='1') then
                  queue_status_ram_client_addr <= client_op_stream_id_reg;
                  stream_sched_state <= sched_rd_wait;
                elsif(sched_ack_op_valid='1') then
                  queue_status_ram_client_addr <= sched_ack_op_stream_id_reg;
                  stream_sched_state <= ack_rd_wait;
                end if;

              when sched_rd_wait =>
                if(rd_wait_cnt/=c_queue_status_ram_lat) then
                  -- Wait for queue status RAM rddata to be valid
                  rd_wait_cnt <= rd_wait_cnt + 1;
                else
                  -- Register the read data
                end if;

                if(stream_config_rd_valid='1') then
                  -- Not sure when the data will come back from the stream config RAM
                  -- wait for arbitration to resolve then register
                  client_op_ack <= '1'; -- ACK now to give event collector time to clear and receive new event
                  stream_sched_state <= sched_decision;
                end if;

              when sched_decision =>
                stream_sched_state <= idle;
                queue_status_ram_client_wr_en <= '1';
                if((queue_bytes_avail+client_op_bytes_avail_reg)>=stream_config_pkt_size) then
                  -- Enough data to schedule a packet
                  -- write the value back to RAM
                  queue_status_ram_client_wr_data <= std_logic_vector(queue_bytes_avail + client_op_bytes_avail_reg - stream_config_pkt_size);
                else
                  queue_status_ram_client_wr_data <= std_logic_vector(queue_bytes_avail + client_op_bytes_avail_reg);
                end if;
            end case;
          end if;
        end if;
      end process;

      -- Can't find an existing component for a single port RAM
      -- Hopefully the tools figure this out
      queue_status_ram : entity siriushdl.dual_port_memory_1_0(dual_port_memory_1_0_arch)
        generic map(
          -- standard parameters
          g_data_width                => queue_status_ram_client_wr_data'length
          g_size                      => 2**g_num_streams_per_client_log,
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
          i_clkA                      => clk,
          i_resetA                    => '0',
          i_byte_write_enable_clkA    => (others=>'1'),
          i_write_enable_clkA         => queue_status_ram_client_wr_en,
          i_address_clkA              => queue_status_ram_client_addr,
          i_wr_data_clkA              => queue_status_ram_client_wr_data,
          o_rd_data_clkA              => queue_status_ram_client_rd_data,

          -- Port B is Read only
          i_clkB                      => clk,
          i_resetB                    => '0',
          i_byte_write_enable_clkB    => (others=>'0'),
          i_write_enable_clkB         => '0',
          i_address_clkB              => (others=>'0'),
          i_wr_data_clkB              => (others=>'0'),
          o_rd_data_clkB              => open
        );

      sched_ram : entity siriushdl.dual_port_memory_1_0(dual_port_memory_1_0_arch)
        generic map(
          -- standard parameters
          g_data_width                => sched_ram_client_wr_data'length
          g_size                      => 2**g_num_streams_per_client_log,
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
          i_clkA                      => clk,
          i_resetA                    => '0',
          i_byte_write_enable_clkA    => (others=>'1'),
          i_write_enable_clkA         => sched_ram_client_wr_en,
          i_address_clkA              => sched_ram_client_addr,
          i_wr_data_clkA              => sched_ram_client_wr_data,
          o_rd_data_clkA              => open,

          -- Port B is Read only
          i_clkB                      => clk,
          i_resetB                    => '0',
          i_byte_write_enable_clkB    => (others=>'0'),
          i_write_enable_clkB         => '0',
          i_address_clkB              => poller_stream_rd_addr(g_num_streams_per_client_log-1 downto 0),
          i_wr_data_clkB              => (others=>'0'),
          o_rd_data_clkB              => poller_stream_rd_data(client)
        );
    end generate;

    p_shaper : process(clk)
      procedure reset is
      begin
      end procedure;
    begin
      if(clk'event and clk='1') then
        if(i_rst='1') then
          reset;
        else
          case(shaper_state) is
            when poll =>
              shaper_state <= poll;
        end if;
    end process; 
end architecture;