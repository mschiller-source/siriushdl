--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  jesd_input_processor_with_aximm_1_0
-- Created by: Matthew Schiller
-- Created on: Jan 22, 2024
-- Description: Wraps JESD Input processor with an AXImm interface
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.jesd_input_processor_with_aximm_cheby_1_0_consts_pkg.all;

entity jesd_input_processor_with_aximm_1_0 is
  generic (
      g_out_buff_size               : integer := 256; -- should be >=2x the g_output_packet_size
      g_output_packet_size          : integer range 5 to 8:= 7;  -- Packet sizes are always a 2^g_output_packet_size multiple of input_samples_wide 5= 32, 6=64, etc and can't exceed 1/2 the size of the buffer.
      g_sample_cnt_width            : integer range 16 to 64 := 64;
      g_1pps_error_threshold        : integer := 4; -- if there is more than 4 cycles of error, assume the 1pps is broken and assert an error output;
      g_transceiver_id              : integer := 0;
      g_input_samples_wide          : integer := 40;
      g_sample_width                : integer := 12;
      g_output_samples_wide         : integer := 16

  );
  port(
      i_aximm_clk                   : in    std_logic;
      i_aximm_reset                 : in    std_logic; -- positive asserted reset!
      i_aximm_c_to_w                : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
      o_aximm_w_to_c                : out   t_axi_mm_lite32_w_to_c;
      o_startchannel_local          : out   std_logic; -- local start channel signal
      i_startchannel_pair           : in    std_logic; -- we want this to go high when both I and q channel are ready.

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

      o_validated_pps               : out std_logic;

      
      -- No clock or unknown clock domain sig
      i_pps_no_clock                : in std_logic;

      -- We transition to a faster clock for output data
      i_output_clk                  : in std_logic; -- outputclk at 500MHz (8GSPS) or 437.5 (7GSPS)
      i_output_clk_div3             : in std_logic;
      i_out_reset                   : in std_logic;


      o_jesd_axis                   : out t_axi_s_c_to_w;
      i_jesd_axis                   : in t_axi_s_w_to_c

  );
end entity jesd_input_processor_with_aximm_1_0;

architecture jesd_input_processor_with_aximm_1_0_arch of jesd_input_processor_with_aximm_1_0 is
signal length_of_second_aximm_clk     : std_logic_vector(31 downto 0);
signal new_length_of_second_aximm_clk : std_logic;
signal length_of_second_j204_clk      : std_logic_vector(31 downto 0);
signal second_delay_aximm_clk         : std_logic_vector(31 downto 0);
signal new_second_delay_aximm_clk     : std_logic;
signal second_delay_j204_clk          : std_logic_vector(31 downto 0);
signal pps_error_aximm_clk            : std_logic_vector(31 downto 0);
signal pps_error_j204_clk             : signed(31 downto 0);
signal pps_error_cc_ready             : std_logic;
signal pps_jesd_error_j204_clk        : std_logic_vector(3 downto 0);
signal pps_jesd_error_aximm_clk       : std_logic_vector(3 downto 0);

signal frame_1pps_error_aximm         : std_logic_vector(31 downto 0) := (others => '0');

signal pps_arrival_frame_j204_clk     : unsigned(5 downto 0);
signal new_pps_arrival_frame_j204_clk : std_logic;
signal pps_arrival_frame_aximm_clk    : std_logic_vector(5 downto 0);

signal stream_number_reg_j204_clk     : std_logic_vector(31 downto 0);
signal stream_number_reg_aximm_clk    : std_logic_vector(31 downto 0);
signal new_stream_number_reg_aximm_clk: std_logic;


signal sync_sample_count_aximm        : std_logic_vector(63 downto 0);
signal new_sync_sample_count_aximm    : std_logic_vector(1 downto 0);
signal sync_sample_count_oclk         : std_logic_vector(g_sample_cnt_width-1 downto 0);
signal sync_sample_count_oclk_p1      : std_logic_vector(g_sample_cnt_width-1 downto 0);
signal sync_sample_count_oclkd3       : std_logic_vector(g_sample_cnt_width-1 downto 0);

signal axi_buffer_error_oclk          : std_logic_vector(6 downto 0) := (others => '0');
signal axi_buffer_error_aximm         : std_logic_vector(31 downto 0) := (others => '0');

signal fpga_chan_num_j204_clk         : unsigned(8 downto 0);
signal fpga_channel_num_aximm         : std_logic_vector(8 downto 0);
signal delay_mux_reg_aximm_clk        : std_logic_vector(7 downto 0);
signal delay_mux_reg_j204_clk         : unsigned(7 downto 0);
signal start_channel_wr               : std_logic;

signal frame_error_cnt_aximm_clk      : std_logic_vector(31 downto 0);
signal frame_error_cnt_j204_clk       : unsigned(31 downto 0);
signal frame_error_cc_ready           : std_logic;
signal multi_frames_counter_aximm_clk : std_logic_vector(31 downto 0);
signal multi_frames_counter_j204_clk  : unsigned(31 downto 0);
signal multi_frames_cc_ready          : std_logic;
signal pps_sync_request_reg_j204_clk  : std_logic;
signal pps_sync_request_reg_aximm_clk : std_logic;
signal raw_pps_sync_request_aximm_clk : std_logic;
signal epoch_sec_reg_aximm_clk        : std_logic_vector(31 downto 0);
signal epoch_sec_wr_aximm_clk         : std_logic;
signal epoch_sec_reg_div3_clk         : std_logic_vector(31 downto 0);
signal epoch_sec_reg_oclk             : std_logic_vector(31 downto 0);
signal epoch_sec_reg_oclk_p1          : std_logic_vector(31 downto 0);
signal start_channel_ready            : std_logic;
signal start_channel_enable_jclk      : std_logic;
begin

jesd_input_inst : entity work.jesd_input_processor_1_0
  generic map(
    g_transceiver_id       => g_transceiver_id,
    g_1pps_error_threshold => g_1pps_error_threshold,
    g_output_packet_size   => g_output_packet_size,
    g_sample_cnt_width     => g_sample_cnt_width,
    g_input_samples_wide   => g_input_samples_wide,
    g_sample_width         => g_sample_width,
    g_out_buff_size        => g_out_buff_size, -- buffer size = g_out_buff_size * g_input_samples_wide;
    g_output_samples_wide  => g_output_samples_wide
  )
  port map(
    i_j204_rx_rst           => i_j204_rx_rst,
    i_j204_rx_clk           => i_j204_rx_clk,
    i_j204c_rx_avst_data    => i_j204c_rx_avst_data,
    i_j204c_rx_avst_valid   => i_j204c_rx_avst_valid,
    o_j204c_rx_avst_ready   => o_j204c_rx_avst_ready,
    i_j204c_link_ready      => i_j204c_link_ready,
    i_j204c_rx_cmd_data     => i_j204c_rx_cmd_data,
    i_j204c_rx_cmd_valid    => i_j204c_rx_cmd_valid,
    o_j204c_rx_cmd_ready    => o_j204c_rx_cmd_ready,
    i_delay_mux_reg         => delay_mux_reg_j204_clk(f_log2_ceil(g_input_samples_wide)-1 downto 0),
    i_length_of_second_reg  => unsigned(length_of_second_j204_clk),
    i_second_delay_time_reg => unsigned(second_delay_j204_clk),
    i_fpga_channel_num      => fpga_chan_num_j204_clk(7 downto 0),
    i_stream_number_reg     => stream_number_reg_j204_clk,
    o_pps_arrival_frame     => pps_arrival_frame_j204_clk,
    o_new_pps_arrival_frame => new_pps_arrival_frame_j204_clk,
    i_pps_sync_request_reg  => pps_sync_request_reg_j204_clk,
    i_channel_change_in_progress_reg => fpga_chan_num_j204_clk(8),
    i_start_channel_reg     => start_channel_enable_jclk,
    o_frame_error_cnt       => frame_error_cnt_j204_clk,
    o_multiframes_processed_cnt => multi_frames_counter_j204_clk,
    o_pps_error             => pps_error_j204_clk,

    o_pps_error_flag        => pps_jesd_error_j204_clk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ERROR_FLAG_OFFSET-c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ERROR_FLAG_OFFSET),
   
    o_frame_to_long_error   => pps_jesd_error_j204_clk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_FRAME_TO_LONG_ERROR_OFFSET-c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ERROR_FLAG_OFFSET),

    o_channel_to_channel_frame_error => pps_jesd_error_j204_clk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_CHANNE_TO_CHANNEL_FRAME_ERROR_OFFSET-c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ERROR_FLAG_OFFSET),
    o_meta_fifo_ovf         => pps_jesd_error_j204_clk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_META_FIFO_OVF_OFFSET-c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ERROR_FLAG_OFFSET),
    o_validated_pps         => o_validated_pps,
    i_pps_no_clock          => i_pps_no_clock,
    i_output_clk            => i_output_clk,
    i_out_reset             => i_out_reset,
    i_epoch_second_reg      => unsigned(epoch_sec_reg_oclk),
    i_starting_sample_cnt_reg => unsigned(sync_sample_count_oclk),
    
    o_preout_fifo_ovf       => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_PREOUT_FIFO_OVF_OFFSET), 
    o_predata_fifo_ovf      => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_PREDATA_FIFO_OVF_OFFSET),
    o_predata_fifo_uf       => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_PREDATA_FIFO_UF_OFFSET),
    o_width_adapt_error     => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_WIDTH_ADAPT_ERROR_OFFSET),
    o_width_out_fifo_ovf    => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_WIDTH_OUT_FIFO_OVF_OFFSET),
    o_width_data_fifo_uf    => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_WIDTH_ADAPT_DATAFIFO_UNDERFLOW_OFFSET),
    o_width_data_fifo_ovf   => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_WIDTH_ADAPT_DATAFIFO_OVERFLOW_OFFSET),
    o_jesd_axis             => o_jesd_axis,
    i_jesd_axis             => i_jesd_axis
  );
pps_jesd_error_gen : for idx in 0 to pps_jesd_error_j204_clk'length-1 generate
  pps_jesd_error_flag_inst : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_j204_rx_clk,
      i_clkA_reset           => i_j204_rx_rst,
      i_input_pulse_clkA     => pps_jesd_error_j204_clk(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => pps_jesd_error_aximm_clk(idx)
    );
end generate;

stchan_enable_cc : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => 1
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA(0)            => i_startchannel_pair,
    i_data_valid_clkA         => start_channel_ready,
    o_data_ready_clkA         => start_channel_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_j204_rx_clk,
    i_reset_clkB              => i_j204_rx_rst,
    o_data(0)                 => start_channel_enable_jclk,
    o_data_valid              => open
  );



pps_arrival_frame_cc : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => pps_arrival_frame_j204_clk'length
  )
  port map(
    i_clkA                    => i_j204_rx_clk,
    i_reset_clkA              => i_j204_rx_rst,
    i_data_clkA               => std_logic_vector(pps_arrival_frame_j204_clk),
    i_data_valid_clkA         => new_pps_arrival_frame_j204_clk,
    o_data_ready_clkA         => open,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => pps_arrival_frame_aximm_clk,
    o_data_valid              => open
  );

pps_error_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => pps_error_j204_clk'length
  )
  port map(
    i_clkA                    => i_j204_rx_clk,
    i_reset_clkA              => i_j204_rx_rst,
    i_data_clkA               => std_logic_vector(pps_error_j204_clk),
    i_data_valid_clkA         => pps_error_cc_ready,
    o_data_ready_clkA         => pps_error_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => pps_error_aximm_clk,
    o_data_valid              => open
  );
frame_errcnt_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => pps_error_j204_clk'length
  )
  port map(
    i_clkA                    => i_j204_rx_clk,
    i_reset_clkA              => i_j204_rx_rst,
    i_data_clkA               => std_logic_vector(frame_error_cnt_j204_clk),
    i_data_valid_clkA         => frame_error_cc_ready,
    o_data_ready_clkA         => frame_error_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => frame_error_cnt_aximm_clk,
    o_data_valid              => open
  );
mult_frame_cnt_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => pps_error_j204_clk'length
  )
  port map(
    i_clkA                    => i_j204_rx_clk,
    i_reset_clkA              => i_j204_rx_rst,
    i_data_clkA               => std_logic_vector(multi_frames_counter_j204_clk),
    i_data_valid_clkA         => multi_frames_cc_ready,
    o_data_ready_clkA         => multi_frames_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => multi_frames_counter_aximm_clk,
    o_data_valid              => open
  );

length_of_second_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => length_of_second_aximm_clk'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => length_of_second_aximm_clk,
    i_data_valid_clkA         => new_length_of_second_aximm_clk,
    o_data_ready_clkA         => open,
    o_data_ack_clkA           => open,
    i_clkB                    => i_j204_rx_clk,
    i_reset_clkB              => i_j204_rx_rst,
    o_data                    => length_of_second_j204_clk,
    o_data_valid              => open
  );
second_delay_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => second_delay_aximm_clk'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => second_delay_aximm_clk,
    i_data_valid_clkA         => new_second_delay_aximm_clk,
    o_data_ready_clkA         => open,
    o_data_ack_clkA           => open,
    i_clkB                    => i_j204_rx_clk,
    i_reset_clkB              => i_j204_rx_rst,
    o_data                    => second_delay_j204_clk,
    o_data_valid              => open
  );
frame_1pps_error_aximm(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ARRIVAL_FRAME_OFFSET+7 downto c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ARRIVAL_FRAME_OFFSET) <= std_logic_vector(resize(unsigned(pps_arrival_frame_aximm_clk),8));
frame_1pps_error_aximm(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_META_FIFO_OVF_OFFSET downto c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ERROR_FLAG_OFFSET) <= pps_jesd_error_aximm_clk(3 downto 0);

sync_sample_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 2,
    g_data_width              => sync_sample_count_oclkd3'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => sync_sample_count_aximm(g_sample_cnt_width-1 downto 0),
    i_data_valid_clkA         => or(new_sync_sample_count_aximm),
    o_data_ready_clkA         => open,
    o_data_ack_clkA           => open,
    i_clkB                    => i_output_clk_div3,
    i_reset_clkB              => i_out_reset,
    o_data                    => sync_sample_count_oclkd3,
    o_data_valid              => open
  );

out_clock_reg_proc : process (i_output_clk)
begin
  if rising_edge(i_output_clk) then
    sync_sample_count_oclk_p1  <= sync_sample_count_oclkd3; -- assumes related clock domain
    sync_sample_count_oclk     <= sync_sample_count_oclk_p1;
    epoch_sec_reg_oclk_p1      <= epoch_sec_reg_div3_clk;
    epoch_sec_reg_oclk         <= epoch_sec_reg_oclk_p1;
  end if;
end process;


epoch_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 2,
    g_data_width              => epoch_sec_reg_aximm_clk'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => epoch_sec_reg_aximm_clk,
    i_data_valid_clkA         => epoch_sec_wr_aximm_clk,
    o_data_ready_clkA         => open,
    o_data_ack_clkA           => open,
    i_clkB                    => i_output_clk_div3,
    i_reset_clkB              => i_out_reset,
    o_data                    => epoch_sec_reg_div3_clk,
    o_data_valid              => open
  );
stream_num_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => stream_number_reg_aximm_clk'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => stream_number_reg_aximm_clk,
    i_data_valid_clkA         => new_stream_number_reg_aximm_clk,
    o_data_ready_clkA         => open,
    o_data_ack_clkA           => open,
    i_clkB                    => i_j204_rx_clk,
    i_reset_clkB              => i_j204_rx_rst,
    o_data                    => stream_number_reg_j204_clk,
    o_data_valid              => open
  );

  sync_request_pulse_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_aximm_clk,
      i_clkA_reset           => i_aximm_reset,
      i_input_pulse_clkA     => pps_sync_request_reg_aximm_clk,
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_j204_rx_clk,
      i_clkB_reset           => i_j204_rx_rst,
      o_output_pulse_clkB    => pps_sync_request_reg_j204_clk
    );
pps_sync_request_reg_aximm_clk <= raw_pps_sync_request_aximm_clk and start_channel_wr;

fpga_chan_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => fpga_chan_num_j204_clk'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => fpga_channel_num_aximm,
    i_data_valid_clkA         => start_channel_wr,
    o_data_ready_clkA         => open,
    o_data_ack_clkA           => open,
    i_clkB                    => i_j204_rx_clk,
    i_reset_clkB              => i_j204_rx_rst,
    unsigned(o_data)          => fpga_chan_num_j204_clk,
    o_data_valid              => open
  );
delay_mux_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => delay_mux_reg_aximm_clk'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => delay_mux_reg_aximm_clk,
    i_data_valid_clkA         => start_channel_wr,
    o_data_ready_clkA         => open,
    o_data_ack_clkA           => open,
    i_clkB                    => i_j204_rx_clk,
    i_reset_clkB              => i_j204_rx_rst,
    unsigned(o_data)          => delay_mux_reg_j204_clk,
    o_data_valid              => open
  );


axi_bufcc_error_gen : for idx in 0 to axi_buffer_error_oclk'length-1 generate
  axi_buf_error_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_output_clk,
      i_clkA_reset           => i_out_reset,
      i_input_pulse_clkA     => axi_buffer_error_oclk(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => axi_buffer_error_aximm(idx)
    );
end generate;



jesd_input_aximm_inst : entity work.jesd_input_processor_with_aximm_cheby_1_0
  port map(
    aclk                                => i_aximm_clk,
    areset_n                            => not(i_aximm_reset),
    awvalid                             => i_aximm_c_to_w.awvalid,
    awready                             => o_aximm_w_to_c.awready,
    awaddr                              => std_logic_vector(i_aximm_c_to_w.awaddr(5 downto 2)),
    awprot                              => i_aximm_c_to_w.awprot,
    wvalid                              => i_aximm_c_to_w.wvalid,
    wready                              => o_aximm_w_to_c.wready,
    wdata                               => i_aximm_c_to_w.wdata,
    wstrb                               => i_aximm_c_to_w.wstrb,
    bvalid                              => o_aximm_w_to_c.bvalid,
    bready                              => i_aximm_c_to_w.bready,
    bresp                               => o_aximm_w_to_c.bresp,
    arvalid                             => i_aximm_c_to_w.arvalid,
    arready                             => o_aximm_w_to_c.arready,
    araddr                              => std_logic_vector(i_aximm_c_to_w.araddr(5 downto 2)),
    arprot                              => i_aximm_c_to_w.arprot,
    rvalid                              => o_aximm_w_to_c.rvalid,
    rready                              => i_aximm_c_to_w.rready,
    rdata                               => o_aximm_w_to_c.rdata,
    rresp                               => o_aximm_w_to_c.rresp,
    length_of_second_o                  => length_of_second_aximm_clk,
    length_of_second_wr_o               => new_length_of_second_aximm_clk,
    second_delay_time_o                 => second_delay_aximm_clk,
    second_delay_time_wr_o              => new_second_delay_aximm_clk,
    stream_number_o                     => stream_number_reg_aximm_clk,
    stream_number_wr_o                  => new_stream_number_reg_aximm_clk,
    epoch_sec_o                         => epoch_sec_reg_aximm_clk,
    epoch_sec_wr_o                      => epoch_sec_wr_aximm_clk,
    sync_sample_count_o                 => sync_sample_count_aximm,
    sync_sample_count_wr_o              => new_sync_sample_count_aximm,
    startchannel_reg_fpga_channel_num_o => fpga_channel_num_aximm(7 downto 0),
    startchannel_reg_channel_changing_flag_o => fpga_channel_num_aximm(8),
    startchannel_reg_pps_sync_req_o     => raw_pps_sync_request_aximm_clk,
    startchannel_reg_delay_mux_reg_o    => delay_mux_reg_aximm_clk,
    startchannel_reg_wr_o               => start_channel_wr,
    pps_error_i                         => pps_error_aximm_clk,
    pps_error_wr_o                      => open,
    frame_error_cnt_i                   => frame_error_cnt_aximm_clk,
    frame_error_cnt_wr_o                => open,
    multi_frames_counter_i              => multi_frames_counter_aximm_clk,
    multi_frames_counter_wr_o           => open,
    j204_Errors_o                       => open,
    j204_Errors_i                       => frame_1pps_error_aximm,
    j204_Errors_wr_o                    => open,
    axi_buffer_errors_i                 => axi_buffer_error_aximm,
    axi_buffer_errors_wr_o              => open,
    startchannel_reg_Enable_Input_Processor_o => o_startchannel_local
  );


end architecture jesd_input_processor_with_aximm_1_0_arch;
