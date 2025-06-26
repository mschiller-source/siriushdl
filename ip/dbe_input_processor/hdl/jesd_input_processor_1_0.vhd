--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  jesd_input_processor_2_0
-- Created by: Matthew Schiller
-- Created on: Jan 24, 2024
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
-- To limit variability, this is the schedule at the DBE level, but the IRDs should all be enabled at the same second... eg Sec0 as the ADCs will run in parallel [even if the mux and/or fiber optic laser is not selected for a given IRD channel]

-- When a channel change is requested (Assumed to be atleast 0.5 seconds before the 1pps boundary if syncing or sometime prior to the old channel's adc  being disconnected at the higher level)
-- data will be marked invalid in this block and will be set to 0x0 during the channel change.
--
--

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;


entity jesd_input_processor_1_0 is
  generic (
      g_transceiver_id                  : integer range 0 to 255;
      g_1pps_error_threshold            : integer range 1 to 12 := 4; -- if there is more than 4 cycles of error, assume the 1pps is broken and assert an error output;
      g_output_packet_size              : integer range 5 to 8:= 7; -- Packet sizes are always a 2^g_output_packet_size multiple of input_samples_wide 5= 32, 6=64, etc and can't exceed 1/2 the size of the buffer.
      g_sample_cnt_width                : integer range 16 to 64 := 64;
      g_input_samples_wide              : integer := 40;
      g_sample_width                    : integer := 12;
      g_out_buff_size                   : integer := 256; --needs to be at least 2x the packet size programmed in g_output_packet_size.
      g_output_samples_wide             : integer := 16

  );
  port(
      -- i_j204_rx_clk clock domain!
			i_j204_rx_rst                     : in  std_logic                       := 'X';             -- 
      -- note this block will work best if the RxLink and RxFrame clk are the same we don't support seperate clocks for avst and cmd
      -- That should be possible if the JESD core is operating in the mode that has those the same frequency

			i_j204_rx_clk                     : in  std_logic                       := 'X';             -- 200MHz "Frame" Clock (8GSPS) or 175MHz (7GSPS)


			i_j204c_rx_avst_data              : in  std_logic_vector((g_input_samples_wide*g_sample_width)-1 downto 0);                     
      -- ADC12SJ5200RF JMODE 30 uses a 240/256 format with "tail bits"
      -- Therefore this is a full 64/66 frame across eight lanes.
      -- 12.375Gbps data x 8 lanes = 99Gbit/sec *64/66 = 96gbit/sec
      -- Note it's assumed that this has the oldest sample in the lowest bits.  eg 11:0 = the oldest sample.
			i_j204c_rx_avst_valid             : in  std_logic;                                          -- valid
			o_j204c_rx_avst_ready             : out std_logic                       := 'X';             -- ready
      i_j204c_link_ready                : in  std_logic;
			i_j204c_rx_cmd_data               : in  std_logic_vector(23 downto 0);                      -- CMD data comes in once every MultiBlock -- @suppress "Unused port: i_j204c_rx_cmd_data is not used in siriushdl.jesd_input_processor_1_0(jesd_input_processor_1_0_arch)"
			i_j204c_rx_cmd_valid              : in  std_logic;                                          -- valid
			o_j204c_rx_cmd_ready              : out std_logic                       := 'X';             -- ready

      -- Software Registers on j204 Clock
      i_delay_mux_reg                   : in unsigned(f_log2_ceil(g_input_samples_wide)-1 downto 0);             
      i_length_of_second_reg            : in  unsigned(31 downto 0)           := x"0BEBC200";     -- The nominal clock rate is 200MHz @8GSPS, however if the external PLLs are changing the sample rate from the nominal sample then this might change.   This will also be lower if operating at 7GSPS
      i_second_delay_time_reg           : in  unsigned(31 downto 0)           := x"0BEBC1C0";     -- Typically 160ns (@8GSPS) less than a second.
      i_fpga_channel_num                : in unsigned(7 downto 0);
      i_stream_number_reg               : in std_logic_vector(31 downto 0);
      o_pps_arrival_frame               : out unsigned(5 downto 0);
      o_new_pps_arrival_frame           : out std_logic;
      i_pps_sync_request_reg            : in std_logic; -- triggered for on order 1 cycle by the write of a register, not by the actual data bits.
      i_channel_change_in_progress_reg  : in std_logic; -- an actual software data bit, since software will set and clear this bit.
      i_start_channel_reg               : in std_logic;

      o_frame_error_cnt                 : out unsigned(31 downto 0); -- sw register to monitor frame error
      o_multiframes_processed_cnt       : out unsigned(31 downto 0); -- sw register to monitor multiframes processed
      o_pps_error                       : out signed(31 downto 0);

      -- error flags
      o_pps_error_flag                  : out std_logic;
      o_frame_to_long_error             : out std_logic;
      o_channel_to_channel_frame_error  : out std_logic; -- we expect only a small change in framing between channels, if it's alot... Tell software we're probably broken.
      o_meta_fifo_ovf                   : out std_logic;




      o_validated_pps                   : out std_logic;

      -- No clock or unknown clock domain sig
      i_pps_no_clock                    : in std_logic;

      -- We transition to a faster clock for output data
      i_output_clk                      : in std_logic; -- outputclk at 500MHz (8GSPS) or 437.5 (7GSPS)
      i_out_reset                       : in std_logic;

      i_epoch_second_reg                : in unsigned(31 downto 0);
      i_starting_sample_cnt_reg         : in unsigned(g_sample_cnt_width-1 downto 0);
      o_preout_fifo_ovf                 : out std_logic;
      o_predata_fifo_ovf                : out std_logic;
      o_predata_fifo_uf                 : out std_logic;

      o_width_adapt_error               : out std_logic;
      o_width_out_fifo_ovf              : out std_logic;
      o_width_data_fifo_uf              : out std_logic;
      o_width_data_fifo_ovf             : out std_logic;

      o_jesd_axis                       : out t_axi_s_c_to_w;
      i_jesd_axis                       : in t_axi_s_w_to_c

  );
end entity jesd_input_processor_1_0;

architecture jesd_input_processor_1_0_arch of jesd_input_processor_1_0 is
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

signal avst_data_en               : std_logic;
signal avst_data                  : std_logic_vector((g_input_samples_wide*g_sample_width)-1 downto 0);
signal cmd_valid                  : std_logic;
signal j204c_link_ready           : std_logic;

signal avst_data_en_pd            : std_logic;
signal avst_data_pd               : std_logic_vector((g_input_samples_wide*g_sample_width)-1 downto 0);
signal avst_store                 : std_logic_vector((g_input_samples_wide*g_sample_width)-1 downto 0);
signal dmux_integer               : integer range 0 to g_input_samples_wide-1;
signal cmd_valid_pd               : std_logic;
signal j204c_link_ready_pd        : std_logic;

signal pps_pending                : std_logic;
signal channel_change_in_progress : std_logic;
signal channel_change_in_progress_pd : std_logic;
signal first_mb_after_channel_chg : std_logic;

signal frame_cnt_addr             : unsigned(8 downto 0);
signal frame_cnt_addr_d1          : unsigned(8 downto 0);
signal frame_cnt                  : unsigned(5 downto 0);
signal frame_error_cnt            : unsigned(31 downto 0);
signal multiframes_processed_cnt  : unsigned(31 downto 0);
signal init_sync                  : std_logic;
signal cb_write_enable            : std_logic;
signal cb_write_data              : std_logic_vector((g_input_samples_wide*g_sample_width)-1 downto 0);
signal pps_sync_flag              : std_logic;
signal accumulated_link_valid     : std_logic;
signal j204c_link_ready_d1        : std_logic;
signal accumulated_channel_change : std_logic;
signal meta_fifo_write_data       : std_logic_vector(42 downto 0);
signal meta_fifo_write_enable     : std_logic;
signal channel_change_in_progress_d1  : std_logic;
signal channel_for_packet         : unsigned(7 downto 0);
signal stream_number_for_packet   : std_logic_vector(31 downto 0);

signal meta_fifo_rden             : std_logic;
signal meta_fifo_rd_valid         : std_logic;
signal meta_fifo_empty            : std_logic;
signal meta_fifo_rd_data          : std_logic_vector(42 downto 0);
signal cb_read_data               : std_logic_vector((g_input_samples_wide*g_sample_width)-1 downto 0);
signal cb_read_address            : unsigned(8 downto 0);

signal sample_counter             : unsigned(g_sample_cnt_width-1 downto 0);
signal starting_sample_cnt_reg    : unsigned(g_sample_cnt_width-1 downto 0);
signal epoch_second_latched       : unsigned(31 downto 0);
signal epoch_second_reg           : unsigned(31 downto 0);
type t_packet_sm is (idle,wait_for_meta,read_data0,read_data1,read_data2,read_dataN,finish_packet0,finish_packet1,finish_packet2);
signal packet_sm                  : t_packet_sm;
constant c_wide_tstrb_length      : integer := integer(ceil(real(g_input_samples_wide*(g_sample_width))/8.0)); 
signal axis_to_prebuf             : t_axi_s_c_to_w(tdata((g_input_samples_wide*(g_sample_width))-1 downto 0),tstrb(c_wide_tstrb_length-1 downto 0),tkeep(c_wide_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal axis_to_prebuf_tready      : t_axi_s_w_to_c;

signal axis_to_width_adapt        : t_axi_s_c_to_w(tdata((g_input_samples_wide*(g_sample_width))-1 downto 0),tstrb(c_wide_tstrb_length-1 downto 0),tkeep(c_wide_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal axis_to_width_adapt_tready : t_axi_s_w_to_c;
constant c_samples_per_packet     : integer := g_input_samples_wide*(2**g_output_packet_size);
begin

assert g_input_samples_wide=40 report "JESD_INPUT_PROCESS: samples must be 40 in this version" severity failure;
assert g_output_samples_wide=16 report "JESD_INPUT_PROCESS: samples must be 16 in this version" severity failure;

-- This block DOES NOT ever allow waits back to the JESD core.. as 1we need continously streaming data whenever possible.
o_j204c_rx_cmd_ready    <= '1';
o_j204c_rx_avst_ready   <= '1';


pps_double_reg : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => FALSE,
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

-- The Frame Sync cbuffer write proc
-- Generates and maintains a frame counter.
-- Software helps to synchronize this counter in the following way:
-- Initialially software will:
--   a) Set a flag, i_channel_change_in_progress_reg to '1' indicating the adc change over is expected
-------- This has the effect of zeroing out input data, as will any data from the JESD code marked as invalid
-------- also some error flags are suppressed
--   b) Set the external "channel" change mux to the desired value
--   c) start the JESD sys_ref signal syncing on both the DBE and the IRDS, by either sending a SPI transaction to an external PLL and/or by setting registers in the JESD204 core
--   d) Verify the JESD core reports lock
--   e) Set the channel number (i_cur_channel_number_reg), stream number (i_stream_number_reg), Epoch second (i_epoch_second_reg)
--   f) set the flag i_pps_sync_request_reg to '1'
-------- This action must be done at the "bottom of a second" eg at 11:59:59.5 if the time is to be set to 12noon
-- No packets will be generated until the 1pps is received, which should be about 0.5 seconds.
-- Data will not be flowing in the DBE during 1pps sync [data will also not flow initially until the force pps sync is received]
--   g) clear the i_channel_change_in_progress_reg to '0' [this action registers in the new configuration on the next packet]


-- On a channel change software will:
--   a) Set a flag, i_channel_change_in_progress_reg to '1' indicating the adc change over is expected
-------- This has the effect of zeroing out input data, as will any data from the JESD code marked as invalid
-------- also some error flags are suppressed
--   b) Set the external "channel" change mux to the desired value
--   c) start the LOCAL JESD sys_ref signal syncing, by either sending a SPI transaction to an external PLL or by setting registers in the JESD204 core
--   d) Verify the JESD core reports lock
--   d) Set the channel number (i_cur_channel_number_reg), stream number (i_stream_number_reg), Epoch second (i_epoch_second_reg)
--   e) clear the i_channel_change_in_progress_reg to '0' [this action registers in the new configuration on the next packet]

-- Critical points for software:
-- 1) Do not enable sysref pulsing on the ADCs (IRDs), only the FPGA
-- 2) Only change the channel changing in progress flag when JESD reports "all good"
-- 3) Do not sync 1pps for most channel changes [1pps can be resynced if you like, but calibration will need to be implemented after any 1pps sync]

-- Once the Frame counter is generated it is used as the write address into a 512x40sample Data buffer.
-- During Channel changes, it's expected for the frame counter to be forced set to a multiple of 32.  The delta between the current cell and the "closest" multiple of 32 will be used
-- to indicate an error.  Channel changes shouldn't result in changes of more than +/- 8 frames.
-- Once synchronized to a new channel frame error should drop to zero.
-- Status registers will be provided to software to indicate the last non-zero value
-- as well as a count of errors while channel is not changing.
frame_sync_cbuffer_write_proc : process (i_j204_rx_clk)
variable valid_data_arrived         : std_logic;
variable channel_change_v           : std_logic;
begin
  if rising_edge(i_j204_rx_clk) then
    j204c_link_ready                          <= i_j204c_link_ready;
    if i_j204c_rx_avst_valid='1' and i_j204c_rx_cmd_valid='1' and i_channel_change_in_progress_reg='0' then
      channel_change_in_progress              <= '0' ;
      channel_change_v                        := '0';
    end if;
    if i_channel_change_in_progress_reg='1' then
      channel_change_in_progress              <= '1';
      channel_change_v                        := '1';
      frame_error_cnt                         <= (others => '0');
      multiframes_processed_cnt               <= (others => '0');
    end if;
    o_frame_error_cnt                         <= frame_error_cnt;
    o_multiframes_processed_cnt               <= multiframes_processed_cnt;
    o_channel_to_channel_frame_error          <= '0';
    o_frame_to_long_error                     <= '0';
    if i_j204c_link_ready='1' and channel_change_v='0' then
      -- when the link isn't ready force zeros through the data path
      avst_data                               <= i_j204c_rx_avst_data;
      if i_j204c_rx_avst_valid='1' then
        valid_data_arrived                    := '1'; -- once valid data arrives the first time... it will never stop flowing again (until reset)
      end if; 
      avst_data_en                            <= valid_data_arrived; -- ready is always one, so no qualification;
    else -- if we changing channels or link isn't ready we zero out the data.
      avst_data                               <= (others => '0');
      avst_data_en                            <= valid_data_arrived;
    end if;
    cmd_valid                                 <= i_j204c_rx_cmd_valid;
    o_new_pps_arrival_frame                   <= '0';
    if internal_1pps='1' then
      o_pps_arrival_frame                     <= frame_cnt;
      o_new_pps_arrival_frame                 <= '1';
      pps_pending                             <= '1';
    end if;
    if i_pps_sync_request_reg='1' then
      init_sync                               <= '0'; -- if software requets a pps sync, we stop processing immediately.
    end if;

    if cmd_valid_pd='1' and avst_data_en_pd='1' and j204c_link_ready_pd='1' then -- top of a multi-block!
      if first_mb_after_channel_chg='0' then
        first_mb_after_channel_chg            <= '1';
      end if;
      if init_sync='1' then
        pps_pending                           <= '0';
      end if;
      frame_cnt                               <= to_unsigned(0,frame_cnt'length);
      if channel_change_in_progress_pd='0' then
        multiframes_processed_cnt             <= multiframes_processed_cnt + 1;
      end if;
      if frame_cnt/="011111" and first_mb_after_channel_chg='1' then
        frame_error_cnt                       <= frame_error_cnt + 1;
      end if;
    elsif frame_cnt(frame_cnt'length-1)='0' then -- frame count should go from 0 to 31 and then a new cmd should arrive.  if we flip over to 32, we'll stop counting and that's an error condition.
      frame_cnt                               <= frame_cnt + 1;
    else
      o_frame_to_long_error                   <= not channel_change_in_progress_pd;
    end if;

    if init_sync='1' then
      --regardless of input data, we increment if we've achieved initial synchronization
      frame_cnt_addr                            <= frame_cnt_addr+1;
    end if;

    cb_write_enable                             <= avst_data_en_pd;
    cb_write_data                               <= avst_data_pd;
    -- frame_cnt_addr IS the cb_write_address
    frame_cnt_addr_d1                           <= frame_cnt_addr;
    j204c_link_ready_d1                         <= j204c_link_ready_pd;
    accumulated_link_valid                      <= cb_write_enable and j204c_link_ready_d1 and accumulated_link_valid;
    accumulated_channel_change                  <= channel_change_in_progress_pd or accumulated_channel_change;
    meta_fifo_write_enable                      <= '0';
    if frame_cnt_addr(g_output_packet_size-1 downto 0)=0 and frame_cnt_addr/=frame_cnt_addr_d1 and init_sync='1' then
      -- we just rolled over tell the reader to generate a packet by writing to the meta_fifo
      meta_fifo_write_data                      <= pps_sync_flag & accumulated_link_valid & accumulated_channel_change & std_logic_vector(channel_for_packet) & stream_number_for_packet;
      meta_fifo_write_enable                    <= '1';
      pps_sync_flag                             <= '0';
      accumulated_link_valid                    <= j204c_link_ready_d1 and avst_data_en_pd;
      accumulated_channel_change                <= channel_change_in_progress_pd;
      
    end if;
    channel_change_in_progress_d1               <= channel_change_in_progress_pd;
    if channel_change_in_progress_pd='0' and channel_change_in_progress_d1='1' then
      channel_for_packet                        <= i_fpga_channel_num;
      stream_number_for_packet                  <= i_stream_number_reg;
    end if;

    if avst_data_en_pd='1' then

      if init_sync='1' then     
        if cmd_valid_pd='1' and j204c_link_ready_pd='1' then
          -- force set the frame cnt_addr if this is the top of a multi-block.
          frame_cnt_addr(4 downto 0)          <= "00000";
          if frame_cnt_addr(4 downto 0)<8 then
            -- don't increment the top bits in this case we're syncing BACK to the closest multi-frame boundary
            frame_cnt_addr(4 downto 0)          <= "00000";
          elsif frame_cnt_addr(4 downto 0)>=24 then
            frame_cnt_addr(4 downto 0)          <= "00000";
            frame_cnt_addr(frame_cnt_addr'length-1 downto 5) <= frame_cnt_addr(frame_cnt_addr'length-1 downto 5) + 1;
          else
            o_channel_to_channel_frame_error    <= not channel_change_in_progress_pd;
          end if;
        end if;
      else
        -- when we're syncing, we stop all processing of data including meta fifo writes
        -- this will mean data will stop being packetized on the read side as well.
        -- 1pps syncs are therefore disruptive to telescope operations.
        frame_cnt_addr                        <= (others => '0');
        if pps_pending='1' and cmd_valid_pd='1' and j204c_link_ready_pd='1' and i_start_channel_reg='1' then
          init_sync                           <= '1'; -- we achieve sync when pps arrives and a cmd_valid arrives!
        end if;
        pps_sync_flag                         <= '1'; -- a flag that will go in the next meta fifo write to indicate that the read side should "set the clock"
      end if;
    end if;
                                             
    if i_j204_rx_rst='1' then
      valid_data_arrived                      := '0';
      init_sync                               <= '0';
      frame_cnt_addr                          <= (others => '0');
      cmd_valid                               <= '0';
      j204c_link_ready                        <= '0';
      channel_change_in_progress              <= '1';
      channel_change_v                        := '1';
      first_mb_after_channel_chg              <= '0';

    end if;
  end if;
end process frame_sync_cbuffer_write_proc;


-- delay block for avst goes here
-- The delay block will allow sample shifting within the avst_data
-- and allow cmd_valid slipping to a later sample (eg delaying by 40 whole samples);

delay_avst_proc : process (i_j204_rx_clk)

begin
  if rising_edge(i_j204_rx_clk) then
    dmux_integer                  <= to_integer(i_delay_mux_reg);
    channel_change_in_progress_pd <= channel_change_in_progress;  -- Pipelined
    avst_data_en_pd               <= avst_data_en;     -- Pipelined
    cmd_valid_pd                  <= cmd_valid;        -- variable delay through block
    j204c_link_ready_pd           <= j204c_link_ready; -- Pipelined
    if avst_data_en='1' then
      avst_store                  <= avst_data;
    end if;
    -- implement a g_input_samples_wide mux
    if dmux_integer=0 then
      avst_data_pd  <= avst_data;
    else
      avst_data_pd <= avst_data((avst_store'length - dmux_integer*g_sample_width)-1 downto 0) & avst_store(avst_store'length-1 downto (avst_store'length - dmux_integer*g_sample_width));
    end if;
  end if;
end process delay_avst_proc;



cb_buffer_ram : entity siriushdl.dual_port_memory_1_0
  generic map(
    g_data_width               => cb_write_data'length,
    g_size                     => 512,
    g_reg_inputs_clka          => true,
    g_reg_outputs_clka         => true,
    g_reg_inputs_clkb          => true,
    g_reg_outputs_clkb         => true,
    g_with_byte_enable         => false,
    g_addr_conflict_resolution => "read_first",
    g_init_file                => "none",
    g_dual_clock               => true,
    g_fail_if_file_not_found   => false
  )
  port map(
    i_clkA                   => i_j204_rx_clk,
    i_resetA                 => '0',
    i_byte_write_enable_clkA => (others => '1'),
    i_write_enable_clkA      => cb_write_enable,
    i_address_clkA           => frame_cnt_addr,
    i_wr_data_clkA           => cb_write_data,
    o_rd_data_clkA           => open,
    i_clkB                   => i_output_clk,
    i_resetB                 => '0',
    i_byte_write_enable_clkB => (others => '0'),
    i_write_enable_clkB      => '0',
    i_address_clkB           => cb_read_address,
    i_wr_data_clkB           => (others => '0'),
    o_rd_data_clkB           => cb_read_data
  );

meta_fifo_cc_inst : entity siriushdl.fifo_async_1_0
  generic map(
    g_data_width             => meta_fifo_write_data'length,
    g_pipe_width             => 1,
    g_size                   => 32,
    g_show_ahead             => false,
    g_almost_empty_threshold => 2,
    g_almost_full_threshold  => 2
  )
  port map(
    i_wrclk               => i_j204_rx_clk,
    i_wrreset             => i_j204_rx_rst,
    i_wr_data             => meta_fifo_write_data,
    i_wren                => meta_fifo_write_enable,
    o_full_wrclk          => open,
    o_almost_full_wrclk   => open,
    o_count_wrclk         => open,
    o_fifo_overflow_wrclk => o_meta_fifo_ovf,
    i_rdclk               => i_output_clk,
    i_rdreset             => i_out_reset,
    i_rden                => meta_fifo_rden,
    i_rd_pipe             => "0",
    o_rd_data             => meta_fifo_rd_data,
    o_rddata_valid        => meta_fifo_rd_valid,
    o_rd_pipe             => open,
    o_empty_rdclk         => meta_fifo_empty,
    o_almost_empty_rdclk  => open,
    o_count_rdclk         => open,
    o_fifo_underflow      => open
  );
--meta_fifo_write_data                      <= pps_sync_flag & accumulated_link_valid & accumulated_channel_change & std_logic_vector(channel_for_packet) & stream_number_for_packet;
-- Now that the data is in the metafifo (header information) and in the CB ram, we should be able to read it out.
-- Packets are marked with the following header on the output
-- The size of the header is deliberately choosen to be a multiple of g_input_samples_wide that divides by g_output_samples_wide
-- with default generics, that means the header is 80 samples wide or two words wide on the input,
-- Since the output is a smaller bitwidth, the header becomes 5 words wide after the size change with default generics.
-- This internal header is partially based on the VITA49 header, which should make downstream processing easier
-- W0 =>

-- 191    - channel change_flag '0' when channel is changing '1' when channel is stable inpacket.
-- 190     - jesd_link_valid  ('1' when jesd link is valid for all cells in packet)
-- 189:160 - Samples / Packet
-- 159:152 - Transciver ID1
-- 151:144 - FPGA channel number of starting cell in packet1 (unused here, will be filled by DBE message resizer/combiner)
-- 143:136 - Transciver ID0
-- 135:128 - FPGA channel number of starting cell in packet0
-- 127:64  - Sample Count of starting cell
-- 63:32   - SW Provided Epoch Second
-- 31:00   - StreamNumber of the first data sample in packet (could be changing mid packet bit channel_change_n is '0')
-- W1 =>
-- <empty>
-- This state machine generates the packets

packet_sm_proc : process (i_output_clk)

begin
  if rising_edge(i_output_clk) then
    epoch_second_reg              <= i_epoch_second_reg;
    starting_sample_cnt_reg       <= i_starting_sample_cnt_reg;
    axis_to_prebuf.tvalid         <= '0';
    axis_to_prebuf.tstart         <= '0';
    axis_to_prebuf.tlast          <= '0';
    axis_to_prebuf.tdest          <= (others => '0');
    axis_to_prebuf.tid            <= (others => '0');
    axis_to_prebuf.tuser          <= (others => '0');
    axis_to_prebuf.tkeep          <= (others => '1');
    axis_to_prebuf.tstrb          <= (others => '1');
    meta_fifo_rden                <= '0';
    case packet_sm is
      when idle =>
        if meta_fifo_empty='0' and axis_to_prebuf_tready.tready='1' then -- packet is available!
          meta_fifo_rden          <= '1';
          packet_sm               <= wait_for_meta;
        end if;
      when wait_for_meta =>
        if meta_fifo_rd_valid='1' then
          if meta_fifo_rd_data(meta_fifo_rd_data'length-1)='1' then -- if pps_Sync_flag='1'!
            sample_counter        <= starting_sample_cnt_reg;
            epoch_second_latched  <= epoch_second_reg;
            cb_read_address       <= (others => '0');
          end if;
          packet_sm               <= read_data0;
        end if;
      when read_data0 =>
        -- send the meta data for this packet
        sample_counter                        <= sample_counter + g_input_samples_wide;
        cb_read_address                       <= cb_read_address + 1;
        axis_to_prebuf.tdata                  <= (others => '0');
        axis_to_prebuf.tdata(191 downto 190)  <= not(meta_fifo_rd_data(40)) & meta_fifo_rd_data(41);
        axis_to_prebuf.tdata(189 downto 160)  <= std_logic_vector(to_unsigned(c_samples_per_packet,30));
        axis_to_prebuf.tdata(159 downto 00)   <= x"0000" & std_logic_vector(to_unsigned(g_transceiver_id,8)) & meta_fifo_rd_data(39 downto 32) & std_logic_vector(resize(sample_counter,64)) & std_logic_vector(epoch_second_latched) & meta_fifo_rd_data(31 downto 0);
        axis_to_prebuf.tvalid                 <= '1';
        axis_to_prebuf.tstart                 <= '1';
        packet_sm                             <= read_data1;
      when read_data1 =>
        cb_read_address                       <= cb_read_address + 1;
        sample_counter                        <= sample_counter + g_input_samples_wide;
        axis_to_prebuf.tdata                  <= (others => '0'); -- second header word is zero.
        axis_to_prebuf.tvalid                 <= '1';
        packet_sm                             <= read_data2;
      when read_data2 =>
        -- no data is valid yet, so we skip this cycle
        packet_sm                             <= read_dataN;
        cb_read_address                       <= cb_read_address + 1;
        sample_counter                        <= sample_counter + g_input_samples_wide;
      when read_dataN =>
        -- by here The read data should be valid even if we changed the address in wait_for_meta
        axis_to_prebuf.tdata                  <= cb_read_data;
        axis_to_prebuf.tvalid                 <= '1';
        cb_read_address                       <= cb_read_address + 1;
        sample_counter                        <= sample_counter + g_input_samples_wide;
        if cb_read_address(g_output_packet_size-1 downto 0) = to_unsigned((2**g_output_packet_size)-1,g_output_packet_size) then
          packet_sm                           <= finish_packet0;
        end if;
      when finish_packet0 =>
        axis_to_prebuf.tdata                  <= cb_read_data;
        axis_to_prebuf.tvalid                 <= '1';
        packet_sm                             <= finish_packet1;
      when finish_packet1 =>
        axis_to_prebuf.tdata                  <= cb_read_data;
        axis_to_prebuf.tvalid                 <= '1';
        packet_sm                             <= finish_packet2;            
      when finish_packet2 =>
        axis_to_prebuf.tdata                  <= cb_read_data;
        axis_to_prebuf.tvalid                 <= '1';
        axis_to_prebuf.tlast                  <= '1';
        packet_sm                             <= idle; 
    end case;
    if i_out_reset='1' then
      packet_sm                               <= idle;
      cb_read_address                         <= (others => '0');               
    end if;
  end if;
end process packet_sm_proc;

pre_buffer : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => g_out_buff_size,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => 16,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => false,
    g_axi_mode_output         => True,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => 2**g_output_packet_size,
    g_use_meta_fifo           => false,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk               => i_output_clk,
    i_axis_wreset             => i_out_reset,
    i_w00_axis                => axis_to_prebuf,
    o_w00_axis                => axis_to_prebuf_tready, 
    o_meta_fifo_ovf           => open, -- we don't use Meta Fifos
    o_data_fifo_ovf           => o_predata_fifo_ovf,
    i_axis_cclk               => i_output_clk,
    i_axis_creset             => i_out_reset,
    o_c00_axis                => axis_to_width_adapt,
    i_c00_axis                => axis_to_width_adapt_tready,
    o_out_fifo_ovf            => o_preout_fifo_ovf,
    o_data_fifo_uf            => o_predata_fifo_uf,
    o_meta_fifo_uf            => open,
    i_read_packet             => '1'
  );


width_adapt : entity siriushdl.axis_width_adapter_1_0
  generic map(
    g_input_width_tdata       => g_input_samples_wide*(g_sample_width),
    g_output_width_tdata      => g_output_samples_wide*(g_sample_width),
    g_input_uses_tkeep        => false,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false
  )
  port map(
    i_clk                     => i_output_clk,
    i_reset                   => i_out_reset,
    i_worker_axis             => axis_to_width_adapt,
    o_worker_axis             => axis_to_width_adapt_tready,
    o_controller_axis         => o_jesd_axis,
    i_controller_axis         => i_jesd_axis,
    o_width_adapt_error       => o_width_adapt_error,
    o_out_fifo_ovf            => o_width_out_fifo_ovf,
    o_data_fifo_uf            => o_width_data_fifo_uf,
    o_data_fifo_ovf           => o_width_data_fifo_ovf
  );

end architecture jesd_input_processor_1_0_arch;