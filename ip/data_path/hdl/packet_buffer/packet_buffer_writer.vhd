---------------------------------------------------------------------------------
-- NRAO ngVLA
---------------------------------------------------------------------------------
---------------------------------------------------------------------------------
-- Copyright NRAO 11/25/2024
---------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use ieee.std_logic_misc.or_reduce;
  
library siriushdl;
  use siriushdl.pkg_sirius_def.f_div_ceil;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.f_sum_slv;
  use siriushdl.pkg_sirius_def.integer_array;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.unsigned_array;

library work;
  use work.data_path_package_common.all;

entity packet_buffer_writer is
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
    wr_rst               : in  std_logic;
    
    -- Wr Segmented Bus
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
    meta_fifo_pkt_blen    : out std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0)

  );
end entity;

architecture rtl of packet_buffer_writer is

  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant num_segs_log             : natural := f_log2_ceil(num_segs);
  constant seg_width_bits           : natural := seg_bus_width/num_segs;
  constant seg_width_bytes          : natural := seg_width_bits/8;
  constant seg_to_bytes_bits        : natural := f_log2_ceil(seg_width_bytes);
  constant max_frame_size_bytes_log : natural := f_log2_ceil(max_frame_size_bytes);

  -- +1 to make sure there are enough bits to actually represent the number
  -- E.g. Representing 8 takes 4 bits but f_log2_ceil(8) = 3
  constant eop_empty_bits  : natural := f_log2_ceil((seg_width_bytes-1)+1);

  constant max_frame_size_segs     : natural := f_div_ceil(max_frame_size_bytes,seg_width_bytes);
  constant max_frame_size_segs_log : natural := f_log2_ceil(max_frame_size_segs);

  constant wr_pipe_lat : natural := 4;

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
  -- signals with _pipe are available at any pipeline stage except the one it is assigned in
  -- signals without _pipe are only available in the next state
  -- Assigned in Stage 0
  signal wr_seg_bus_if_pipe               : seg_bus_if_record_array(wr_pipe_lat downto 1)(
                                              data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                                              inframe(num_segs-1 downto 0),
                                              eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                            );
  signal wr_pkt_abort_pipe                : slv_array(wr_pipe_lat downto 1)(num_segs-1 downto 0);
  signal wr_seg_bus_sop_pipe              : slv_array(wr_pipe_lat downto 1)(num_segs-1 downto 0);
  signal wr_seg_bus_eop_pipe              : slv_array(wr_pipe_lat downto 1)(num_segs-1 downto 0);
  signal wr_seg_bus_sop_any_pipe          : std_logic_vector(wr_pipe_lat downto 1);
  signal wr_seg_bus_eop_any_pipe          : std_logic_vector(wr_pipe_lat downto 1);

  -- Assigned in Stage 1
  signal any_abort_pipe                   : std_logic_vector(wr_pipe_lat downto 1);
  signal abort_before_sop                 : std_logic;
  signal abort_on_or_after_sop            : std_logic;
  signal eop_after_sop                    : std_logic;

  -- Assigned in Stage 2
  signal wr_state                         : wr_state_t;
  signal seg_cnt                          : unsigned(max_frame_size_segs_log downto 0);
  signal eop_seg_cnt                      : unsigned(max_frame_size_segs_log downto 0);
  signal wr_offset                        : unsigned(num_segs_log-1 downto 0);
  signal sop_index                        : unsigned(num_segs_log-1 downto 0);
  signal tail_sop_index                   : unsigned(num_segs_log-1 downto 0);
  signal seg_en                           : std_logic_vector(num_segs-1 downto 0);
  signal reset_addrs_pipe                 : std_logic_vector(wr_pipe_lat downto 2);

  -- Assigned in Stage 3
  signal pkt_blen                         : std_logic_vector(max_frame_size_bytes_log downto 0);
  signal wr_seg_bus_if_rotated_data       : slv_array(num_segs-1 downto 0)(seg_bus_width/num_segs-1 downto 0);
  signal wr_seg_bus_if_rotated_inframe    : std_logic_vector(num_segs-1 downto 0);

  -- Assigned in Stage 4
  signal pkt_ram_wr_en_i                  : std_logic_vector(num_segs-1 downto 0);
  signal pkt_ram_wr_data_i                : slv_array(num_segs-1 downto 0)(seg_bus_width/num_segs-1 downto 0);
  signal current_pkt_ram_wr_addr          : unsigned_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0);
  signal next_pkt_ram_wr_addr             : unsigned_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0);
  signal tail_pkt_ram_wr_addr             : unsigned_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0);

begin

  p_wr : process(wr_clk, wr_rst)
    procedure reset is
    begin
      -- Stage 0
      for stage in 1 to wr_pipe_lat loop
        wr_seg_bus_if_pipe(stage).data(wr_seg_bus_if.data'range)           <= (wr_seg_bus_if.data'range=>(wr_seg_bus_if.data(0)'range=>'0'));
        wr_seg_bus_if_pipe(stage).valid                                    <= '0';
        wr_seg_bus_if_pipe(stage).inframe(wr_seg_bus_if.inframe'range)     <= (wr_seg_bus_if.inframe'range=>'0');
        wr_seg_bus_if_pipe(stage).eop_empty(wr_seg_bus_if.eop_empty'range) <= (wr_seg_bus_if.eop_empty'range=>(wr_seg_bus_if.eop_empty(0)'range=>'0'));
      end loop;
      wr_pkt_abort_pipe              <= (others=>(others=>'0'));
      wr_seg_bus_sop_pipe            <= (others=>(others=>'0'));
      wr_seg_bus_eop_pipe            <= (others=>(others=>'0'));
      wr_seg_bus_sop_any_pipe        <= (others=>'0');
      wr_seg_bus_eop_any_pipe        <= (others=>'0');
      -- Stage 1
      wr_sop_err                     <= '0';
      any_abort_pipe                 <= (others=>'0');
      abort_before_sop               <= '0';
      abort_on_or_after_sop          <= '0';
      eop_after_sop                  <= '0';
      -- Stage 2
      wr_state                       <= idle;
      wr_drop_event                  <= '0';
      wr_drop_cnt                    <= "00";
      seg_cnt                        <= (others=>'0');
      eop_seg_cnt                    <= (others=>'0');
      wr_offset                      <= (others=>'0');
      sop_index                      <= to_unsigned(num_segs-1, sop_index'length);
      tail_sop_index                 <= to_unsigned(num_segs-1, tail_sop_index'length);
      seg_en                         <= (others=>'0');
      reset_addrs_pipe               <= (others=>'0');
      -- Stage 3
      meta_fifo_wr_en                <= '0';
      meta_fifo_pkt_blen             <= (others=>'0');
      wr_seg_bus_if_rotated_data     <= (others=>(others=>'0'));
      wr_seg_bus_if_rotated_inframe  <= (others=>'0');
      -- Stage 4
      pkt_ram_wr_en_i                <= (others=>'0');
      pkt_ram_wr_data_i              <= (others=>(others=>'0'));
      current_pkt_ram_wr_addr        <= (others=>(others=>'1'));
      next_pkt_ram_wr_addr           <= (others=>(others=>'0'));
      tail_pkt_ram_wr_addr           <= (others=>(others=>'0'));
      wr_overflow                    <= '0';
      wr_buf_depth                   <= (others=>'0');
    end procedure;
    variable v_inframe_sum : unsigned(num_segs_log downto 0);
  begin
    if(arst0_srst1='0' and wr_rst=rst_act_lvl) then -- Async reset
      reset;
    elsif(wr_clk'event and wr_clk='1') then
      if(arst0_srst1='1' and wr_rst=rst_act_lvl) then -- Sync reset
        reset;
      else
        ------------------------------
        -- Pipelines
        ------------------------------
        wr_seg_bus_if_pipe(wr_pipe_lat downto 1) <= wr_seg_bus_if_pipe(wr_pipe_lat-1 downto 1) & wr_seg_bus_if;
        wr_pkt_abort_pipe(wr_pipe_lat downto 2) <= wr_pkt_abort_pipe(wr_pipe_lat-1 downto 1);
        any_abort_pipe(wr_pipe_lat downto 2) <= any_abort_pipe(wr_pipe_lat-1 downto 1);
        wr_seg_bus_sop_pipe(wr_pipe_lat downto 2) <= wr_seg_bus_sop_pipe(wr_pipe_lat-1 downto 1);
        wr_seg_bus_eop_pipe(wr_pipe_lat downto 2) <= wr_seg_bus_eop_pipe(wr_pipe_lat-1 downto 1);
        wr_seg_bus_sop_any_pipe(wr_pipe_lat downto 2) <= wr_seg_bus_sop_any_pipe(wr_pipe_lat-1 downto 1);
        wr_seg_bus_eop_any_pipe(wr_pipe_lat downto 2) <= wr_seg_bus_eop_any_pipe(wr_pipe_lat-1 downto 1);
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
        -- Need to give highest order segment prio (i.e. put it last in the for loop)
        -- because we want to find the FIRST instance of an SOP/EOP in the word
        for seg in 0 to num_segs-1 loop
          if(seg=num_segs-1) then
            -- If looking at segment 0, need to check the last segment of the previous cycle to infer SOP/EOP
            -- SOP segments
            if(wr_seg_bus_if.inframe(seg)='1' and wr_seg_bus_if_pipe(1).inframe(0)='0') then
              wr_seg_bus_sop_pipe(1)(seg) <= '1';
              wr_seg_bus_sop_any_pipe(1)  <= '1';
            end if;
            -- EOP segments
            if(wr_seg_bus_if.inframe(seg)='0' and wr_seg_bus_if_pipe(1).inframe(0)='1') then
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
          
          if(next_pkt_ram_wr_addr(seg)-unsigned(pkt_ram_rd_addr_min)>=(2**pkt_ram_depth_log-1-wr_pipe_lat) or -- About to overflow
            wr_pkt_abort(seg)='1') then -- Client aborted the packet
            any_abort_pipe(1) <= '1';
            wr_pkt_abort_pipe(1)(seg) <= '1';
          end if;
        end loop;

        ------------------------------
        -- Stage 1
        ------------------------------
        -- Several components in this block need an enable for each lane
        -- For the purposes of these enables, a modified inframe can be used
        -- Update wr_seg_bus_if_pipe(2) to assert inframe='1' for the EOP segments too
        -- We now have SOP/EOP markers so no loss of frame delineation
        for seg in num_segs-1 downto 0 loop
          wr_seg_bus_if_pipe(2).inframe(seg) <= wr_seg_bus_if_pipe(1).inframe(seg) or wr_seg_bus_eop_pipe(1)(seg);
        end loop;

        if(wr_seg_bus_if_pipe(1).valid='1') then
          -- Error checking
          if(f_sum_slv(wr_seg_bus_sop_pipe(1))>1) then
            assert (false) report "packet_buffer.vhd: more than 1 SOP per clock cycle not supported" severity failure;
            wr_sop_err <= '1';
          else
            wr_sop_err <= '0';
          end if;

          -- Used to assess if the first of two active packets on a given clock cycle was aborted
          -- Can distinguish an error strictly from wr_pkt_abort signal if there is only one packet active on a given clock cycle
          abort_before_sop <= '0'; -- DEFAULT
          for seg in num_segs-1 downto 0  loop
            if(seg=num_segs-1) then
              -- Can't have an abort before the SOP if the SOP is on the first segment
              abort_before_sop <= '0';
            else
              -- Don't include the SOP seg location since this is an abort BEFORE the SOP
              if(wr_seg_bus_sop_pipe(1)(seg)='1' and or_reduce(wr_pkt_abort_pipe(1)(num_segs-1 downto seg+1))='1') then
                abort_before_sop <='1';
              end if;
            end if;
          end loop;

          -- Used to assess if the second of two active packets on a given clock cycle was aborted
          -- Can distinguish an error strictly from wr_pkt_abort signal if there is only one packet active on a given clock cycle
          abort_on_or_after_sop <= '0'; -- DEFAULT
          for seg in num_segs-1 downto 0  loop
            if(wr_seg_bus_sop_pipe(1)(seg)='1' and or_reduce(wr_pkt_abort_pipe(1)(seg downto 0))='1') then
              abort_on_or_after_sop <='1';
            end if;
          end loop;

          -- Find out if there is an EOP after an SOP (on the same clock cycle)
          -- This is used later to find out if a packet is completed in one cycle
          eop_after_sop<='0'; -- DEFAULT
          for seg in num_segs-1 downto 0 loop
            if(seg=0) then
              -- Can't have an EOP after the SOP if the SOP is on the very last segment
              eop_after_sop<='0';
            else
              if(wr_seg_bus_sop_pipe(1)(seg)='1' and or_reduce(wr_seg_bus_eop_pipe(1)(seg-1 downto 0))='1') then
                eop_after_sop<='1';
              end if;
            end if;
          end loop;

        end if;

        ------------------------------
        -- Stage 2
        ------------------------------
        case(wr_state) is
          when idle =>
            -- Don't need to reset addresses for aborts from idle since the packet never starts
            reset_addrs_pipe(3) <= '0';

            seg_en <= (others=>'0'); -- DEFAULT
            wr_drop_event <= '0'; -- DEFAULT
            wr_drop_cnt   <= (others=>'0'); -- DEFAULT
            if(wr_seg_bus_if_pipe(2).valid='1') then
              -- Note: Could be in idle with valid='1' if aborting a packet
              --       Just ignore them and wait for the next SOP
              if(wr_seg_bus_sop_any_pipe(2)='1' and abort_on_or_after_sop='0') then
                if(eop_after_sop='1') then
                  -- EOP after an SOP on the same cycle means a packet finished in one clock cycle
                  assert (false) report "packet_buffer.vhd: Implement packet completion in 1 clock cycle" severity failure;
                else
                  -- Packet starting that wasn't aborted on the SOP word
                  wr_state <= in_packet;
                  seg_en <= wr_seg_bus_if_pipe(2).inframe;
                  v_inframe_sum := to_unsigned(f_sum_slv(wr_seg_bus_if_pipe(2).inframe),v_inframe_sum'length); -- Get rid of the to_unsigned truncated vector warning
                  sop_index <= sop_index - v_inframe_sum(num_segs_log-1 downto 0);
                  -- Save off important info in case this packet is aborted
                  tail_sop_index <= sop_index; -- Save off what sop_index would've been
                  for seg in num_segs-1 downto 0 loop
                    if(wr_seg_bus_sop_pipe(2)(seg)='1') then
                      wr_offset <= sop_index-to_unsigned(seg,wr_offset'length);
                      seg_cnt   <= to_unsigned(f_sum_slv(wr_seg_bus_if_pipe(2).inframe(seg downto 0)),seg_cnt'length);
                    end if;
                  end loop;
                end if;
              end if;

              if(wr_seg_bus_sop_any_pipe(2)='1' and abort_on_or_after_sop='1') then
                wr_drop_event <= '1';
                wr_drop_cnt   <= "01";
              end if;
            end if;

          when in_packet =>
            reset_addrs_pipe(3) <= '0'; -- DEFAULT
            if(wr_seg_bus_if_pipe(2).valid='1') then
              seg_cnt <= seg_cnt + to_unsigned(num_segs,seg_cnt'length); -- DEFAULT
              seg_en <= wr_seg_bus_if_pipe(2).inframe; -- DEFAULT
              if(any_abort_pipe(2)='1') then
                reset_addrs_pipe(3) <= '1';
                wr_drop_event <= '1';
                -- Clean up of some sort to do
                -- 5 Options:
                --    1. Packet was aborted on the EOP cycle and a second packet has started (not aborted yet) and completes
                --    2. Packet was aborted on the EOP cycle and a second packet has started (not aborted yet) and does not complete
                --    2. Packet was aborted on the EOP cycle and a second packet has started (already aborted)
                --    3. Packet was aborted on the EOP cycle, no second packet to deal with
                --    4. Packet was aborted prior to the EOP cycle
                if(abort_before_sop='1') then
                  -- Packet was aborted and there is another packet that is ingressing
                  -- Need to check if the second packet is aborted as well
                  if(abort_on_or_after_sop='1') then
                    -- Second packet was aborted as well
                    -- Just squash all seg_ens, reset offsets, and return to idle
                    wr_drop_cnt   <= "10";
                    wr_state <= idle;
                    seg_en <= (others=>'0');
                    sop_index <= tail_sop_index;
                  else
                    wr_drop_cnt   <= "01";
                    -- Second packet has not been aborted yet
                    -- Continue with the packet
                    -- Restart from offset saved off at the beginning of the aborted packet
                    -- FIFO tail data doesn't update since the last packet was aborted
                    if(eop_after_sop='1') then
                      -- EOP after an SOP on the same cycle means a packet finished in one clock cycle
                      assert (false) report "packet_buffer.vhd: Implement packet completion in 1 clock cycle" severity failure;
                    else
                      -- Second packet continues into next word
                      wr_state <= in_packet;
                      for seg in num_segs-1 downto 0 loop
                        if(wr_seg_bus_sop_pipe(2)(seg)='1') then
                          wr_offset <= tail_sop_index-to_unsigned(seg,wr_offset'length);
                          sop_index <= tail_sop_index-f_sum_slv(wr_seg_bus_if_pipe(2).inframe(seg downto 0));
                          if(seg=num_segs-1) then
                            assert (false) report "packet_buffer_writer.vhd: Aborted a packet BEFORE SOP when SOP was on the most significant segment" severity failure;
                            seg_en <= wr_seg_bus_if_pipe(2).inframe;
                          else
                            seg_en(num_segs-1 downto seg+1) <= (others=>'0');
                            seg_en(seg downto 0) <= wr_seg_bus_if_pipe(2).inframe(seg downto 0);
                          end if;
                        end if;
                      end loop;
                    end if;
                  end if;
                else
                  -- No second packet to deal with
                  -- Just squash all seg_ens, reset offsets, and return to idle
                  wr_drop_cnt   <= "01";
                  wr_state <= idle;
                  seg_en <= (others=>'0');
                  sop_index <= tail_sop_index;
                end if;
              elsif(wr_seg_bus_eop_any_pipe(2)='1') then
                for seg in num_segs-1 downto 0 loop
                  if(wr_seg_bus_eop_pipe(2)(seg)='1') then
                    eop_seg_cnt <= seg_cnt + f_sum_slv(wr_seg_bus_if_pipe(2).inframe(num_segs-1 downto seg));
                  end if;
                end loop;
                -- The current packet was EOP'd without error (since any_abort_pipe(2)='0')
                if(wr_seg_bus_sop_any_pipe(2)='1') then
                  -- The SOP is from the next packet
                  -- Replicate idle state logic here
                  if(eop_after_sop='1') then
                    -- EOP after an SOP on the same cycle means a packet finished in one clock cycle
                    assert (false) report "packet_buffer.vhd: Implement packet completion in 1 clock cycle" severity failure;
                  else
                    wr_state <= in_packet;
                    seg_en <= wr_seg_bus_if_pipe(2).inframe;
                    -- Save off important info in case this packet is aborted
                    tail_sop_index <= sop_index; -- Save off what sop_index would've been
                    for seg in num_segs-1 downto 0 loop
                      if(wr_seg_bus_sop_pipe(2)(seg)='1') then
                        wr_offset <= sop_index-to_unsigned(seg,wr_offset'length);
                        seg_cnt   <= to_unsigned(f_sum_slv(wr_seg_bus_if_pipe(2).inframe(seg downto 0)),seg_cnt'length);
                      end if;
                    end loop;
                  end if;
                else
                  -- EOP without additional SOP (return to idle)
                  wr_state <= idle;
                  seg_en <= wr_seg_bus_if_pipe(2).inframe;
                  sop_index <= sop_index - f_sum_slv(wr_seg_bus_if_pipe(2).inframe);
                end if;
              end if;
            end if;
        end case;

        ------------------------------
        -- Stage 3
        ------------------------------
        -- Rotate the data to fill the Pkt RAM
        for seg in num_segs-1 downto 0 loop
          for offset in num_segs-1 downto 0 loop
            if(wr_offset=offset) then
              if(seg>=offset) then
                wr_seg_bus_if_rotated_data(seg)    <= wr_seg_bus_if_pipe(3).data(seg-offset);
                wr_seg_bus_if_rotated_inframe(seg) <= wr_seg_bus_if_pipe(3).inframe(seg-offset) and seg_en(seg-offset);
              else
                wr_seg_bus_if_rotated_data(seg)    <= wr_seg_bus_if_pipe(3).data(num_segs-(offset-seg));
                wr_seg_bus_if_rotated_inframe(seg) <= wr_seg_bus_if_pipe(3).inframe(num_segs-(offset-seg)) and seg_en(num_segs-(offset-seg));
              end if;
            end if;
          end loop;
        end loop;
        
        -- Write the blen the meta data FIFO for the read side
        meta_fifo_wr_en <= '0'; -- DEFAULT
        for seg in num_segs-1 downto 0 loop
          if(seg_en(seg)='1' and wr_seg_bus_eop_pipe(3)(seg)='1') then
            meta_fifo_wr_en <= '1';
            -- eop_seg_cnt will contain the same number of bits as meta_fifo_pkt_blen or fewer
            meta_fifo_pkt_blen <= std_logic_vector(resize(eop_seg_cnt & to_unsigned(0,seg_to_bytes_bits),meta_fifo_pkt_blen'length) - resize(unsigned(wr_seg_bus_if_pipe(3).eop_empty(seg)),meta_fifo_pkt_blen'length));
          end if;
        end loop;

        ------------------------------
        -- Stage 4
        ------------------------------
        -- Fine to just always assign the data since it won't be qualified by pkt_ram_en_i if the packet was aborted
        pkt_ram_wr_data_i <= wr_seg_bus_if_rotated_data;
        -- pkt_ram_en_i is always correct (masked off when pkt is aborted)
        pkt_ram_wr_en_i <= wr_seg_bus_if_pipe(4).valid and wr_seg_bus_if_rotated_inframe;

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

        wr_overflow <= '0'; -- DEFAULT
        for seg in num_segs-1 downto 0 loop
          -- Use the pkt_ram_rd_addr_min - 1 as the write boundary to distinguish empty (wr_addr=rd_addr)
          -- from full (writing to wr_addr=rd_addr-1 which leads to wr_addr=rd_addr --> empty)
          if(pkt_ram_wr_en_i(seg)='1' and current_pkt_ram_wr_addr(seg)=unsigned(pkt_ram_rd_addr_min)-1) then
            assert (false) report "packet_buffer_writer.vhd: Overflow! Exceeded write boundary." severity failure;
            wr_overflow <= '1';
          end if;
        end loop;

        wr_buf_depth <= std_logic_vector(next_pkt_ram_wr_addr(num_segs-1) - unsigned(pkt_ram_rd_addr_min));
      end if;
    end if;
  end process;

  g_pkt_ram_assignment : for seg in 0 to num_segs-1 generate
  begin
    pkt_ram_wr_en(seg)<= pkt_ram_wr_en_i(seg);
    pkt_ram_wr_addr(seg) <= std_logic_vector(current_pkt_ram_wr_addr(seg));
    pkt_ram_wr_data(seg) <= pkt_ram_wr_data_i(seg);
  end generate;

end architecture;