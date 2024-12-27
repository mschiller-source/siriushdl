---------------------------------------------------------------------------------
-- NRAO ngVLA
---------------------------------------------------------------------------------
---------------------------------------------------------------------------------
-- Copyright NRAO 12/10/2024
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
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.unsigned_array;

library work;
  use work.data_path_package_common.all;

entity egress_scheduler is
  generic (
    arst0_srst1          : std_logic;
    rst_act_lvl          : std_logic;
    num_srcs             : natural;
    seg_bus_width        : natural;
    num_segs             : natural;
    buffer_depth_bytes   : natural;
    max_frame_size_bytes : natural;
    min_frame_size_bytes : natural
  );
  port (
    clk                       : in  std_logic;
    rst                       : in  std_logic;

    -- Pacing
    pacing                    : in  std_logic;

    -- Source Buffer Status
    src_rd_pkt_avail          : in  std_logic_vector(num_srcs-1 downto 0);
    src_rd_pkt_blen           : in  slv_array(num_srcs-1 downto 0)(f_log2_ceil(max_frame_size_bytes) downto 0);

    -- Rd Requests
    src_rd_req                : out std_logic_vector(num_srcs-1 downto 0);
    src_rd_byte_length        : out std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0);
    src_rd_sop_loc            : out std_logic_vector(f_log2_ceil(num_segs)-1 downto 0);

    -- Status
    src_sched_fifo_overflow   : out std_logic_vector(num_srcs-1 downto 0);
    src_sched_fifo_underflow  : out std_logic_vector(num_srcs-1 downto 0);
    port_sched_fifo_overflow  : out std_logic;
    port_sched_fifo_underflow : out std_logic

  );
end entity;

architecture rtl of egress_scheduler is
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant num_srcs_log             : natural := f_log2_ceil(num_srcs);
  constant max_pkts                 : natural := f_div_ceil(buffer_depth_bytes,min_frame_size_bytes);
  constant max_pkts_log             : natural := f_log2_ceil(max_pkts);
  constant num_segs_log             : natural := f_log2_ceil(num_segs);
  constant seg_width_bits           : natural := seg_bus_width/num_segs;
  constant seg_width_bytes          : natural := seg_width_bits/8;
  constant bytes_to_words_bits      : natural := f_log2_ceil(seg_bus_width/8);
  constant bytes_to_segs_bits       : natural := f_log2_ceil(seg_width_bytes);
  constant max_frame_size_bytes_log : natural := f_log2_ceil(max_frame_size_bytes);
  constant max_frame_size_segs_log  : natural := max_frame_size_bytes_log-bytes_to_segs_bits;

  -- RAM config
  -- Internal RAM sels
  constant ram_sel_src_sched    : std_logic_vector(1 downto 0) := "00";
  constant ram_sel_port_sched  : std_logic_vector(1 downto 0) := "01";

  -- OP code definitions
  constant ram_op_code_wr      : std_logic_vector(1 downto 0) := "00";

  -- Sched FIFO
  constant sched_fifo_rd_lat   : natural := 1;

  -- Port Scheduler
  constant req_queue_depth     : natural := 2;
  constant req_queue_depth_log : natural := f_log2_ceil(req_queue_depth);

  ---------------------------------------------------
  -- Types
  ---------------------------------------------------

  type sched_state_t is (
    idle,
    req_burst
  );

  type read_state_t is (
    idle,
    read
  );

  ---------------------------------------------------
  -- Functions
  ---------------------------------------------------
  function init_equal_src_prio return unsigned_array is
    variable src_prio : unsigned_array(num_srcs-1 downto 0)(num_srcs_log-1 downto 0);
  begin
    for prio in num_srcs-1 downto 0 loop
      src_prio(prio) := to_unsigned(prio,num_srcs_log);
    end loop;
    return src_prio;
  end function;

  function update_src_prio(current_src_prio : unsigned_array; scheduled_src : natural) return unsigned_array is
    variable src_prio : unsigned_array(num_srcs-1 downto 0)(num_srcs_log-1 downto 0);
  begin
    -- src_prio(0) has the highest priority since the code uses a num_srcs downto 0 for the loop
    -- Shift the old srcs up before 
    for prio in 0 to num_srcs-1 loop
      if(current_src_prio(prio) = scheduled_src) then
        -- Dont' update the prio list if the scheduled_src was the lowest prio anyway
        if(prio/=num_srcs-1) then
          for rem_prio in prio downto num_srcs-2 loop
            src_prio(rem_prio) := current_src_prio(rem_prio+1);
          end loop;
          -- Put the just scheduled src at the lowest prio to give other srcs a chance to catch up
          src_prio(num_srcs-1) := to_unsigned(scheduled_src,num_srcs_log);
        else
          -- Put the just scheduled src at the lowest prio to give other srcs a chance to catch up
          src_prio(num_srcs-1) := to_unsigned(scheduled_src,num_srcs_log);
        end if;
      else
        src_prio(num_srcs-1) := current_src_prio(prio);
      end if;
    end loop;
    return src_prio;
  end function;

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  -- src Scheduler
  signal src_sched_fifo_rd_en_pipe  : slv_array(num_srcs-1 downto 0)(sched_fifo_rd_lat-1 downto 0);
  signal src_sched_fifo_count       : unsigned_array(num_srcs-1 downto 0)(max_pkts_log downto 0);
  signal src_sched_fifo_rd_valid    : std_logic_vector(num_srcs-1 downto 0);
  signal src_sched_pkt_src          : slv_array(num_srcs-1 downto 0)(num_srcs_log-1 downto 0);
  signal src_sched_pkt_blen         : slv_array(num_srcs-1 downto 0)(max_frame_size_bytes_log downto 0);

  signal src_prio                   : unsigned_array(num_srcs-1 downto 0)(num_srcs_log-1 downto 0);
  signal port_pkt_avail            : std_logic;
  signal port_pkt_src              : std_logic_vector(num_srcs_log-1 downto 0);
  signal port_pkt_blen             : std_logic_vector(max_frame_size_bytes_log downto 0);

  -- Port Scheduler
  signal port_sched_fifo_rd_en_pipe: std_logic_vector(sched_fifo_rd_lat-1 downto 0);
  signal port_sched_fifo_count     : unsigned(max_pkts_log downto 0);
  signal port_sched_fifo_rd_valid  : std_logic;
  signal port_sched_pkt_src        : std_logic_vector(num_srcs_log-1 downto 0);
  signal port_sched_pkt_blen       : std_logic_vector(max_frame_size_bytes_log downto 0);

  -- Request Pipeline
  signal wr_req_id                 : unsigned(req_queue_depth_log downto 0);
  signal port_sched_pkt_src_reg    : slv_array(req_queue_depth-1 downto 0)(num_srcs_log-1 downto 0);
  signal port_sched_pkt_blen_reg   : slv_array(req_queue_depth-1 downto 0)(max_frame_size_bytes_log downto 0);

  -- Read Packer
  signal read_state                : read_state_t;
  signal rd_req_id                 : unsigned(req_queue_depth_log downto 0);
  signal sop_word                  : std_logic;
  signal src_rd_req_i               : std_logic_vector(num_srcs-1 downto 0);
  signal sop_segs                  : unsigned(num_segs_log downto 0);
  signal wr_offset                 : unsigned(num_segs_log-1 downto 0);
  signal next_sop_segs             : unsigned(num_segs_log downto 0);
  signal rd_segs                   : unsigned(max_frame_size_segs_log downto 0);

begin

  g_src_sched_fifos : for src in num_srcs-1 downto 0 generate
    signal src_sched_fifo_wr_data : std_logic_vector(num_srcs_log+src_rd_pkt_blen(0)'length-1 downto 0);
    signal src_sched_fifo_rd_data : std_logic_vector(num_srcs_log+src_rd_pkt_blen(0)'length-1 downto 0);
  begin
    src_sched_fifo_wr_data(num_srcs_log+src_rd_pkt_blen(src)'length-1 downto src_rd_pkt_blen(src)'length) <= std_logic_vector(to_unsigned(src,num_srcs_log));
    src_sched_fifo_wr_data(src_rd_pkt_blen(src)'length-1 downto 0) <= src_rd_pkt_blen(src);

    src_sched_fifo : entity work.sched_fifo(rtl)
      generic map(
        arst0_srst1              => arst0_srst1,
        rst_act_lvl              => rst_act_lvl,
        data_width               => num_srcs_log+src_rd_pkt_blen(src)'length,
        depth                    => max_pkts
      )
      port map(
        clk                      => clk,
        rst                      => rst,

        wr_data                  => src_sched_fifo_wr_data,
        wr_en                    => src_rd_pkt_avail(src),

        rd_en                    => src_sched_fifo_rd_en_pipe(src)(0),
        rd_data                  => src_sched_fifo_rd_data,
        rd_valid                 => src_sched_fifo_rd_valid(src),

        -- Status Flags
        empty                    => open,
        full                     => open,
        count                    => src_sched_fifo_count(src),

        -- Error Flags
        overflow                 => src_sched_fifo_overflow(src),
        underflow                => src_sched_fifo_underflow(src)
      );

    src_sched_pkt_src(src) <= src_sched_fifo_rd_data(num_srcs_log+src_rd_pkt_blen(src)'length-1 downto src_rd_pkt_blen(src)'length);
    src_sched_pkt_blen(src) <= src_sched_fifo_rd_data(src_rd_pkt_blen(src)'length-1 downto 0);
  end generate;

  g_port_sched_fifos : if(true) generate
    signal port_sched_fifo_wr_data : std_logic_vector(num_srcs_log+port_pkt_blen'length-1 downto 0);
    signal port_sched_fifo_rd_data : std_logic_vector(num_srcs_log+port_pkt_blen'length-1 downto 0);
  begin
    port_sched_fifo_wr_data(num_srcs_log+port_pkt_blen'length-1 downto port_pkt_blen'length) <= port_pkt_src;
    port_sched_fifo_wr_data(port_pkt_blen'length-1 downto 0) <= port_pkt_blen;

    port_sched_fifo : entity work.sched_fifo(rtl)
      generic map(
        arst0_srst1              => arst0_srst1,
        rst_act_lvl              => rst_act_lvl,
        data_width               => num_srcs_log+port_pkt_blen'length,
        depth                    => max_pkts
      )
      port map(
        clk                      => clk,
        rst                      => rst,

        wr_data                  => port_sched_fifo_wr_data,
        wr_en                    => port_pkt_avail,

        rd_en                    => port_sched_fifo_rd_en_pipe(0),
        rd_data                  => port_sched_fifo_rd_data,
        rd_valid                 => port_sched_fifo_rd_valid,

        -- Status Flags
        empty                    => open,
        full                     => open,
        count                    => port_sched_fifo_count,

        -- Error Flags
        overflow                 => port_sched_fifo_overflow,
        underflow                => port_sched_fifo_underflow
      );

    port_sched_pkt_src <= port_sched_fifo_rd_data(num_srcs_log+port_pkt_blen'length-1 downto port_pkt_blen'length);
    port_sched_pkt_blen <= port_sched_fifo_rd_data(port_pkt_blen'length-1 downto 0);
  end generate;

  p_scheduling : process(clk, rst)
    procedure reset is
    begin
      -- src Scheduler
      src_prio                  <= init_equal_src_prio;
      src_sched_fifo_rd_en_pipe <= (others=>(others=>'0'));
      port_pkt_avail           <= '0';
      port_pkt_src             <= (others=>'0');
      port_pkt_blen            <= (others=>'0');
      -- Port Scheduler
      port_sched_fifo_rd_en_pipe <= (others=>'0');
      -- Request Pipeline
      wr_req_id                <= (others=>'0');
      port_sched_pkt_src_reg   <= (others=>(others=>'0'));
      port_sched_pkt_blen_reg  <= (others=>(others=>'0'));
      -- Read Packer
      read_state               <= idle;
      rd_req_id                <= (others=>'0');
      sop_word                 <= '0';
      src_rd_sop_loc            <= (others=>'0');
      src_rd_byte_length        <= (others=>'0');
      src_rd_req_i              <= (others=>'0');
      sop_segs                 <= to_unsigned(num_segs,sop_segs'length);
      wr_offset                <= (others=>'0');
      next_sop_segs            <= to_unsigned(num_segs,sop_segs'length);
      rd_segs                  <= (others=>'0');
    end procedure;
    variable v_req_queue_depth : unsigned(wr_req_id'range);
    variable v_next_seg_cnt    : unsigned(rd_segs'range);
    variable v_next_sop_index  : unsigned(num_segs_log-1 downto 0);
    variable v_next_sop_segs   : unsigned(num_segs_log downto 0);
    variable v_next_wr_offset  : unsigned(num_segs_log-1 downto 0);
  begin
    if(arst0_srst1='0' and rst=rst_act_lvl) then
      reset;
    elsif(clk'event and clk='1') then
      if(arst0_srst1='1' and rst=rst_act_lvl) then
        reset;
      else
        -------------------
        -- src Requests
        -------------------
        -- Need to sequence the credits since all srcs could have credit 
        -- Issue one request at a time based on round-robin and credit availability
        -- Note: Could add weighting and strict prio here if desired
        -- The contents of src_prio(prio) represents the packet buffer src port that
        -- has highest priority
        for prio in num_srcs-1 downto 0 loop
          for src in num_srcs-1 downto 0 loop
            if(src_prio(prio)=src) then
              if(src_sched_fifo_count(src)>to_unsigned(f_sum_slv(src_sched_fifo_rd_en_pipe(src)),src_sched_fifo_count(src)'length)) then
                src_sched_fifo_rd_en_pipe(src)(0) <= '1';
                src_prio <= update_src_prio(src_prio,src);
              else
                src_sched_fifo_rd_en_pipe(src)(0) <= '0';
              end if;
            else
              src_sched_fifo_rd_en_pipe(src)(0)<= '0';
            end if;
          end loop;
        end loop;

        -- Multiplex the requests knowing there will only be one valid at a time
        port_pkt_avail <= '0'; -- DEFAULT
        for src in num_srcs-1 downto 0 loop
          if(src_sched_fifo_rd_valid(src)='1') then
            port_pkt_avail <= '1';
            port_pkt_src  <= src_sched_pkt_src(src);
            port_pkt_blen <= src_sched_pkt_blen(src);
          end if;
        end loop;

        -------------------
        -- Port Requests
        -------------------
        -- Limit number of outstand rd_ens to min(current valid FIFO depth, depth of request queue)
        v_req_queue_depth := wr_req_id - rd_req_id;
        if(port_sched_fifo_count>to_unsigned(f_sum_slv(port_sched_fifo_rd_en_pipe),port_sched_fifo_count'length) and
           v_req_queue_depth<to_unsigned(req_queue_depth,v_req_queue_depth'length)) then
          port_sched_fifo_rd_en_pipe(0) <= '1';
        else
          port_sched_fifo_rd_en_pipe(0) <= '0';
        end if;

        -------------------
        -- Request Queue
        -------------------
        -- Store off the requests as they come back
        -- The port_sched_fifo requester limits the number
        -- of results based on current request queue depth
        if(port_sched_fifo_rd_valid='1') then
          -- Store the results in flops for easy access
          wr_req_id <= wr_req_id + 1;
          for req in req_queue_depth-1 downto 0 loop
            if(wr_req_id(req_queue_depth_log-1 downto 0)=req) then
              port_sched_pkt_src_reg(req) <= port_sched_pkt_src;
              port_sched_pkt_blen_reg(req) <= port_sched_pkt_blen;
            end if;
          end loop;
        end if;

        -------------------
        -- Read Packer
        -------------------
        case(read_state) is
          when idle =>
            -- When coming from idle always use the optimal SOP location on the bus
            sop_word   <= '1';
            src_rd_sop_loc <= std_logic_vector(to_unsigned(num_segs-1,src_rd_sop_loc'length));
            sop_segs <= to_unsigned(num_segs,sop_segs'length);
            wr_offset <= to_unsigned(0,wr_offset'length);

            -- Wait for a result to come back
            src_rd_req_i <= (others=>'0'); -- DEFAULT
            if(rd_req_id/=wr_req_id) then
              
              -- Respect backpressure from the MAC
              if(pacing='1') then
                rd_req_id <= rd_req_id + 1;

                -- Set the request parameters and prepare to read
                for req in req_queue_depth-1 downto 0 loop
                  if(rd_req_id(req_queue_depth_log-1 downto 0)=req) then
                    src_rd_byte_length <= port_sched_pkt_blen_reg(req);
                    rd_segs    <= bytes_to_segs(unsigned(port_sched_pkt_blen_reg(req)),seg_width_bytes);
                    for src in num_srcs-1 downto 0 loop
                      if(unsigned(port_sched_pkt_src_reg(req))=to_unsigned(src,port_sched_pkt_src'length)) then
                        src_rd_req_i(src) <= '1';
                      end if;
                    end loop;
                  end if;
                end loop;
                read_state <= read;
              end if;
            end if;

          when read =>
            src_rd_req_i <= (others=>'0'); -- DEFAULT
            if(pacing='1') then
              if(sop_word='1') then
                -- First word/partial word
                sop_word <= '0'; -- No longer SOP next cycle
                -- rd_segs % num_segs --> number of remaining segments on the last cycle
                -- Subtract off the segments being read out right now (sop_segs)
                v_next_sop_index := (num_segs-1)-wr_offset-rd_segs(num_segs_log-1 downto 0);
                v_next_sop_segs  := ("0" & (v_next_sop_index)) + 1;
                --v_next_sop_segs := num_segs-(resize("0",sop_segs'length-wr_offset'length) & wr_offset)-((resize("0",sop_segs'length-src_rd_sop_loc'length) & rd_segs(num_segs_log-1 downto 0)));
                v_next_wr_offset := wr_offset + rd_segs(num_segs_log-1 downto 0);
                v_next_seg_cnt := rd_segs - sop_segs;
              else
                v_next_sop_segs := next_sop_segs;
                v_next_wr_offset := wr_offset;
                v_next_seg_cnt := rd_segs - num_segs;
              end if;
              next_sop_segs <= v_next_sop_segs;
              wr_offset <= v_next_wr_offset;
              rd_segs <= v_next_seg_cnt;

              if(v_next_seg_cnt<=num_segs) then
                -- Replicate Idle here
                if(rd_req_id/=wr_req_id and v_next_seg_cnt/=num_segs) then
                  rd_req_id <= rd_req_id + 1;
                  -- Make the request for the packet
                  sop_segs <= v_next_sop_segs;
                  src_rd_sop_loc <= std_logic_vector(resize(v_next_sop_segs-1,num_segs_log));
                  -- Pull the request data from the request queue
                  for req in req_queue_depth-1 downto 0 loop
                    if(rd_req_id(req_queue_depth_log-1 downto 0)=req) then
                      src_rd_byte_length <= port_sched_pkt_blen_reg(req);
                      rd_segs    <= bytes_to_segs(unsigned(port_sched_pkt_blen_reg(req)),seg_width_bytes);
                      for src in num_srcs-1 downto 0 loop
                        if(unsigned(port_sched_pkt_src_reg(req))=to_unsigned(src,port_sched_pkt_src'length)) then
                          src_rd_req_i(src) <= '1';
                        end if;
                      end loop;
                    end if;
                  end loop;
                  -- Get ready to read
                  sop_word   <= '1';
                  read_state <= read;
                else
                  read_state <= idle;
                end if;
              end if;
            end if;
        end case;
      end if;
    end if;
  end process;

  src_rd_req <= src_rd_req_i;

end architecture;