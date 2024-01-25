--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  jesd_input_processor_2_0
-- Created by: Matthew Schiller
-- Created on: Jan 10, 2024
-- Description: The JESD Input Processor accepts a 1pps input as well as the cmd and streaming interface
-- from the JESD 204C/D core.
-- It's assumed that the JESD204C/D core is shared between several ADCs via a upstream Fiber optic muxing
-- This could be a fiber optic switch or it could be a mux in the wrapper between two JESD204C/D cores with parallel interfaces to the ADCs
-- Virtual channels inside this block keep track of the current sample count on each channel
-- This is accomplished with seperate sample counters for each configured channel
-- initially the sample counters for no channels are counting
-- When the first channel, eg channel 0, is turned on, software will provide a force sync bit and an initial sample count
-- This will be applied on the detected multi-frame frame 0 on a 1pps edge.
-- once started the sample counter for that channel will be free-running as it's assumed that i_j204_rx_clk is frequency locked to all adcs
-- Sometime later, after software changes the channel mux to connect to a different adc,
-- this process will repeat for the next channel, eg channel 1.  Software will set a different initial sample count thus
-- aligning channel 1 to where channel0 would've been on this 1pps edge.
-- Note if the frame clock rate, eg the clock rate of i_j204_rx_clk is not a multiple of 1hz, it's possible that there will be initial jitter on the timing
-- difference between channel 0 and channel 1, but that timing difference will be locked in during startup.
-- A good plan might be to deliberately run all channels during power up one by one on a defined schedule to achieve a reliable startup
-- eg
-- sec 0      - enable channel 0
-- sec 1-4    - <run bit tests>
-- sec 5      - enable channel 1 <run bit tests>
-- sec 6-9    - <run bit tests>
-- sec 10     - enable channel 2 <run bit tests>
-- sec 11-14  - <run bit tests>
-- <etc>

-- When a channel change is requested (Assumed to be about 0.5 seconds before the 1pps boundary if syncing or sometime prior to the old channel's adc from being disconnected at the higher level)
-- data will be marked invalid in this block and will be set to 0x0.
-- Data will keep flowing as zero until the old sample count = the programmed channel change sample count-40
-- in parallel data will be captured starting when the new channel's sample count = the programmed channel change sample count
-- To facilitate that hand-over, with potentially overlapping data sources, a ping-pong fifo structure will be used in the channel mux
-- Software should be careful how they configure this block
-- The change over point should always be a multiple of g_input_samples_wide
--
--
-- Packets are marked with the following header on the output
-- The size of the header is deliberately choosen to be a multiple of g_input_samples_wide that divides by g_output_samples_wide
-- with default generics, that means the header is 80 samples wide or two words wide on the input,
-- Since the output is smaller bitwidth, the header becomes 5 words wide after the size change with default generics.
-- This internall header is partially based on the VITA49 header, which should make downstream processing easier
-- W0 =>
-- 143     - jesd_link_valid  ('1' when jesd link is valid for all cells in packet)
-- 142     - Channel_Change_n ('1' when no cells in packet are doing a channel change or force sync event, '0' for packets that have data from two different channels (eg in valid packets))
-- 135:128 - FPGA channel number of starting cell in packet
-- 127:64  - Sample Count of starting cell
-- 63:32   - SW Provided Epoch Second
-- 31:00   - StreamNumber of the first data sample in packet (could be changing mid packet bit channel_change_n is '0')
-- W1 =>
-- <empty>



--------------------------------------------------------------------------------
-- Copyright NRAO 1/24/2024
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.jesd_input_pkg_1_0.all;

entity jesd_input_processor_2_0 is
  generic (
      g_1pps_error_threshold        : integer range 1 to 12 := 4; -- if there is more than 4 cycles of error, assume the 1pps is broken and assert an error output;
      g_cmd_fifo_depth              : integer := 32;
      g_ping_pong_fifo_depth        : integer := 32;
      g_jesd_channels               : integer range 1 to 15 := 5; 
      g_input_samples_wide          : integer := 40;
      g_sample_width                : integer := 12;
      g_output_samples_wide         : integer := 16

  );
  port(
      -- i_j204_rx_clk clock domain!
			i_j204_rx_rst                 : in  std_logic                       := 'X';             -- 
      -- note this block will work best if the RxLink and RxFrame clk are the same we don't support seperate clocks for avst and cmd
      -- That should be possible if the JESD core is operating in the mode that has those the same frequency

			i_j204_rx_clk                 : in  std_logic                       := 'X';             -- 200MHz "Frame" Clock (8GSPS) or 175MHz (7GSPS)


			i_j204c_rx_avst_data          : in  std_logic_vector((g_input_samples_wide*g_sample_width)-1 downto 0);                     
      -- ADC12SJ5200RF JMODE 30 uses a 240/256 format with "tail bits"
      -- Therefore this is a full 64/66 frame across eight lanes.
      -- 12.375Gbps data x 8 lanes = 99Gbit/sec *64/66 = 96gbit/sec
      -- Note it's assumed that this has the oldest sample in the lowest bits.  eg 11:0 = the oldest sample.
			i_j204c_rx_avst_valid         : in  std_logic;                                          -- valid
			o_j204c_rx_avst_ready         : out std_logic                       := 'X';             -- ready
      i_j204c_link_ready            : in  std_logic;
			i_j204c_rx_cmd_data           : in  std_logic_vector(23 downto 0);                      -- CMD data comes in once every MultiBlock -- @suppress "Unused port: i_j204c_rx_cmd_data is not used in siriushdl.jesd_input_processor_1_0(jesd_input_processor_1_0_arch)"
			i_j204c_rx_cmd_valid          : in  std_logic;                                          -- valid
			o_j204c_rx_cmd_ready          : out std_logic                       := 'X';             -- ready

      i_length_of_second_reg        : in  unsigned(31 downto 0)           := x"0BEBC200";     -- The nominal clock rate is 200MHz @8GSPS, however if the external PLLs are changing the sample rate from the nominal sample then this might change.   This will also be lower if operating at 7GSPS
      i_second_delay_time_reg       : in  unsigned(31 downto 0)           := x"0BEBC1C0";     -- Typically 160ns (@8GSPS) less than a second.

      o_pps_error_flag              : out std_logic;
      o_pps_error                   : out signed(31 downto 0);
      o_frame_error                 : out std_logic;
      o_pps_arrival_frame           : out unsigned(5 downto 0);
      o_new_pps_arrival_frame       : out std_logic;
      o_validated_pps               : out std_logic;
      o_ping_pong_fifo_ovf          : out std_logic_vector(1 downto 0);

      -- cmd (typically AXIMM clock) clock domain
      i_cmd_clk                     : in std_logic;
      i_cmd_reset                   : in std_logic;
      i_cmd_in                      : in t_dbe_jesd_input_cmd;
      i_cmd_in_valid                : in std_logic;
      o_cmd_fifo_ovf                : out std_logic;
      o_cmd_fifo_count              : out unsigned(f_log2_ceil(g_cmd_fifo_depth) downto 0);
      o_cmd_fifo_full               : out std_logic;
      o_cmd_fifo_ovf_pkt            : out std_logic;
      o_cmd_fifo_count_pkt          : out unsigned(f_log2_ceil(g_cmd_fifo_depth) downto 0);
      o_cmd_fifo_full_pkt           : out std_logic;



      -- No clock or unknown clock domain sig
      i_pps_no_clock                : in std_logic;

      -- We transition to a faster clock for output data
      i_output_clk                  : in std_logic; -- outputclk at 500MHz (8GSPS) or 437.5 (7GSPS)
      i_out_reset                   : in std_logic;


      o_jesd_axis                   : out t_axi_s_c_to_w;
      i_jesd_axis                   : in t_axi_s_w_to_c

  );
end entity jesd_input_processor_2_0;

architecture jesd_input_processor_2_0_arch of jesd_input_processor_2_0 is
signal pps_jesd_clk               : std_logic;
constant c_1pps_ring_protection   : integer := 4;
signal pps_jesd_clk_v             : unsigned(c_1pps_ring_protection-1 downto 0);
signal validated_1pps             : std_logic;
signal validated_1pps_d1          : std_logic;
signal pps_count                  : unsigned(31 downto 0);
signal length_of_second           : unsigned(31 downto 0);
signal second_delay_time          : unsigned(31 downto 0);
signal pps_error                  : signed(31 downto 0);
signal internal_1pps              : std_logic;

signal frame_cnt                  : unsigned(5 downto 0);
signal avst_data_en               : std_logic;
signal avst_data                  : std_logic_vector((g_input_samples_wide*g_sample_width)-1 downto 0);
signal cmd_valid                  : std_logic;
signal valid_data_arrived         : std_logic;
signal j204c_link_ready           : std_logic;
signal pps_pending                : std_logic;



constant c_cmd_data_width         : integer := 1 + t_dbe_jesd_input_cmd.epoch_second'length + t_dbe_jesd_input_cmd.fpga_channel_num_for_cmd'length + t_dbe_jesd_input_cmd.sample_number'length + t_dbe_jesd_input_cmd.stream_number'length;
signal cmd_wr_data                : std_logic_vector(c_cmd_data_width-1 downto 0);
signal cmd_rd_data                : std_logic_vector(c_cmd_data_width-1 downto 0);
signal cmd_rd_data_struct         : t_dbe_jesd_input_cmd;
signal cmd_fifo_empty             : std_logic;
signal cmd_fifo_rdack             : std_logic;
signal cmd_fifo_rdack_oclk        : std_logic;
signal cmd_rd_data_oclk           : std_logic_vector(c_cmd_data_width-1 downto 0);
signal cmd_fifo_empty_oclk        : std_logic;
signal cmd_rd_data_struct_oclk    : t_dbe_jesd_input_cmd;

-- command processor signals
signal cur_processing_cmd         : std_logic;
signal cmd_to_process             : t_dbe_jesd_input_cmd;
signal new_cmd_to_process         : std_logic;

signal channel_sync_in_progress   : std_logic_vector(g_jesd_channels-1 downto 0);
signal channel_init_synced        : std_logic_vector(g_jesd_channels-1 downto 0);
signal channel_running            : std_logic_vector(g_jesd_channels-1 downto 0);
signal wait_for_channel_to_end    : std_logic;
signal wait_for_channel_to_start  : std_logic;
signal sample_cnt                 : unsigned_array(g_jesd_channels-1 downto 0)(63 downto 0);
signal ping_pong                  : std_logic;
constant c_ping_pong_fifo_width   : integer := ((g_input_samples_wide*g_sample_width)+t_dbe_jesd_input_cmd.sample_number'length + 5);
signal cc_ping_pong_data          : slv_array(1 downto 0)((c_ping_pong_fifo_width-1 downto 0));
subtype t_ping_pong is integer range 0 to 1;
type t_ping_pong_array is array(natural range <>)     of t_ping_pong;
signal channel_fifo_writeidx      : t_ping_pong_array(g_jesd_channels-1 downto 0);       
signal cc_ping_pong_fifo_write    : std_logic_vector(1 downto 0);
signal cc_ping_pong_rden          : std_logic_vector(1 downto 0);
signal cc_ping_pong_read_valid    : std_logic_vector(1 downto 0);
signal cc_ping_pong_fifo_empty    : std_logic_vector(1 downto 0);
signal cc_ping_pong_read_data     : slv_array(1 downto 0)((c_ping_pong_fifo_width-1 downto 0));


begin

assert real(g_input_samples_wide)/real(g_output_samples_wide)=2.5 report "JESD_INPUT_PROCESS: Only 2.5 input/output ratio is supported currently" severity failure;

-- This block DOES NOT ever allow waits back to the JESD core.. as 1we need continously streaming data whenever possible.
o_j204c_rx_cmd_ready    <= '1';
o_j204c_rx_avst_ready   <= '1';


pps_double_reg : entity cern_general_cores.gc_sync_register
  generic map(
    g_width   => 1
  ) 
  port map(
    clk_i         => i_j204_rx_clk,
    rst_n_a_i     => '1', -- don't reset these
    d_i(0)        => i_pps_no_clock,
    q_o(0)        => pps_jesd_clk
  ) ;


pps_delay_proc: process (i_j204_rx_clk)
begin
  if rising_edge(i_j204_rx_clk) then
    -- to simplify 1pps assignment logic we will detect the 1pps rising edge and delay that rising edge some large number of clocks to allow the 1pps to always arrive before the super-frame it applies to
    -- In real hardware, this will mean we typically delay by approximately 1sec-160ns (just under a second)
    -- This code will also implement a 1pps monitoring circuit that will end up in the FPGA status registers
    -- This same code can be used to effect an arbitrary time correction/delay
    -- In addition, because the 1pps could "ring" depending on the signal integerity
    -- we validate that it's been low for at least c_1pps_ring_protection clock cycles, before accepting a rising_edge (eg 1pps)
    pps_jesd_clk_v            <= pps_jesd_clk_v(pps_jesd_clk_v'length-2 downto 0) & pps_jesd_clk;
    validated_1pps            <= '0';
    length_of_second          <= i_length_of_second_reg;
    second_delay_time         <= i_second_delay_time_reg;
    if pps_jesd_clk_v=0 and pps_jesd_clk='1' then
      validated_1pps          <= '1';
      --ignore_error(0)         <= '0';
    end if;
    -- This logic assumes that hold-over is handled upstream by the timing subsystem.  we assume 1pps is reliable here.
    -- while we will detect gross errors and provide error outputs for monitoring
    -- we don't attempt to fix the errors using a pll-like functionality or to implement hold-over in this block
    -- if that functionality is needed, a block above this should be added.
    -- 1pps could still "jitter" a few samples back and forth on the i_j204_rx_clk, but since the "real" 1pps will be found on the data itself, that shouldn't be a problem.
    if validated_1pps='1' then
      pps_count               <= to_unsigned(1,pps_count'length);
      pps_error               <= signed(pps_count) - signed(length_of_second); -- positive error indicates the second was longer than expected, while negative error indicates it was shorter than expected.
    
    elsif pps_count(31 downto 30)="00" then -- don't allow the count to get too large so that the counter doesn't roll over and the error always is in the "right" direction.
      pps_count               <= pps_count + 1;
      
    end if;
    validated_1pps_d1         <= validated_1pps;
    o_pps_error_flag          <= '0';
    o_validated_pps           <= validated_1pps_d1;
    if pps_error>g_1pps_error_threshold or pps_error<(-g_1pps_error_threshold) then
      o_pps_error_flag        <= '1';
    end if;
    o_pps_error               <= pps_error;
    if pps_count(31 downto 30)/="00" then -- if pps count is stopped, trigger an error update.
      pps_error               <= signed(pps_count) - signed(length_of_second); -- go ahead an update the pps_error, which should trigger an error on the next cycle.
    end if;
    --if ignore_error/="00" then
    --  o_pps_error_flag        <= '0';
    --end if;

    internal_1pps             <= '0';
    if pps_count=second_delay_time then
      internal_1pps           <= '1';
      --ignore_error(1)         <= '0';
    end if;

    if i_j204_rx_rst='1' then
      internal_1pps           <= '0';
      pps_count               <= x"FFFFFFFF"; -- default FFFFFFFF which will cause a unique error that can only happen if we NEVER receive a 1pps.
      o_pps_error_flag        <= '0';
      validated_1pps          <= '0';
      pps_jesd_clk_v          <= (others => '1');  -- require some cycles of 0 before any validated 1pps.
      --ignore_error            <= "11";
    end if;
  end if;
end process pps_delay_proc;

-- Implement the Command Fifo to capture commands from software until execution.
cmd_wr_data <= i_cmd_in.force_1pps_sync & std_logic_vector(i_cmd_in.fpga_channel_num_for_cmd) & std_logic_vector(i_cmd_in.epoch_second) & std_logic_vector(i_cmd_in.stream_number) & std_logic_vector(i_cmd_in.sample_number); -- @suppress "Incorrect array size in assignment: expected (<c_cmd_data_width>) but was (<137>)"
cmd_fifoA_inst : entity work.fifo_async_1_0
  generic map(
    g_data_width             => cmd_wr_data'length,
    g_pipe_width             => 1,
    g_size                   => g_cmd_fifo_depth,
    g_show_ahead             => true,
    g_almost_empty_threshold => 2,
    g_almost_full_threshold  => 2
  )
  port map(
    i_wrclk               => i_cmd_clk,
    i_wrreset             => i_cmd_reset,
    i_wr_data             => cmd_wr_data,
    i_wren                => i_cmd_in_valid,
    o_full_wrclk          => o_cmd_fifo_full,
    o_almost_full_wrclk   => open,
    o_count_wrclk         => o_cmd_fifo_count,
    o_fifo_overflow_wrclk => o_cmd_fifo_ovf,
    i_rdclk               => i_j204_rx_clk,
    i_rdreset             => i_j204_rx_rst,
    i_rden                => cmd_fifo_rdack,
    i_rd_pipe             => "0",
    o_rd_data             => cmd_rd_data,
    o_rddata_valid        => open,
    o_rd_pipe             => open,
    o_empty_rdclk         => cmd_fifo_empty,
    o_almost_empty_rdclk  => open,
    o_count_rdclk         => open,
    o_fifo_underflow      => open
  );
cmd_rd_data_struct.force_1pps_sync          <= cmd_rd_data(cmd_rd_data'length-1);
cmd_rd_data_struct.fpga_channel_num_for_cmd <= unsigned(cmd_rd_data(cmd_rd_data'length-2 downto cmd_rd_data'length-1-t_dbe_jesd_input_cmd.fpga_channel_num_for_cmd'length));
cmd_rd_data_struct.epoch_second             <= unsigned(cmd_rd_data(t_dbe_jesd_input_cmd.sample_number'length+t_dbe_jesd_input_cmd.stream_number'length+t_dbe_jesd_input_cmd.epoch_second'length-1 downto t_dbe_jesd_input_cmd.sample_number'length+t_dbe_jesd_input_cmd.stream_number'length));
cmd_rd_data_struct.stream_number            <= unsigned(cmd_rd_data(t_dbe_jesd_input_cmd.sample_number'length+t_dbe_jesd_input_cmd.stream_number'length-1 downto t_dbe_jesd_input_cmd.sample_number'length));
cmd_rd_data_struct.sample_number            <= unsigned(cmd_rd_data(t_dbe_jesd_input_cmd.sample_number'length-1 downto 0));

-- This command fifo moves data to the output clock domain for packetization
cmd_fifoB_inst : entity work.fifo_async_1_0
  generic map(
    g_data_width             => cmd_wr_data'length,
    g_pipe_width             => 1,
    g_size                   => g_cmd_fifo_depth,
    g_show_ahead             => true,
    g_almost_empty_threshold => 2,
    g_almost_full_threshold  => 2
  )
  port map(
    i_wrclk               => i_cmd_clk,
    i_wrreset             => i_cmd_reset,
    i_wr_data             => cmd_wr_data,
    i_wren                => i_cmd_in_valid,
    o_full_wrclk          => o_cmd_fifo_full_pkt,
    o_almost_full_wrclk   => open,
    o_count_wrclk         => o_cmd_fifo_count_pkt,
    o_fifo_overflow_wrclk => o_cmd_fifo_ovf_pkt,
    i_rdclk               => i_output_clk,
    i_rdreset             => i_out_reset,
    i_rden                => cmd_fifo_rdack_oclk,
    i_rd_pipe             => "0",
    o_rd_data             => cmd_rd_data_oclk,
    o_rddata_valid        => open,
    o_rd_pipe             => open,
    o_empty_rdclk         => cmd_fifo_empty_oclk,
    o_almost_empty_rdclk  => open,
    o_count_rdclk         => open,
    o_fifo_underflow      => open
  );


cmd_rd_data_struct_oclk.force_1pps_sync          <= cmd_rd_data_oclk(cmd_rd_data'length-1);
cmd_rd_data_struct_oclk.fpga_channel_num_for_cmd <= unsigned(cmd_rd_data_oclk(cmd_rd_data'length-2 downto cmd_rd_data'length-1-t_dbe_jesd_input_cmd.fpga_channel_num_for_cmd'length));
cmd_rd_data_struct_oclk.epoch_second             <= unsigned(cmd_rd_data_oclk(t_dbe_jesd_input_cmd.sample_number'length+t_dbe_jesd_input_cmd.stream_number'length+t_dbe_jesd_input_cmd.epoch_second'length-1 downto t_dbe_jesd_input_cmd.sample_number'length+t_dbe_jesd_input_cmd.stream_number'length));
cmd_rd_data_struct_oclk.stream_number            <= unsigned(cmd_rd_data_oclk(t_dbe_jesd_input_cmd.sample_number'length+t_dbe_jesd_input_cmd.stream_number'length-1 downto t_dbe_jesd_input_cmd.sample_number'length));
cmd_rd_data_struct_oclk.sample_number            <= unsigned(cmd_rd_data_oclk(t_dbe_jesd_input_cmd.sample_number'length-1 downto 0));


jesd_channel_counters_process : process (i_j204_rx_clk)
begin
  if rising_edge(i_j204_rx_clk) then
    cmd_fifo_rdack                <= '0';
    new_cmd_to_process            <= '0';
    if cur_processing_cmd='0' then
      if cmd_fifo_empty='0' then
        cur_processing_cmd        <= '1';
        new_cmd_to_process        <= '1';
        cmd_to_process            <= cmd_rd_data_struct;
        cmd_fifo_rdack            <= '1';
        wait_for_channel_to_start <= '1'; --every command should result in a channel to start;
        wait_for_channel_to_end   <= or(channel_running); -- if a channel is running, we may need to wait for an end as well.
      end if;
    end if;
    if wait_for_channel_to_start='0' and wait_for_channel_to_end='0'then
      cur_processing_cmd          <= '0';
      ping_pong                   <= not ping_pong; -- be sure the next command uses the opposite set of fifos.
    end if;
    
    j204c_link_ready                          <= i_j204c_link_ready;
    if i_j204c_link_ready='1' then
      -- when the link isn't ready force zeros through the data path
      avst_data                               <= i_j204c_rx_avst_data;
      if i_j204c_rx_avst_valid='1' then
        valid_data_arrived                    <= '1'; -- once valid data arrives the first time... it will never stop flowing again (until reset)
      end if; 
      avst_data_en                            <= valid_data_arrived; -- ready is always one, so no qualification;
    else
      avst_data                               <= (others => '0');
      avst_data_en                            <= valid_data_arrived;
    end if;
    cmd_valid                                 <= i_j204c_rx_cmd_valid;

    o_new_pps_arrival_frame                   <= '0';
    if internal_1pps='1' then
      o_pps_arrival_frame                     <= frame_cnt;
      o_new_pps_arrival_frame                 <= or(channel_running);
      pps_pending                             <= '1';
    end if;

    if cmd_valid='1' and avst_data_en='1' then -- top of a multi-block!
      pps_pending                           <= '0';
      frame_cnt                             <= to_unsigned(0,frame_cnt'length);
      o_frame_error                         <= '0';
    elsif frame_cnt(frame_cnt'length-1)='0' then -- frame count should go from 0 to 31 and then a new cmd should arrive.  if we flip over to 32, we'll stop counting and that's an error condition.
      frame_cnt                             <= frame_cnt + 1;  
    else
      -- it's only a frame error if there is a channel running.
      o_frame_error                         <= or(channel_running);
    end if;
    
    
  
    for channelidx in 0 to g_jesd_channels-1 loop
      if cmd_to_process.fpga_channel_num_for_cmd=channelidx and new_cmd_to_process='1' then -- the next command to execute is for this channel
        if channel_init_synced(channelidx)='0' or (cmd_to_process.force_1pps_sync='1') then
          -- this channel needs to be synced default the init_synced to '0';
          channel_init_synced(channelidx)       <='0';
          channel_sync_in_progress(channelidx)  <='1';
        end if;
          
      end if;
      
      --cc_ping_pong_fifo_write                               <= "00";
      if channel_sync_in_progress(channelidx)='1' then
        if cmd_valid='1' and avst_data_en='1' and pps_pending='1' then
          sample_cnt(channelidx)                                        <= cmd_to_process.sample_number + g_input_samples_wide;
          channel_sync_in_progress(channelidx)                          <= '0';
          channel_init_synced(channelidx)                               <= '1';
          channel_running(channelidx)                                   <= '1';        
          if ping_pong='1' then            
            channel_fifo_writeidx(channelidx)                           <= 0;
            cc_ping_pong_fifo_write(0)                                  <= '1'; -- this is data for the next channel
          else            
            channel_fifo_writeidx(channelidx)                           <= 1;
            cc_ping_pong_fifo_write(1)                                  <= '1'; -- this is data for the next channel            
          end if;
        end if;
      else
        -- don't do this for this channel if sync is in progress
        -- this will mean software will need to be very careful to not send a start messages 2x times to the same channel
        -- as things could break.
        if channel_init_synced(channelidx)='1' then
          sample_cnt(channelidx)                                        <= sample_cnt(channelidx) + g_input_samples_wide;
          -- if we aren't init synced don't increment the sample cnt as it's broken.
          -- we shouldn't be running in this case anyway.
        end if;                          
        if channel_running(channelidx)='1' then
          cc_ping_pong_data(channel_fifo_writeidx(channelidx))          <= std_logic_vector(to_unsigned(channelidx,4)) & (j204c_link_ready and channel_init_synced(channelidx)) & std_logic_vector(sample_cnt(channelidx)) & avst_data;
          if sample_cnt(channelidx)=cmd_to_process.sample_number then
            cc_ping_pong_fifo_write(channel_fifo_writeidx(channelidx))  <= '0'; -- surpress this sample
            channel_running(channelidx)                                 <= '0'; -- kill this channel, no longer running;
            wait_for_channel_to_end                                     <= '0'; -- channel has ended
          else
            -- channel is running and it's not stopping here.
            cc_ping_pong_fifo_write(channel_fifo_writeidx(channelidx))  <= '1';
          end if;
        end if;
        -- next if we are on the channel that's starting.... start it up!
        if cmd_to_process.fpga_channel_num_for_cmd=channelidx and sample_cnt(channelidx)=cmd_to_process.sample_number  and wait_for_channel_to_start='1' then
          channel_running(channelidx)                                 <= '1';
          wait_for_channel_to_start                                   <= '0';                            
          if ping_pong='1' then
            channel_fifo_writeidx(channelidx)                         <= 0;
            cc_ping_pong_fifo_write(0)                                <= '1'; -- this is data for the next channel
          else
            channel_fifo_writeidx(channelidx)                         <= 1;
            cc_ping_pong_fifo_write(1)                                <= '1'; -- this is data for the next channel            
          end if;
        end if;
        
      end if;
    end loop;
    if i_j204_rx_rst='1' then
      cc_ping_pong_fifo_write                                         <= "00";
      channel_running                                                 <= (others => '0');
      wait_for_channel_to_start                                       <= '0';
      wait_for_channel_to_end                                         <= '0';
      sample_cnt                                                      <= (others => (others => '0'));
      channel_init_synced                                             <= (others => '0');
      channel_sync_in_progress                                        <= (others => '0');
      cur_processing_cmd                                              <= '0';
      valid_data_arrived                                              <= '0';
    end if;
  end if;
      
end process jesd_channel_counters_process;

pingpong_fifo_gen : for idx in 0 to 1 generate
begin
pingpong_fifo : entity siriushdl.fifo_async_1_0
  generic map(
    g_data_width             => c_ping_pong_fifo_width,
    g_pipe_width             => 1,
    g_size                   => g_ping_pong_fifo_depth,
    g_show_ahead             => false,
    g_almost_empty_threshold => 2,
    g_almost_full_threshold  => 2
  )
  port map(
    i_wrclk               => i_j204_rx_clk,
    i_wrreset             => i_j204_rx_rst,
    i_wr_data             => cc_ping_pong_data(idx),
    i_wren                => cc_ping_pong_fifo_write(idx),
    o_full_wrclk          => open,
    o_almost_full_wrclk   => open,
    o_count_wrclk         => open,
    o_fifo_overflow_wrclk => o_ping_pong_fifo_ovf(idx),
    i_rdclk               => i_output_clk,
    i_rdreset             => i_out_reset,
    i_rden                => cc_ping_pong_rden(idx),
    i_rd_pipe             => "0",
    o_rd_data             => cc_ping_pong_read_data(idx),
    o_rddata_valid        => cc_ping_pong_read_valid(idx),
    o_rd_pipe             => open,
    o_empty_rdclk         => cc_ping_pong_fifo_empty(idx),
    o_almost_empty_rdclk  => open,
    o_count_rdclk         => open,
    o_fifo_underflow      => open
  );

end generate pingpong_fifo_gen;

-- Message generation State machine
-- The message generation state machine generates output messages
-- 

end architecture jesd_input_processor_2_0_arch;