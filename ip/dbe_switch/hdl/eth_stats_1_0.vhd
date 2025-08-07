--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Monitors the segmented bus to calculate stats such as:
--  - Packets
--  - Bytes
--
-- Has a generic to control width of counters. At 400G, large counters are required
-- to push out the min time to saturation to a reasonable value such that they can
-- be polled by software. The fastest saturation of counters occurs with larger
-- packets for the byte counter. With 9600-byte packets the byte counter would
-- saturate in:
--
--    36-bit counters -->  1.377 seconds
--    37-bit counters -->  2.754 seconds
--    38-bit counters -->  5.509 seconds
--    39-bit counters --> 11.018 seconds
--    40-bit counters --> 22.036 seconds
--    41-bit counters --> 44.072 seconds
--    42-bit counters --> 88.144 seconds
--    ...
--    54-bit counters --> ~100 hours
--
-- The width of the counters should ultimately be decided by the software implementation.
-- If the software cannot read the counters for all stats blocks within the given interval,
-- the counters will saturate and invalidate tests. Additional overheard is warranted as well
-- since software will need to do more than simply read counters.
--
-- Note on byte calculation: To simplify calculation of bytes, bytes are 
-- are not added on a per-packet basis. Instead, valid segments per word are identified
-- and added per valid cycle regardless of which packet contributed to the 
--   
--
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.seg_bus_package_common.all;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.f_sum_slv;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.unsigned_array;

entity eth_stats_1_0 is
  generic(
    g_include_pkts  : boolean;
    g_include_bytes : boolean;
    g_include_tod   : boolean;
    g_stats_bits    : natural;
    g_tod_bits      : natural
  );
  port(
    i_clk                   : in  std_logic;
    i_rst                   : in  std_logic;

    -- Control
    i_stats_req_clear       : in  std_logic;
    i_stats_req_sample      : in  std_logic;
    o_stats_req_done        : out std_logic;

    -- Source
    i_src_seg_bus_if        : in  seg_bus_if_record;
   
    -- TOD 
    i_tod                   : in  std_logic_vector(g_tod_bits-1 downto 0);

    -- Stats
    o_stats_pkts            : out unsigned(g_stats_bits-1 downto 0);
    o_stats_bytes           : out unsigned(g_stats_bits-1 downto 0);
    o_stats_tod_first       : out std_logic_vector(g_tod_bits-1 downto 0);
    o_stats_tod_last        : out std_logic_vector(g_tod_bits-1 downto 0)

  );
end entity eth_stats_1_0;

architecture rtl of eth_stats_1_0 is
  ---------------------------------------------------
  -- Types
  ---------------------------------------------------
  type t_stats_state is (
    idle,
    in_pkt
  );

  type t_op_state is (
    not_done,
    done
  );
  
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant c_seg_bus_width      : natural := i_src_seg_bus_if.data'length * i_src_seg_bus_if.data(0)'length;
  constant c_bytes_per_word     : natural := c_seg_bus_width/8;
  constant c_bytes_per_word_log : natural := f_log2_ceil(c_bytes_per_word);

  constant c_num_segs           : natural := i_src_seg_bus_if.data'length;
  constant c_num_segs_log       : natural := f_log2_ceil(c_num_segs);
  constant c_seg_width_bits     : natural := i_src_seg_bus_if.data(0)'length;
  constant c_bytes_per_seg      : natural := c_seg_width_bits/8;

  constant c_eop_empty_bits     : natural := i_src_seg_bus_if.eop_empty(0)'length;

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  -- Assigned in stage 0
  signal inframe_d            : std_logic_vector(c_num_segs-1 downto 0);
  signal sop                  : std_logic;
  signal eop                  : std_logic;
  signal lane_valid           : std_logic_vector(c_num_segs-1 downto 0);
  signal eop_empty_bytes      : unsigned(c_eop_empty_bits-1 downto 0);
  -- Assigned in stage 1
  signal sop_d                : std_logic;
  signal valid_bytes          : unsigned(c_bytes_per_word_log downto 0);
  -- Internal Stats
  signal stats_req_clear_d    : std_logic;
  signal first_pkt            : std_logic;
  signal stats_pkts           : unsigned(g_stats_bits-1 downto 0);
  signal stats_bytes          : unsigned(g_stats_bits-1 downto 0);
  signal stats_tod_first      : std_logic_vector(g_tod_bits-1 downto 0);
  signal stats_tod_last       : std_logic_vector(g_tod_bits-1 downto 0);
  -- External Stats
  signal stats_req_sample_d   : std_logic;
  signal op_state             : t_op_state;
begin

  -- Process Description:
  -- - Uses the egr_port attribute from classification to fwd the packet to the correct destination on a per-packet basis
  p_stats : process(i_clk)
    procedure reset is
    begin
      -- Stage 0
      inframe_d            <= (others=>'0');
      sop                  <= '0';
      eop                  <= '0';
      lane_valid           <= (others=>'0');
      eop_empty_bytes      <= (others=>'0');
      -- Stage 1
      sop_d                <= '0';
      valid_bytes          <= (others=>'0');
      -- Internal Stats
      stats_req_clear_d    <= '0';
      first_pkt            <= '0';
      stats_pkts           <= (others=>'0');
      stats_bytes          <= (others=>'0');
      stats_tod_first      <= (others=>'0');
      stats_tod_last       <= (others=>'0');
      -- External Stats
      stats_req_sample_d   <= '0';
      op_state             <= not_done;
      o_stats_req_done     <= '0';
      o_stats_pkts         <= (others=>'0');
      o_stats_bytes        <= (others=>'0');
      o_stats_tod_first    <= (others=>'0');
      o_stats_tod_last     <= (others=>'0');
    end procedure;
  begin
    if(i_clk'event and i_clk='1') then
      if(i_rst='1') then
        reset;
      else
        -----------------
        -- Stage 0
        -----------------
        inframe_d <= i_src_seg_bus_if.inframe;

        sop <= '0'; -- DEFAULT
        eop <= '0'; -- DEFAULT
        lane_valid <= (others=>'0'); -- DEFAULT
        eop_empty_bytes <= (others=>'0');
        if(i_src_seg_bus_if.valid='1') then
          -- Find which segment has the SOP
          for seg in c_num_segs-1 downto 0 loop
            lane_valid(seg) <= i_src_seg_bus_if.inframe(seg); -- Can be overriden by EOP below
            if(seg=c_num_segs-1) then
              -- If looking at most significant segment, need to check the last segment of the previous cycle to infer SOP/EOP
              if(i_src_seg_bus_if.inframe(seg)='1' and inframe_d(0)='0') then
                sop <= '1';
              end if;
            else
              if(i_src_seg_bus_if.inframe(seg)='1' and i_src_seg_bus_if.inframe(seg+1)='0') then
                sop <= '1';
              end if;
            end if;

            -- Find which segment has the SOP
            if(seg=c_num_segs-1) then
              -- If looking at most significant segment, need to check the last segment of the previous cycle to infer SOP/EOP
              if(i_src_seg_bus_if.inframe(seg)='0' and inframe_d(0)='1') then
                eop <= '1';
                eop_empty_bytes <= unsigned(i_src_seg_bus_if.eop_empty(seg));
                lane_valid(seg) <= '1';
              end if;
            else
              if(i_src_seg_bus_if.inframe(seg)='0' and i_src_seg_bus_if.inframe(seg+1)='1') then
                eop <= '1';
                eop_empty_bytes <= unsigned(i_src_seg_bus_if.eop_empty(seg));
                lane_valid(seg) <= '1';
              end if;
            end if;
          end loop;
        end if;

        -----------------
        -- Stage 1
        -----------------
        -- Align pkt count and bytes count
        sop_d <= sop;

        for num_valid_lanes in c_num_segs downto 0 loop
          if(f_sum_slv(lane_valid) = num_valid_lanes) then
            valid_bytes <= to_unsigned(c_bytes_per_seg*num_valid_lanes, valid_bytes'length) - eop_empty_bytes;
          end if;
        end loop;

        -----------------
        -- Internal Stats
        -----------------
        stats_req_clear_d <= i_stats_req_clear;

        if(g_include_pkts) then
          if(i_stats_req_clear='1' and stats_req_clear_d='0') then
            stats_pkts <= (others=>'0');
          elsif(sop_d='1') then
            stats_pkts <= stats_pkts + 1;
          end if;
        else
          stats_pkts <= (others=>'0');
        end if;

        if(g_include_bytes) then
          if(i_stats_req_clear='1' and stats_req_clear_d='0') then
            stats_bytes <= (others=>'0');
          else
            stats_bytes <= stats_bytes + valid_bytes;
          end if;
        else
          stats_bytes <= (others=>'0');
        end if;

        if(g_include_tod) then
          -- Sample the first pkt arrival
          if(i_stats_req_clear='1' and stats_req_clear_d='0') then
            first_pkt <= '0';
            stats_tod_first <= (others=>'0');
          elsif(sop_d='1' and first_pkt='0') then
            first_pkt <= '1';
            stats_tod_first <= i_tod;
          end if;

          if(i_stats_req_clear='1' and stats_req_clear_d='0') then
            stats_tod_last <= (others=>'0');
          elsif(sop_d='1') then
            stats_tod_last <= i_tod;
          end if;
        else
          stats_tod_first <= (others=>'0');
          stats_tod_last  <= (others=>'0');
        end if;

        -----------------
        -- External Stats
        -----------------
        stats_req_sample_d <= i_stats_req_sample;

        case(op_state) is
          when not_done =>
            o_stats_req_done <= '0';
            if(i_stats_req_clear='1' and stats_req_clear_d='0') or
              (i_stats_req_sample='1' and stats_req_sample_d='0') then
              op_state <= done;
            end if;
          when done =>
            o_stats_req_done <= '1';
            if(i_stats_req_clear='0' and stats_req_clear_d='1') or
              (i_stats_req_sample='0' and stats_req_sample_d='1') then
              op_state <= not_done;
            end if;
        end case;

        if(g_include_pkts) then
          if(i_stats_req_sample='1' and stats_req_sample_d='0') then
            o_stats_pkts <= stats_pkts;
          end if;
        else
          o_stats_pkts <= (others=>'0');
        end if;

        if(g_include_bytes) then
          if(i_stats_req_sample='1' and stats_req_sample_d='0') then
            o_stats_bytes <= stats_bytes;
          end if;
        else
          o_stats_bytes <= (others=>'0');
        end if;

        if(g_include_tod) then
          if(i_stats_req_sample='1' and stats_req_sample_d='0') then
            o_stats_tod_first <= stats_tod_first;
            o_stats_tod_last <= stats_tod_last;
          end if;
        else
          o_stats_tod_first <= (others=>'0');
          o_stats_tod_last  <= (others=>'0');
        end if;

      end if;
    end if;
  end process;

end architecture;