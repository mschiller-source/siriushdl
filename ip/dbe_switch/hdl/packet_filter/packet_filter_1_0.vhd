--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Filters the following packets:
--  - 1st packet of a clock cycle where there are 2 SOPs.
--    Give preference to a potentially larger packet (i.e. the 2nd packet).
--
--  - 2nd packet of a clock cycle where there are 2 EOPs.
--    Give preference to the completing packet (i.e. the 1st packet).
--
--  - If dest_port_ready='0' at the start of a packet, the packet is filtered.
--
--  - Single cycle packets (SOP and EOP on the same clock)
--
-- Special handling:
--  - Packets that are less than or equal to one word but due to SOP location end on a different clock cycle than it started
--    are padded out using the remainder of segments on the final clock cycle. This results in a packet that is guaranteed to be
--    greater than one word in length. This can result in a subsequent packet being dropped due to the padding function
--    (which is a protection mechanism for the packet buffer)
--
--    E.g. If there are 16 segments in a word, a one word packet that starts on segment 14 and ends on segment 15 of the next clock
--         is padded to a total of 31 segments.
--
-- Limitations:
--  - Packets smaller than the min_frame_size_bytes are not filtered or aborted.
--    This block relies on the MAC to either filter or abort packets smaller than the min frame size.
--
--  - Packets larger than the max_frame_size_bytes are not filtered or aborted.
--    This block relies on the MAC to either filter or truncate+abort packets larger than the max frame size.
--
--  - Does not filter aborted packets; simply passes along the abort status
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  --use ieee.std_logic_misc.or_reduce; -- @suppress "Non-standard package"
  
library siriushdl;
  use siriushdl.pkg_sirius_def.f_div_ceil;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.f_sum_slv;
  use siriushdl.pkg_sirius_def.integer_array;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.slv_array_pipe;
  use siriushdl.pkg_sirius_def.unsigned_array;

--library work;
  use work.seg_bus_package_common.all;

entity packet_filter_1_0 is
  generic (
    arst0_srst1          : std_logic;
    rst_act_lvl          : std_logic;
    seg_bus_width        : natural;
    num_segs             : natural;
    max_frame_size_bytes : natural;
    min_frame_size_bytes : natural -- @suppress "Unused generic: min_frame_size_bytes is not used in siriushdl.packet_filter_1_0(rtl)"
  );
  port (
    ----------------------
    -- Source Interface
    ----------------------
    src_clk                  : in  std_logic;
    src_arst                 : in  std_logic;
    src_srst                 : in  std_logic;
    
    -- Source Segmented Buses
    src_seg_bus_if           : in  seg_bus_if_record;
    src_pkt_abort            : in  std_logic_vector(num_segs-1 downto 0);

    -- Source Status
    src_pad_event            : out std_logic;
    src_drop_event           : out std_logic;
    src_drop_cnt             : out std_logic_vector(1 downto 0);
    src_drop_2_sops          : out std_logic;
    src_drop_2_eops          : out std_logic;
    src_drop_congestion      : out std_logic;
    src_drop_short           : out std_logic;
    src_drop_prev_pad        : out std_logic;

    ----------------------
    -- Filtered Interface
    ----------------------
    -- Destination Segmented Bus
    dest_port_ready          : in  std_logic;
    dest_seg_bus_if          : out seg_bus_if_record;
    dest_pkt_abort           : out std_logic_vector(num_segs-1 downto 0);
    dest_sop                 : out std_logic_vector(num_segs-1 downto 0); -- DEBUG only
    dest_eop                 : out std_logic_vector(num_segs-1 downto 0)  -- DEBUG only

  );
end entity;

architecture rtl of packet_filter_1_0 is
  --------------------------------------------
  -- Constants
  --------------------------------------------
  constant num_segs_log        : natural := f_log2_ceil(num_segs);
  constant seg_width_bits      : natural := seg_bus_width/num_segs;
  constant seg_width_bytes     : natural := seg_width_bits/8;
  --constant seg_to_bytes_bits   : natural := f_log2_ceil(seg_width_bytes);

  -- +1 to make sure there are enough bits to actually represent the number
  -- E.g. Representing 8 takes 4 bits but f_log2_ceil(8) = 3
  constant eop_empty_bits      : natural := f_log2_ceil((seg_width_bytes-1)+1);

  constant max_frame_size_segs     : natural := f_div_ceil(max_frame_size_bytes,seg_width_bytes);
  constant max_frame_size_segs_log : natural := f_log2_ceil(max_frame_size_segs);

  --constant min_frame_size_segs : natural := f_div_ceil(min_frame_size_bytes,seg_width_bytes);

  constant pipe_lat            : natural := 7;
  ---------------------------------------------------
  -- Types
  ---------------------------------------------------
  type filt_state_t is (
    idle,
    in_packet,
    pad
  );

  --------------------------------------------
  -- Signals
  --------------------------------------------
  signal src_seg_bus_if_ctrl              : seg_bus_if_ctrl_record(
                                             inframe(num_segs-1 downto 0),
                                             eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                            );

  -- Stage 0
  signal last_valid_inframe_s0            : std_logic_vector(num_segs-1 downto 0);
  signal src_seg_bus_if_data_pipe         : slv_array_pipe(pipe_lat downto 1)(num_segs-1 downto 0)(seg_width_bits-1 downto 0);
  signal src_seg_bus_if_ctrl_pipe         : seg_bus_if_ctrl_record_array(pipe_lat downto 1)(
                                             inframe(num_segs-1 downto 0),
                                             eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                            );
  signal any_abort_pipe                   : std_logic_vector(pipe_lat downto 1);
  signal src_pkt_abort_pipe               : slv_array(pipe_lat downto 1)(num_segs-1 downto 0);
  signal src_seg_bus_sop_pipe             : slv_array(pipe_lat downto 1)(num_segs-1 downto 0);
  signal src_seg_bus_eop_pipe             : slv_array(pipe_lat downto 1)(num_segs-1 downto 0);
  signal src_seg_bus_sop_any_pipe         : std_logic_vector(pipe_lat downto 1);
  signal src_seg_bus_eop_any_pipe         : std_logic_vector(pipe_lat downto 1);

  -- Stage 1
  signal pkt1_one_cycle_mask              : std_logic_vector(num_segs-1 downto 0);
  signal pkt2_one_cycle_mask              : std_logic_vector(num_segs-1 downto 0);

  -- Stage 2
  signal seg_bus_if_filt_mask             : std_logic_vector(num_segs-1 downto 0);
  signal src_drop_2_sops_i                : std_logic;
  signal src_drop_2_eops_i                : std_logic;

  -- Stage 3 recomputes existing signals so no new ones are added
  signal last_valid_inframe_s3            : std_logic_vector(num_segs-1 downto 0);

  -- Stage 4
  signal eop_after_sop                    : std_logic;
  signal eop_sum                          : unsigned(num_segs_log downto 0);

  -- Stage 5
  signal filt_state                       : filt_state_t;
  signal drop                             : std_logic;
  signal seg_cnt                          : unsigned(max_frame_size_segs_log downto 0);
  signal src_drop_congestion_i            : std_logic;
  signal src_drop_short_i                 : std_logic;
  signal src_drop_prev_pad_i              : std_logic;

  -- Status
  signal src_drop_slv                     : std_logic_vector(2 downto 0);

begin

  src_seg_bus_if_ctrl.valid     <= src_seg_bus_if.valid;
  src_seg_bus_if_ctrl.inframe   <= src_seg_bus_if.inframe;
  src_seg_bus_if_ctrl.eop_empty <= src_seg_bus_if.eop_empty;

  p_filter : process(src_clk, src_arst)
    procedure reset is
    begin
      -- Stage 0
      for stage in 1 to pipe_lat loop
        src_seg_bus_if_ctrl_pipe(stage).valid     <= '0';
        src_seg_bus_if_ctrl_pipe(stage).inframe   <= (others=>'0');
        src_seg_bus_if_ctrl_pipe(stage).eop_empty <= (others=>(others=>'0'));
      end loop;
      last_valid_inframe_s0          <= (others=>'0');
      any_abort_pipe                 <= (others=>'0');
      src_pkt_abort_pipe             <= (others=>(others=>'0'));
      src_seg_bus_sop_pipe           <= (others=>(others=>'0'));
      src_seg_bus_eop_pipe           <= (others=>(others=>'0'));
      src_seg_bus_sop_any_pipe       <= (others=>'0');
      src_seg_bus_eop_any_pipe       <= (others=>'0');
      -- Stage 1
      pkt1_one_cycle_mask            <= (others=>'0');
      pkt2_one_cycle_mask            <= (others=>'0');
      -- Stage 2
      seg_bus_if_filt_mask           <= (others=>'0');
      src_drop_2_sops_i              <= '0';
      src_drop_2_eops_i              <= '0';
      -- Stage 3 recomputes existing signals so no new ones are added
      last_valid_inframe_s3          <= (others=>'0');
      -- Stage 4
      eop_after_sop                  <= '0';
      -- Stage 5
      filt_state                     <= idle;
      drop                           <= '0';
      src_drop_congestion_i          <= '0';
      src_drop_short_i               <= '0';
      src_drop_prev_pad_i            <= '0';
      -- Status
      src_pad_event                  <= '0';
      src_drop_event                 <= '0';
      src_drop_cnt                   <= (others=>'0');
      src_drop_2_sops                <= '0';
      src_drop_2_eops                <= '0';
      src_drop_congestion            <= '0';
      src_drop_short                 <= '0';
      src_drop_prev_pad              <= '0';
      dest_sop                       <= (others=>'0');
      dest_eop                       <= (others=>'0');
      eop_sum                        <= (others => '0');
      seg_cnt                        <= (others => '0');
    end procedure;
  begin
    if(arst0_srst1='0' and src_arst=rst_act_lvl) then -- Async reset
      reset;
    elsif(src_clk'event and src_clk='1') then
      if(arst0_srst1='1' and src_srst=rst_act_lvl) then -- Sync reset
        reset;
      else
        ------------------------------
        -- Pipelines
        ------------------------------
        -- Assigned in Stage 0
        src_seg_bus_if_ctrl_pipe(pipe_lat downto 1) <= src_seg_bus_if_ctrl_pipe(pipe_lat-1 downto 1) & src_seg_bus_if_ctrl; -- DEFAULT (overriden in in Stage 3)
        src_pkt_abort_pipe(pipe_lat downto 2) <= src_pkt_abort_pipe(pipe_lat-1 downto 1);
        any_abort_pipe(pipe_lat downto 2) <= any_abort_pipe(pipe_lat-1 downto 1);
        src_seg_bus_sop_pipe(pipe_lat downto 2) <= src_seg_bus_sop_pipe(pipe_lat-1 downto 1);
        src_seg_bus_eop_pipe(pipe_lat downto 2) <= src_seg_bus_eop_pipe(pipe_lat-1 downto 1);
        src_seg_bus_sop_any_pipe(pipe_lat downto 2) <= src_seg_bus_sop_any_pipe(pipe_lat-1 downto 1);
        src_seg_bus_eop_any_pipe(pipe_lat downto 2) <= src_seg_bus_eop_any_pipe(pipe_lat-1 downto 1);

        ------------------------------
        -- Stage 0
        ------------------------------
        -- Generate SOP/EOP locations for the segments
        src_seg_bus_sop_pipe(1)     <= (others=>'0'); -- DEFAULT
        src_seg_bus_sop_any_pipe(1) <= '0'; -- DEFAULT
        src_seg_bus_eop_pipe(1)     <= (others=>'0'); -- DEFAULT
        src_seg_bus_eop_any_pipe(1) <= '0'; -- DEFAULT
        any_abort_pipe(1)           <= '0'; -- DEFAULT
        src_pkt_abort_pipe(1)       <= (others=>'0'); -- DEFAULT
        if(src_seg_bus_if.valid='1') then
          last_valid_inframe_s0 <= src_seg_bus_if.inframe;
          for seg in 0 to num_segs-1 loop
            if(seg=num_segs-1) then
              -- If looking at most significant segment, need to check the last segment of the previous cycle to infer SOP/EOP
              -- SOP segments
              if(src_seg_bus_if.inframe(seg)='1' and last_valid_inframe_s0(0)='0') then
                src_seg_bus_sop_pipe(1)(seg) <= '1';
                src_seg_bus_sop_any_pipe(1)  <= '1';
              end if;
              -- EOP segments
              if(src_seg_bus_if.inframe(seg)='0' and last_valid_inframe_s0(0)='1') then
                src_seg_bus_eop_pipe(1)(seg) <= '1';
                src_seg_bus_eop_any_pipe(1)  <= '1';
              end if;
            else
              -- SOP segments
              if(src_seg_bus_if.inframe(seg)='1' and src_seg_bus_if.inframe(seg+1)='0') then
                src_seg_bus_sop_pipe(1)(seg) <= '1';
                src_seg_bus_sop_any_pipe(1)  <= '1';
              end if;
              -- EOP segments
              if(src_seg_bus_if.inframe(seg)='0' and src_seg_bus_if.inframe(seg+1)='1') then
                src_seg_bus_eop_pipe(1)(seg) <= '1';
                src_seg_bus_eop_any_pipe(1)  <= '1';
              end if;
            end if;

            if(src_pkt_abort(seg)='1') then -- Client aborted the packet
              any_abort_pipe(1) <= '1';
              src_pkt_abort_pipe(1)(seg) <= '1';
            end if;
          end loop;
        end if;

        ------------------------------
        -- Stage 1
        ------------------------------
        --assert (f_sum_slv(src_seg_bus_sop_pipe(1))<=2) report "packet_filter.vhd: Detected more than 2 SOPs in a single clock cycle. Only coded to handle 2 SOPs per clock" severity failure;
        --assert (f_sum_slv(src_seg_bus_eop_pipe(1))<=2) report "packet_filter.vhd: Detected more than 2 EOPs in a single clock cycle. Only coded to handle 2 EOPs per clock" severity failure;

        pkt1_one_cycle_mask <= (others=>'0'); -- DEFAULT
        pkt2_one_cycle_mask <= (others=>'0'); -- DEFAULT
        if(src_seg_bus_if_ctrl_pipe(1).valid='1') then
          -- Generate a mask for the first one-cycle packet
          -- This signal won't be valid if there there isn't an SOP/EOP pair this cycle
          -- Only need to check for SOPs down to segment 1 since an SOP on segment 0 won't have an EOP on the same cycle (and therefore not a one cycle packet)
          for sop_seg in 1 to num_segs-1 loop
            if(src_seg_bus_sop_pipe(1)(sop_seg)='1') then
              for eop_seg in 0 to sop_seg-1 loop
                if(src_seg_bus_eop_pipe(1)(eop_seg)='1') then
                  -- Always assign every bit of the mask to make sure the first packet gets priority
                  pkt1_one_cycle_mask <= (others=>'0');
                  pkt1_one_cycle_mask(sop_seg downto eop_seg) <= (others=>'1');
                end if;
              end loop;
            end if;
          end loop;

          -- Generate a mask for the second one-cycle packet
          -- Find the second SOP/EOP so go from num_segs-1 downto 0
          -- This signal won't be valid if there is only one SOP/EOP pair this cycle
          -- This signal won't be valid if there there isn't an SOP/EOP pair this cycle
          -- Only need to check for SOPs down to segment 1 since an SOP on segment 0 won't have an EOP on the same cycle (and therefore not a one cycle packet)
          for sop_seg in num_segs-1 downto 1 loop
            if(src_seg_bus_sop_pipe(1)(sop_seg)='1') then
              for eop_seg in sop_seg-1 downto 0 loop
                if(src_seg_bus_eop_pipe(1)(eop_seg)='1') then
                  -- Always assign every bit of the mask to make sure the second packet gets priority
                  pkt2_one_cycle_mask <= (others=>'0');
                  pkt2_one_cycle_mask(sop_seg downto eop_seg) <= (others=>'1');
                end if;
              end loop;
            end if;
          end loop;
        end if;

        ------------------------------
        -- Stage 2
        ------------------------------
        -- Generate filters for multi-SOPs-per-cycle packets leaving the second of 2 packets
        -- Generate filters for multi-EOPs-per-cycle packets leaving the first of 2 packets
        seg_bus_if_filt_mask <= (others=>'0'); -- DEFAULT
        src_drop_2_sops_i    <= '0'; -- DEFAULT
        src_drop_2_eops_i    <= '0'; -- DEFAULT
        if(src_seg_bus_if_ctrl_pipe(2).valid='1') then
          if(src_seg_bus_sop_any_pipe(2)='1') then
            -- Check for 2 SOPs
            if(f_sum_slv(src_seg_bus_sop_pipe(2))>1)then
              -- If there are 2 SOPs, there is at least 1 EOP
              -- Squashing the first pacekt is easier since it is guaranteed to be squashable in one clock cycle
              -- Second packet is of unknown length (unless it was also EOP'd this cycle)
              -- Give the second packet priority due to ease of squashing first
              src_drop_2_sops_i <= '1';
              seg_bus_if_filt_mask <= pkt1_one_cycle_mask;
            else -- one SOP
              if(f_sum_slv(src_seg_bus_eop_pipe(2))=2)then
                -- 1 SOP and 2 EOPs means a multi-cycle packet finished and a one cycle packet finished
                -- Squash the small packet since it is gauranteed to be done in one clock
                src_drop_2_eops_i <= '1';
                seg_bus_if_filt_mask <= pkt2_one_cycle_mask;
              else
                -- One cycle packet in isolation OR
                -- Packet started but did not finish
                -- Both are valid cases
                null;
              end if;
            end if;
          end if;
        end if;

        ------------------------------
        -- Stage 3
        ------------------------------
        -- Apply filter mask to update the seg_bus_if
        src_seg_bus_if_ctrl_pipe(4).valid <= src_seg_bus_if_ctrl_pipe(3).valid; -- DEFAULT
        -- Need to check that there isn't an EOP in addition to the inframe being completely 0's
        -- inframe can still be all 0's if there is a valid EOP on the very first segment which means this clock needs to be valid
        -- If there is an EOP on any other segment from a previously started packet, it will be preceeded by an inframe='1' which won't be masked off by seg_bus_if_filt_mask
        if((src_seg_bus_if_ctrl_pipe(3).inframe AND not(seg_bus_if_filt_mask)) = std_logic_vector(to_unsigned(0,num_segs)) and src_seg_bus_eop_pipe(3)(num_segs-1)='0') then
          src_seg_bus_if_ctrl_pipe(4).valid <= '0';
        end if;
        src_seg_bus_if_ctrl_pipe(4).inframe <= src_seg_bus_if_ctrl_pipe(3).inframe AND not(seg_bus_if_filt_mask);

        -- Apply filter mask to remove any aborts associated with filtered packets
        src_pkt_abort_pipe(4) <= src_pkt_abort_pipe(3) AND not(seg_bus_if_filt_mask);

        -- Recompute SOP/EOP locations for the segments (use seg_bus_if_filt mask as well)
        src_seg_bus_sop_pipe(4)     <= (others=>'0'); -- DEFAULT
        src_seg_bus_sop_any_pipe(4) <= '0'; -- DEFAULT
        src_seg_bus_eop_pipe(4)     <= (others=>'0'); -- DEFAULT
        src_seg_bus_eop_any_pipe(4) <= '0'; -- DEFAULT
        if(src_seg_bus_if_ctrl_pipe(3).valid='1') then
          last_valid_inframe_s3 <= src_seg_bus_if_ctrl_pipe(3).inframe;
          for seg in 0 to num_segs-1 loop
            if(seg=num_segs-1) then
              -- If looking at most significant segment, need to check the last segment of the previous cycle to infer SOP/EOP
              -- SOP segments
              if((src_seg_bus_if_ctrl_pipe(3).inframe(seg)='1' and seg_bus_if_filt_mask(seg)='0')and last_valid_inframe_s3(0)='0') then
                src_seg_bus_sop_pipe(4)(seg) <= '1';
                src_seg_bus_sop_any_pipe(4)  <= '1';
              end if;
              -- EOP segments
              if((src_seg_bus_if_ctrl_pipe(3).inframe(seg)='0' and seg_bus_if_filt_mask(seg)='0')and last_valid_inframe_s3(0)='1') then
                src_seg_bus_eop_pipe(4)(seg) <= '1';
                src_seg_bus_eop_any_pipe(4)  <= '1';
              end if;
            else
              -- SOP segments
              if((src_seg_bus_if_ctrl_pipe(3).inframe(seg)='1' and seg_bus_if_filt_mask(seg)='0')and src_seg_bus_if_ctrl_pipe(3).inframe(seg+1)='0') then
                src_seg_bus_sop_pipe(4)(seg) <= '1';
                src_seg_bus_sop_any_pipe(4)  <= '1';
              end if;
              -- EOP segments
              if((src_seg_bus_if_ctrl_pipe(3).inframe(seg)='0' and seg_bus_if_filt_mask(seg)='0')and src_seg_bus_if_ctrl_pipe(3).inframe(seg+1)='1') then
                src_seg_bus_eop_pipe(4)(seg) <= '1';
                src_seg_bus_eop_any_pipe(4)  <= '1';
              end if;
            end if;
          end loop;
        end if;

        ------------------------------
        -- Stage 4
        ------------------------------
        -- Find out if there is an EOP after an SOP (on the same clock cycle)
        -- Note: Can't have an EOP after the SOP if the SOP is on the very last segment
        -- This is used later to find out if a packet is completed in one cycle
        eop_after_sop <='0'; -- DEFAULT
        eop_sum <= (others=>'0'); -- DEFAULT
        if(src_seg_bus_if_ctrl_pipe(4).valid='1') then
          for seg in num_segs-1 downto 1 loop
            if(src_seg_bus_sop_pipe(4)(seg)='1' and or(src_seg_bus_eop_pipe(4)(seg-1 downto 0))='1') then
              eop_after_sop<='1';
            end if;
          end loop;
          for seg in num_segs-1 downto 0 loop
            if(src_seg_bus_eop_pipe(4)(seg)='1') then
              eop_sum <= to_unsigned(num_segs-seg,eop_sum'length);
            end if;
          end loop;
        end if;

        ------------------------------
        -- Stage 5
        ------------------------------
        case(filt_state) is
          when idle =>
            src_pad_event <= '0';
            src_seg_bus_if_ctrl_pipe(6).valid   <= '0'; -- DEFAULT
            src_seg_bus_if_ctrl_pipe(6).inframe <= (others=>'0'); -- DEFAULT
            src_drop_congestion_i <= '0'; -- DEFAULT;
            src_drop_short_i      <= '0'; -- DEFAULT;
            src_drop_prev_pad_i   <= '0'; -- DEFAULT;
            drop <= '0'; -- DEFAULT
            if(src_seg_bus_if_ctrl_pipe(5).valid='1') then
              -- Count how many segments
              for seg in num_segs-1 downto 0 loop
                if(src_seg_bus_sop_pipe(5)(seg)='1') then
                  -- Note: seg_cnt only valid when leaving idle
                  seg_cnt <= to_unsigned(f_sum_slv(src_seg_bus_if_ctrl_pipe(5).inframe(seg downto 0)),seg_cnt'length);
                end if;
              end loop;
              if(src_seg_bus_sop_any_pipe(5)='1') then
                -- Check for an EOP after SOP since we shouldn't transition away from idle
                if(eop_after_sop='1') then
                  -- Don't bother leaving idle since the packet already finished
                  -- Fine to squash everything since double-SOP and double-EOPs already eliminated
                  src_drop_short_i <= '1';
                  src_seg_bus_if_ctrl_pipe(6).valid   <= '0';
                  src_seg_bus_if_ctrl_pipe(6).inframe <= (others=>'0');
                else
                  filt_state <= in_packet;
                  if(dest_port_ready='0') then
                    src_drop_congestion_i <= '1';
                    drop <= '1';
                    src_seg_bus_if_ctrl_pipe(6).valid   <= '0';
                    src_seg_bus_if_ctrl_pipe(6).inframe <= (others=>'0');
                  else
                    src_seg_bus_if_ctrl_pipe(6).valid   <= src_seg_bus_if_ctrl_pipe(5).valid;
                    -- From idle, only use the inframes from the SOP segment and down
                    -- If a packet was dropped the EOP segments could share with the SOP segments of a valid packet
                    for seg in num_segs-1 downto 0 loop
                      if(or(src_seg_bus_sop_pipe(5)(num_segs-1 downto seg))='1') then
                        src_seg_bus_if_ctrl_pipe(6).inframe(seg) <= src_seg_bus_if_ctrl_pipe(5).inframe(seg);
                      end if;
                    end loop;
                  end if;
                end if;
              end if;
            end if;

          when in_packet =>
            src_drop_congestion_i <= '0'; -- DEFAULT
            src_drop_short_i      <= '0'; -- DEFAULT;
            src_drop_prev_pad_i   <= '0'; -- DEFAULT;
            if(src_seg_bus_if_ctrl_pipe(5).valid='1') then
              if(src_seg_bus_eop_any_pipe(5)='1') then
                if(seg_cnt+eop_sum<=num_segs) then
                  -- To simplify logic, packet needs padding regardless of whether it was dropped or not.
                  -- Also, this state machine only needs to pad to > 1 word (so at least 1 word + 1 segment).
                  -- Any packet ending in the in_packet state must have at least 1 segment on a prior cycle
                  -- since it would have otherwise been dropped as a single-cycle packet.
                  -- So it is sufficient to pad the remainder of the word on the last cycle (this one) guaranteeing
                  -- padded packets are between 1 word + segment and 1 word + num_segs-1 segments.
                  filt_state <= idle;
                  if(src_seg_bus_sop_any_pipe(5)='1') then
                    src_drop_prev_pad_i <= '1';
                  end if;
                  if(drop='1') then
                    -- Squash valid and all inframes
                    src_seg_bus_if_ctrl_pipe(6).valid   <= '0';
                    src_seg_bus_if_ctrl_pipe(6).inframe <= (others=>'0');
                  else
                    -- Pad but abort
                    src_pad_event <= '1';
                    src_seg_bus_if_ctrl_pipe(6).valid   <= '1';
                    src_seg_bus_if_ctrl_pipe(6).inframe(num_segs-1 downto 1) <=  (others=>'1');
                    src_seg_bus_if_ctrl_pipe(6).inframe(0) <=  '0';
                    src_seg_bus_if_ctrl_pipe(6).eop_empty <= (others=>(others=>'0'));
                    src_pkt_abort_pipe(6) <= (others=>'1');
                  end if;
                elsif(src_seg_bus_sop_any_pipe(5)='1') then
                  -- After filtering out the double-EOP scenario
                  -- A packet should always take at least two clocks to complete (i.e. go to in_packet state)
                  for seg in num_segs-1 downto 0 loop
                    if(src_seg_bus_sop_pipe(5)(seg)='1') then
                      -- Note: seg_cnt only valid when leaving idle
                      seg_cnt <= to_unsigned(f_sum_slv(src_seg_bus_if_ctrl_pipe(5).inframe(seg downto 0)),seg_cnt'length);
                    end if;
                  end loop;
                  filt_state <= in_packet;
                  if(dest_port_ready='0') then
                    -- Squash the inframe of the new packet
                    -- May still need to be valid here since the previous packet is completing
                    src_drop_congestion_i <= '1';
                    drop <= '1';
                    if(drop='1') then
                      -- Previous packet was dropped too
                      -- Squash valid and all inframes
                      src_seg_bus_if_ctrl_pipe(6).valid   <= '0';
                      src_seg_bus_if_ctrl_pipe(6).inframe <= (others=>'0');
                    else
                      -- Previous packet was not squashed
                      -- Keep valid but squash inframes for the new packet
                      src_seg_bus_if_ctrl_pipe(6).valid   <= '1';
                      for seg in num_segs-1 downto 0 loop
                        if(src_seg_bus_sop_pipe(5)(seg)='1') then
                          if (seg/=num_segs-1) then
                            src_seg_bus_if_ctrl_pipe(6).inframe(seg downto 0) <= (others => '0');
                            src_seg_bus_if_ctrl_pipe(6).inframe(num_segs-1 downto seg+1) <= src_seg_bus_if_ctrl_pipe(5).inframe(num_segs-1 downto seg+1);
                          end if;
                        end if;
                      end loop;
                    end if;
                  else
                    -- New packet can be accepted so valid is guaranteed
                    drop <= '0';
                    src_seg_bus_if_ctrl_pipe(6).valid   <= '1';
                    if(drop='1') then -- Drop is in reference to the completing packet since it has not yet updated
                      -- Previous packet was dropped
                      -- Keep valid and only squash the previous packet's inframes
                      src_seg_bus_if_ctrl_pipe(6).valid   <= '1';
                      for seg in num_segs-1 downto 0 loop
                        if(src_seg_bus_eop_pipe(5)(seg)='1') then
                          src_seg_bus_if_ctrl_pipe(6).inframe(num_segs-1 downto seg) <= (num_segs-1 downto seg =>'0');
                        end if;
                      end loop;
                    end if;
                    filt_state <= in_packet;
                  end if;
                else
                  -- EOP without additional SOP (return to idle)
                  if(drop='1') then
                    src_seg_bus_if_ctrl_pipe(6).valid   <= '0';
                    src_seg_bus_if_ctrl_pipe(6).inframe <= (others=>'0');
                  else
                    src_seg_bus_if_ctrl_pipe(6).valid   <= src_seg_bus_if_ctrl_pipe(5).valid;
                    src_seg_bus_if_ctrl_pipe(6).inframe <= src_seg_bus_if_ctrl_pipe(5).inframe;
                  end if;
                  filt_state <= idle;
                end if;
              else
                seg_cnt <= seg_cnt + to_unsigned(num_segs,seg_cnt'length);
                if(drop='1') then
                  src_seg_bus_if_ctrl_pipe(6).valid   <= '0';
                  src_seg_bus_if_ctrl_pipe(6).inframe <= (others=>'0');
                else
                  src_seg_bus_if_ctrl_pipe(6).valid   <= src_seg_bus_if_ctrl_pipe(5).valid;
                  src_seg_bus_if_ctrl_pipe(6).inframe <= src_seg_bus_if_ctrl_pipe(5).inframe;
                end if;
              end if;
            end if;
          when pad =>
            -- To simplify logic, packet needs padding regardless of whether it was dropped or not
            filt_state <= idle;
            src_pad_event <= '1';
            src_drop_prev_pad_i <= '0'; -- DEFAULT
            if(src_seg_bus_sop_any_pipe(5)='1') then
              src_drop_prev_pad_i <= '1';
            end if;
            if(drop='1') then
              -- Squash valid and all inframes
              src_seg_bus_if_ctrl_pipe(6).valid   <= '0';
              src_seg_bus_if_ctrl_pipe(6).inframe <= (others=>'0');
            else
              -- Pad but abort
              src_seg_bus_if_ctrl_pipe(6).valid <= '1';
              src_seg_bus_if_ctrl_pipe(6).inframe(num_segs-1 downto 1) <=  (others=>'1');
              src_seg_bus_if_ctrl_pipe(6).inframe(0) <=  '0';
              src_seg_bus_if_ctrl_pipe(6).eop_empty <= (others=>(others=>'0'));
              src_pkt_abort_pipe(6) <= (others=>'1');
            end if;
        end case;

        ------------------------------
        -- Status
        ------------------------------
        src_drop_event <= '0'; -- DEFAULT
        if(src_drop_2_sops_i='1' or
           src_drop_2_eops_i = '1' or
           src_drop_congestion_i='1' or
           src_drop_short_i='1' or
           src_drop_prev_pad_i='1') then
          src_drop_event <= '1';
          src_drop_cnt   <= std_logic_vector(to_unsigned(f_sum_slv(src_drop_slv),src_drop_cnt'length));
        end if;

        src_drop_2_sops     <= src_drop_2_sops_i;
        src_drop_2_eops     <= src_drop_2_eops_i;
        src_drop_congestion <= src_drop_congestion_i;
        src_drop_short      <= src_drop_short_i;
        src_drop_prev_pad   <= src_drop_prev_pad_i;

        -- Generate SOP/EOP locations for the segments
        dest_sop <= (others=>'0'); -- DEFAULT
        dest_eop <= (others=>'0'); -- DEFAULT
        if(src_seg_bus_if_ctrl_pipe(6).valid='1') then
          for seg in 0 to num_segs-1 loop
            if(seg=num_segs-1) then
              -- If looking at most significant segment, need to check the last segment of the previous cycle to infer SOP/EOP
              -- SOP segments
              if(src_seg_bus_if_ctrl_pipe(6).inframe(seg)='1' and src_seg_bus_if_ctrl_pipe(7).inframe(0)='0') then
                dest_sop(seg) <= '1';
              end if;
              -- EOP segments
              if(src_seg_bus_if_ctrl_pipe(6).inframe(seg)='0' and src_seg_bus_if_ctrl_pipe(7).inframe(0)='1') then
                dest_eop(seg) <= '1';
              end if;
            else
              -- SOP segments
              if(src_seg_bus_if_ctrl_pipe(6).inframe(seg)='1' and src_seg_bus_if_ctrl_pipe(6).inframe(seg+1)='0') then
                dest_sop(seg) <= '1';
              end if;
              -- EOP segments
              if(src_seg_bus_if_ctrl_pipe(6).inframe(seg)='0' and src_seg_bus_if_ctrl_pipe(6).inframe(seg+1)='1') then
                dest_eop(seg) <= '1';
              end if;
            end if;
          end loop;
        end if;
      end if;
    end if;
  end process;

  -- No resets on these pipelines to minimize reset routing
  -- Data is only used when qualified by a control signal that is reset
  p_data_pipe : process(src_clk)
  begin
    if(src_clk'event and src_clk='1') then
      ------------------------------
      -- Pipelines
      ------------------------------
      src_seg_bus_if_data_pipe(pipe_lat downto 2) <= src_seg_bus_if_data_pipe(pipe_lat-1 downto 1) & src_seg_bus_if.data;
      src_seg_bus_if_data_pipe(1) <= src_seg_bus_if.data; -- DEFAULT
      
    end if;

  end process;

  -- Assign drops to an SLV to easily count them
  src_drop_slv(2)     <= src_drop_2_sops_i;
  src_drop_slv(1)     <= src_drop_2_eops_i;
  src_drop_slv(0)     <= src_drop_congestion_i or src_drop_short_i or src_drop_prev_pad_i;

  -- Assign outputs from the end of the pipeline
  dest_seg_bus_if.valid     <= src_seg_bus_if_ctrl_pipe(6).valid;
  dest_seg_bus_if.inframe   <= src_seg_bus_if_ctrl_pipe(6).inframe;
  dest_seg_bus_if.eop_empty <= src_seg_bus_if_ctrl_pipe(6).eop_empty;
  dest_seg_bus_if.data      <= src_seg_bus_if_data_pipe(6);
  dest_pkt_abort            <= src_pkt_abort_pipe(6);

end architecture;