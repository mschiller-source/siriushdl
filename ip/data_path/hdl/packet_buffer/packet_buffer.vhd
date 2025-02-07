--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Packet Buffer Features:
--
--  - Async/Sync modes of operations
--
--  - Segmented bus for improved throughput at a given bus width and clock frequency
--
--  - Configurable bus width and number of segments
--    - Number of segments must be a power-of-2
--    - bus width must be evenly divisible by the number of segments
--    - Note that the seg_bus_if signaling format does not support a packet fewer than 2 segments;
--      It is impossible to delineate SOP/EOP using this format with only 1 segment.
--      If num_segs=1, this increases the minimum packet size to 2 words.
--
-- Write Interface:
--
--  - Segmented Bus
--    - SOP and EOP can occur on any segment (including non-optimally packed packets)
--    - Packet length conveyed through segmented bus signaling + eop_empty
--
--  - Error (e.g. FCS, byte length out of spec., etc.) filtration via abort signal
--    - Errored packets are transported to the read side and supressed instead of
--      resetting buffer state upon reception of an error
-- 
--  - Limitations:
--    - Does not support the following packets:
--      - Single-cycle packets (i.e. packets with a seg_len <= num_segs)
--      - 2 SOPs on the same clock cycle (asserts wr_sop_err for one clock on wr_clk domain)
--      - 2 EOPs on the same clock cycle (asserts wr_eop_err for one clock on wr_clk domain)
--
--    - Unsupported scenarios must be pre-filtered such that the asssociated signaling is never exercised
--
--  Read Interface:
--
--    - Outputs packet availability information as it becomes available.
--      This information must be stored or consumed immediately by the buffer's client
--      since the buffer does track packet metadata separately. Instead, the requested number
--      of bytes (to the corresponding segment boundary) are output at the requested location.
--
--    - Read requests are made by the client. The client is responsible for requesting enough bytes
--      to dequeue full packets and dequeue them at the correct rate.
--
--    - Read requests to the buffer can only be made at a time when a valid SOP can be placed on the output bus.
--      Think of the read request as the SOP indication of the packet on a virtual segmented bus.
--      The actual output bus is a time delayed version of what was requested earlier
--      Read requests made at an unsupported time are ignored and generate a rd_req_err.
--
--                                           _______                                     _______
--      rd_req                            __|       |___________________________________|       |____
--                                           _______                                     _______ 
--      sop_loc                             X___3___X                                   X___0___X
--                                           _________________________________________________________
--      virtual_rd_seg_bus_if.inframe[3]  __|                                                   
--                                           _________________________________________________________
--      virtual_rd_seg_bus_if.inframe[2]  __|                                                   
--                                           ____________________________________________        _____
--      virtual_rd_seg_bus_if.inframe[1]  __|                                            |______|
--                                           _________________________________________________________
--      virtual_rd_seg_bus_if.inframe[0]  __|                                                   
--
--      The output from the buffer is delayed relative to the rd_requst
--
--                                                 ----> output delay of 5 clock cycles
--                                                      _________________________________________________________
--      rd_seg_bus_if.inframe[3]                     __|                                                   
--                                                      _________________________________________________________
--      rd_seg_bus_if.inframe[2]                     __|                                                   
--                                           ...        ____________________________________________        _____
--      rd_seg_bus_if.inframe[1]                     __|                                            |______|
--                                                      _________________________________________________________
--      rd_seg_bus_if.inframe[0]                     __|                                                   
--
--    - Any starting SOP location can be requested subject to constraints.
--      - If there is not an EOP on the virtual output bus, any SOP location can be requested.
--      - If there is an EOP on the virtual output bus, only optimal SOP locations for the next packet are considered.
--        All other requests are ignored and the optimal starting location is used instead.
--
--    - Limitations:
--      - The read state machine does not handle packets that can finish in one clock cycle.
--        These packets should be filtered out such that they are never committed to the buffer on the write side.
--    
--
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use ieee.std_logic_misc.or_reduce;

library siriushdl;
  use siriushdl.pkg_sirius_def.f_div_ceil;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.data_path_package_common.all;

entity packet_buffer is
  generic (
    arst0_srst1          : std_logic;
    rst_act_lvl          : std_logic;
    seg_bus_width        : natural;
    num_segs             : natural;
    depth_bytes          : natural;
    max_frame_size_bytes : natural;
    min_frame_size_bytes : natural;
    async                : boolean
  );
  port (
    ----------------------
    -- Write Interface
    ----------------------
    wr_clk                : in  std_logic;
    wr_rst                : in  std_logic;
    
    -- Wr Segmented Bus
    wr_ready              : out std_logic;
    wr_seg_bus_if         : in  seg_bus_if_record;
    wr_pkt_abort          : in  std_logic_vector(num_segs-1 downto 0);

    -- Wr Status
    wr_buf_depth_max_clr  : in  std_logic;
    wr_buf_depth_max      : out std_logic_vector(15 downto 0);
    wr_drop_event         : out std_logic;
    wr_drop_cnt           : out std_logic_vector(1 downto 0);
    wr_sop_err            : out std_logic;
    wr_eop_err            : out std_logic;
    wr_pkt_ram_overflow   : out std_logic;
    wr_meta_fifo_overflow : out std_logic;

    ----------------------
    -- Read Interface
    ----------------------
    rd_clk                : in  std_logic;
    rd_rst                : in  std_logic;

    -- Available Packets
    rd_pkt_avail          : out std_logic;
    rd_pkt_abort          : out std_logic;
    rd_pkt_blen           : out std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0);

    -- Rd Requests
    rd_req                : in  std_logic;
    rd_abort              : in  std_logic;
    rd_short              : in  std_logic;
    rd_sop_loc            : in  std_logic_vector(f_log2_ceil(num_segs)-1 downto 0);
    rd_byte_length        : in  std_logic_vector(f_log2_ceil(max_frame_size_bytes) downto 0);

    -- Rd Segmented Bus
    rd_en                 : in  std_logic;
    rd_seg_bus_if         : out seg_bus_if_record;
    rd_sop                : out std_logic_vector(num_segs-1 downto 0);
    rd_seg_en             : out std_logic_vector(num_segs-1 downto 0);
    rd_eop                : out std_logic_vector(num_segs-1 downto 0);

    -- Rd Status
    rd_req_err             : out std_logic;
    rd_pkt_ram_underflow   : out std_logic;
    rd_meta_fifo_underflow : out std_logic

  );
end entity;

architecture rtl of packet_buffer is
  ----------------------
  -- Constants
  ----------------------
  constant pkt_ram_depth            : natural := f_div_ceil(depth_bytes*8,seg_bus_width);
  constant pkt_ram_depth_log        : natural := f_log2_ceil(pkt_ram_depth);
  
  constant max_frame_size_bytes_log : natural := f_log2_ceil(max_frame_size_bytes);

  constant max_pkts                 : natural := f_div_ceil(depth_bytes,min_frame_size_bytes);

  ----------------------
  -- Signals
  ----------------------
  -- Write
  signal wr_rst_sync           : std_logic_vector(2 downto 0);
  signal wr_srst               : std_logic;
  signal pkt_ram_wr_en         : std_logic_vector(num_segs-1 downto 0);
  signal pkt_ram_wr_addr       : slv_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0);
  signal pkt_ram_wr_data       : slv_array(num_segs-1 downto 0)(seg_bus_width/num_segs-1 downto 0);
  signal pkt_ram_rd_addr_min   : std_logic_vector(pkt_ram_depth_log-1 downto 0);
  signal meta_fifo_wr_en       : std_logic;
  signal meta_fifo_pkt_wr_abort: std_logic;
  signal meta_fifo_pkt_wr_blen : std_logic_vector(max_frame_size_bytes_log downto 0);
  signal wr_buf_depth          : std_logic_vector(pkt_ram_depth_log-1 downto 0);
  signal wr_buf_depth_max_i    : unsigned(pkt_ram_depth_log-1 downto 0);

  -- Read
  signal rd_rst_sync           : std_logic_vector(2 downto 0);
  signal rd_srst               : std_logic;
  signal pkt_ram_rd_addr       : slv_array(num_segs-1 downto 0)(pkt_ram_depth_log-1 downto 0) := (others=>(others=>'0'));
  signal pkt_ram_rd_data       : slv_array(num_segs-1 downto 0)(seg_bus_width/num_segs-1 downto 0);
  signal meta_fifo_rd_en       : std_logic;
  signal meta_fifo_rd_valid    : std_logic;
  signal meta_fifo_pkt_rd_abort: std_logic;
  signal meta_fifo_pkt_rd_blen : std_logic_vector(max_frame_size_bytes_log downto 0);
  signal meta_fifo_rd_count    : unsigned(f_log2_ceil(max_pkts) downto 0);

begin

  p_wr_srst : process(wr_clk)
  begin
    if(wr_clk'event and wr_clk='1') then
      wr_rst_sync <= wr_rst_sync(1 downto 0) & wr_rst;
      if(wr_rst_sync(2)=rst_act_lvl) then
        wr_srst <= '1';
      else
        wr_srst <= '0';
      end if;
    end if;
  end process;

  p_wr_stats : process(wr_clk,wr_rst)
    procedure reset is
    begin
      wr_buf_depth_max_i <= (others=>'0');
    end procedure;
  begin
    if(arst0_srst1='0' and wr_rst=rst_act_lvl) then
      reset;
    elsif(wr_clk'event and wr_clk='1') then
      if(arst0_srst1='1' and wr_rst=rst_act_lvl) then
        reset;
      else
        if(wr_buf_depth_max_clr='1') then
          wr_buf_depth_max_i <= (others=>'0');
        elsif(unsigned(wr_buf_depth)>wr_buf_depth_max_i) then
          wr_buf_depth_max_i <= unsigned(wr_buf_depth);
        end if;
      end if;
    end if;
  end process;
  wr_buf_depth_max <= std_logic_vector(resize(wr_buf_depth_max_i,wr_buf_depth_max'length));

  writer : entity siriushdl.packet_buffer_writer(rtl)
    generic map (
      arst0_srst1              => arst0_srst1,
      rst_act_lvl              => rst_act_lvl,
      seg_bus_width            => seg_bus_width,
      num_segs                 => num_segs,
      pkt_ram_depth_log        => pkt_ram_depth_log,
      max_frame_size_bytes     => max_frame_size_bytes
    )
    port map (
      ----------------------
      -- Write Interface
      ----------------------
      wr_clk               => wr_clk,
      wr_rst               => wr_rst,

      -- Wr Segmented Bus
      wr_ready             => wr_ready,
      wr_seg_bus_if        => wr_seg_bus_if,
      wr_pkt_abort         => wr_pkt_abort ,
                              
      -- Wr Status
      wr_buf_depth         => wr_buf_depth, -- Debug only for now
      wr_drop_event        => wr_drop_event,
      wr_drop_cnt          => wr_drop_cnt,
      wr_sop_err           => wr_sop_err,
      wr_overflow          => wr_pkt_ram_overflow,

      ----------------------------
      -- Pkt RAM Write Interface
      ----------------------------
      pkt_ram_wr_en        => pkt_ram_wr_en,
      pkt_ram_wr_addr      => pkt_ram_wr_addr, 
      pkt_ram_wr_data      => pkt_ram_wr_data,
      pkt_ram_rd_addr_min  => pkt_ram_rd_addr_min,

      ----------------------------
      -- Meta FIFO Write Interface
      ----------------------------
      meta_fifo_wr_en      => meta_fifo_wr_en,
      meta_fifo_pkt_abort  => meta_fifo_pkt_wr_abort,
      meta_fifo_pkt_blen   => meta_fifo_pkt_wr_blen
    );

  g_rams : for seg in num_segs-1 downto 0 generate
  begin
    ram : entity siriushdl.dual_port_memory_1_0(dual_port_memory_1_0_arch)
      generic map(
        -- standard parameters
        g_data_width                => seg_bus_width/num_segs,
        g_size                      => 2**pkt_ram_depth_log,
        g_reg_inputs_clka           => false,
        g_reg_outputs_clka          => false,
        g_reg_inputs_clkb           => false,
        g_reg_outputs_clkb          => false,
        g_with_byte_enable          => false,
        g_addr_conflict_resolution  => "read_first",
        g_init_file                 => "",
        g_dual_clock                => async,
        g_fail_if_file_not_found    => false
      )
      port map(
        -- Port A
        i_clkA                      => wr_clk,
        i_resetA                    => wr_srst,
        i_byte_write_enable_clkA    => (others=>'1'),
        i_write_enable_clkA         => pkt_ram_wr_en(seg),
        i_address_clkA              => unsigned(pkt_ram_wr_addr(seg)),
        i_wr_data_clkA              => pkt_ram_wr_data(seg),
        o_rd_data_clkA              => open,

        -- Port B is Read only
        i_clkB                      => rd_clk,
        i_resetB                    => rd_srst,
        i_byte_write_enable_clkB    => (others=>'0'),
        i_write_enable_clkB         => '0',
        i_address_clkB              => unsigned(pkt_ram_rd_addr(seg)),
        i_wr_data_clkB              => (others=>'0'),
        o_rd_data_clkB              => pkt_ram_rd_data(seg)
      );
  end generate;

  g_sync_cc: if(not async) generate
  begin
    -- Use data from write/read side directly since wr_clk/rd_clk are synchronous

     -- meta_fifo_rd_en is unused since there isn't a FIFO to read from
     meta_fifo_rd_valid    <= meta_fifo_wr_en;
     meta_fifo_pkt_rd_blen <= meta_fifo_pkt_wr_blen;
     meta_fifo_rd_count    <= (others=>'0');

    pkt_ram_rd_addr_min <= pkt_ram_rd_addr(0);
  end generate;

  g_async_cc: if(async) generate
    signal meta_fifo_wr_data  : std_logic_vector((max_frame_size_bytes_log+1) downto 0);
    signal meta_fifo_rd_data  : std_logic_vector((max_frame_size_bytes_log+1) downto 0);
    signal rd_addr_fifo_rd_en : std_logic;
    signal rd_addr_fifo_empty : std_logic;
  begin
    -- Use async FIFOs to pass data from write/read side since wr_clk/rd_clk are asynchronous

    meta_fifo_wr_data(max_frame_size_bytes_log+1)        <= meta_fifo_pkt_wr_abort;
    meta_fifo_wr_data(max_frame_size_bytes_log downto 0) <= meta_fifo_pkt_wr_blen;

    pkt_blen_fifo : entity siriushdl.fifo_async_1_0(fifo_async_1_0_arch)
      generic map(
        g_data_width              => (max_frame_size_bytes_log+1)+1,
        g_pipe_width              => 1,
        g_size                    => max_pkts,
        g_show_ahead              => false,
        g_almost_empty_threshold  => 1,
        g_almost_full_threshold   => max_pkts-1
      )
      port map(
        i_wrclk                   => wr_clk,
        i_wrreset                 => wr_srst,

        i_wr_data                 => meta_fifo_wr_data,
        i_wren                    => meta_fifo_wr_en,
        o_full_wrclk              => open,
        o_almost_full_wrclk       => open,
      
        o_count_wrclk             => open,
        -- WR Error Flags
        o_fifo_overflow_wrclk     => wr_meta_fifo_overflow,

        -------------------------------------------
        i_rdclk                   => rd_clk,
        i_rdreset                 => rd_srst,
        i_rden                    => meta_fifo_rd_en,
        -- rd pipe allows data to be passed with equal pipe delay as the rden to rddata output
        -- This is sometimes useful for start and last flags for example.
        i_rd_pipe                 => "0",
        o_rd_data                 => meta_fifo_rd_data,
        o_rddata_valid            => meta_fifo_rd_valid,
        o_rd_pipe                 => open,

        -- Status Flags on rdclk
        o_empty_rdclk             => open,
        o_almost_empty_rdclk      => open,
        o_count_rdclk             => meta_fifo_rd_count,

        -- RD Error Flags
        o_fifo_underflow          => rd_meta_fifo_underflow
      );

    meta_fifo_pkt_rd_abort <= meta_fifo_rd_data(max_frame_size_bytes_log+1);
    meta_fifo_pkt_rd_blen  <= meta_fifo_rd_data(max_frame_size_bytes_log downto 0);

    rd_addr_fifo : entity siriushdl.fifo_async_1_0(fifo_async_1_0_arch)
      generic map(
        g_data_width              => pkt_ram_depth_log,
        g_pipe_width              => 1,
        g_size                    => 8,
        g_show_ahead              => false,
        g_almost_empty_threshold  => 1,
        g_almost_full_threshold   => 7
      )
      port map(
        i_wrclk                   => rd_clk,
        i_wrreset                 => rd_srst,

        i_wr_data                 => pkt_ram_rd_addr(0), -- use the least significant segment address for worst case read-out
        i_wren                    => '1', -- Always write
        o_full_wrclk              => open,
        o_almost_full_wrclk       => open,
      
        o_count_wrclk             => open,
        -- WR Error Flags
        o_fifo_overflow_wrclk     => open,

        -------------------------------------------
        i_rdclk                   => wr_clk,
        i_rdreset                 => wr_srst,
        i_rden                    => rd_addr_fifo_rd_en,
        -- rd pipe allows data to be passed with equal pipe delay as the rden to rddata output
        -- This is sometimes useful for start and last flags for example.
        i_rd_pipe                 => "0",
        o_rd_data                 => pkt_ram_rd_addr_min,
        o_rddata_valid            => open,
        o_rd_pipe                 => open,

        -- Status Flags on rdclk
        o_empty_rdclk             => rd_addr_fifo_empty,
        o_almost_empty_rdclk      => open,
        o_count_rdclk             => open,

        -- RD Error Flags
        o_fifo_underflow          => open
      );

      process(wr_clk, wr_rst)
        procedure reset is
        begin
          rd_addr_fifo_rd_en <= '0';
        end procedure;
      begin
        if(arst0_srst1='0' and wr_rst=rst_act_lvl) then
          reset;
        elsif(wr_clk'event and wr_clk='1') then
          if(arst0_srst1='1' and wr_rst=rst_act_lvl) then
            reset;
          else
            rd_addr_fifo_rd_en <= not rd_addr_fifo_empty;
          end if;
        end if;
      end process;
  end generate;

  p_rd_srst : process(rd_clk)
  begin
    if(rd_clk'event and rd_clk='1') then
      rd_rst_sync <= rd_rst_sync(1 downto 0) & rd_rst;
      if(rd_rst_sync(2)=rst_act_lvl) then
        rd_srst <= '1';
      else
        rd_srst <= '0';
      end if;
    end if;
  end process;

  reader : entity siriushdl.packet_buffer_reader(rtl)
    generic map (
      arst0_srst1               => arst0_srst1,
      rst_act_lvl               => rst_act_lvl,
      seg_bus_width             => seg_bus_width,
      num_segs                  => num_segs,
      pkt_ram_depth_log         => pkt_ram_depth_log,
      max_frame_size_bytes      => max_frame_size_bytes,
      max_pkts                  => max_pkts,
      async                     => async
    )
    port map(
      ----------------------------
      -- System Interface
      ----------------------------
      rd_clk                => rd_clk,
      rd_rst                => rd_rst,
                               
      -- Packets Available
      rd_pkt_avail          => rd_pkt_avail,
      rd_pkt_abort          => rd_pkt_abort,
      rd_pkt_blen           => rd_pkt_blen, 
                               
      -- Rd Requests
      rd_req                => rd_req,
      rd_abort              => rd_abort,
      rd_short              => rd_short,
      rd_sop_loc            => rd_sop_loc,
      rd_byte_length        => rd_byte_length(max_frame_size_bytes_log downto 0),
                               
      -- Rd Segmented Bus
      rd_en                 => rd_en,
      rd_seg_bus_if         => rd_seg_bus_if,
      rd_sop                => rd_sop,
      rd_seg_en             => rd_seg_en,
      rd_eop                => rd_eop,
                               
      -- Rd Status
      rd_req_err            => rd_req_err,

      ----------------------------
      -- Pkt RAM Read Interface
      ----------------------------
      pkt_ram_rd_addr       => pkt_ram_rd_addr,
      pkt_ram_rd_data       => pkt_ram_rd_data,

      ----------------------------
      -- Meta FIFO Read Interface
      ----------------------------
      meta_fifo_rd_count    => std_logic_vector(meta_fifo_rd_count),
      meta_fifo_rd_en       => meta_fifo_rd_en,
      meta_fifo_rd_valid    => meta_fifo_rd_valid,
      meta_fifo_rd_abort    => meta_fifo_pkt_rd_abort,
      meta_fifo_rd_blen     => meta_fifo_pkt_rd_blen
    );

end architecture;