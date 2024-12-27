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
  use siriushdl.pkg_sirius_def.maxintarray;
  use siriushdl.pkg_sirius_def.f_div_ceil;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.f_sum_slv;
  use siriushdl.pkg_sirius_def.integer_array;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.unsigned_array;

library work;
  use work.data_path_package_common.all;

entity packet_buffer_reader is
  generic (
    arst0_srst1          : std_logic;
    rst_act_lvl          : std_logic;
    seg_bus_width        : natural;
    num_segs             : natural;
    pkt_ram_depth_log    : natural;
    max_frame_size_bytes : natural;
    max_pkts             : natural
  );
  port (
    ----------------------------
    -- System Interface
    ----------------------------
    rd_clk               : in  std_logic;
    rd_rst               : in  std_logic;

    -- Requests
    rd_pkt_avail         : out std_logic;
    rd_pkt_blen          : out std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0);

    rd_req               : in  std_logic;
    rd_sop_loc           : in  std_logic_vector(f_log2_ceil(num_segs)-1 downto 0);
    rd_byte_length       : in  std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0);
    rd_pacing            : in  std_logic;

    -- Rd Segmented Bus
    rd_seg_bus_if        : out seg_bus_if_record;
    rd_sop               : out std_logic_vector(num_segs-1 downto 0);
    rd_seg_en            : out std_logic_vector(num_segs-1 downto 0);
    rd_eop               : out std_logic_vector(num_segs-1 downto 0);

    -- Rd Status
    rd_underflow         : out std_logic;

    ----------------------------
    -- Pkt RAM Read Interface
    ----------------------------
    pkt_ram_rd_addr      : out slv_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0);
    pkt_ram_rd_data      : in  slv_array(num_segs-1 downto 0)(seg_bus_width/num_segs-1 downto 0);

    ----------------------------
    -- Meta FIFO Read Interface
    ----------------------------
    meta_fifo_rd_count   : in  std_logic_vector(f_log2_ceil(max_pkts) downto 0);
    meta_fifo_rd_en      : out std_logic;
    meta_fifo_rd_valid   : in  std_logic;
    meta_fifo_rd_blen    : in  std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0)
  );
end entity;

architecture rtl of packet_buffer_reader is

  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------

  constant num_segs_log             : natural := f_log2_ceil(num_segs);
  constant seg_width_bits           : natural := seg_bus_width/num_segs;
  constant seg_width_bytes          : natural := seg_width_bits/8;
  constant bytes_to_segs_bits       : natural := f_log2_ceil(seg_width_bytes);
  constant max_frame_size_bytes_log : natural := f_log2_ceil(max_frame_size_bytes);
  constant max_frame_size_segs_log  : natural := max_frame_size_bytes_log - bytes_to_segs_bits;

  -- +1 to make sure there are enough bits to actually represent the number
  -- E.g. Representing 8 takes 4 bits but f_log2_ceil(8) = 3
  constant eop_empty_bits  : natural := f_log2_ceil((seg_width_bytes-1)+1);

  constant max_frame_size_segs      : natural := f_div_ceil(max_frame_size_bytes,seg_width_bytes);
  constant max_frame_size_segs_log2 : natural := f_log2_ceil(max_frame_size_segs);

  constant rd_pipe_lat            : natural := 4;
  constant meta_fifo_rd_lat       : natural := 4;
  constant meta_fifo_compare_bits : natural := maxintarray((f_log2_ceil(meta_fifo_rd_lat), f_log2_ceil(max_pkts)+1));

  constant rd_lat                 : natural := 4;
  ---------------------------------------------------
  -- Types
  ---------------------------------------------------
  type read_state_t is (
    idle,
    read_wait,
    read
  );

  type unsigned_array_pipe is array(natural range <>) of unsigned_array;

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  -- signals with _pipe are available at any pipeline stage except the one it is assigned in
  -- signals without _pipe are only available in the next state
  signal meta_fifo_rd_en_pipe    : std_logic_vector(meta_fifo_rd_lat-1 downto 0);
  
  -- Assigned in Stage 0
  signal read_state              : read_state_t;
  signal sop_word                : std_logic;
  signal rd_offset               : unsigned(num_segs_log-1 downto 0);
  signal next_rd_offset          : unsigned(num_segs_log-1 downto 0);
  signal sop_index_raw           : unsigned(num_segs_log-1 downto 0);
  signal rd_sop_loc_reg          : std_logic_vector(num_segs_log-1 downto 0);
  signal rd_byte_length_reg      : std_logic_vector(max_frame_size_bytes_log downto 0);
 -- Make seg_cnt the same size as rd_byte_length since bytes_to_segs returns an SLV the same length as the input
  signal seg_cnt                 : unsigned(max_frame_size_segs_log downto 0);
  signal rd_segs                 : unsigned(max_frame_size_segs_log downto 0);
  signal bytes_on_eop            : unsigned(max_frame_size_bytes_log downto 0);
  signal segs_on_eop             : unsigned(max_frame_size_segs_log downto 0);
  signal rd_en_raw_pipe          : slv_array(rd_lat-1 downto 1)(num_segs-1 downto 0);
  signal rd_valid_pipe           : std_logic_vector(rd_lat-1 downto 1);
  signal shift_index_pipe        : unsigned_array_pipe(rd_lat-1 downto 1)(num_segs-1 downto 0)(num_segs_log-1 downto 0);
  signal sop_segs                : unsigned(num_segs_log downto 0);
  signal rd_sop_raw_pipe         : slv_array(rd_lat-1 downto 1)(num_segs-1 downto 0);
  signal rd_eop_raw_pipe         : slv_array(rd_lat-1 downto 1)(num_segs-1 downto 0);

  -- Assigned in Stage 1
  signal rd_en_shifted           : std_logic_vector(num_segs-1 downto 0);
  signal rd_eop_shifted_pipe     : slv_array(rd_lat-1 downto 2)(num_segs-1 downto 0);
  signal eop_empty_bytes_full    : unsigned_array(num_segs-1 downto 0)(max_frame_size_bytes_log downto 0);

  -- Assigned in Stage 2
  signal current_pkt_ram_rd_addr : slv_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0);
  signal next_pkt_ram_rd_addr    : unsigned_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0);
  signal eop_empty_bytes_trunc   : unsigned_array(num_segs-1 downto 0)(eop_empty_bits-1 downto 0);
begin

  meta_fifo_rd_en  <= meta_fifo_rd_en_pipe(0);
  rd_pkt_avail     <= meta_fifo_rd_valid;
  rd_pkt_blen      <= meta_fifo_rd_blen;

  p_rd : process(rd_clk, rd_rst)
    procedure reset is
    begin
      meta_fifo_rd_en_pipe <= (others=>'0');
      read_state               <= idle;
      sop_word                 <= '0';
      rd_offset                <= to_unsigned(0,rd_offset'length);
      next_rd_offset           <= to_unsigned(0,rd_offset'length);
      sop_index_raw            <= to_unsigned(num_segs-1,sop_index_raw'length);
      rd_sop_loc_reg           <= (others=>'0');
      rd_byte_length_reg       <= (others=>'0');
      seg_cnt                  <= (others=>'0');
      rd_segs                  <= (others=>'0');
      bytes_on_eop             <= (others=>'0');
      segs_on_eop              <= (others=>'0');
      rd_valid_pipe            <= (others=>'0');
      rd_en_raw_pipe           <= (others=>(others=>'0'));
      shift_index_pipe         <= (others=>(others=>(others=>'0')));
      sop_segs                 <= (others=>'0');
      rd_sop_raw_pipe          <= (others=>(others=>'0'));
      rd_eop_raw_pipe          <= (others=>(others=>'0'));
      -- Assigned in Stage 1
      rd_en_shifted            <= (others=>'0');
      rd_eop_shifted_pipe      <= (others=>(others=>'0'));
      eop_empty_bytes_full     <= (others=>(others=>'0'));
      -- Assigned in Stage 2
      current_pkt_ram_rd_addr  <= (others=>(others=>'0'));
      next_pkt_ram_rd_addr     <= (others=>(others=>'0'));
      seg_bus_if_null(rd_seg_bus_if);
      eop_empty_bytes_trunc    <= (others=>(others=>'0'));
      rd_sop                   <= (others=>'0');
      rd_seg_en                <= (others=>'0');
      rd_eop                   <= (others=>'0');
    end procedure;
    variable v_next_sop_index_raw : unsigned(num_segs_log-1 downto 0);
    variable v_next_rd_offset     : unsigned(num_segs_log-1 downto 0);
    variable v_next_seg_cnt       : unsigned(seg_cnt'range);
  begin
    if(arst0_srst1='0' and rd_rst=rst_act_lvl) then -- Async reset
      reset;
    elsif(rd_clk'event and rd_clk='1') then
      if(arst0_srst1='1' and rd_rst=rst_act_lvl) then -- Sync reset
        reset;
      else
        ------------------------------
        -- Pipelines
        ------------------------------
        -- Valid from Stage 0
        meta_fifo_rd_en_pipe(meta_fifo_rd_lat-1 downto 1) <= meta_fifo_rd_en_pipe(meta_fifo_rd_lat-2 downto 0);

        -- Valid from Stage 1
        rd_en_raw_pipe(rd_lat-1 downto 2)   <= rd_en_raw_pipe(rd_lat-2 downto 1);
        shift_index_pipe(rd_lat-1 downto 2) <= shift_index_pipe(rd_lat-2 downto 1);
        rd_valid_pipe(rd_lat-1 downto 2)    <= rd_valid_pipe(rd_lat-2 downto 1);
        rd_sop_raw_pipe(rd_lat-1 downto 2)  <= rd_sop_raw_pipe(rd_lat-2 downto 1);
        rd_eop_raw_pipe(rd_lat-1 downto 2)  <= rd_eop_raw_pipe(rd_lat-2 downto 1);

        -- Valid from Stage 2
        rd_eop_shifted_pipe(rd_lat-1 downto 3) <= rd_eop_shifted_pipe(rd_lat-2 downto 2);
        

        ------------------------------
        -- Meta FIFO Reader
        ------------------------------
        -- Note: Count/empty only valid while not being read
        --       There is significant delay between the rd_en and the fifo count/empty update
        --       Make sure the total rd_en count over the pipe latency doesn't exceed the reported depth
        meta_fifo_rd_en_pipe(0) <= '0'; -- DEFAULT
        if(to_unsigned(f_sum_slv(meta_fifo_rd_en_pipe),meta_fifo_compare_bits)<resize(unsigned(meta_fifo_rd_count),meta_fifo_compare_bits)) then
          meta_fifo_rd_en_pipe(0) <= '1';
        end if;

        ------------------------------
        -- Stage 0
        ------------------------------
        case(read_state) is
          when idle =>
            -- Safe to let these update outside of rd_req='1' since
            -- rd_req='1' will transition away from this state
            -- registering the correct values
            rd_sop_raw_pipe(1) <= (others=>'0');
            rd_eop_raw_pipe(1) <= (others=>'0');
            sop_word           <= '1';
            rd_byte_length_reg <= rd_byte_length;
            seg_cnt            <= bytes_to_segs(unsigned(rd_byte_length),seg_width_bytes);
            rd_segs            <= bytes_to_segs(unsigned(rd_byte_length),seg_width_bytes);
            rd_sop_loc_reg     <= rd_sop_loc;
            sop_segs           <= (resize("0",sop_segs'length-rd_sop_loc'length) & unsigned(rd_sop_loc))+1;
            for seg in num_segs-1 downto 0 loop
              -- Generate only the correct number of rd_ens here starting at the requested SOP location
              -- Shift them into place later
              rd_en_raw_pipe(1)(seg) <= '0'; -- DEFAULT
              if(seg<=unsigned(rd_sop_loc)) then
                rd_en_raw_pipe(1)(seg) <= '1';
              end if;
            end loop;

            for dst_seg in num_segs-1 downto 0 loop
              -- For each "destination" segment of the pkt_ram, generate source segments indices from the rd_en_raw (which is formatted based on rd_sop_loc).
              -- The contents of shift_index_pipe(*)(dst_seg) refers to which segment of rd_en_raw needs to be applied to the read address of the dst_seg pkt RAM.
              -- For example if shift_index_pipe(1)(13)=3, rd_en_raw(3) should be applied to the read address of the pkt RAM for segment 13 (internal)
              shift_index_pipe(1)(dst_seg) <= dst_seg - (num_segs-1-rd_offset-unsigned(rd_sop_loc));
            end loop;

            rd_valid_pipe(1)   <= '0'; -- DEFAULT
            rd_sop_raw_pipe(1) <= (others=>'0'); -- DEFAULT
            if(rd_req='1') then
              if(rd_pacing='1') then
                rd_valid_pipe(1) <= '1';
                -- Format an SOP signal
                for seg in num_segs-1 downto 0 loop
                  if(seg=unsigned(rd_sop_loc)) then
                    rd_sop_raw_pipe(1)(seg) <= '1';
                  end if;
                end loop;
                read_state <= read;
              else
                read_state <= read_wait;
              end if;
            end if;

          when read_wait =>
            -- Waiting on MAC to release backpressure
            rd_valid_pipe(1)   <= '0'; -- DEFAULT
            rd_sop_raw_pipe(1) <= (others=>'0'); -- DEFAULT
            if(rd_pacing='1') then
              rd_valid_pipe(1) <= '1';
              -- Format an SOP signal
              for seg in num_segs-1 downto 0 loop
                if(seg=unsigned(rd_sop_loc)) then
                  rd_sop_raw_pipe(1)(seg) <= '1';
                end if;
              end loop;
              read_state <= read;
            end if;

          when read =>
            rd_valid_pipe(1)   <= '0'; -- DEFAULT
            rd_en_raw_pipe(1)  <= (others=>'0'); -- DEFAULT
            rd_sop_raw_pipe(1) <=  (others=>'0'); -- DEFAULT
            rd_eop_raw_pipe(1) <= (others=>'0'); -- DEFAULT
            v_next_seg_cnt     := (others=>'0'); -- DEFAULT
            if(rd_pacing='1') then

              if(sop_word='1') then
                -- First word/partial word
                sop_word <= '0'; -- No longer SOP next cycle

                -- seg_cnt % num_segs --> number of remaining segments on the last cycle
                -- sop_index_raw finds the location of the next packet possible packet on the bus (not the pkt RAM)
                -- sop_index_raw resets with every packet
                -- It is used to find the correct number of rd_en_raws on the EOP cycle of the current packet
                v_next_sop_index_raw :=  unsigned(rd_sop_loc_reg) - seg_cnt(num_segs_log-1 downto 0);

                -- rd_offset finds the location of the next actual packet in the pkt RAM (not the location on the bus)
                -- rd_offset is cummulative until the buffer is reset
                v_next_rd_offset := rd_offset + seg_cnt(num_segs_log-1 downto 0);

                -- Subtract off the segments being read out right now (sop_segs)
                v_next_seg_cnt := seg_cnt - sop_segs;
              else
                v_next_sop_index_raw := sop_index_raw; -- Only update sop_index_raw once on SOP
                v_next_rd_offset := rd_offset; -- Only update rd_offset once on SOP
                v_next_seg_cnt := seg_cnt - num_segs;
              end if;
              sop_index_raw <= v_next_sop_index_raw;
              rd_offset <= v_next_rd_offset;
              seg_cnt   <= v_next_seg_cnt;

              rd_valid_pipe(1) <= '1'; -- DEFAULT
              if(v_next_seg_cnt<=num_segs) then
                -- Finish up current packet
                for seg in num_segs-1 downto 0 loop
                  if(seg=v_next_sop_index_raw+1) then
                    rd_eop_raw_pipe(1)(seg) <= '1';
                  end if;
                  if(to_unsigned(seg,v_next_sop_index_raw'length)>v_next_sop_index_raw or v_next_seg_cnt=num_segs) then
                    rd_en_raw_pipe(1)(seg) <= '1';
                  else
                    rd_en_raw_pipe(1)(seg) <= '0';
                  end if;
                end loop;
                bytes_on_eop <= unsigned(rd_byte_length_reg);
                segs_on_eop  <= rd_segs;

                -- Look for the next request starting this cycle too
                if(rd_req='1' and v_next_seg_cnt/=num_segs) then
                  -- Continue on with the next packet immediately
                  rd_en_raw_pipe(1)  <= (others=>'1'); -- OVERRIDE (Guaranteed to use all segments because we don't currently allow packets < 1 word)
                  sop_word           <= '1';
                  rd_sop_loc_reg     <= rd_sop_loc;
                  rd_byte_length_reg <= rd_byte_length;
                  seg_cnt            <= bytes_to_segs(unsigned(rd_byte_length),seg_width_bytes);
                  rd_segs            <= bytes_to_segs(unsigned(rd_byte_length),seg_width_bytes);
                  sop_segs           <= (resize("0",sop_segs'length-rd_sop_loc'length) & unsigned(rd_sop_loc))+1;
                  read_state         <= read;
                  for seg in num_segs-1 downto 0 loop
                    -- Format an SOP signal
                    rd_sop_raw_pipe(1)(seg) <= '0'; -- DEFAULT
                    if(seg=unsigned(rd_sop_loc)) then
                      rd_sop_raw_pipe(1)(seg) <= '1';
                    end if;
                  end loop;

                  for dst_seg in num_segs-1 downto 0 loop
                    -- For each "destination" segment of the pkt_ram, generate source segments indices from the rd_en_raw (which is formatted based on rd_sop_loc).
                    -- The contents of shift_index_pipe(*)(dst_seg) refers to which segment of rd_en_raw needs to be applied to the read address of the dst_seg pkt RAM.
                    -- For example if shift_index_pipe(1)(13)=3, rd_en_raw(3) should be applied to the read address of the pkt RAM for segment 13 (internal)
                    shift_index_pipe(1)(dst_seg) <= dst_seg - (num_segs-1-v_next_rd_offset-unsigned(rd_sop_loc));
                  end loop;
                else
                  read_state <= idle;
                end if;
              else
                rd_en_raw_pipe(1)  <= (others=>'1');
              end if;
            end if;
        end case;

        ------------------------------
        -- Stage 1
        ------------------------------
        -- Shift the rd_en_raw to match to offset into the pkt RAM
        rd_en_shifted <= (others=>'0'); -- DEFAULT
        rd_eop_shifted_pipe(2) <= (others=>'0');
        if(rd_valid_pipe(1)='1') then
          for seg in num_segs-1 downto 0 loop
            rd_en_shifted(seg) <= rd_en_raw_pipe(1)(to_integer(shift_index_pipe(1)(seg)));
            rd_eop_shifted_pipe(2)(seg) <= rd_eop_raw_pipe(1)(to_integer(shift_index_pipe(1)(seg)));
            if(rd_eop_raw_pipe(1)(seg)='1') then
              eop_empty_bytes_full(seg) <= segs_to_bytes(segs_on_eop,seg_width_bytes) - bytes_on_eop;
            else
              eop_empty_bytes_full(seg) <= (others=>'0');
            end if;
          end loop;
        end if;

        ------------------------------
        -- Stage 2
        ------------------------------
        -- Manage addresses
        for seg in num_segs-1 downto 0 loop
          next_pkt_ram_rd_addr(seg)  <= next_pkt_ram_rd_addr(seg) + rd_en_shifted(seg);
          assert (eop_empty_bytes_full(seg)<to_unsigned(2**eop_empty_bits,eop_empty_bytes_full'length)) report "packet_buffer_reader: Detected invalid number of bytes for eop_empty." severity error;
          eop_empty_bytes_trunc(seg) <= eop_empty_bytes_full(seg)(eop_empty_bits-1 downto 0);
        end loop;

        ------------------------------
        -- Stage 3
        ------------------------------
        rd_seg_bus_if.valid <= rd_valid_pipe(3);
        rd_sop    <= rd_sop_raw_pipe(3);
        rd_seg_en <= rd_en_raw_pipe(3);
        rd_eop    <= rd_eop_raw_pipe(3);

        for dst_seg in num_segs-1 downto 0 loop
          -- Format the seg_bus_if
          if(rd_en_raw_pipe(3)(dst_seg)='1') then
            -- The *_raw signals were computed based on the requested SOP location
            -- Use them directly
            if(rd_eop_raw_pipe(3)(dst_seg)='1') then
              rd_seg_bus_if.inframe(dst_seg) <= '0';
              rd_seg_bus_if.eop_empty(dst_seg) <= std_logic_vector(eop_empty_bytes_trunc(dst_seg));
            else
              rd_seg_bus_if.inframe(dst_seg) <= '1';
              rd_seg_bus_if.eop_empty(dst_seg) <= (rd_seg_bus_if.eop_empty(0)'range=>'0');
            end if;
            -- The contents of shift_index_pipe(*)(dst_seg) refers to which segment of rd_en_raw was applied to the address of the dst_seg pkt RAM.
            -- Do a reverse look-up.
            -- Find which pkt RAM segment (src_seg) needs to go to the requested output location of the seg_bus_if (dst_seg)
            for src_seg in num_segs-1 downto 0 loop
              if(shift_index_pipe(3)(src_seg)=dst_seg) then
                rd_seg_bus_if.data(dst_seg) <= pkt_ram_rd_data(src_seg);
              end if;
            end loop;
          else
            rd_seg_bus_if.inframe(dst_seg) <= '0';
            rd_seg_bus_if.data(dst_seg) <= (rd_seg_bus_if.data(0)'range=>'0');
            rd_seg_bus_if.eop_empty(dst_seg) <= (rd_seg_bus_if.eop_empty(0)'range=>'0');
          end if;
        end loop;
      end if;
    end if;
  end process;

  g_ram_addrs : for seg in num_segs-1 downto 0 generate
  begin
    pkt_ram_rd_addr(seg) <= std_logic_vector(next_pkt_ram_rd_addr(seg));
  end generate;

end architecture;