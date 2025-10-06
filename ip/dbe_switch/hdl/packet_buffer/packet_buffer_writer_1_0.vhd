--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Manages write side of the packet buffer.
-- See comments in packet_buffer.vhd for more details.
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  
library siriushdl;
  use siriushdl.pkg_sirius_def.f_div_ceil;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.f_sum_slv;
  use siriushdl.pkg_sirius_def.integer_array;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.slv_array_pipe;
  use siriushdl.pkg_sirius_def.unsigned_array;

library siriushdl;
  use siriushdl.seg_bus_package_common.all;

entity packet_buffer_writer_1_0 is
  generic (
    arst0_srst1              : std_logic;
    rst_act_lvl              : std_logic;
    seg_bus_width            : natural;
    num_segs                 : natural;
    pkt_ram_depth_log        : natural;
    max_frame_size_bytes     : natural
  );
  port (
    ----------------------------
    -- System Interface
    ----------------------------
    wr_clk               : in  std_logic;
    wr_arst              : in  std_logic;
    wr_srst              : in  std_logic;
    
    -- Wr Segmented Bus
    wr_ready             : out std_logic;
    wr_seg_bus_if        : in  seg_bus_if_record;
    wr_pkt_abort         : in  std_logic_vector(num_segs-1 downto 0);

    -- Wr Status
    wr_buf_depth         : out std_logic_vector(pkt_ram_depth_log-1 downto 0);
    wr_drop_event        : out std_logic;
    wr_drop_cnt          : out std_logic_vector(1 downto 0);
    wr_sop_err           : out std_logic;
    wr_overflow          : out std_logic;

    ----------------------------
    -- Pkt RAM Write Interface
    ----------------------------
    pkt_ram_wr_en        : out std_logic_vector(num_segs-1 downto 0);
    pkt_ram_wr_addr      : out slv_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0);
    pkt_ram_wr_data      : out slv_array(num_segs-1 downto 0)(seg_bus_width/num_segs-1 downto 0);
    pkt_ram_rd_addr_min  : in  std_logic_vector(pkt_ram_depth_log-1 downto 0);

    ----------------------------
    -- Meta FIFO Write Interface
    ----------------------------
    meta_fifo_wr_en       : out std_logic;
    meta_fifo_pkt_abort   : out std_logic;
    meta_fifo_pkt_blen    : out std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0)

  );
end entity;

architecture rtl of packet_buffer_writer_1_0 is

  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant num_segs_log             : natural := f_log2_ceil(num_segs);
  constant seg_width_bits           : natural := seg_bus_width/num_segs;
  constant seg_width_bytes          : natural := seg_width_bits/8;
  constant seg_to_bytes_bits        : natural := f_log2_ceil(seg_width_bytes);
  --constant max_frame_size_bytes_log : natural := f_log2_ceil(max_frame_size_bytes);

  -- +1 to make sure there are enough bits to actually represent the number
  -- E.g. Representing 8 takes 4 bits but f_log2_ceil(8) = 3
  constant eop_empty_bits  : natural := f_log2_ceil((seg_width_bytes-1)+1);

  constant max_frame_size_segs     : natural := f_div_ceil(max_frame_size_bytes,seg_width_bytes);
  constant max_frame_size_segs_log : natural := f_log2_ceil(max_frame_size_segs);
  
  constant max_frame_size_words    : natural := f_div_ceil(max_frame_size_bytes*8,seg_bus_width);

  constant wr_pipe_lat : natural := 4;
  constant guard_band  : natural := 10;

  ---------------------------------------------------
  -- Types
  ---------------------------------------------------
  type wr_state_t is (
    idle,
    in_packet
  );

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  signal wr_seg_bus_if_ctrl               : seg_bus_if_ctrl_record(
                                             inframe(num_segs-1 downto 0),
                                             eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                            );
  -- signals with _pipe are available at any pipeline stage except the one it is assigned in
  -- signals without _pipe are only available in the next state
  -- Assigned in Stage 0
  signal wr_seg_bus_if_data_pipe          : slv_array_pipe(wr_pipe_lat downto 1)(num_segs-1 downto 0)(seg_width_bits-1 downto 0);
  signal wr_seg_bus_if_ctrl_pipe          : seg_bus_if_ctrl_record_array(wr_pipe_lat downto 1)(
                                              inframe(num_segs-1 downto 0),
                                              eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                            );
  signal last_valid_inframe               : std_logic_vector(num_segs-1 downto 0);
  signal wr_pkt_abort_pipe                : slv_array(wr_pipe_lat downto 1)(num_segs-1 downto 0);
  signal wr_seg_bus_sop_pipe              : slv_array(wr_pipe_lat downto 1)(num_segs-1 downto 0);
  signal wr_seg_bus_eop_pipe              : slv_array(wr_pipe_lat downto 1)(num_segs-1 downto 0);
  signal wr_seg_bus_sop_any_pipe          : std_logic_vector(wr_pipe_lat downto 1);
  signal wr_seg_bus_eop_any_pipe          : std_logic_vector(wr_pipe_lat downto 1);
  signal wr_ready_i                       : std_logic;

  -- Assigned in Stage 1
  signal wr_ready_i_d1                    : std_logic;
  signal wr_ready_i_d2                    : std_logic;
  signal any_abort_pipe                   : std_logic_vector(wr_pipe_lat downto 1);
  signal abort_on_or_before_eop           : std_logic;
  signal abort_on_or_after_sop            : std_logic; -- @suppress "Signal abort_on_or_after_sop is never read"
  signal sop_abort_seg_en_mask            : std_logic_vector(num_segs-1 downto 0); -- @suppress "Signal sop_abort_seg_en_mask is never read"
  signal eop_after_sop                    : std_logic;
  signal sop_loc                          : unsigned(num_segs_log-1 downto 0);
  signal sop_loc_reg                      : unsigned(num_segs_log-1 downto 0); -- @suppress "Signal sop_loc_reg is never read"
  --signal eop_loc                          : unsigned(num_segs_log-1 downto 0);
  signal sop_word                         : std_logic_vector(num_segs-1 downto 0);
  signal next_sop_word                    : std_logic_vector(num_segs-1 downto 0);
  signal eop_sum_pipe                     : unsigned_array(wr_pipe_lat downto 2)(num_segs_log downto 0);
  signal sop_last_valid_s1                : std_logic_vector(num_segs-1 downto 0);

  -- Assigned in Stage 2
  signal wr_state                         : wr_state_t;
  signal wr_dest                          : unsigned_array(num_segs-1 downto 0)(num_segs_log-1 downto 0);
  signal seg_cnt                          : unsigned(max_frame_size_segs_log downto 0);
  signal eop_seg_cnt                      : unsigned(max_frame_size_segs_log downto 0);
  signal wr_offset                        : unsigned(num_segs_log-1 downto 0);
  signal seg_en                           : std_logic_vector(num_segs-1 downto 0);
  signal reset_addrs_pipe                 : std_logic_vector(wr_pipe_lat downto 2);
  signal any_abort_reg                    : std_logic;
  signal abort_req                        : std_logic;

  -- Assigned in Stage 3
  --signal pkt_blen                         : std_logic_vector(max_frame_size_bytes_log downto 0);
  signal wr_seg_bus_if_rotated_data       : slv_array(num_segs-1 downto 0)(seg_bus_width/num_segs-1 downto 0);
  signal wr_seg_bus_if_rotated_inframe    : std_logic_vector(num_segs-1 downto 0);

  -- Assigned in Stage 4
  signal pkt_ram_wr_en_i                  : std_logic_vector(num_segs-1 downto 0);
  signal pkt_ram_wr_data_i                : slv_array(num_segs-1 downto 0)(seg_bus_width/num_segs-1 downto 0);
  signal current_pkt_ram_wr_addr          : unsigned_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0);
  signal next_pkt_ram_wr_addr             : unsigned_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0);
  signal tail_pkt_ram_wr_addr             : unsigned_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0);
  signal wr_buf_depth_i                   : unsigned(pkt_ram_depth_log-1 downto 0);

begin

  wr_seg_bus_if_ctrl.valid     <= wr_seg_bus_if.valid;
  wr_seg_bus_if_ctrl.inframe   <= wr_seg_bus_if.inframe;
  wr_seg_bus_if_ctrl.eop_empty <= wr_seg_bus_if.eop_empty;

  p_wr : process(wr_clk, wr_arst)
    procedure reset is
    begin
      -- Stage 0
      for stage in 1 to wr_pipe_lat loop
        wr_seg_bus_if_ctrl_pipe(stage).valid     <= '0';
        wr_seg_bus_if_ctrl_pipe(stage).inframe   <= (others=>'0');
        wr_seg_bus_if_ctrl_pipe(stage).eop_empty <= (others=>(others=>'0'));
      end loop;
      last_valid_inframe             <= (others=>'0');
      wr_pkt_abort_pipe              <= (others=>(others=>'0'));
      wr_seg_bus_sop_pipe            <= (others=>(others=>'0'));
      wr_seg_bus_eop_pipe            <= (others=>(others=>'0'));
      wr_seg_bus_sop_any_pipe        <= (others=>'0');
      wr_seg_bus_eop_any_pipe        <= (others=>'0');
      wr_ready_i                     <= '0';
      -- Stage 1
      wr_ready_i_d1                  <= '0';
      wr_ready_i_d2                  <= '0';
      wr_overflow                    <= '0';
      wr_sop_err                     <= '0';
      any_abort_pipe                 <= (others=>'0');
      abort_on_or_before_eop         <= '0';
      abort_on_or_after_sop          <= '0';
      sop_abort_seg_en_mask          <= (others=>'0');
      eop_after_sop                  <= '0';
      sop_loc                        <= (others=>'0');
      sop_loc_reg                    <= (others=>'0');
      sop_word                       <= (others=>'0');
      next_sop_word                  <= (others=>'0');
      sop_last_valid_s1              <= (others=>'0');
      -- Stage 2
      wr_state                       <= idle;
      wr_dest                        <= (others=>(others=>'0'));
      seg_cnt                        <= (others=>'0');
      eop_seg_cnt                    <= (others=>'0');
      wr_offset                      <= (others=>'0');
      seg_en                         <= (others=>'0');
      reset_addrs_pipe               <= (others=>'0');
      wr_drop_event                  <= '0';
      wr_drop_cnt                    <= "00";
      any_abort_reg                  <= '0';
      abort_req                      <= '0';
      -- Stage 3
      meta_fifo_wr_en                <= '0';
      meta_fifo_pkt_abort            <= '0';
      meta_fifo_pkt_blen             <= (others=>'0');
      wr_seg_bus_if_rotated_inframe  <= (others=>'0');
      -- Stage 4
      pkt_ram_wr_en_i                <= (others=>'0');
      current_pkt_ram_wr_addr        <= (others=>(others=>'1'));
      next_pkt_ram_wr_addr           <= (others=>(others=>'0'));
      tail_pkt_ram_wr_addr           <= (others=>(others=>'0'));
      wr_buf_depth_i                 <= (others=>'0');
    end procedure;
  begin
    if(arst0_srst1='0' and wr_arst=rst_act_lvl) then -- Async reset
      reset;
    elsif(wr_clk'event and wr_clk='1') then
      if(arst0_srst1='1' and wr_srst=rst_act_lvl) then -- Sync reset
        reset;
      else
        ------------------------------
        -- Pipelines
        ------------------------------
        -- Assigned in Stage 0
        wr_seg_bus_if_ctrl_pipe(wr_pipe_lat downto 1) <= wr_seg_bus_if_ctrl_pipe(wr_pipe_lat-1 downto 1) & wr_seg_bus_if_ctrl;
        wr_pkt_abort_pipe(wr_pipe_lat downto 2) <= wr_pkt_abort_pipe(wr_pipe_lat-1 downto 1);
        any_abort_pipe(wr_pipe_lat downto 2) <= any_abort_pipe(wr_pipe_lat-1 downto 1);
        wr_seg_bus_sop_pipe(wr_pipe_lat downto 2) <= wr_seg_bus_sop_pipe(wr_pipe_lat-1 downto 1);
        wr_seg_bus_eop_pipe(wr_pipe_lat downto 2) <= wr_seg_bus_eop_pipe(wr_pipe_lat-1 downto 1);
        wr_seg_bus_sop_any_pipe(wr_pipe_lat downto 2) <= wr_seg_bus_sop_any_pipe(wr_pipe_lat-1 downto 1);
        wr_seg_bus_eop_any_pipe(wr_pipe_lat downto 2) <= wr_seg_bus_eop_any_pipe(wr_pipe_lat-1 downto 1);
        -- Assigned in Stage 1
        eop_sum_pipe(wr_pipe_lat downto 3) <= eop_sum_pipe(wr_pipe_lat-1 downto 2);
        -- Assigned in Stage 2
        reset_addrs_pipe(wr_pipe_lat downto 4) <= reset_addrs_pipe(wr_pipe_lat-1 downto 3);

        ------------------------------
        -- Stage 0
        ------------------------------
        -- Generate SOP/EOP locations for the segments
        wr_seg_bus_sop_pipe(1)     <= (others=>'0'); -- DEFAULT
        wr_seg_bus_sop_any_pipe(1) <= '0'; -- DEFAULT
        wr_seg_bus_eop_pipe(1)     <= (others=>'0'); -- DEFAULT
        wr_seg_bus_eop_any_pipe(1) <= '0'; -- DEFAULT
        any_abort_pipe(1)          <= '0'; -- DEFAULT
        wr_pkt_abort_pipe(1)       <= (others=>'0'); -- DEFAULT
        for seg in 0 to num_segs-1 loop
          if(wr_seg_bus_if.valid='1') then
            last_valid_inframe <= wr_seg_bus_if.inframe;
            if(seg=num_segs-1) then
              -- If looking at the most significant segment, need to check the last segment of the previous cycle to infer SOP/EOP
              -- SOP segments
              if(wr_seg_bus_if.inframe(seg)='1' and last_valid_inframe(0)='0') then
                wr_seg_bus_sop_pipe(1)(seg) <= '1';
                wr_seg_bus_sop_any_pipe(1)  <= '1';
              end if;
              -- EOP segments
              if(wr_seg_bus_if.inframe(seg)='0' and last_valid_inframe(0)='1') then
                wr_seg_bus_eop_pipe(1)(seg) <= '1';
                wr_seg_bus_eop_any_pipe(1)  <= '1';
              end if;
            else
              -- SOP segments
              if(wr_seg_bus_if.inframe(seg)='1' and wr_seg_bus_if.inframe(seg+1)='0') then
                wr_seg_bus_sop_pipe(1)(seg) <= '1';
                wr_seg_bus_sop_any_pipe(1)  <= '1';
              end if;
              -- EOP segments
              if(wr_seg_bus_if.inframe(seg)='0' and wr_seg_bus_if.inframe(seg+1)='1') then
                wr_seg_bus_eop_pipe(1)(seg) <= '1';
                wr_seg_bus_eop_any_pipe(1)  <= '1';
              end if;
            end if;
          end if;

          wr_ready_i <= '0'; -- DEFAULT

          if(wr_buf_depth_i<2**pkt_ram_depth_log-max_frame_size_words-wr_pipe_lat-guard_band) then
            wr_ready_i <= '1';
          end if;

          if(wr_pkt_abort(seg)='1') then -- Client aborted the packet
            any_abort_pipe(1) <= '1';
            wr_pkt_abort_pipe(1)(seg) <= '1';
          end if;
        end loop;

        ------------------------------
        -- Stage 1
        ------------------------------
        wr_overflow <= '0'; -- DEFAULT
        if(wr_seg_bus_if_ctrl_pipe(1).valid='1') then
          if(wr_ready_i_d2='0' and wr_seg_bus_sop_any_pipe(1)='1') then
            assert (false) report "packet_buffer_writer.vhd: Overflow! Wrote to buffer with wr_ready deasserted." severity failure;
            wr_overflow <= '1';
          end if;
        end if;

        wr_ready_i_d1 <= wr_ready_i;
        wr_ready_i_d2 <= wr_ready_i_d1;
        -- Several components in this block need an enable for each lane
        -- For the purposes of these enables, a modified inframe can be used
        -- Update wr_seg_bus_if_ctrl_pipe(2) to assert inframe='1' for the EOP segments too
        -- We now have SOP/EOP markers so no loss of frame delineation
        for seg in num_segs-1 downto 0 loop
          wr_seg_bus_if_ctrl_pipe(2).inframe(seg) <= wr_seg_bus_if_ctrl_pipe(1).inframe(seg) or wr_seg_bus_eop_pipe(1)(seg);
        end loop;

        if(wr_seg_bus_if_ctrl_pipe(1).valid='1') then
          -- Error checking
          if(f_sum_slv(wr_seg_bus_sop_pipe(1))>1) then
            assert (false) report "packet_buffer.vhd: more than 1 SOP per clock cycle not supported" severity failure;
            wr_sop_err <= '1';
          else
            wr_sop_err <= '0';
          end if;

          -- Used to assess if the first of two active packets on a given clock cycle was aborted
          -- Can distinguish an error strictly from wr_pkt_abort signal if there is only one packet active on a given clock cycle
          abort_on_or_before_eop <= '0'; -- DEFAULT
          for seg in num_segs-1 downto 0  loop
            if(wr_seg_bus_eop_pipe(1)(seg)='1' and or(wr_pkt_abort_pipe(1)(num_segs-1 downto seg))='1') then
              abort_on_or_before_eop <='1';
            end if;
          end loop;

          -- Used to assess if the second of two active packets on a given clock cycle was aborted
          -- Can distinguish an error strictly from wr_pkt_abort signal if there is only one packet active on a given clock cycle
          abort_on_or_after_sop <= '0'; -- DEFAULT
          sop_abort_seg_en_mask <= (others=>'0');
          for seg in num_segs-1 downto 0  loop
            if(wr_seg_bus_sop_pipe(1)(seg)='1' and or(wr_pkt_abort_pipe(1)(seg downto 0))='1') then
              abort_on_or_after_sop <='1';
              sop_abort_seg_en_mask(seg downto 0) <= (others=>'1');
            end if;
          end loop;

          -- Find out if there is an EOP after an SOP (on the same clock cycle)
          -- Note: Can't have an EOP after the SOP if the SOP is on the very last segment
          -- This is used later to find out if a packet is completed in one cycle
          eop_after_sop<='0'; -- DEFAULT
          for seg in num_segs-1 downto 1 loop
            if(wr_seg_bus_sop_pipe(1)(seg)='1' and or(wr_seg_bus_eop_pipe(1)(seg-1 downto 0))='1') then
              eop_after_sop<='1';
            end if;
          end loop;

          sop_loc <= (others=>'0'); -- DEFAULT
          for seg in num_segs-1 downto 0 loop
            if(wr_seg_bus_sop_pipe(1)(seg)='1') then
              sop_loc <= to_unsigned(seg,sop_loc'length);
            end if;
          end loop;

          -- Used to determine when to pick up new wr_dest
          -- 1. sop_word is used to handle setting wr_dest when there is SOP in isolation
          -- 2. next_sop_word only covers the very first portion of the SOP word of a packet after an EOP on the same cycle
          --    sop_word takes over for the second portion of the word
          -- Note: next_sop_word gets priority in wr_dest assignment

          -- Handle the first/second part of the SOP word
          -- No need to maintain next_sop_word since it is safe to assign it as sop_word now
          sop_last_valid_s1 <= wr_seg_bus_sop_pipe(1);
          sop_word      <= (others=>'0'); -- DEFAULT
          for seg in num_segs-1 downto 0 loop
            if(sop_last_valid_s1(seg)='1') then
              sop_word(num_segs-1 downto seg+1) <= (num_segs-1 downto seg+1 => '1');
            elsif(wr_seg_bus_sop_pipe(1)(seg)='1') then
              sop_word(seg downto 0) <= (seg downto 0 => '1');
            end if;
          end loop;

          -- Handle the initial part of the SOP word after an EOP
          -- Only need to look downto to segment 1 since an EOP on segment 0 means that a second packet can't start (hence next_sop_word is 0's)
          next_sop_word <= (others=>'0'); -- DEFAULT
          for seg in num_segs-1 downto 1 loop
            if(wr_seg_bus_eop_pipe(1)(seg)='1' and or(wr_seg_bus_sop_pipe(1)(seg-1 downto 0))='1') then
              -- SOP after an EOP
              next_sop_word(seg-1 downto 0) <= (seg-1 downto 0 => '1');
            end if;
          end loop;

          eop_sum_pipe(2) <= (others=>'0'); -- DEFAULT
          for seg in num_segs-1 downto 0 loop
            if(wr_seg_bus_eop_pipe(1)(seg)='1') then
              eop_sum_pipe(2) <= to_unsigned(num_segs-seg,eop_sum_pipe(2)'length);
            end if;
          end loop;

        end if;

        ------------------------------
        -- Stage 2
        ------------------------------
        case(wr_state) is
          when idle =>
            -- Don't need to reset addresses/abort metadata for aborts from idle since the packet never starts
            reset_addrs_pipe(3) <= '0';
            abort_req <= '0';

            for src_seg in num_segs-1 downto 0 loop
              -- Only update the wr_dest on the SOP word of the current packet
              -- There could be offsets still in use from the previous packet
              if(sop_word(src_seg)='1') then
                -- For each "source" segment of the wr_seg_bus_if, generate destination segment indices.
                -- The contents of wr_dest(src_seg) refers to which segment of the pkt_ram the src_seg needs to be written to
                -- For example if wr_dest(13)=3, wr_seg_bus_if.data(13) should be applied to the pkt RAM segment 3
                wr_dest(src_seg) <= src_seg + (num_segs-1-wr_offset-sop_loc);
              end if;
            end loop;

            wr_drop_event <= '0'; -- DEFAULT
            wr_drop_cnt   <= "00"; -- DEFAULT
            seg_en <= (others=>'0'); -- DEFAULT
            any_abort_reg <= '0'; -- DEFAULT
            if(wr_seg_bus_if_ctrl_pipe(2).valid='1') then
              --if(abort_on_or_after_sop='1') then
              --  -- Possible to safely drop this packet without actually committing it to the buffer
              --  wr_drop_event <= '1';
              --  wr_drop_cnt   <= "01";
              if(wr_seg_bus_sop_any_pipe(2)='1') then
                -- Any abort is associated with the packet
                if(any_abort_pipe(2)='1') then
                  any_abort_reg <= '1';
                end if;
                if(eop_after_sop='1') then
                  -- EOP after an SOP on the same cycle means a packet finished in one clock cycle
                  seg_en <= wr_seg_bus_if_ctrl_pipe(2).inframe;
                  wr_offset <= wr_offset + to_unsigned(f_sum_slv(wr_seg_bus_if_ctrl_pipe(2).inframe),wr_offset'length);
                  -- Don't leave idle
                else
                  -- Packet starting that wasn't aborted on the SOP word
                  wr_state <= in_packet;
                  sop_loc_reg <= sop_loc;
                  seg_en <= wr_seg_bus_if_ctrl_pipe(2).inframe;
                  wr_offset <= wr_offset + to_unsigned(f_sum_slv(wr_seg_bus_if_ctrl_pipe(2).inframe),wr_offset'length);
                  for seg in num_segs-1 downto 0 loop
                    if(wr_seg_bus_sop_pipe(2)(seg)='1') then
                      seg_cnt   <= to_unsigned(f_sum_slv(wr_seg_bus_if_ctrl_pipe(2).inframe(seg downto 0)),seg_cnt'length);
                    end if;
                  end loop;
                end if;
              end if;
            end if;

          when in_packet =>
            abort_req <= '0'; -- DEFAULT
            reset_addrs_pipe(3) <= '0'; -- DEFAULT
            wr_drop_event <= '0'; -- DEFAULT
            wr_drop_cnt <= "00"; -- DEFAULT
            seg_en <= (others=> '0'); -- DEFAULT
            if(wr_seg_bus_if_ctrl_pipe(2).valid='1') then
              -- Update any remaining segments of the SOP word
              for src_seg in num_segs-1 downto 0 loop
                -- Only update the wr_dest on the SOP word of the current packet
                -- or the wr_dest segments of the next packet
                -- For each "source" segment of the wr_seg_bus_if, generate destination segment indices.
                -- The contents of wr_dest(src_seg) refers to which segment of the pkt_ram the src_seg needs to be written to
                -- For example if wr_dest(13)=3, wr_seg_bus_if.data(13) should be applied to the pkt RAM segment 3
                if(next_sop_word(src_seg)='1') then
                  wr_dest(src_seg) <= src_seg + (num_segs-1-(wr_offset+eop_sum_pipe(2)(num_segs_log-1 downto 0))-sop_loc);
                elsif(sop_word(src_seg)='1') then
                  -- No longer need to consider sop_loc since the most significant segment is always num_segs-1 until the end of the packet
                  wr_dest(src_seg) <= src_seg - wr_offset;
                end if;
              end loop;

              seg_cnt <= seg_cnt + to_unsigned(num_segs,seg_cnt'length); -- DEFAULT
              seg_en <= wr_seg_bus_if_ctrl_pipe(2).inframe; -- DEFAULT
              if(wr_seg_bus_eop_any_pipe(2)='1') then
                -- The current packet was EOP'd without error (since any_abort_pipe(2)='0')
                eop_seg_cnt <= seg_cnt + resize(eop_sum_pipe(2),eop_seg_cnt'length);
                wr_offset <= wr_offset + to_unsigned(f_sum_slv(wr_seg_bus_if_ctrl_pipe(2).inframe),wr_offset'length);

                -- Request that an abort signal be written to the metadata FIFO
                -- Only request an abort for the packet ending here
                -- If the new packet is aborted as well, the sop_abort_seg_en_mask + returning to idle takes care of it
                any_abort_reg <= '0'; -- Clear out any_abort_reg in case we return to in_packet
                if(any_abort_reg='1' or abort_on_or_before_eop='1') then
                  abort_req <= '1';
                  wr_drop_event <= '1';
                  wr_drop_cnt <= "01";
                end if;

                -- Find out how many drops (if any)
                --if((any_abort_reg='1' or abort_on_or_before_eop='1') and abort_on_or_after_sop='1') then
                --  -- Previous packet aborted and newly starting packt abort
                --  wr_drop_event <= '1';
                --  wr_drop_cnt <= "10";
                --elsif((any_abort_reg='1' or abort_on_or_before_eop='1') or abort_on_or_after_sop='1') then
                --  -- Either previous packet aborted or newly starting packt abort (but not both)
                --  wr_drop_event <= '1';
                --  wr_drop_cnt <= "01";
                --end if;

                --if(abort_on_or_after_sop='1') then
                --  -- Possible to safely drop this packet without actually committing it to the buffer
                --  -- Mask off the inframes from the packet being aborted
                --  -- No need to update abort_req since going back to idle
                --  seg_en   <= wr_seg_bus_if_ctrl_pipe(2).inframe and not sop_abort_seg_en_mask;
                --  wr_state <= idle;
                if(wr_seg_bus_sop_any_pipe(2)='1') then
                  -- The SOP is from the next packet
                  -- Replicate idle state logic here
                  if(eop_after_sop='1') then
                    -- EOP after an SOP on the same cycle means a packet finished in one clock cycle
                    assert (false) report "packet_buffer.vhd: 2 EOPs per clock not allowed" severity failure;
                  else
                    wr_state <= in_packet;
                    sop_loc_reg <= sop_loc;
                    for seg in num_segs-1 downto 0 loop
                      if(wr_seg_bus_sop_pipe(2)(seg)='1') then
                        seg_cnt   <= to_unsigned(f_sum_slv(wr_seg_bus_if_ctrl_pipe(2).inframe(seg downto 0)),seg_cnt'length);
                      end if;
                    end loop;
                  end if;
                else
                  -- EOP without additional SOP (return to idle)
                  wr_state <= idle;
                end if;
              else
                -- In the middle of a packet, any abort is associated with the packet
                if(any_abort_pipe(2)='1') then
                  any_abort_reg <= '1';
                end if;
              end if;
            end if;
        end case;

        ------------------------------
        -- Stage 3
        ------------------------------
        -- Find which of the destination segments 
        wr_seg_bus_if_rotated_inframe <= (others=>'0');
        for dest_seg in num_segs-1 downto 0 loop
          for src_seg in num_segs-1 downto 0 loop
            if(seg_en(src_seg)='1' and wr_dest(src_seg)=to_unsigned(dest_seg,num_segs_log)) then
              wr_seg_bus_if_rotated_inframe(dest_seg) <= wr_seg_bus_if_ctrl_pipe(3).inframe(src_seg) and seg_en(src_seg);
            end if;
          end loop;
        end loop;
        
        -- Write the blen the meta data FIFO for the read side
        meta_fifo_wr_en <= '0'; -- DEFAULT
        for seg in num_segs-1 downto 0 loop
          if(seg_en(seg)='1' and wr_seg_bus_eop_pipe(3)(seg)='1') then
            meta_fifo_wr_en <= '1';
            meta_fifo_pkt_abort <= abort_req;
            meta_fifo_pkt_blen <= std_logic_vector(resize(eop_seg_cnt & to_unsigned(0,seg_to_bytes_bits),meta_fifo_pkt_blen'length) - resize(unsigned(wr_seg_bus_if_ctrl_pipe(3).eop_empty(seg)),meta_fifo_pkt_blen'length));
          end if;
        end loop;

        ------------------------------
        -- Stage 4
        ------------------------------
        -- pkt_ram_en_i is always correct (masked off when pkt is aborted)
        pkt_ram_wr_en_i <= wr_seg_bus_if_ctrl_pipe(4).valid and wr_seg_bus_if_rotated_inframe;

        for seg in num_segs-1 downto 0 loop
          if(reset_addrs_pipe(4)='1') then
            -- Packet was aborted doesn't matter how many or what kind
            -- Restart from offset saved off at the beginning of the aborted packet
            -- FIFO tail data doesn't update since the last packet was aborted
            current_pkt_ram_wr_addr(seg) <= tail_pkt_ram_wr_addr(seg);
            next_pkt_ram_wr_addr(seg)    <= tail_pkt_ram_wr_addr(seg) + wr_seg_bus_if_rotated_inframe(seg);
          else
            current_pkt_ram_wr_addr(seg) <= next_pkt_ram_wr_addr(seg);
            next_pkt_ram_wr_addr(seg)    <= next_pkt_ram_wr_addr(seg) + wr_seg_bus_if_rotated_inframe(seg);
            if(wr_seg_bus_sop_any_pipe(4)='1') then
              tail_pkt_ram_wr_addr(seg) <= next_pkt_ram_wr_addr(seg); -- Save off where to restart if this packet is aborted
            end if;
          end if;
        end loop;

        wr_buf_depth_i <= next_pkt_ram_wr_addr(num_segs-1) - unsigned(pkt_ram_rd_addr_min);
      end if;
    end if;
  end process;

  -- No resets on these pipelines to minimize reset routing
  -- Data is only used when qualified by a control signal that is reset
  p_data_pipe : process(wr_clk)
  begin
    if(wr_clk'event and wr_clk='1') then
      ------------------------------
      -- Pipelines
      ------------------------------
      
      wr_seg_bus_if_data_pipe(wr_pipe_lat downto 2) <= wr_seg_bus_if_data_pipe(wr_pipe_lat-1 downto 1); -- DEFAULT
      wr_seg_bus_if_data_pipe(1)                    <= wr_seg_bus_if.data; -- DEFAULT
      ------------------------------
      -- Stage 3
      ------------------------------
      -- Find which of the destination segments 
      for dest_seg in num_segs-1 downto 0 loop
        for src_seg in num_segs-1 downto 0 loop
          if(seg_en(src_seg)='1' and wr_dest(src_seg)=to_unsigned(dest_seg,num_segs_log)) then
            wr_seg_bus_if_rotated_data(dest_seg) <= wr_seg_bus_if_data_pipe(3)(src_seg);
          end if;
        end loop;
      end loop;

      ------------------------------
      -- Stage 4
      ------------------------------
      -- Fine to just always assign the data since it won't be qualified by pkt_ram_en_i if the packet was aborted
      pkt_ram_wr_data_i <= wr_seg_bus_if_rotated_data;
    end if;

  end process;

  wr_buf_depth <= std_logic_vector(wr_buf_depth_i);
  wr_ready <= wr_ready_i;

  g_pkt_ram_assignment : for seg in 0 to num_segs-1 generate
  begin
    pkt_ram_wr_en(seg)<= pkt_ram_wr_en_i(seg);
    pkt_ram_wr_addr(seg) <= std_logic_vector(current_pkt_ram_wr_addr(seg));
    pkt_ram_wr_data(seg) <= pkt_ram_wr_data_i(seg);
  end generate;

end architecture;