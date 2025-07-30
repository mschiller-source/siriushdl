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
    g_num_clients         : natural;
    g_num_clients_log     : natural;
    g_num_streams_log     : natural;
    g_queue_update_cycles : natural;
    g_queue_update_bytes  : natural
  );
  port(
    i_clk                        : in  std_logic;
    i_rst                        : in  std_logic;

    -------------------------
    -- Config/Status
    -------------------------
    i_enabled                    : in  std_logic;

    -------------------------
    -- Stream Queue Status Interface
    -------------------------
    o_client_req                 : out std_logic_vector(g_num_clients-1 downto 0);
    o_client_stream_id           : out slv_array(g_num_clients-1 downto 0)(g_num_streams_log-1 downto 0);
    o_client_bytes_avail         : out unsigned_array(g_num_clients-1 downto 0)(15 downto 0)
  );
end entity;

architecture rtl of dbe_output_packetizer_simple_client_1_0 is
  -------------------------
  -- Types
  -------------------------
  type t_client_state is (
    idle,
    gen_streams
  );

  -------------------------
  -- Constants
  -------------------------
  constant c_queue_update_cycles_log : natural := f_log2_ceil(g_queue_update_cycles);
  constant c_streams_per_client      : natural := 2**(g_num_streams_log - g_num_clients_log);
  constant c_streams_per_client_log  : natural := f_log2_ceil(c_streams_per_client);

  -------------------------
  -- Signals
  -------------------------
  signal client_state   : t_client_state;
  signal cycle_cnt      : unsigned(c_queue_update_cycles_log downto 0);
  signal next_stream_id : unsigned_array(g_num_clients-1 downto 0)(g_num_streams_log-1 downto 0);
begin

  -- Process Description:
  --  - Generates simultaneous client requests of specified size and cadence
  p_clients : process(i_clk)
    procedure reset is
    begin
      client_state         <= idle;
      cycle_cnt            <= (others=>'0');
      next_stream_id       <= (others=>(others=>'0'));
      o_client_req         <= (others=>'0');
      o_client_stream_id   <= (others=>(others=>'0'));
      o_client_bytes_avail <= (others=>to_unsigned(g_queue_update_bytes,o_client_bytes_avail(0)'length));
    end procedure;
  begin
    if(i_clk'event and i_clk='1') then
      if(i_rst='1') then
        reset;
      else
        case(client_state) is
          when idle =>
            cycle_cnt            <= (others=>'0');
            for client in g_num_clients-1 downto 0 loop
              next_stream_id(client) <= to_unsigned(client*c_streams_per_client,next_stream_id(client)'length);
            end loop;
            o_client_req         <= (others=>'0');
            o_client_stream_id   <= (others=>(others=>'0'));
            o_client_bytes_avail <= (others=>to_unsigned(g_queue_update_bytes,o_client_bytes_avail(0)'length));

            if(i_enabled='1') then
              client_state <= gen_streams;
            end if;

          when gen_streams =>
            cycle_cnt            <= cycle_cnt + 1; -- DEFAULT
            o_client_req         <= (others=>'0'); -- DEFAULT
            o_client_stream_id   <= (others=>(others=>'0')); -- DEFAULT
            o_client_bytes_avail <= (others=>to_unsigned(g_queue_update_bytes,o_client_bytes_avail(0)'length));
            if(i_enabled='0') then
              client_state <= idle;
            else
              if(cycle_cnt = to_unsigned(g_queue_update_cycles, cycle_cnt'length)) then
                -- Time to generate a request
                cycle_cnt          <= (others=>'0');
                o_client_req       <= (others=>'1');
                for client in g_num_clients-1 downto 0 loop
                  o_client_stream_id(client) <= std_logic_vector(next_stream_id(client));
                  if(next_stream_id(client)=to_unsigned((client+1)*c_streams_per_client-1,next_stream_id(client)'length)) then
                    -- End of streams produced by this client
                    -- Reset to starting stream ID
                    next_stream_id(client) <= to_unsigned(client*c_streams_per_client,next_stream_id(client)'length);
                  else
                    next_stream_id(client) <= next_stream_id(client) + 1;
                  end if;
                end loop;
              end if;
            end if;
        end case;
      end if;
    end if;
  end process;
  
end architecture;