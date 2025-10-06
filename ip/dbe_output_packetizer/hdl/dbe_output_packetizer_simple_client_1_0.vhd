--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Faux client to generate queue updates on a particular cadence.
-- Used to simulate the buffering system and subband generator prior to completion
-- of entire system.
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

entity dbe_output_packetizer_simple_client_1_0 is
  generic(
    g_num_streams_log : natural
  );
  port(
    i_clk                        : in  std_logic;
    i_rst                        : in  std_logic;

    -------------------------
    -- Config/Status
    -------------------------
    i_enabled                    : in  std_logic;
    o_running                    : out std_logic;
    i_gen_mode                   : in  std_logic_vector(1 downto 0);
    i_gen_limit                  : in  unsigned(31 downto 0);
    i_gen_num_streams            : in  unsigned(g_num_streams_log-1 downto 0);
    i_start_stream_id            : in  unsigned(g_num_streams_log-1 downto 0);
    i_queue_update_cycles        : in  unsigned(7 downto 0);
    i_queue_update_bytes         : in  unsigned(15 downto 0);
    
    -------------------------
    -- Stream Queue Status Interface
    -------------------------
    o_client_req                 : out std_logic;
    o_client_stream_id           : out std_logic_vector(g_num_streams_log-1 downto 0);
    o_client_bytes_avail         : out unsigned(15 downto 0)
  );
end entity;

architecture rtl of dbe_output_packetizer_simple_client_1_0 is
  -------------------------
  -- Types
  -------------------------
  type t_client_state is (
    disabled,
    gen_streams
  );

  -------------------------
  -- Signals
  -------------------------
  signal enabled_d      : std_logic;
  signal client_state   : t_client_state;
  signal gen_cnt        : unsigned(i_gen_limit'range);
  signal cycle_cnt      : unsigned(i_queue_update_cycles'range);
  signal last_stream_id : unsigned(g_num_streams_log-1 downto 0);
  signal next_stream_id : unsigned(g_num_streams_log-1 downto 0);

begin

  -- Process Description:
  --  - Generates simultaneous client requests of specified size and cadence
  p_clients : process(i_clk)
    procedure reset is
    begin
      enabled_d            <= '0';
      client_state         <= disabled;
      o_running            <= '0';
      gen_cnt              <= (others=>'0');
      cycle_cnt            <= (others=>'0');
      last_stream_id       <= (others=>'0');
      next_stream_id       <= (others=>'0');
      o_client_req         <= '0';
      o_client_stream_id   <= (others=>'0');
      o_client_bytes_avail <= (others=>'0');
    end procedure;
  begin
    if(i_clk'event and i_clk='1') then
      if(i_rst='1') then
        reset;
      else

        enabled_d <= i_enabled;

        case(client_state) is
          when disabled =>
            o_running            <= '0';
            cycle_cnt            <= (others=>'0');
            gen_cnt              <= (others=>'0');
            next_stream_id       <= i_start_stream_id;
            o_client_req         <= '0';
            o_client_stream_id   <= (others=>'0');
            o_client_bytes_avail <= i_queue_update_bytes;
            last_stream_id       <= i_start_stream_id + i_gen_num_streams - 1;

            if(i_enabled='1' and enabled_d='0') then
              client_state <= gen_streams;
            end if;

          when gen_streams =>
            o_running    <= '1';
            cycle_cnt    <= cycle_cnt + 1; -- DEFAULT
            o_client_req <= '0'; -- DEFAULT
            if(i_enabled='0') then
              client_state <= disabled;
            else
              if(cycle_cnt = i_queue_update_cycles-1) then
                -- Time to generate a request
                cycle_cnt          <= (others=>'0');
                o_client_req       <= '1';
                o_client_stream_id <= std_logic_vector(next_stream_id);
                gen_cnt            <= gen_cnt + i_queue_update_bytes;
                if(next_stream_id=last_stream_id) then
                  -- End of streams produced by this client
                  -- Reset to starting stream ID
                  next_stream_id <= i_start_stream_id;
                else
                  next_stream_id <= next_stream_id + 1;
                end if;
                client_state <= gen_streams; -- DEFAULT
                if(i_gen_mode="10") then -- Byte-based fixed generation
                  if(gen_cnt+i_queue_update_bytes>=i_gen_limit) then
                    client_state <= disabled;
                  end if;
                end if;
              end if;
            end if;
        end case;
      end if;
    end if;
  end process;
  
end architecture;