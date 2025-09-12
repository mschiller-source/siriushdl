--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Manages read side of the packet buffer.
-- See comments in packet_buffer.vhd for more details.
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  
library siriushdl;
  use siriushdl.pkg_sirius_def.maxintarray;
  use siriushdl.pkg_sirius_def.f_div_ceil;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.f_sum_slv;
  use siriushdl.pkg_sirius_def.integer_array;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.unsigned_array;
  use siriushdl.seg_bus_package_common.all;

entity packet_buffer_reader_1_0 is
  generic (
    arst0_srst1          : std_logic;
    rst_act_lvl          : std_logic;
    seg_bus_width        : natural;
    num_segs             : natural;
    pkt_ram_depth_log    : natural;
    max_frame_size_bytes : natural;
    max_pkts             : natural;
    async                : boolean
  );
  port (
    ----------------------------
    -- System Interface
    ----------------------------
    rd_clk               : in  std_logic;
    rd_arst              : in  std_logic;
    rd_srst              : in  std_logic;

    -- Available Packets
    rd_pkt_avail         : out std_logic;
    rd_pkt_abort         : out std_logic;
    rd_pkt_blen          : out std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0);

    -- Rd Requests
    rd_req               : in  std_logic;
    rd_abort             : in  std_logic;
    rd_short             : in  std_logic;
    rd_sop_loc           : in  std_logic_vector(f_log2_ceil(num_segs)-1 downto 0);
    rd_byte_length       : in  std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0);

    -- Rd Segmented Bus
    rd_opp               : in  std_logic;
    rd_seg_bus_if        : out seg_bus_if_record;
    rd_sop               : out std_logic_vector(num_segs-1 downto 0);
    rd_seg_en            : out std_logic_vector(num_segs-1 downto 0);
    rd_eop               : out std_logic_vector(num_segs-1 downto 0);

    -- Rd Status
    rd_req_err           : out std_logic;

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
    meta_fifo_rd_abort   : in  std_logic;
    meta_fifo_rd_blen    : in  std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0)
  );
end entity;

architecture rtl of packet_buffer_reader_1_0 is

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

  --constant max_frame_size_segs      : natural := f_div_ceil(max_frame_size_bytes,seg_width_bytes);
  --constant max_frame_size_segs_log2 : natural := f_log2_ceil(max_frame_size_segs);

  constant meta_fifo_rd_lat         : natural := 4;
  constant meta_fifo_compare_bits   : natural := maxintarray((f_log2_ceil(meta_fifo_rd_lat), f_log2_ceil(max_pkts)+1));

  constant rd_lat                   : natural := 4;

  ---------------------------------------------------
  -- Types
  ---------------------------------------------------
  type pkt_rd_req_t is record
    abort        : std_logic;
    short        : std_logic;
    sop_loc      : unsigned(num_segs_log-1 downto 0);
    next_sop_loc : unsigned(num_segs_log-1 downto 0);
    blen         : unsigned(max_frame_size_bytes_log downto 0);
    slen         : unsigned(max_frame_size_segs_log downto 0);
    sop_segs     : unsigned(max_frame_size_segs_log downto 0);
  end record;

  constant pkt_rd_req_null : pkt_rd_req_t := (
    abort        => '0',
    short        => '0',
    sop_loc      => (others=>'0'),
    next_sop_loc => (others=>'0'),
    blen         => (others=>'0'),
    slen         => (others=>'0'),
    sop_segs     => (others=>'0')
  );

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

  -- Read Request
  signal rd_req_i                : std_logic;
  signal prov_rd_en              : std_logic;
  signal req_data                : pkt_rd_req_t;

  -- Assigned in Stage 0
  signal read_state              : read_state_t;
  signal rd_offset               : unsigned(num_segs_log-1 downto 0);
  signal next_rd_offset          : unsigned(num_segs_log-1 downto 0);
  signal sop_index_raw           : unsigned(num_segs_log-1 downto 0); -- @suppress "Signal sop_index_raw is never read"
  signal next_sop_index_raw      : unsigned(num_segs_log-1 downto 0);
  signal rd_sop_loc_reg          : std_logic_vector(num_segs_log-1 downto 0); -- @suppress "Signal rd_sop_loc_reg is never read"
  signal rd_abort_reg            : std_logic;
  signal rd_short_reg            : std_logic;
  signal rd_byte_length_reg      : unsigned(max_frame_size_bytes_log downto 0);
  signal rd_seg_length_reg       : unsigned(max_frame_size_segs_log downto 0);
 -- Make seg_cnt the same size as rd_byte_length since bytes_to_segs returns an SLV the same length as the input
  signal seg_cnt                 : unsigned(max_frame_size_segs_log downto 0);
  signal rd_segs                 : unsigned(max_frame_size_segs_log downto 0); -- @suppress "Signal rd_segs is never read"
  signal bytes_on_eop            : unsigned(max_frame_size_bytes_log downto 0);
  signal segs_on_eop             : unsigned(max_frame_size_segs_log downto 0);
  signal data_valid_pipe         : std_logic_vector(rd_lat-1 downto 1);
  signal inframe_pipe            : slv_array(rd_lat-1 downto 1)(num_segs-1 downto 0);
  signal rd_en_pipe              : slv_array(rd_lat-1 downto 1)(num_segs-1 downto 0);
  signal eop_abort_mask_pipe     : slv_array(rd_lat-1 downto 1)(num_segs-1 downto 0);
  signal use_eop_abort_mask_pipe : std_logic_vector(rd_lat-1 downto 1);
  signal sop_abort_mask_pipe     : slv_array(rd_lat-1 downto 1)(num_segs-1 downto 0);
  signal use_sop_abort_mask_pipe : std_logic_vector(rd_lat-1 downto 1);
  signal abort_mask_pipe         : std_logic_vector(rd_lat-1 downto 1);
  signal rd_valid_pipe           : std_logic_vector(rd_lat-1 downto 1);
  signal shift_index_pipe        : unsigned_array_pipe(rd_lat-1 downto 1)(num_segs-1 downto 0)(num_segs_log-1 downto 0);
  signal rd_sop_raw_pipe         : slv_array(rd_lat-1 downto 1)(num_segs-1 downto 0);
  signal rd_eop_raw_pipe         : slv_array(rd_lat-1 downto 1)(num_segs-1 downto 0);

  -- Assigned in Stage 1
  signal rd_en_shifted           : std_logic_vector(num_segs-1 downto 0);
  signal eop_empty_bytes_full    : unsigned_array(num_segs-1 downto 0)(max_frame_size_bytes_log downto 0);

  -- Assigned in Stage 2
  signal next_pkt_ram_rd_addr    : unsigned_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0);
  signal eop_empty_bytes_trunc   : unsigned_array(num_segs-1 downto 0)(eop_empty_bits-1 downto 0);

  -- Assigned in Stage 3
  signal rd_seg_bus_if_ctrl      : seg_bus_if_ctrl_record(
                                    inframe(num_segs-1 downto 0),
                                    eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                   );
  signal rd_seg_bus_if_data      : slv_array(num_segs-1 downto 0)(seg_width_bits-1 downto 0);                                 
    
begin

  meta_fifo_rd_en  <= meta_fifo_rd_en_pipe(0);
  rd_pkt_avail     <= meta_fifo_rd_valid;
  rd_pkt_abort     <= meta_fifo_rd_abort;
  rd_pkt_blen      <= meta_fifo_rd_blen;

  p_rd_ctrl : process(rd_clk, rd_arst)
    procedure reset is
    begin
      meta_fifo_rd_en_pipe <= (others=>'0');
      -- Read Requests
      rd_req_i                 <= '0';
      prov_rd_en               <= '0';
      req_data                 <= pkt_rd_req_null;
      -- Assigned in Stage 0
      read_state               <= idle;
      rd_offset                <= to_unsigned(0,rd_offset'length);
      next_rd_offset           <= to_unsigned(0,rd_offset'length);
      sop_index_raw            <= to_unsigned(num_segs-1,sop_index_raw'length);
      rd_sop_loc_reg           <= (others=>'0');
      rd_abort_reg             <= '0';
      rd_short_reg             <= '0';
      rd_byte_length_reg       <= (others=>'0');
      seg_cnt                  <= (others=>'0');
      rd_segs                  <= (others=>'0');
      bytes_on_eop             <= (others=>'0');
      segs_on_eop              <= (others=>'0');
      rd_valid_pipe            <= (others=>'0');
      data_valid_pipe          <= (others=>'0');
      inframe_pipe             <= (others=>(others=>'0'));
      rd_en_pipe               <= (others=>(others=>'0'));
      abort_mask_pipe          <= (others=>'0');
      eop_abort_mask_pipe      <= (others=>(others=>'0'));
      use_eop_abort_mask_pipe  <= (others=>'0');
      sop_abort_mask_pipe      <= (others=>(others=>'0'));
      use_sop_abort_mask_pipe  <= (others=>'0');
      shift_index_pipe         <= (others=>(others=>(others=>'0')));
      rd_sop_raw_pipe          <= (others=>(others=>'0'));
      rd_eop_raw_pipe          <= (others=>(others=>'0'));
      rd_req_err               <= '0';
      -- Assigned in Stage 1
      rd_en_shifted            <= (others=>'0');
      eop_empty_bytes_full     <= (others=>(others=>'0'));
      -- Assigned in Stage 2
      next_pkt_ram_rd_addr     <= (others=>(others=>'0'));
      seg_bus_if_ctrl_null(rd_seg_bus_if_ctrl);
      eop_empty_bytes_trunc    <= (others=>(others=>'0'));
      rd_sop                   <= (others=>'0');
      rd_seg_en                <= (others=>'0');
      rd_eop                   <= (others=>'0');
      next_sop_index_raw       <= (others=>'0');
      rd_seg_length_reg        <= (others=>'0');
    end procedure;
    variable v_next_shift_index   : unsigned(num_segs_log-1 downto 0);
  begin
    if(arst0_srst1='0' and rd_arst=rst_act_lvl) then -- Async reset
      reset;
    elsif(rd_clk'event and rd_clk='1') then
      if(arst0_srst1='1' and rd_srst=rst_act_lvl) then -- Sync reset
        reset;
      else
        ------------------------------
        -- Meta FIFO Reader
        ------------------------------
        if(async) then
          -- The metadata FIFO is only needed for async mode
          meta_fifo_rd_en_pipe(meta_fifo_rd_lat-1 downto 1) <= meta_fifo_rd_en_pipe(meta_fifo_rd_lat-2 downto 0);

          -- Note: Count/empty only valid while not being read
          --       There is significant delay between the rd_en and the fifo count/empty update
          --       Make sure the total rd_en count over the pipe latency doesn't exceed the reported depth
          meta_fifo_rd_en_pipe(0) <= '0'; -- DEFAULT
          if(to_unsigned(f_sum_slv(meta_fifo_rd_en_pipe),meta_fifo_compare_bits)<resize(unsigned(meta_fifo_rd_count),meta_fifo_compare_bits)) then
            meta_fifo_rd_en_pipe(0) <= '1';
          end if;
        else
          -- The metadata FIFO isn't necessary in synchronous mode
          -- Metadata is passed directly from the write side to the read side
          meta_fifo_rd_en_pipe <= (others=>'0');
        end if;
        ------------------------------
        -- Pipelines
        ------------------------------

        -- Valid from Stage 1
        data_valid_pipe(rd_lat-1 downto 2)         <= data_valid_pipe(rd_lat-2 downto 1);
        inframe_pipe(rd_lat-1 downto 2)            <= inframe_pipe(rd_lat-2 downto 1);
        rd_en_pipe(rd_lat-1 downto 2)              <= rd_en_pipe(rd_lat-2 downto 1);
        abort_mask_pipe(rd_lat-1 downto 2)         <= abort_mask_pipe(rd_lat-2 downto 1);
        eop_abort_mask_pipe(rd_lat-1 downto 2)     <= eop_abort_mask_pipe(rd_lat-2 downto 1);
        use_eop_abort_mask_pipe(rd_lat-1 downto 2) <= use_eop_abort_mask_pipe(rd_lat-2 downto 1);
        sop_abort_mask_pipe(rd_lat-1 downto 2)     <= sop_abort_mask_pipe(rd_lat-2 downto 1);
        use_sop_abort_mask_pipe(rd_lat-1 downto 2) <= use_sop_abort_mask_pipe(rd_lat-2 downto 1);
        shift_index_pipe(rd_lat-1 downto 2)        <= shift_index_pipe(rd_lat-2 downto 1);
        rd_valid_pipe(rd_lat-1 downto 2)           <= rd_valid_pipe(rd_lat-2 downto 1);
        rd_sop_raw_pipe(rd_lat-1 downto 2)         <= rd_sop_raw_pipe(rd_lat-2 downto 1);
        rd_eop_raw_pipe(rd_lat-1 downto 2)         <= rd_eop_raw_pipe(rd_lat-2 downto 1);


        ------------------------------
        -- Read Request
        ------------------------------
        -- Store off the requests as they are made
        -- Pre-compute a few thing before handing off to the read state machine
        rd_req_i <= '0'; -- DEFAULT
        if(rd_req='1') then
          -- Store the results in flops for easy access
          rd_req_i              <= '1';
          req_data.abort        <= rd_abort;
          req_data.short        <= rd_short;
          req_data.sop_loc      <= unsigned(rd_sop_loc);
          -- rd_seg_length % num_segs --> number of remaining segments on the last cycle (assuming the packet starts on the first segment 15)
          -- next_sop_loc finds the location of the next packet possible packet on the bus (not the pkt RAM)
          -- next_sop_loc resets with every packet
          -- It is used to find the correct number of rd_en_reals on the EOP cycle of the current packet
          req_data.next_sop_loc <= unsigned(rd_sop_loc) - bytes_to_segs(unsigned(rd_byte_length),seg_width_bytes)(num_segs_log-1 downto 0);
          req_data.blen         <= unsigned(rd_byte_length);
          req_data.slen         <= bytes_to_segs(unsigned(rd_byte_length),seg_width_bytes);
          req_data.sop_segs     <= (resize("0",req_data.sop_segs'length-rd_sop_loc'length) & unsigned(rd_sop_loc))+1;
        end if;
        prov_rd_en <= rd_opp;

        ------------------------------
        -- Stage 0
        ------------------------------
        -- data_valid to the MAC shoudl always mirror prov_rd_en (which is ultimately derived from MAC TX ready signal)
        data_valid_pipe(1) <= prov_rd_en;
        case(read_state) is
          when idle =>
            rd_eop_raw_pipe(1) <= (others=>'0');
            eop_abort_mask_pipe(1) <= (others=>'0');
            use_eop_abort_mask_pipe(1) <= '0';
            sop_abort_mask_pipe(1) <= (others=>'0');
            use_sop_abort_mask_pipe(1) <= '0';

            rd_en_pipe(1) <= (others=>'0'); -- DEFAULT
            inframe_pipe(1)  <= (others=>'0'); -- DEFAULT
            rd_valid_pipe(1)   <= '0'; -- DEFAULT
            rd_sop_raw_pipe(1) <= (others=>'0'); -- DEFAULT
            if(rd_req_i='1') then
              for seg in num_segs-1 downto 0 loop
                -- Generate the correct number of rd_ens here starting at the requested SOP location
                -- Shift them into place later to match the location of the rd_offset
                if(req_data.short='0') then
                  -- Guaranteed to take more than one cycle
                  if(seg<=req_data.sop_loc) then
                    rd_en_pipe(1)(seg) <= '1';
                    inframe_pipe(1)(seg) <= '1';
                  end if;
                else
                  -- Guaranteed to finish this cycle (which means next_sop_loc is applicable)
                  -- If next_sop_loc is not taken into account, the buffer will underflow
                  if(seg<=req_data.sop_loc and seg>req_data.next_sop_loc) then
                    rd_en_pipe(1)(seg) <= '1';
                    inframe_pipe(1)(seg) <= '1';
                    use_eop_abort_mask_pipe(1) <= '1';
                    eop_abort_mask_pipe(1)(seg) <= req_data.abort;
                  end if;
                  if(seg=req_data.next_sop_loc+1) then
                    rd_eop_raw_pipe(1)(seg) <= '1';
                  end if;
                end if;
              end loop;

              if(req_data.short='0') then
                bytes_on_eop <= (others=>'0');
                segs_on_eop  <= (others=>'0');
                -- rd_offset finds the location of the next actual packet in the pkt RAM (not the location on the bus)
                -- rd_offset is cummulative until the buffer is reset
                next_rd_offset <= rd_offset + req_data.slen(num_segs_log-1 downto 0);
              else
                -- Finish up current packet
                -- rd_offset finds the location of the next actual packet in the pkt RAM (not the location on the bus)
                -- rd_offset is cummulative until the buffer is reset
                -- Update rd_offset directly
                rd_offset <= rd_offset + req_data.slen(num_segs_log-1 downto 0);
                bytes_on_eop <= req_data.blen;
                segs_on_eop  <= req_data.slen;
              end if;

              for dst_seg in num_segs-1 downto 0 loop
                -- For each "destination" segment of the pkt_ram, generate source segments indices from the rd_en_real (which is formatted based on rd_sop_loc).
                -- The contents of shift_index_pipe(*)(dst_seg) refers to which segment of rd_en_real needs to be applied to the read address of the dst_seg pkt RAM.
                -- For example if shift_index_pipe(1)(13)=3, rd_en_real(3) should be applied to the read address of the pkt RAM for segment 13 (internal)
                shift_index_pipe(1)(dst_seg) <= dst_seg - (num_segs-1-rd_offset-req_data.sop_loc);
              end loop;

              -- Save off the byte length and seg length for 
              rd_abort_reg       <= req_data.abort;
              rd_short_reg       <= req_data.short;
              rd_byte_length_reg <= req_data.blen;
              rd_seg_length_reg  <= req_data.slen;

              -- rd_seg_length % num_segs --> number of remaining segments on the last cycle (assuming the packet starts on the first segment 15)
              -- sop_index_raw finds the location of the next packet possible packet on the bus (not the pkt RAM)
              -- sop_index_raw resets with every packet
              -- It is used to find the correct number of rd_en_reals on the EOP cycle of the current packet
              --next_sop_index_raw <= req_data.sop_loc - req_data.slen(num_segs_log-1 downto 0);
              next_sop_index_raw <= req_data.next_sop_loc;

            
              -- Subtract off the segments being read out right now (sop_segs)
              seg_cnt <= req_data.slen - req_data.sop_segs;

              if(prov_rd_en='1') then
                -- Format seg_bus_if and debug signals
                rd_valid_pipe(1) <= '1';
                abort_mask_pipe(1) <= req_data.abort;
                for seg in num_segs-1 downto 0 loop
                  if(seg=unsigned(rd_sop_loc)) then
                    rd_sop_raw_pipe(1)(seg) <= '1';
                  end if;
                end loop;
                if(req_data.short='0') then
                 -- Packet cannot be finished in one clock; go to read
                  read_state <= read;
                else
                 -- Packet can be finished in one clock; never leave idle
                  read_state <= idle;
                end if;
              else
                read_state <= read_wait;
              end if;
            end if;

          when read_wait =>
            rd_req_err <= '0'; -- DEFAULT
            if(rd_req_i='1') then
              rd_req_err <= '1';
              assert (false) report "packet_buffer_reader.vhd: Got a read quest while still processing the last packet." severity failure;
            end if;

            -- Waiting on MAC to release backpressure
            rd_valid_pipe(1)   <= '0'; -- DEFAULT
            rd_sop_raw_pipe(1) <= (others=>'0'); -- DEFAULT
            if(prov_rd_en='1') then
              rd_valid_pipe(1) <= '1';
              abort_mask_pipe(1) <= rd_abort_reg;
              -- Format an SOP signal
              for seg in num_segs-1 downto 0 loop
                if(seg=unsigned(rd_sop_loc)) then
                  rd_sop_raw_pipe(1)(seg) <= '1';
                end if;
              end loop;
              if(rd_short_reg='0') then
               -- Packet cannot be finished in one clock; go to read
                read_state <= read;
              else
               -- Packet can be finished in one clock; never leave idle
                read_state <= idle;
              end if;
            end if;

          when read =>
            abort_mask_pipe(1) <= rd_abort_reg; -- DEFAULT
            eop_abort_mask_pipe(1) <= (others=>'0'); -- DEFAULT
            use_eop_abort_mask_pipe(1) <= '0'; -- DEFAULT
            sop_abort_mask_pipe(1) <= (others=>'0'); -- DEFAULT
            use_sop_abort_mask_pipe(1) <= '0'; -- DEFAULT
            rd_valid_pipe(1)   <= '0'; -- DEFAULT
            rd_en_pipe(1)  <= (others=>'0'); -- DEFAULT
            rd_sop_raw_pipe(1) <=  (others=>'0'); -- DEFAULT
            rd_eop_raw_pipe(1) <= (others=>'0'); -- DEFAULT
            rd_req_err         <= '0'; -- DEFAULT
            if(prov_rd_en='1') then
              rd_valid_pipe(1) <= '1';

              if(seg_cnt<=num_segs) then
                -- Finish up current packet
                use_eop_abort_mask_pipe(1) <= rd_abort_reg;
                for seg in num_segs-1 downto 0 loop
                  if(seg=next_sop_index_raw+1) then
                    rd_eop_raw_pipe(1)(seg) <= '1';
                  end if;
                  -- Note: next_sop_index_raw wraps to 15 when the last valid segment of a packet is on segment 0
                  --       Still need the rd_en_real for segment 0 so need an additional criterion to catch it
                  if(to_unsigned(seg,next_sop_index_raw'length)>next_sop_index_raw or seg_cnt=num_segs) then
                    rd_en_pipe(1)(seg) <= '1';
                    inframe_pipe(1)(seg) <= '1';
                    eop_abort_mask_pipe(1)(seg) <= rd_abort_reg;
                  else
                    rd_en_pipe(1)(seg) <= '0';
                    inframe_pipe(1)(seg) <= '0';
                  end if;
                end loop;
                rd_offset <= next_rd_offset;
                bytes_on_eop <= rd_byte_length_reg;
                segs_on_eop  <= rd_seg_length_reg;

                -- Look for the next request starting this cycle too
                if(rd_req_i='1' and seg_cnt/=num_segs) then
                  -- Continue on with the next packet immediately
                  if(rd_abort_reg='0' or req_data.abort='0') then
                    -- Even if the new packet is aborted, the previous one must be finished (rd_abort_reg='0')
                    -- Even if the previous packet is aborted, the new one must be started (req_data.abort='0')
                    abort_mask_pipe(1) <= '0';
                  else -- rd_abort_reg='1' and req_data.abort='1'
                    abort_mask_pipe(1) <= '1';
                  end if;
                  if(req_data.abort='1') then
                    for seg in num_segs-1 downto 0 loop
                      if(to_unsigned(seg,next_sop_index_raw'length)<=next_sop_index_raw) then
                        sop_abort_mask_pipe(1)(seg) <= '1';
                      end if;
                    end loop;
                  end if;
                  use_sop_abort_mask_pipe(1) <= req_data.abort;
                  rd_abort_reg       <= req_data.abort;
                  rd_byte_length_reg <= req_data.blen;
                  rd_seg_length_reg  <= req_data.slen;

                  assert(next_sop_index_raw=req_data.sop_loc) report "packet_buffer_reader.vhd: Add support for back-to-back packets with offset SOP locations." severity failure;

                  -- rd_seg_length % num_segs --> number of remaining segments on the last cycle (assuming the packet starts on the first segment 15)
                  -- sop_index_raw finds the location of the next packet possible packet on the bus (not the pkt RAM)
                  -- sop_index_raw resets with every packet
                  -- It is used to find the correct number of rd_en_reals on the EOP cycle of the current packet
                  ---next_sop_index_raw <= req_data.sop_loc - req_data.slen(num_segs_log-1 downto 0);
                  next_sop_index_raw <= req_data.next_sop_loc;

                  -- rd_offset finds the location of the next actual packet in the pkt RAM (not the location on the bus)
                  -- rd_offset is cummulative until the buffer is reset
                  next_rd_offset <= next_rd_offset + req_data.slen(num_segs_log-1 downto 0);

                  -- Subtract off the segments being read out right now (sop_segs)
                  seg_cnt <= req_data.slen - req_data.sop_segs; -- OVERRIDE

                  for dst_seg in num_segs-1 downto 0 loop
                    -- For each "destination" segment of the pkt_ram, generate source segments indices from the rd_en_real (which is formatted based on rd_sop_loc).
                    -- The contents of shift_index_pipe(*)(dst_seg) refers to which segment of rd_en_real needs to be applied to the read address of the dst_seg pkt RAM.
                    -- For example if shift_index_pipe(1)(13)=3, rd_en_real(3) should be applied to the read address of the pkt RAM for segment 13 (internal)
                    v_next_shift_index := dst_seg - (num_segs-1-next_rd_offset-req_data.sop_loc);
                    assert (shift_index_pipe(1)(dst_seg)=v_next_shift_index) report "packet_buffer_reader.vhd: Unexpected v_next_shift_index." severity failure;
                    shift_index_pipe(1)(dst_seg) <= v_next_shift_index;
                  end loop;

                  -- Continue formatting seg_bus_if and debug signals
                  rd_en_pipe(1)  <= (others=>'1'); -- OVERRIDE (Guaranteed to use all segments because we don't currently allow packets < 1 word)
                  inframe_pipe(1)  <= (others=>'1'); -- OVERRIDE (Guaranteed to use all segments because we don't currently allow packets < 1 word)
                  for seg in num_segs-1 downto 0 loop
                    -- Format an SOP signal
                    rd_sop_raw_pipe(1)(seg) <= '0'; -- DEFAULT
                    if(seg=unsigned(rd_sop_loc)) then
                      rd_sop_raw_pipe(1)(seg) <= '1';
                    end if;
                  end loop;

                  read_state <= read;
                else
                  abort_mask_pipe(1) <= rd_abort_reg;
                  read_state <= idle;
                end if;
              else
                if(rd_req_i='1') then
                  rd_req_err <= '1';
                  assert (false) report "packet_buffer_reader.vhd: Got a read quest while still processing the last packet." severity failure;
                end if;
                rd_valid_pipe(1)   <= '1';
                abort_mask_pipe(1) <= rd_abort_reg;
                rd_en_pipe(1)  <= (others=>'1');
                inframe_pipe(1)  <= (others=>'1');
                seg_cnt            <= seg_cnt - num_segs;
              end if;
            end if;
        end case;

        ------------------------------
        -- Stage 1
        ------------------------------
        -- Shift the rd_en_real to match to offset into the pkt RAM
        rd_en_shifted <= (others=>'0'); -- DEFAULT
        if(rd_valid_pipe(1)='1') then
          for seg in num_segs-1 downto 0 loop
            rd_en_shifted(seg) <= rd_en_pipe(1)(to_integer(shift_index_pipe(1)(seg)));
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
        rd_seg_bus_if_ctrl.valid <= data_valid_pipe(3);
        --rd_seg_bus_if_ctrl.valid <= rd_valid_pipe(3) and not abort_mask_pipe(3);
        rd_sop    <= rd_sop_raw_pipe(3);
        rd_seg_en <= rd_en_pipe(3);
        rd_eop    <= rd_eop_raw_pipe(3);

        -- Handle Controls in this process with a reset
        -- Handle rd_data separately in a process without a reset
        for dst_seg in num_segs-1 downto 0 loop
          -- Format the seg_bus_if
          --if(rd_en_pipe(3)(dst_seg)='1') then
            -- The *_raw signals were computed based on the requested SOP location
            -- Use them directly
            if(rd_eop_raw_pipe(3)(dst_seg)='1') then
              rd_seg_bus_if_ctrl.inframe(dst_seg) <= '0';
              rd_seg_bus_if_ctrl.eop_empty(dst_seg) <= std_logic_vector(eop_empty_bytes_trunc(dst_seg));
            else
              if(sop_abort_mask_pipe(3)(dst_seg)='1') then
                rd_seg_bus_if_ctrl.inframe(dst_seg) <= '0'; -- inframe_pipe(3)(dst_seg) and not sop_abort_mask_pipe(3)(dst_seg); -- IF aborting, to zero out asserted segments on the SOP cycle (it could be sharing valid with an unerrored packet that is ending)
              elsif(eop_abort_mask_pipe(3)(dst_seg)='1') then
                rd_seg_bus_if_ctrl.inframe(dst_seg) <= '0'; -- inframe_pipe(3)(dst_seg) and not eop_abort_mask_pipe(3)(dst_seg); -- IF aborting, zero out asserted segments on the EOP cycle (it could be sharing valid with an unerrored packet that is starting)
              else -- in pkt but not SOP or EOP
                rd_seg_bus_if_ctrl.inframe(dst_seg) <= inframe_pipe(3)(dst_seg) and not abort_mask_pipe(3); -- IF aborting, zero out asserted segments in the middle of the packet
              end if;
              rd_seg_bus_if_ctrl.eop_empty(dst_seg) <= (rd_seg_bus_if_ctrl.eop_empty(0)'range=>'0');
            end if;
          --else
          --  rd_seg_bus_if_ctrl.inframe(dst_seg) <= '0';
          --  rd_seg_bus_if_ctrl.eop_empty(dst_seg) <= (rd_seg_bus_if_ctrl.eop_empty(0)'range=>'0');
          --end if;
        end loop;
      end if;
    end if;
  end process;

  p_rd_data : process(rd_clk)
  begin
    if(rd_clk'event and rd_clk='1') then
        ------------------------------
        -- Stage 3
        ------------------------------
        -- Handle rd_data in this process without a reset
        -- Handle Controls in this process with a reset
        for dst_seg in num_segs-1 downto 0 loop
          if(inframe_pipe(3)(dst_seg)='1') then
            -- The contents of shift_index_pipe(*)(dst_seg) refers to which segment of rd_en_real was applied to the address of the dst_seg pkt RAM.
            -- Do a reverse look-up.
            -- Find which pkt RAM segment (src_seg) needs to go to the requested output location of the seg_bus_if (dst_seg)
            for src_seg in num_segs-1 downto 0 loop
              if(shift_index_pipe(3)(src_seg)=dst_seg) then
                rd_seg_bus_if_data(dst_seg) <= pkt_ram_rd_data(src_seg);
              end if;
            end loop;
          else
            rd_seg_bus_if_data(dst_seg) <= (rd_seg_bus_if.data(0)'range=>'0');
          end if;
        end loop;
    end if;
  end process;

  -- Assign outputs from the end of the pipeline
  rd_seg_bus_if.valid     <= rd_seg_bus_if_ctrl.valid;
  rd_seg_bus_if.inframe   <= rd_seg_bus_if_ctrl.inframe;
  rd_seg_bus_if.eop_empty <= rd_seg_bus_if_ctrl.eop_empty;
  rd_seg_bus_if.data      <= rd_seg_bus_if_data;

  g_ram_addrs : for seg in num_segs-1 downto 0 generate
  begin
    pkt_ram_rd_addr(seg) <= std_logic_vector(next_pkt_ram_rd_addr(seg));
  end generate;

end architecture;