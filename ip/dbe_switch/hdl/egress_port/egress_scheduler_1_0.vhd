--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Keeps track of outstanding packets in the source packet buffers and sequences requests to them
--
-- Implements a modified round-robin priority algorithm to maintain dequeue fairness across the source buffers
-- while maximizing throughput to the destination port.
--    - A source buffer with the highest priority that also has a packet available is always selected next.
--
--    - Scheduling a packet demotes the corresponding source buffer to the lowest priority.
--      All source buffers with lower prio than the just-scheduled source buffer are promoted in priority.
--
--    - If a source buffer with the highest priority does not have a packet available for dequeue,
--      it is not demoted to lowest priority. Instead, its priority is preserved until it has a packet to dequeue.
--
--    - In summary, the algorithm implements round-robin amongst source buffers with a packet available
--      at any given instant.
-- 
-- Monitors for backpressure from the destination port and pauses packet read-out when appropriate
--
-- Optimally packs data from the source buffers onto the destination segemented bus
-- regardless of which source buffer is scheduled next.
--    - If there is room for a new packet to start at the end of the previous packet,
--      the starting location of the next packet is requested such that all segments
--      of the bus are utilized.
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
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.unsigned_array;
  use siriushdl.seg_bus_package_common.all;

entity egress_scheduler_1_0 is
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
    arst                      : in  std_logic;
    srst                      : in  std_logic;

    -- Port Status
    port_ready                : in  std_logic;

    -- Source Buffer Status
    src_rd_pkt_avail          : in  std_logic_vector(num_srcs-1 downto 0);
    src_rd_pkt_abort          : in  std_logic_vector(num_srcs-1 downto 0);
    src_rd_pkt_blen           : in  slv_array(num_srcs-1 downto 0)(f_log2_ceil(max_frame_size_bytes) downto 0);

    -- Rd Requests
    src_rd_req                : out std_logic_vector(num_srcs-1 downto 0);
    src_rd_abort              : out std_logic;
    src_rd_short              : out std_logic;
    src_rd_byte_length        : out std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0);
    src_rd_sop_loc            : out std_logic_vector(f_log2_ceil(num_segs)-1 downto 0);

    -- Rd Segmented Bus
    src_rd_opp                : out std_logic_vector(num_srcs-1 downto 0);

    -- Status
    src_sched_fifo_overflow   : out std_logic_vector(num_srcs-1 downto 0);
    src_sched_fifo_underflow  : out std_logic_vector(num_srcs-1 downto 0);
    port_sched_fifo_overflow  : out std_logic;
    port_sched_fifo_underflow : out std_logic

  );
end entity;

architecture rtl of egress_scheduler_1_0 is
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant num_srcs_log             : natural := f_log2_ceil(num_srcs);
  constant c_buffer_depth_bytes_log : natural := f_log2_ceil(buffer_depth_bytes);
  constant max_pkts                 : natural := f_div_ceil(buffer_depth_bytes,min_frame_size_bytes);
  constant max_pkts_log             : natural := f_log2_ceil(max_pkts);
  constant num_segs_log             : natural := f_log2_ceil(num_segs);
  constant seg_width_bits           : natural := seg_bus_width/num_segs;
  constant seg_width_bytes          : natural := seg_width_bits/8;
  --constant bytes_to_words_bits      : natural := f_log2_ceil(seg_bus_width/8);
  constant bytes_to_segs_bits       : natural := f_log2_ceil(seg_width_bytes);
  constant max_frame_size_bytes_log : natural := f_log2_ceil(max_frame_size_bytes);
  constant max_frame_size_segs_log  : natural := max_frame_size_bytes_log-bytes_to_segs_bits;

  -- RAM config
  -- Internal RAM sels
  --constant ram_sel_src_sched    : std_logic_vector(1 downto 0) := "00";
  --constant ram_sel_port_sched  : std_logic_vector(1 downto 0) := "01";

  -- OP code definitions
  --constant ram_op_code_wr      : std_logic_vector(1 downto 0) := "00";

  -- Sched FIFO
  constant sched_fifo_rd_lat   : natural := 3;

  -- Port Scheduler
  constant req_queue_depth     : natural := 4;
  constant req_queue_depth_log : natural := f_log2_ceil(req_queue_depth);

  ---------------------------------------------------
  -- Functions
  ---------------------------------------------------
  function init_prio(constant num_srcs : natural) return unsigned_array is
    constant num_srcs_log : natural := f_log2_ceil(num_srcs);
    variable v_prio : unsigned_array(num_srcs-1 downto 0)(num_srcs_log-1 downto 0);
  begin
    for src in num_srcs-1 downto 0 loop
      v_prio(src) := to_unsigned(src,num_srcs_log);
    end loop;
    return v_prio;
  end function;

  ---------------------------------------------------
  -- Types
  ---------------------------------------------------

  type pkt_rd_req_t is record
    src   : unsigned(num_srcs_log-1 downto 0);
    abort : std_logic;
    short : std_logic;
    blen  : std_logic_vector(max_frame_size_bytes_log downto 0);
    slen  : unsigned(max_frame_size_segs_log downto 0);
  end record;

  constant pkt_rd_req_null : pkt_rd_req_t := (
    src   => (others=>'0'),
    abort => '0',
    short => '0',
    blen  => (others=>'0'),
    slen  => (others=>'0')
  );

  type pkt_rd_req_queue_t is array(natural range <>) of pkt_rd_req_t;

  type read_state_t is (
    idle,
    read
  );

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  -- Source Scheduler
  signal src_sched_fifo_rd_en_pipe  : slv_array(sched_fifo_rd_lat-1 downto 0)(num_srcs-1 downto 0);
  signal src_sched_fifo_count       : unsigned_array(num_srcs-1 downto 0)(max_pkts_log downto 0);
  signal src_sched_fifo_rd_valid    : std_logic_vector(num_srcs-1 downto 0);
  signal src_sched_pkt_abort        : std_logic_vector(num_srcs-1 downto 0);
  signal src_sched_pkt_src          : slv_array(num_srcs-1 downto 0)(num_srcs_log-1 downto 0);
  signal src_sched_pkt_blen         : slv_array(num_srcs-1 downto 0)(max_frame_size_bytes_log downto 0);

  signal src_buf_depth              : unsigned_array(num_srcs-1 downto 0)(c_buffer_depth_bytes_log downto 0);
  signal compare_cnt                : unsigned(num_srcs_log-1 downto 0);
  signal buffer_depth_rank          : unsigned_array(num_srcs-1 downto 0)(c_buffer_depth_bytes_log downto 0);
  signal src_prio                   : unsigned_array(num_srcs-1 downto 0)(num_srcs_log-1 downto 0);
  signal port_pkt_avail             : std_logic;
  signal port_pkt_abort             : std_logic;
  signal port_pkt_src               : std_logic_vector(num_srcs_log-1 downto 0);
  signal port_pkt_blen              : std_logic_vector(max_frame_size_bytes_log downto 0);

  -- Port Scheduler
  signal port_sched_fifo_rd_en_pipe: std_logic_vector(sched_fifo_rd_lat-1 downto 0);
  signal port_sched_fifo_count     : unsigned(max_pkts_log+num_srcs_log downto 0);
  signal port_sched_fifo_rd_valid  : std_logic;
  signal port_sched_pkt_abort      : std_logic;
  signal port_sched_pkt_src        : std_logic_vector(num_srcs_log-1 downto 0);
  signal port_sched_pkt_blen       : std_logic_vector(max_frame_size_bytes_log downto 0);

  -- Request Pipeline
  signal wr_req_id_req               : unsigned(req_queue_depth_log downto 0);
  signal wr_req_id_valid             : unsigned(req_queue_depth_log downto 0);
  signal port_sched_pkt_rd_req_queue : pkt_rd_req_queue_t(req_queue_depth-1 downto 0);

  -- Read Packer
  signal read_state                : read_state_t;
  signal rd_src_reg                : unsigned(num_srcs_log-1 downto 0);
  signal rd_req_id                 : unsigned(req_queue_depth_log downto 0);
  signal sop_word                  : std_logic; -- @suppress "Signal sop_word is never read"
  signal src_rd_req_i              : std_logic_vector(num_srcs-1 downto 0);
  signal src_rd_byte_length_i      : std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0);
  signal next_wr_offset            : unsigned(num_segs_log-1 downto 0);
  signal next_sop_segs             : unsigned(num_segs_log downto 0);
  signal seg_cnt                   : unsigned(max_frame_size_segs_log downto 0);
  signal next_sop_index            : unsigned(num_segs_log-1 downto 0);

begin

  g_src_sched_fifos : for src in num_srcs-1 downto 0 generate
    signal src_sched_fifo_wr_data : std_logic_vector(num_srcs_log+src_rd_pkt_blen(0)'length downto 0);
    signal src_sched_fifo_rd_data : std_logic_vector(num_srcs_log+src_rd_pkt_blen(0)'length downto 0);
  begin
    src_sched_fifo_wr_data(num_srcs_log+src_rd_pkt_blen(src)'length) <= src_rd_pkt_abort(src);
    src_sched_fifo_wr_data(num_srcs_log+src_rd_pkt_blen(src)'length-1 downto src_rd_pkt_blen(src)'length) <= std_logic_vector(to_unsigned(src,num_srcs_log));
    src_sched_fifo_wr_data(src_rd_pkt_blen(src)'length-1 downto 0) <= src_rd_pkt_blen(src);

    src_sched_fifo : entity siriushdl.sched_fifo_1_0(rtl)
      generic map(
        arst0_srst1              => arst0_srst1,
        rst_act_lvl              => rst_act_lvl,
        data_width               => src_sched_fifo_wr_data'length,
        depth                    => max_pkts
      )
      port map(
        clk                      => clk,
        arst                     => arst,
        srst                     => srst,

        wr_data                  => src_sched_fifo_wr_data,
        wr_en                    => src_rd_pkt_avail(src),

        rd_en                    => src_sched_fifo_rd_en_pipe(0)(src),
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

    src_sched_pkt_abort(src) <= src_sched_fifo_rd_data(num_srcs_log+src_rd_pkt_blen(src)'length);
    src_sched_pkt_src(src) <= src_sched_fifo_rd_data(num_srcs_log+src_rd_pkt_blen(src)'length-1 downto src_rd_pkt_blen(src)'length);
    src_sched_pkt_blen(src) <= src_sched_fifo_rd_data(src_rd_pkt_blen(src)'length-1 downto 0);
  end generate;

  g_port_sched_fifos : if(true) generate
    signal port_sched_fifo_wr_data : std_logic_vector(num_srcs_log+port_pkt_blen'length downto 0);
    signal port_sched_fifo_rd_data : std_logic_vector(num_srcs_log+port_pkt_blen'length downto 0);
  begin
    port_sched_fifo_wr_data(num_srcs_log+port_pkt_blen'length) <= port_pkt_abort;
    port_sched_fifo_wr_data(num_srcs_log+port_pkt_blen'length-1 downto port_pkt_blen'length) <= port_pkt_src;
    port_sched_fifo_wr_data(port_pkt_blen'length-1 downto 0) <= port_pkt_blen;

    port_sched_fifo : entity siriushdl.sched_fifo_1_0(rtl)
      generic map(
        arst0_srst1              => arst0_srst1,
        rst_act_lvl              => rst_act_lvl,
        data_width               => port_sched_fifo_wr_data'length,
        depth                    => num_srcs*max_pkts
      )
      port map(
        clk                      => clk,
        arst                     => arst,
        srst                     => srst,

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

    port_sched_pkt_abort <= port_sched_fifo_rd_data(num_srcs_log+port_pkt_blen'length);
    port_sched_pkt_src   <= port_sched_fifo_rd_data(num_srcs_log+port_pkt_blen'length-1 downto port_pkt_blen'length);
    port_sched_pkt_blen  <= port_sched_fifo_rd_data(port_pkt_blen'length-1 downto 0);
  end generate;

  p_scheduling : process(clk, arst)
    procedure reset is
    begin
      -- Src Scheduler
      src_buf_depth               <= (others=>(others=>'0'));
      compare_cnt                 <= (others=>'0');
      buffer_depth_rank           <= (others=>(others=>'0'));
      src_prio                    <= init_prio(num_srcs);
      src_sched_fifo_rd_en_pipe   <= (others=>(others=>'0'));
      port_pkt_avail              <= '0';
      port_pkt_abort              <= '0';
      port_pkt_src                <= (others=>'0');
      port_pkt_blen               <= (others=>'0');
      -- Port Scheduler
      port_sched_fifo_rd_en_pipe  <= (others=>'0');
      -- Request Pipeline
      wr_req_id_req               <= (others=>'0');
      wr_req_id_valid             <= (others=>'0');
      port_sched_pkt_rd_req_queue <= (others=>pkt_rd_req_null);
      -- Read Packer
      read_state                  <= idle;
      rd_src_reg                  <= (others=>'0');
      rd_req_id                   <= (others=>'0');
      sop_word                    <= '0';
      src_rd_sop_loc              <= (others=>'0');
      src_rd_byte_length_i        <= (others=>'0');
      src_rd_req_i                <= (others=>'0');
      src_rd_abort                <= '0';
      src_rd_short                <= '0';
      next_wr_offset              <= (others=>'0');
      next_sop_segs               <= to_unsigned(num_segs,next_sop_segs'length);
      seg_cnt                     <= (others=>'0');
      next_sop_index              <= (others=> '0');
      src_rd_opp                  <= (others => '0');
    end procedure;
    variable v_src_prio_assigned         : std_logic_vector(num_srcs-1 downto 0);
    variable v_src_sched_fifo_rd_en_pipe : std_logic_vector(src_sched_fifo_rd_en_pipe'range);
    variable v_req_queue_depth           : unsigned(wr_req_id_req'range);
    variable v_next_sop_index            : unsigned(num_segs_log-1 downto 0);
  begin
    if(arst0_srst1='0' and arst=rst_act_lvl) then
      reset;
    elsif(clk'event and clk='1') then
      if(arst0_srst1='1' and srst=rst_act_lvl) then
        reset;
      else
        -------------------
        -- Src Prio
        -------------------
        -- Continually track buffer depths and adjust prios.
        -- Buffers that are fuller will bubble up in prio.
        -- Should be fine to track with minimal effort instead of maximum precision since
        -- eventually a buffer will gain prio if not given enough reads.
        for src in num_srcs-1 downto 0 loop
          -- 1. Calculate buffer depth
          if(src_rd_pkt_avail(src)='1' and src_rd_req_i(src)='1') then
            src_buf_depth(src) <= src_buf_depth(src) + unsigned(src_rd_pkt_blen(src)) - unsigned(src_rd_byte_length_i);
          elsif(src_rd_pkt_avail(src)='1') then
            src_buf_depth(src) <= src_buf_depth(src) + unsigned(src_rd_pkt_blen(src));
          elsif(src_rd_req_i(src)='1') then
            src_buf_depth(src) <= src_buf_depth(src) - unsigned(src_rd_byte_length_i);
          end if;
        end loop;

        ---- 0 is highest prio
        --v_src_prio_assigned := (others=>'0');
        --for prio in 0 to num_srcs-1 loop
        --  for src in num_srcs-1 downto 0 loop
        --    if(prio=0) then
        --      if(src_buf_depth(src)>buffer_depth_rank(prio) and v_src_prio_assigned(src)='0') then
        --        v_src_prio_assigned(src) := '1';
        --        src_prio(prio) <= to_unsigned(src, num_srcs_log);
        --        buffer_depth_rank(prio) <= src_buf_depth(src);
        --      end if;
        --    else
        --      if(src_buf_depth(src)>buffer_depth_rank(prio) and
        --         src_buf_depth(src)<=buffer_depth_rank(prio-1) and v_src_prio_assigned(src)='0') then
        --        v_src_prio_assigned(src) := '1';
        --        src_prio(prio) <= to_unsigned(src, num_srcs_log);
        --        buffer_depth_rank(prio) <= src_buf_depth(src);
        --      end if;
        --    end if;
        --  end loop;
        --end loop;

        -- Sequentially compare buffer depths
        -- n-1 comparisons need to be made to get correct buffer depth prio
        for compare in num_srcs-2 downto 0 loop
          if(compare_cnt=compare) then
            if(buffer_depth_rank(compare+1)>buffer_depth_rank(compare)) then
              -- Swap prios!
              buffer_depth_rank(compare) <= buffer_depth_rank(compare+1);
              src_prio(compare) <= src_prio(compare+1);
              buffer_depth_rank(compare+1) <= buffer_depth_rank(compare);
              src_prio(compare+1) <= src_prio(compare);
            end if;
          end if;

          -- On the last comparison, update ranked buffer depths using current buffer depths
          if(compare_cnt=0) then
            for prio in num_srcs-1 downto 0 loop
              for src in num_srcs-1 downto 0 loop
                if(src_prio(prio) = src) then
                  buffer_depth_rank(prio) <= src_buf_depth(src);
                end if;
              end loop;
            end loop;
          end if;
        end loop;

        if(compare_cnt=0) then
          compare_cnt <= to_unsigned(num_srcs-2, num_srcs_log);
        else
          compare_cnt <= compare_cnt - 1;
        end if;

        -------------------
        -- Src FIFO Requests
        -------------------
        for src in num_srcs-1 downto 0 loop
          for stage in src_sched_fifo_rd_en_pipe'left downto 1 loop
          src_sched_fifo_rd_en_pipe(stage)(src) <= src_sched_fifo_rd_en_pipe(stage-1)(src);
          end loop;
        end loop;

        -- Limit number of outstand rd_ens to min(current valid FIFO depth, depth of request queue)
        -- Note: Could add weighting and strict prio here if desired
        -- The contents of src_prio(prio) represents the packet buffer src port that
        -- has highest priority
        src_sched_fifo_rd_en_pipe(0)<= (others=>'0'); -- DEFAULT
        for prio in num_srcs-1 downto 0 loop
          for src in num_srcs-1 downto 0 loop
            v_src_sched_fifo_rd_en_pipe := (others=>'0');
            for stage in v_src_sched_fifo_rd_en_pipe'range loop
              v_src_sched_fifo_rd_en_pipe(stage) := src_sched_fifo_rd_en_pipe(stage)(src);
            end loop;
            if(src_prio(prio)=src) then
              if(src_sched_fifo_count(src)>to_unsigned(f_sum_slv(v_src_sched_fifo_rd_en_pipe),src_sched_fifo_count(src)'length)) then
                src_sched_fifo_rd_en_pipe(0)<= (others=>'0'); -- Override any other decisions based on prio
                src_sched_fifo_rd_en_pipe(0)(src) <= '1';
              end if;
            end if;
          end loop;
        end loop;

        -- Multiplex the requests knowing there will only be one valid at a time
        port_pkt_avail <= '0'; -- DEFAULT
        for src in num_srcs-1 downto 0 loop
          if(src_sched_fifo_rd_valid(src)='1') then
            port_pkt_avail <= '1';
            port_pkt_src   <= src_sched_pkt_src(src);
            port_pkt_abort <= src_sched_pkt_abort(src);
            port_pkt_blen  <= src_sched_pkt_blen(src);
          end if;
        end loop;

        -------------------
        -- Port Requests
        -------------------
        -- Limit number of outstand rd_ens to min(current valid FIFO depth, depth of request queue)
        port_sched_fifo_rd_en_pipe(port_sched_fifo_rd_en_pipe'left downto 1) <= port_sched_fifo_rd_en_pipe(port_sched_fifo_rd_en_pipe'left-1 downto 0);
        v_req_queue_depth := wr_req_id_req - rd_req_id;
        if(port_sched_fifo_count>to_unsigned(f_sum_slv(port_sched_fifo_rd_en_pipe),port_sched_fifo_count'length) and
           v_req_queue_depth<to_unsigned(req_queue_depth,v_req_queue_depth'length)) then
          wr_req_id_req <= wr_req_id_req + 1;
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
          wr_req_id_valid <= wr_req_id_valid + 1;
          for req in req_queue_depth-1 downto 0 loop
            if(wr_req_id_valid(req_queue_depth_log-1 downto 0)=req) then
              port_sched_pkt_rd_req_queue(req).src   <= unsigned(port_sched_pkt_src);
              port_sched_pkt_rd_req_queue(req).abort <= port_sched_pkt_abort;
              -- Attempt to optimize away unecessary code by settting short to a constant '0';
              -- The packet_filter should pad+request an abort of packets that are shorter than allowed
              port_sched_pkt_rd_req_queue(req).short <= '0';
              port_sched_pkt_rd_req_queue(req).blen  <= port_sched_pkt_blen;
              port_sched_pkt_rd_req_queue(req).slen  <= bytes_to_segs(unsigned(port_sched_pkt_blen),seg_width_bytes);
            end if;
          end loop;
        end if;

        -------------------
        -- Read Packer
        -------------------
        -- Only inframe is used to determine packet validity (which is formulated later).
        -- data_valid must follow egr_port_ready with a fixed latency at all times.
        -- The src buffers wait for a rd_req before actually reading from the buffer.
        -- The data_valids from the src buffers must follow this rd opportunity
        -- but are qualified by the MAC using their individual inframes.
        -- Furthermore, only one data_valid is need from a src_buffer since all should
        -- have the same latency. data_valid from src buffer 0 is used externally but
        -- validated against all other src_buffers.
        src_rd_opp <= (others=>'0'); -- DEFAULT
        if(port_ready='1') then
          for src in num_srcs-1 downto 0 loop
            src_rd_opp(src) <= '1';
          end loop;
        end if;

        case(read_state) is
          when idle =>
            -- When coming from idle always use the optimal SOP location on the bus
            sop_word   <= '1';
            src_rd_sop_loc <= std_logic_vector(to_unsigned(num_segs-1,src_rd_sop_loc'length));

            -- Wait for a packet to become available
            src_rd_req_i <= (others=>'0'); -- DEFAULT
            src_rd_abort <= '0'; -- DEFAULT
            src_rd_short <= '0'; -- DEFAULT
            if(rd_req_id/=wr_req_id_valid) then
              -- Set the request parameters and prepare to read
              for req in req_queue_depth-1 downto 0 loop
                if(rd_req_id(req_queue_depth_log-1 downto 0)=req) then
                  rd_src_reg           <= port_sched_pkt_rd_req_queue(req).src;
                  src_rd_byte_length_i <= port_sched_pkt_rd_req_queue(req).blen;
                  src_rd_abort         <= port_sched_pkt_rd_req_queue(req).abort;
                  src_rd_short         <= port_sched_pkt_rd_req_queue(req).short;
                  -- Subtract off the segments read the first cycle
                  -- Note: When starting in idle, always able to read num_segs since the packet can be scheduled for the optimal starting location
                  seg_cnt           <= port_sched_pkt_rd_req_queue(req).slen - to_unsigned(num_segs,seg_cnt'length);

                  -- seg_cnt % num_segs --> number of remaining segments on the last cycle
                  -- Note: next_wr_offset not taken into account here because the optimal SOP location is always used when starting from idle
                  v_next_sop_index := (num_segs-1)-port_sched_pkt_rd_req_queue(req).slen(num_segs_log-1 downto 0);
                  next_sop_index   <= v_next_sop_index;
                  next_sop_segs    <= (resize("0",next_sop_segs'length-v_next_sop_index'length) & (v_next_sop_index)) + 1;

                  -- Current wr_offset is always 0 when starting in idle
                  -- Update next_wr_offset in case a back-to-back packet can be scheduled
                  next_wr_offset <= port_sched_pkt_rd_req_queue(req).slen(num_segs_log-1 downto 0); -- Effectively 0 + (slen % num_segs)

                  -- Respect backpressure from the MAC
                  if(port_ready='1') then
                    rd_req_id <= rd_req_id + 1;
                    -- Make the request
                    for src in num_srcs-1 downto 0 loop
                      if(port_sched_pkt_rd_req_queue(req).src=to_unsigned(src,port_sched_pkt_src'length)) then
                        src_rd_req_i(src) <= '1';
                      end if;
                    end loop;

                    if(port_sched_pkt_rd_req_queue(req).short) then
                      -- Packet can be be finished in one clock; never leave idle
                      read_state <= idle;
                    else
                      -- Packet cannot be finished in one clock; go to read
                      read_state <= read;
                    end if;
                  end if;
                end if;
              end loop;
            end if;

          when read =>
            src_rd_req_i <= (others=>'0'); -- DEFAULT
            if(port_ready='1') then
              if(seg_cnt<=num_segs) then
                -- See if the next request is available
                if(rd_req_id/=wr_req_id_valid and seg_cnt/=num_segs) then
                  for req in req_queue_depth-1 downto 0 loop
                    if(rd_req_id(req_queue_depth_log-1 downto 0)=req) then
                      if(port_sched_pkt_rd_req_queue(req).short='0') then
                        -- Pull the request data from the request queue
                        rd_req_id <= rd_req_id + 1;
                        -- Set the request parameters and prepare to read
                        src_rd_sop_loc       <= std_logic_vector(next_sop_index);
                        rd_src_reg           <= port_sched_pkt_rd_req_queue(req).src;
                        src_rd_byte_length_i <= port_sched_pkt_rd_req_queue(req).blen;
                        src_rd_abort         <= port_sched_pkt_rd_req_queue(req).abort;
                        src_rd_short         <= port_sched_pkt_rd_req_queue(req).short;

                        -- Subtract off the segments read the first cycle
                        -- Note: When starting in idle, always able to read num_segs since the packet can be scheduled for the optimal starting location
                        seg_cnt <= port_sched_pkt_rd_req_queue(req).slen - (resize("0",seg_cnt'length-next_sop_segs'length) & next_sop_segs);

                        -- seg_cnt % num_segs --> number of remaining segments on the last cycle
                        v_next_sop_index := (num_segs-1)-next_wr_offset-port_sched_pkt_rd_req_queue(req).slen(num_segs_log-1 downto 0);
                        next_sop_index   <= v_next_sop_index;
                        next_sop_segs    <= (resize("0",next_sop_segs'length-v_next_sop_index'length) & (v_next_sop_index)) + 1;

                        -- Update next_wr_offset in case a back-to-back packet can be scheduled
                        next_wr_offset  <= next_wr_offset + port_sched_pkt_rd_req_queue(req).slen(num_segs_log-1 downto 0);
                        for src in num_srcs-1 downto 0 loop
                          if(port_sched_pkt_rd_req_queue(req).src=to_unsigned(src,port_sched_pkt_src'length)) then
                            src_rd_req_i(src) <= '1';
                            src_rd_opp(src) <= '1';
                          end if;
                        end loop;
                        read_state <= read;
                      else
                        read_state <= idle;
                      end if;
                    end if;
                  end loop;
                else
                  read_state <= idle;
                end if;
              else
                seg_cnt <= seg_cnt - num_segs;
              end if;
            end if;
        end case;
      end if;
    end if;
  end process;

  src_rd_req         <= src_rd_req_i;
  src_rd_byte_length <= src_rd_byte_length_i;

end architecture;