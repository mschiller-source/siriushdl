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
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_c_to_w;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_w_to_c;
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
    g_include_drops : boolean;
    g_stats_bits    : natural;
    g_drop_bits     : natural;
    g_tod_bits      : natural
  );
  port(
    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_aximm_clk             : in  std_logic;
    i_aximm_reset           : in  std_logic;

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    i_aximm_c_to_w          : in  t_axi_mm_lite32_c_to_w;
    o_aximm_w_to_c          : out t_axi_mm_lite32_w_to_c;

    -------------------------
    -- Ethernet Clock/Reset
    -------------------------
    i_eth_clk               : in  std_logic;
    i_eth_rst               : in  std_logic;

    -- Source
    i_src_seg_bus_if        : in  seg_bus_if_record;

    -- Drops
    i_drop_event            : in  std_logic;
    i_drop_cnt              : in  unsigned(g_drop_bits-1 downto 0);
   
    -- TOD 
    i_tod                   : in  std_logic_vector(g_tod_bits-1 downto 0)

  );
end entity eth_stats_1_0;

architecture rtl of eth_stats_1_0 is
  ---------------------------------------------------
  -- Functions
  ---------------------------------------------------
  function f_resize_slv(slv : std_logic_vector; size : natural) return std_logic_vector is
  begin
      return std_logic_vector(resize(unsigned(slv),size));
  end function;

  ---------------------------------------------------
  -- Types
  ---------------------------------------------------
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
  constant c_num_segs_log       : natural := f_log2_ceil(c_num_segs); -- @suppress "Unused declaration"
  constant c_seg_width_bits     : natural := i_src_seg_bus_if.data(0)'length;
  constant c_bytes_per_seg      : natural := c_seg_width_bits/8;

  constant c_eop_empty_bits     : natural := i_src_seg_bus_if.eop_empty(0)'length;

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  -- AXI clock domain
  signal stats_req_clear_axi        : std_logic;
  signal stats_req_sample_axi       : std_logic;
  signal stats_req_done_axi         : std_logic;
  signal stats_pkts_axi             : std_logic_vector(63 downto 0);
  signal stats_bytes_axi            : std_logic_vector(63 downto 0);
  signal stats_drops_axi            : std_logic_vector(63 downto 0);
  signal stats_tod_first_axi        : std_logic_vector(63 downto 0);
  signal stats_tod_last_axi         : std_logic_vector(63 downto 0);

  -- AXI to Eth crossing
  signal   stats_req_clear_eth      : std_logic;
  signal   stats_req_sample_eth     : std_logic;
  constant c_stats_req_clear_lsb    : natural := 0;
  constant c_stats_req_clear_msb    : natural := c_stats_req_clear_lsb; -- 1 bit
  constant c_stats_req_sample_lsb   : natural := c_stats_req_clear_msb + 1;
  constant c_stats_req_sample_msb   : natural := c_stats_req_sample_lsb; -- 1 bit
  constant c_regs_cc_axi_to_eth_slv_len : natural := c_stats_req_sample_msb + 1;
  signal   regs_cc_axi_to_eth_slv_axi   : std_logic_vector(c_regs_cc_axi_to_eth_slv_len-1 downto 0);
  signal   regs_cc_axi_to_eth_slv_eth   : std_logic_vector(c_regs_cc_axi_to_eth_slv_len-1 downto 0);
  signal   axi_to_eth_req               : std_logic;

  -- Eth to AXI crossing
  signal   stats_req_done_eth       : std_logic;
  signal   stats_pkts_eth           : unsigned(g_stats_bits-1 downto 0);
  signal   stats_bytes_eth          : unsigned(g_stats_bits-1 downto 0);
  signal   stats_drops_eth          : unsigned(g_stats_bits-1 downto 0);
  signal   stats_tod_first_eth      : std_logic_vector(g_tod_bits-1 downto 0);
  signal   stats_tod_last_eth       : std_logic_vector(g_tod_bits-1 downto 0);
  constant c_stats_req_done_lsb     : natural := 0;
  constant c_stats_req_done_msb     : natural := c_stats_req_done_lsb; -- 1 bit
  constant c_stats_pkts_lsb         : natural := c_stats_req_done_msb+1;
  constant c_stats_pkts_msb         : natural := c_stats_pkts_lsb + stats_pkts_eth'length-1;
  constant c_stats_bytes_lsb        : natural := c_stats_pkts_msb + 1;
  constant c_stats_bytes_msb        : natural := c_stats_bytes_lsb +stats_bytes_eth'length-1;
  constant c_stats_drops_lsb        : natural := c_stats_bytes_msb + 1;
  constant c_stats_drops_msb        : natural := c_stats_drops_lsb + stats_drops_eth'length-1;
  constant c_stats_tod_first_lsb    : natural := c_stats_drops_msb + 1;
  constant c_stats_tod_first_msb    : natural := c_stats_tod_first_lsb + stats_tod_first_eth'length-1;
  constant c_stats_tod_last_lsb     : natural := c_stats_tod_first_msb + 1;
  constant c_stats_tod_last_msb     : natural := c_stats_tod_last_lsb + stats_tod_last_eth'length-1;
  constant c_regs_cc_eth_to_axi_slv_len : natural := c_stats_tod_last_msb + 1;
  signal   regs_cc_eth_to_axi_slv_axi   : std_logic_vector(c_regs_cc_eth_to_axi_slv_len-1 downto 0);
  signal   regs_cc_eth_to_axi_slv_eth   : std_logic_vector(c_regs_cc_eth_to_axi_slv_len-1 downto 0);
  signal   eth_to_axi_req               : std_logic;

  -- Assigned in stage 0
  signal inframe_d            : std_logic_vector(c_num_segs-1 downto 0);
  signal sop                  : std_logic;
  signal eop                  : std_logic; -- @suppress "Signal eop is never read"
  signal lane_valid           : std_logic_vector(c_num_segs-1 downto 0);
  signal eop_empty_bytes      : unsigned(c_eop_empty_bits-1 downto 0);
  -- Assigned in stage 1
  signal sop_d                : std_logic;
  signal valid_bytes          : unsigned(c_bytes_per_word_log downto 0);
  -- Internal Stats
  signal stats_req_clear_d    : std_logic;
  signal first_pkt            : std_logic;
  signal int_stats_pkts       : unsigned(g_stats_bits-1 downto 0);
  signal int_stats_bytes      : unsigned(g_stats_bits-1 downto 0);
  signal int_stats_drops      : unsigned(g_stats_bits-1 downto 0);
  signal int_stats_tod_first  : std_logic_vector(g_tod_bits-1 downto 0);
  signal int_stats_tod_last   : std_logic_vector(g_tod_bits-1 downto 0);
  -- External Stats
  signal stats_req_sample_d   : std_logic;
  signal op_state             : t_op_state;

begin

  regs : entity siriushdl.eth_stats_cheby_1_0
    port map(
      aclk                               => i_aximm_clk,
      areset_n                           => not(i_aximm_reset),

      awvalid                            => i_aximm_c_to_w.awvalid,
      awaddr                             => std_logic_vector(i_aximm_c_to_w.awaddr(5 downto 2)),
      awprot                             => i_aximm_c_to_w.awprot,
      wvalid                             => i_aximm_c_to_w.wvalid,
      wdata                              => i_aximm_c_to_w.wdata ,
      wstrb                              => i_aximm_c_to_w.wstrb ,
      bready                             => i_aximm_c_to_w.bready,
      arvalid                            => i_aximm_c_to_w.arvalid,
      araddr                             => std_logic_vector(i_aximm_c_to_w.araddr(5 downto 2)),
      arprot                             => i_aximm_c_to_w.arprot,
      rready                             => i_aximm_c_to_w.rready,

      awready                            => o_aximm_w_to_c.awready,
      wready                             => o_aximm_w_to_c.wready,
      bvalid                             => o_aximm_w_to_c.bvalid,
      bresp                              => o_aximm_w_to_c.bresp ,
      arready                            => o_aximm_w_to_c.arready,
      rvalid                             => o_aximm_w_to_c.rvalid,
      rdata                              => o_aximm_w_to_c.rdata ,
      rresp                              => o_aximm_w_to_c.rresp ,

      -- REG eth_stats_ctrl
      eth_stats_ctrl_stats_req_clear_o       => stats_req_clear_axi,
      eth_stats_ctrl_stats_req_sample_o      => stats_req_sample_axi,

      -- REG eth_stats_status
      eth_stats_status_stats_req_done_i      => stats_req_done_axi,

      -- REG eth_stats_pkts_lo
      eth_stats_pkts_lo_i                    => stats_pkts_axi(31 downto 0),

      -- REG eth_stats_pkts_hi
      eth_stats_pkts_hi_i                    => stats_pkts_axi(63 downto 32),

      -- REG eth_stats_bytes_lo
      eth_stats_bytes_lo_i                   => stats_bytes_axi(31 downto 0),

      -- REG eth_stats_bytes_hi
      eth_stats_bytes_hi_i                   => stats_bytes_axi(63 downto 32),

      -- REG eth_stats_drops_lo
      eth_stats_drops_lo_i                   => stats_drops_axi(31 downto 0),

      -- REG eth_stats_drops_hi
      eth_stats_drops_hi_i                   => stats_drops_axi(63 downto 32),

      -- REG eth_stats_tod_first_lo
      eth_stats_tod_first_lo_i               => stats_tod_first_axi(31 downto 0),

      -- REG eth_stats_tod_first_hi
      eth_stats_tod_first_hi_i               => stats_tod_first_axi(63 downto 32),

      -- REG eth_stats_tod_last_lo
      eth_stats_tod_last_lo_i                => stats_tod_last_axi(31 downto 0),

      -- REG eth_stats_tod_last_hi
      eth_stats_tod_last_hi_i                => stats_tod_last_axi(63 downto 32)

    );

  -- AXI to Ethernet
  regs_cc_axi_to_eth_slv_axi(c_stats_req_clear_lsb)          <= stats_req_clear_axi;
  regs_cc_axi_to_eth_slv_axi(c_stats_req_sample_lsb)         <= stats_req_sample_axi;

  axi_to_eth_cc : entity siriushdl.cc_bus_ack_sync_1_0
    generic map(
      g_delay_valid_clkb_cycles     => 3,
      g_extra_pipe_regs             => 0,
      g_data_width                  => c_regs_cc_axi_to_eth_slv_len
    )
    port map(
      i_clkA                        => i_aximm_clk,
      i_reset_clkA                  => i_aximm_reset,
      i_data_clkA                   => regs_cc_axi_to_eth_slv_axi,
      i_data_valid_clkA             => axi_to_eth_req,
      o_data_ready_clkA             => axi_to_eth_req,
      o_data_ack_clkA               => open,

      i_clkB                        => i_eth_clk,
      i_reset_clkB                  => i_eth_rst,
      o_data                        => regs_cc_axi_to_eth_slv_eth,
      o_data_valid                  => open
    );

   stats_req_clear_eth  <= regs_cc_axi_to_eth_slv_eth(c_stats_req_clear_lsb);
   stats_req_sample_eth <= regs_cc_axi_to_eth_slv_eth(c_stats_req_sample_lsb);

   -- Ethernet to AXI
   regs_cc_eth_to_axi_slv_eth(c_stats_req_done_lsb)                               <= stats_req_done_eth;
   regs_cc_eth_to_axi_slv_eth(c_stats_pkts_msb downto c_stats_pkts_lsb)           <= std_logic_vector(stats_pkts_eth);
   regs_cc_eth_to_axi_slv_eth(c_stats_bytes_msb downto c_stats_bytes_lsb)         <= std_logic_vector(stats_bytes_eth);
   regs_cc_eth_to_axi_slv_eth(c_stats_drops_msb downto c_stats_drops_lsb)         <= std_logic_vector(stats_drops_eth);
   regs_cc_eth_to_axi_slv_eth(c_stats_tod_first_msb downto c_stats_tod_first_lsb) <= stats_tod_first_eth;
   regs_cc_eth_to_axi_slv_eth(c_stats_tod_last_msb downto c_stats_tod_last_lsb)   <= stats_tod_last_eth;

   eth_to_axi_cc : entity siriushdl.cc_bus_ack_sync_1_0
     generic map(
       g_delay_valid_clkb_cycles     => 3,
       g_extra_pipe_regs             => 0,
       g_data_width                  => c_regs_cc_eth_to_axi_slv_len
     )
     port map(
       i_clkA                        => i_eth_clk,
       i_reset_clkA                  => i_eth_rst,
       i_data_clkA                   => regs_cc_eth_to_axi_slv_eth,
       i_data_valid_clkA             => eth_to_axi_req,
       o_data_ready_clkA             => eth_to_axi_req,
       o_data_ack_clkA               => open,

       i_clkB                        => i_aximm_clk,
       i_reset_clkB                  => i_aximm_reset,
       o_data                        => regs_cc_eth_to_axi_slv_axi,
       o_data_valid                  => open
     );

   stats_req_done_axi  <= regs_cc_eth_to_axi_slv_axi(c_stats_req_done_lsb);
   stats_pkts_axi      <= f_resize_slv(regs_cc_eth_to_axi_slv_axi(c_stats_pkts_msb downto c_stats_pkts_lsb),stats_pkts_axi'length);
   stats_bytes_axi     <= f_resize_slv(regs_cc_eth_to_axi_slv_axi(c_stats_bytes_msb downto c_stats_bytes_lsb),stats_bytes_axi'length);
   stats_drops_axi     <= f_resize_slv(regs_cc_eth_to_axi_slv_axi(c_stats_drops_msb downto c_stats_drops_lsb),stats_drops_axi'length);
   stats_tod_first_axi <= f_resize_slv(regs_cc_eth_to_axi_slv_axi(c_stats_tod_first_msb downto c_stats_tod_first_lsb),stats_tod_first_axi'length);
   stats_tod_last_axi  <= f_resize_slv(regs_cc_eth_to_axi_slv_axi(c_stats_tod_last_msb downto c_stats_tod_last_lsb),stats_tod_last_axi'length);

  -- Process Description:
  -- - Uses the egr_port attribute from classification to fwd the packet to the correct destination on a per-packet basis
  p_stats : process(i_eth_clk)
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
      int_stats_pkts       <= (others=>'0');
      int_stats_bytes      <= (others=>'0');
      int_stats_drops      <= (others=>'0');
      int_stats_tod_first  <= (others=>'0');
      int_stats_tod_last   <= (others=>'0');
      -- External Stats
      stats_req_sample_d   <= '0';
      op_state             <= not_done;
      stats_req_done_eth   <= '0';
      stats_pkts_eth       <= (others=>'0');
      stats_bytes_eth      <= (others=>'0');
      stats_drops_eth      <= (others=>'0');
      stats_tod_first_eth  <= (others=>'0');
      stats_tod_last_eth   <= (others=>'0');
    end procedure;
  begin
    if(i_eth_clk'event and i_eth_clk='1') then
      if(i_eth_rst='1') then
        reset;
      else
        -----------------
        -- Stage 0
        -----------------
        sop <= '0'; -- DEFAULT
        eop <= '0'; -- DEFAULT
        lane_valid <= (others=>'0'); -- DEFAULT
        eop_empty_bytes <= (others=>'0');
        if(i_src_seg_bus_if.valid='1') then
          inframe_d <= i_src_seg_bus_if.inframe;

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

            -- Find which segment has the EOP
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
        stats_req_clear_d <= stats_req_clear_eth;

        if(g_include_pkts) then
          if(stats_req_clear_eth='1' and stats_req_clear_d='0') then
            int_stats_pkts <= (others=>'0');
          elsif(sop_d='1') then
            int_stats_pkts <= int_stats_pkts + 1;
          end if;
        else
          int_stats_pkts <= (others=>'0');
        end if;

        if(g_include_bytes) then
          if(stats_req_clear_eth='1' and stats_req_clear_d='0') then
            int_stats_bytes <= (others=>'0');
          else
            int_stats_bytes <= int_stats_bytes + valid_bytes;
          end if;
        else
          int_stats_bytes <= (others=>'0');
        end if;
        
        if(g_include_drops) then
          if(stats_req_clear_eth='1' and stats_req_clear_d='0') then
            int_stats_drops <= (others=>'0');
          elsif(i_drop_event='1') then
            int_stats_drops <= int_stats_drops + i_drop_cnt;
          end if;
        else
          int_stats_drops <= (others=>'0');
        end if;

        if(g_include_tod) then
          -- Sample the first pkt arrival
          if(stats_req_clear_eth='1' and stats_req_clear_d='0') then
            first_pkt <= '0';
            int_stats_tod_first <= (others=>'0');
          elsif(sop_d='1' and first_pkt='0') then
            first_pkt <= '1';
            int_stats_tod_first <= i_tod;
          end if;

          if(stats_req_clear_eth='1' and stats_req_clear_d='0') then
            int_stats_tod_last <= (others=>'0');
          elsif(sop_d='1') then
            int_stats_tod_last <= i_tod;
          end if;
        else
          int_stats_tod_first <= (others=>'0');
          int_stats_tod_last  <= (others=>'0');
        end if;

        -----------------
        -- External Stats
        -----------------
        stats_req_sample_d <= stats_req_sample_eth;

        case(op_state) is
          when not_done =>
            stats_req_done_eth <= '0';
            if(stats_req_clear_eth='1' and stats_req_clear_d='0') or
              (stats_req_sample_eth='1' and stats_req_sample_d='0') then
              op_state <= done;
            end if;
          when done =>
            stats_req_done_eth <= '1';
            if(stats_req_clear_eth='0' and stats_req_clear_d='1') or
              (stats_req_sample_eth='0' and stats_req_sample_d='1') then
              op_state <= not_done;
            end if;
        end case;

        if(g_include_pkts) then
          if(stats_req_sample_eth='1' and stats_req_sample_d='0') then
            stats_pkts_eth <= int_stats_pkts;
          end if;
        else
          stats_pkts_eth <= (others=>'0');
        end if;

        if(g_include_bytes) then
          if(stats_req_sample_eth='1' and stats_req_sample_d='0') then
            stats_bytes_eth <= int_stats_bytes;
          end if;
        else
          stats_bytes_eth <= (others=>'0');
        end if;

        if(g_include_drops) then
          if(stats_req_sample_eth='1' and stats_req_sample_d='0') then
            stats_drops_eth <= int_stats_drops;
          end if;
        else
          stats_drops_eth <= (others=>'0');
        end if;

        if(g_include_tod) then
          if(stats_req_sample_eth='1' and stats_req_sample_d='0') then
            stats_tod_first_eth <= int_stats_tod_first;
            stats_tod_last_eth <= int_stats_tod_last;
          end if;
        else
          stats_tod_first_eth <= (others=>'0');
          stats_tod_last_eth  <= (others=>'0');
        end if;

      end if;
    end if;
  end process;

end architecture;