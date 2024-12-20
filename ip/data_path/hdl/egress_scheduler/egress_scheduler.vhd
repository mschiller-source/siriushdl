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
    num_pbs              : natural;
    seg_bus_width        : natural;
    num_segs             : natural;
    depth_bytes          : natural;
    max_frame_size_bytes : natural;
    min_frame_size_bytes : natural
  );
  port (
    clk                       : in  std_logic;
    rst                       : in  std_logic;

    ----------------------
    -- Config Interfaces
    ----------------------
    ram_sel                   : in  std_logic_vector(1 downto 0);
    ram_op_req                : in  std_logic;
    ram_op_code               : in  std_logic_vector(1 downto 0);
    ram_op_addr               : in  std_logic_vector(15 downto 0);
    ram_op_wr_data            : in  std_logic_vector(63 downto 0);

    ram_op_busy               : out std_logic;
    ram_op_err                : out std_logic;
    ram_op_rd_data            : out std_logic_vector(63 downto 0);

    ----------------------
    -- Read Interfaces
    ----------------------
    pacing                    : in  std_logic;

    -- Packet Buffer Status
    pb_rd_pkt_avail           : in  std_logic_vector(num_pbs-1 downto 0);
    pb_rd_pkt_blen            : in  slv_array(num_pbs-1 downto 0)(15 downto 0);

    -- Rd Requests
    pb_rd_req                 : out std_logic_vector(num_pbs-1 downto 0);
    pb_rd_byte_length         : out std_logic_vector(15 downto 0);
    pb_rd_sop_loc             : out std_logic_vector(f_log2_ceil(num_segs)-1 downto 0);

    -- Rd Segmented Bus
    rd_seg_bus_if             : in  seg_bus_if_record_array(num_pbs-1 downto 0);
    rd_sop                    : in  slv_array(num_pbs-1 downto 0)(num_segs-1 downto 0);
    rd_eop                    : in  slv_array(num_pbs-1 downto 0)(num_segs-1 downto 0);

    -- Status
    pb_sched_fifo_rd_en_err          : out std_logic_vector(num_pbs-1 downto 0);
    pb_sched_fifo_overflow    : out std_logic_vector(num_pbs-1 downto 0);
    pb_sched_fifo_underflow   : out std_logic_vector(num_pbs-1 downto 0);
    port_sched_fifo_overflow  : out std_logic;
    port_sched_fifo_underflow : out std_logic;
    port_sched_err            : out std_logic;

    ----------------------
    -- Egress Interface
    ----------------------
    egress_seg_bus_if         : out seg_bus_if_record

  );
end entity;

architecture rtl of egress_scheduler is
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant num_pbs_log         : natural := f_log2_ceil(num_pbs);
  constant max_pkts            : natural := f_div_ceil(depth_bytes,min_frame_size_bytes);
  constant max_pkts_log        : natural := f_log2_ceil(max_pkts);
  constant num_segs_log        : natural := f_log2_ceil(num_segs);
  constant seg_width_bits      : natural := seg_bus_width/num_segs;
  constant seg_width_bytes     : natural := seg_width_bits/8;
  constant bytes_to_words_bits : natural := f_log2_ceil(seg_bus_width/8);
  constant bytes_to_segs_bits  : natural := f_log2_ceil(seg_width_bytes);

  -- RAM config
  -- Internal RAM sels
  constant ram_sel_pb_sched    : std_logic_vector(1 downto 0) := "00";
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
  function init_equal_pb_prio return unsigned_array is
    variable pb_prio : unsigned_array(num_pbs-1 downto 0)(num_pbs_log-1 downto 0);
  begin
    for prio in num_pbs-1 downto 0 loop
      pb_prio(prio) := to_unsigned(prio,num_pbs_log);
    end loop;
    return pb_prio;
  end function;

  function update_pb_prio(current_pb_prio : unsigned_array; scheduled_pb : natural) return unsigned_array is
    variable pb_prio : unsigned_array(num_pbs-1 downto 0)(num_pbs_log-1 downto 0);
  begin
    -- pb_prio(0) has the highest priority since the code uses a num_pbs downto 0 for the loop
    -- Shift the old PBs up before 
    for prio in 0 to num_pbs-1 loop
      if(current_pb_prio(prio) = scheduled_pb) then
        -- Dont' update the prio list if the scheduled_pb was the lowest prio anyway
        if(prio/=num_pbs-1) then
          for rem_prio in prio downto num_pbs-2 loop
            pb_prio(rem_prio) := current_pb_prio(rem_prio+1);
          end loop;
          -- Put the just scheduled PB at the lowest prio to give other PBs a chance to catch up
          pb_prio(num_pbs-1) := to_unsigned(scheduled_pb,num_pbs_log);
        else
          -- Put the just scheduled PB at the lowest prio to give other PBs a chance to catch up
          pb_prio(num_pbs-1) := to_unsigned(scheduled_pb,num_pbs_log);
        end if;
      else
        pb_prio(num_pbs-1) := current_pb_prio(prio);
      end if;
    end loop;
    return pb_prio;
  end function;

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  -- RAM Config
  signal ram_op_req_d              : std_logic;
  signal pb_sched_tx_rate          : slv_array(num_pbs-1 downto 0)(7 downto 0);
  signal port_sched_tx_rate        : std_logic_vector(7 downto 0);

  -- PB Scheduler
  signal pb_sched_fifo_rd_en_pipe  : slv_array(num_pbs-1 downto 0)(sched_fifo_rd_lat-1 downto 0);
  signal pb_sched_fifo_count       : unsigned_array(num_pbs-1 downto 0)(max_pkts_log downto 0);
  signal pb_sched_fifo_rd_valid    : std_logic_vector(num_pbs-1 downto 0);
  signal pb_sched_pkt_src          : slv_array(num_pbs-1 downto 0)(num_pbs_log-1 downto 0);
  signal pb_sched_pkt_blen         : slv_array(num_pbs-1 downto 0)(15 downto 0);

  signal pb_prio                   : unsigned_array(num_pbs-1 downto 0)(num_pbs_log-1 downto 0);
  signal port_pkt_avail            : std_logic;
  signal port_pkt_src              : std_logic_vector(num_pbs_log-1 downto 0);
  signal port_pkt_blen             : std_logic_vector(15 downto 0);

  -- Port Scheduler
  signal port_sched_fifo_rd_en_pipe: std_logic_vector(sched_fifo_rd_lat-1 downto 0);
  signal port_sched_fifo_count     : unsigned(max_pkts_log downto 0);
  signal port_sched_fifo_rd_valid  : std_logic;
  signal port_sched_pkt_src        : std_logic_vector(num_pbs_log-1 downto 0);
  signal port_sched_pkt_blen       : std_logic_vector(15 downto 0);

  -- Request Pipeline
  signal wr_req_id                 : unsigned(req_queue_depth_log downto 0);
  signal port_sched_pkt_src_reg    : slv_array(req_queue_depth-1 downto 0)(num_pbs_log-1 downto 0);
  signal port_sched_pkt_blen_reg   : slv_array(req_queue_depth-1 downto 0)(15 downto 0);

  -- Read Packer
  signal read_state                : read_state_t;
  signal rd_req_id                 : unsigned(req_queue_depth_log downto 0);
  signal sop_word                  : std_logic;
  signal pb_rd_req_i               : std_logic_vector(num_pbs-1 downto 0);
  signal sop_segs                  : unsigned(num_segs_log downto 0);
  signal wr_offset                 : unsigned(num_segs_log-1 downto 0);
  signal next_sop_segs             : unsigned(num_segs_log downto 0);
  signal rd_segs                   : unsigned(15 downto 0);

begin
  p_ram_ops : process(clk, rst)
    procedure reset is
    begin
      ram_op_req_d       <= '0';
      ram_op_busy        <= '0';
      ram_op_err         <= '0';
      ram_op_rd_data     <= (others=>'0');
      pb_sched_tx_rate   <= (others=>std_logic_vector(to_unsigned(seg_bus_width/8,pb_sched_tx_rate(0)'length)));
      port_sched_tx_rate <= std_logic_vector(to_unsigned(seg_bus_width/8,port_sched_tx_rate'length));
    end procedure;
  begin
    if(arst0_srst1='0' and rst=rst_act_lvl) then
      reset;
    elsif(clk'event and clk='1') then
      if(arst0_srst1='1' and rst=rst_act_lvl) then
        reset;
      else
        ram_op_req_d <= ram_op_req;

        -- All RAM operations are atomic
        ram_op_busy <= '0';
        ram_op_err  <= '0';

        if(ram_op_req='1' and ram_op_req_d='0') then
          if(ram_sel=ram_sel_pb_sched) then
            if(ram_op_code=ram_op_code_wr) then
              -- Don't need a true RAM for this
              -- Just store the credit information directly as flops
              for pb in num_pbs-1 downto 0 loop
                if(unsigned(ram_op_addr(num_pbs_log-1 downto 0))=to_unsigned(pb,num_pbs_log)) then
                  pb_sched_tx_rate(pb) <= ram_op_wr_data(pb_sched_tx_rate'range);
                end if;
              end loop;
            end if;
          elsif(ram_sel=ram_sel_port_sched) then
            if(ram_op_code=ram_op_code_wr) then
              -- Don't need a true RAM for this
              -- Just store the credit information directly as flops
              port_sched_tx_rate <= ram_op_wr_data(port_sched_tx_rate'range);
            end if;
          end if;
        end if;
      end if;
    end if;
  end process;

  g_pb_sched_fifos : for pb in num_pbs-1 downto 0 generate
    signal pb_sched_fifo_wr_data : std_logic_vector(num_pbs_log+pb_rd_pkt_blen(0)'length-1 downto 0);
    signal pb_sched_fifo_rd_data : std_logic_vector(num_pbs_log+pb_rd_pkt_blen(0)'length-1 downto 0);
  begin
    pb_sched_fifo_wr_data(num_pbs_log+pb_rd_pkt_blen(pb)'length-1 downto pb_rd_pkt_blen(pb)'length) <= std_logic_vector(to_unsigned(pb,num_pbs_log));
    pb_sched_fifo_wr_data(pb_rd_pkt_blen(pb)'length-1 downto 0) <= pb_rd_pkt_blen(pb);

    pb_sched_fifo : entity work.sched_fifo(rtl)
      generic map(
        arst0_srst1              => arst0_srst1,
        rst_act_lvl              => rst_act_lvl,
        data_width               => num_pbs_log+pb_rd_pkt_blen(pb)'length,
        depth                    => max_pkts
      )
      port map(
        clk                      => clk,
        rst                      => rst,

        wr_data                  => pb_sched_fifo_wr_data,
        wr_en                    => pb_rd_pkt_avail(pb),

        rd_en                    => pb_sched_fifo_rd_en_pipe(pb)(0),
        rd_data                  => pb_sched_fifo_rd_data,
        rd_valid                 => pb_sched_fifo_rd_valid(pb),

        -- Status Flags
        empty                    => open,
        full                     => open,
        count                    => pb_sched_fifo_count(pb),

        -- Error Flags
        overflow                 => pb_sched_fifo_overflow(pb),
        underflow                => pb_sched_fifo_underflow(pb)
      );

    pb_sched_pkt_src(pb) <= pb_sched_fifo_rd_data(num_pbs_log+pb_rd_pkt_blen(pb)'length-1 downto pb_rd_pkt_blen(pb)'length);
    pb_sched_pkt_blen(pb) <= pb_sched_fifo_rd_data(pb_rd_pkt_blen(pb)'length-1 downto 0);
  end generate;

  g_port_sched_fifos : if(true) generate
    signal port_sched_fifo_wr_data : std_logic_vector(num_pbs_log+port_pkt_blen'length-1 downto 0);
    signal port_sched_fifo_rd_data : std_logic_vector(num_pbs_log+port_pkt_blen'length-1 downto 0);
  begin
    port_sched_fifo_wr_data(num_pbs_log+port_pkt_blen'length-1 downto port_pkt_blen'length) <= port_pkt_src;
    port_sched_fifo_wr_data(port_pkt_blen'length-1 downto 0) <= port_pkt_blen;

    port_sched_fifo : entity work.sched_fifo(rtl)
      generic map(
        arst0_srst1              => arst0_srst1,
        rst_act_lvl              => rst_act_lvl,
        data_width               => num_pbs_log+port_pkt_blen'length,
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

    port_sched_pkt_src <= port_sched_fifo_rd_data(num_pbs_log+port_pkt_blen'length-1 downto port_pkt_blen'length);
    port_sched_pkt_blen <= port_sched_fifo_rd_data(port_pkt_blen'length-1 downto 0);
  end generate;

  p_scheduling : process(clk, rst)
    procedure reset is
    begin
      -- PB Scheduler
      pb_prio                  <= init_equal_pb_prio;
      pb_sched_fifo_rd_en_pipe <= (others=>(others=>'0'));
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
      port_sched_err           <= '0';
      pb_rd_sop_loc            <= (others=>'0');
      pb_rd_byte_length        <= (others=>'0');
      pb_rd_req_i              <= (others=>'0');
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
        -- PB Requests
        -------------------
        -- Need to sequence the credits since all PBs could have credit 
        -- Issue one request at a time based on round-robin and credit availability
        -- Note: Could add weighting and strict prio here if desired
        -- The contents of pb_prio(prio) represents the packet buffer src port that
        -- has highest priority
        for prio in num_pbs-1 downto 0 loop
          for pb in num_pbs-1 downto 0 loop
            if(pb_prio(prio)=pb) then
              if(pb_sched_fifo_count(pb)>to_unsigned(f_sum_slv(pb_sched_fifo_rd_en_pipe(pb)),pb_sched_fifo_count(pb)'length)) then
                pb_sched_fifo_rd_en_pipe(pb)(0) <= '1';
                pb_prio <= update_pb_prio(pb_prio,pb);
              else
                pb_sched_fifo_rd_en_pipe(pb)(0) <= '0';
              end if;
            else
              pb_sched_fifo_rd_en_pipe(pb)(0)<= '0';
            end if;
          end loop;
        end loop;

        -- Multiplex the requests knowing there will only be one valid at a time
        port_pkt_avail <= '0'; -- DEFAULT
        for pb in num_pbs-1 downto 0 loop
          if(pb_sched_fifo_rd_valid(pb)='1') then
            port_pkt_avail <= '1';
            port_pkt_src  <= pb_sched_pkt_src(pb);
            port_pkt_blen <= pb_sched_pkt_blen(pb);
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
            pb_rd_sop_loc <= std_logic_vector(to_unsigned(num_segs-1,pb_rd_sop_loc'length));
            sop_segs <= to_unsigned(num_segs,sop_segs'length);
            wr_offset <= to_unsigned(0,wr_offset'length);

            -- Wait for a result to come back
            pb_rd_req_i <= (others=>'0'); -- DEFAULT
            if(rd_req_id/=wr_req_id) then
              
              -- Respect backpressure from the MAC
              if(pacing='1') then
                rd_req_id <= rd_req_id + 1;

                -- Set the request parameters and prepare to read
                for req in req_queue_depth-1 downto 0 loop
                  if(rd_req_id(req_queue_depth_log-1 downto 0)=req) then
                    pb_rd_byte_length <= port_sched_pkt_blen_reg(req);
                    rd_segs    <= bytes_to_segs(unsigned(port_sched_pkt_blen_reg(req)),seg_width_bytes);
                    for pb in num_pbs-1 downto 0 loop
                      if(unsigned(port_sched_pkt_src_reg(req))=to_unsigned(pb,port_sched_pkt_src'length)) then
                        pb_rd_req_i(pb) <= '1';
                      end if;
                    end loop;
                  end if;
                end loop;
                read_state <= read;
              end if;
            end if;

          when read =>
            pb_rd_req_i <= (others=>'0'); -- DEFAULT
            if(pacing='1') then
              if(sop_word='1') then
                -- First word/partial word
                sop_word <= '0'; -- No longer SOP next cycle
                -- rd_segs % num_segs --> number of remaining segments on the last cycle
                -- Subtract off the segments being read out right now (sop_segs)
                v_next_sop_index := (num_segs-1)-wr_offset-rd_segs(num_segs_log-1 downto 0);
                v_next_sop_segs  := ("0" & (v_next_sop_index)) + 1;
                --v_next_sop_segs := num_segs-(resize("0",sop_segs'length-wr_offset'length) & wr_offset)-((resize("0",sop_segs'length-pb_rd_sop_loc'length) & rd_segs(num_segs_log-1 downto 0)));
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
                if(rd_req_id/=wr_req_id) then
                  rd_req_id <= rd_req_id + 1;
                  -- Make the request for the packet
                  sop_segs <= v_next_sop_segs;
                  pb_rd_sop_loc <= std_logic_vector(resize(v_next_sop_segs-1,num_segs_log));
                  -- Pull the request data from the request queue
                  for req in req_queue_depth-1 downto 0 loop
                    if(rd_req_id(req_queue_depth_log-1 downto 0)=req) then
                      pb_rd_byte_length <= port_sched_pkt_blen_reg(req);
                      rd_segs    <= bytes_to_segs(unsigned(port_sched_pkt_blen_reg(req)),seg_width_bytes);
                      for pb in num_pbs-1 downto 0 loop
                        if(unsigned(port_sched_pkt_src_reg(req))=to_unsigned(pb,port_sched_pkt_src'length)) then
                          pb_rd_req_i(pb) <= '1';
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

  pb_rd_req <= pb_rd_req_i;

end architecture;