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
-- Copyright NRAO 1/22/2024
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
      g_out_buff_size               : integer := 1024; -- should be >=2x the g_max_packet_size, but the units are g_output_Samples_wide, so this programs 16,384 samples of storage with default genertics.
      g_max_packet_size             : integer range 1 to 32768 := 512;  -- max packet size in g_output_samples_wide units.. eg this is 8192 with defaults.
      g_1pps_error_threshold        : integer := 4; -- if there is more than 4 cycles of error, assume the 1pps is broken and assert an error output;
      g_channel_num                 : integer := 0;
      g_sample_cnt_width            : integer := 48;
      g_input_samples_wide          : integer := 40;
      g_sample_width                : integer := 12;
      g_output_samples_wide         : integer := 16

  );
  port(
      i_aximm_clk                   : in    std_logic;
      i_aximm_reset                 : in    std_logic; -- positive asserted reset!
      i_aximm_c_to_w                : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
      o_aximm_w_to_c                : out   t_axi_mm_lite32_w_to_c;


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
signal pps_jesd_error_j204_clk        : std_logic_vector(2 downto 0);
signal pps_jesd_error_aximm_clk       : std_logic_vector(2 downto 0);

signal frame_1pps_error_aximm         : std_logic_vector(31 downto 0);

signal pps_arrival_frame_j204_clk     : unsigned(5 downto 0);
signal pps_arrival_frame_cc_ready     : std_logic;
signal pps_arrival_frame_aximm_clk    : std_logic_vector(5 downto 0);

signal sync_sample_count_aximm        : std_logic_vector(63 downto 0);
signal new_sync_sample_count_aximm    : std_logic_vector(1 downto 0);
signal sync_sample_count_oclk         : std_logic_vector(g_sample_cnt_width-1 downto 0);
signal force_sync_oclk                : std_logic;
signal force_sync_aximm               : std_logic;
signal frame_length_init_aximm        : std_logic_vector(15 downto 0);
signal frame_length_aximm             : std_logic_vector(15 downto 0);
signal frame_length_init_oclk         : std_logic_vector(15 downto 0);
signal frame_length_oclk              : std_logic_vector(15 downto 0);
signal new_frame_length_aximm         : std_logic;
signal axi_buffer_error_oclk          : std_logic_vector(11 downto 0) := (others => '0');
signal axi_buffer_error_aximm         : std_logic_vector(31 downto 0) := (others => '0');
begin

jesd_input_inst : entity work.jesd_input_processor_1_0
  generic map(
    g_out_buff_size        => g_out_buff_size,
    g_max_packet_size      => g_max_packet_size,
    g_1pps_error_threshold => g_1pps_error_threshold,
    g_channel_num          => g_channel_num,
    g_sample_cnt_width     => g_sample_cnt_width,
    g_input_samples_wide   => g_input_samples_wide,
    g_sample_width         => g_sample_width,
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
    i_length_of_second_reg  => unsigned(length_of_second_j204_clk),
    i_second_delay_time_reg => unsigned(second_delay_j204_clk),
    o_pps_error_flag        => pps_jesd_error_j204_clk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_1PPS_ERROR_PPS_ERROR_FLAG_OFFSET-c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_1PPS_ERROR_PPS_ERROR_FLAG_OFFSET),
    o_pps_error             => pps_error_j204_clk,
    o_validated_pps         => o_validated_pps,
    o_pps_arrival_frame     => pps_arrival_frame_j204_clk,
    o_frame_error           => pps_jesd_error_j204_clk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_1PPS_ERROR_JESD_FRAME_ERROR_OFFSET-c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_1PPS_ERROR_PPS_ERROR_FLAG_OFFSET),
    o_predata_fifo_ovf      => pps_jesd_error_j204_clk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_1PPS_ERROR_PREDATA_FIFO_OVERFLOW_OFFSET-c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_1PPS_ERROR_PPS_ERROR_FLAG_OFFSET),
    i_pps_no_clock          => i_pps_no_clock,
    i_output_clk            => i_output_clk,
    i_out_reset             => i_out_reset,
    i_force_sync            => force_sync_oclk,
    i_sample_at_sync        => unsigned(sync_sample_count_oclk),
    i_frame_length_init     => unsigned(frame_length_init_oclk),
    i_frame_length          => unsigned(frame_length_oclk),
    o_width_adapt_error     => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_WIDTH_ADAPT_ERROR_OFFSET), 
    o_preout_fifo_ovf       => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_PREOUT_FIFO_OVERFLOW_OFFSET),
    o_predata_fifo_uf       => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_PREDATA_FIFO_UNDERFLOW_OFFSET),
    o_width_out_fifo_ovf    => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_WIDTH_ADAPT_OUTFIFO_OVERFLOW_OFFSET),
    o_width_data_fifo_uf    => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_WIDTH_ADAPT_DATAFIFO_UNDERFLOW_OFFSET),
    o_width_data_fifo_ovf   => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_WIDTH_ADAPT_DATAFIFO_OVERFLOW_OFFSET),
    o_outmeta_fifo_ov       => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_OUT_META_FIFO_OVERFLOW_OFFSET),
    o_outdata_fifo_ovf      => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_OUT_DATA_FIFO_OVERFLOW_OFFSET),
    o_jesd_axis             => o_jesd_axis,
    i_jesd_axis             => i_jesd_axis,
    o_outdata_fifo_uf       => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_OUT_DATA_FIFO_UNDERFLOW_OFFSET),
    o_outdataout_fifo_ovf   => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_OUT_DATA_FINAL_FIFO_OVERFLOW_OFFSET),
    o_outmeta_fifo_uf       => axi_buffer_error_oclk(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_OUT_DATA_META_FIFO_UNDERFLOW_OFFSET)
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

pps_arrival_frame_cc : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_data_width              => pps_arrival_frame_j204_clk'length
  )
  port map(
    i_clkA                    => i_j204_rx_clk,
    i_reset_clkA              => i_j204_rx_rst,
    i_data_clkA               => std_logic_vector(pps_arrival_frame_j204_clk),
    i_data_valid_clkA         => pps_arrival_frame_cc_ready,
    o_data_ready_clkA         => pps_arrival_frame_cc_ready,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => pps_arrival_frame_aximm_clk,
    o_data_valid              => open
  );

pps_error_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_data_width              => pps_error_j204_clk'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => std_logic_vector(pps_error_j204_clk),
    i_data_valid_clkA         => pps_error_cc_ready,
    o_data_ready_clkA         => pps_error_cc_ready,
    i_clkB                    => i_j204_rx_clk,
    i_reset_clkB              => i_j204_rx_rst,
    o_data                    => pps_error_aximm_clk,
    o_data_valid              => open
  );

length_of_second_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_data_width              => length_of_second_aximm_clk'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => length_of_second_aximm_clk,
    i_data_valid_clkA         => new_length_of_second_aximm_clk,
    o_data_ready_clkA         => open,
    i_clkB                    => i_j204_rx_clk,
    i_reset_clkB              => i_j204_rx_rst,
    o_data                    => length_of_second_j204_clk,
    o_data_valid              => open
  );
second_delay_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_data_width              => second_delay_aximm_clk'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => second_delay_aximm_clk,
    i_data_valid_clkA         => new_second_delay_aximm_clk,
    o_data_ready_clkA         => open,
    i_clkB                    => i_j204_rx_clk,
    i_reset_clkB              => i_j204_rx_rst,
    o_data                    => second_delay_j204_clk,
    o_data_valid              => open
  );
frame_1pps_error_aximm(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_1PPS_ERROR_PPS_ERROR_FLAG_OFFSET) <= pps_jesd_error_aximm_clk(0);
frame_1pps_error_aximm(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_1PPS_ERROR_PPS_ARRIVAL_FRAME_OFFSET+7 downto c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_1PPS_ERROR_PPS_ARRIVAL_FRAME_OFFSET) <= std_logic_vector(resize(unsigned(pps_arrival_frame_aximm_clk),8));
frame_1pps_error_aximm(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_1PPS_ERROR_JESD_FRAME_ERROR_OFFSET) <= pps_jesd_error_aximm_clk(1);
frame_1pps_error_aximm(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_1PPS_ERROR_PREDATA_FIFO_OVERFLOW_OFFSET) <= pps_jesd_error_aximm_clk(2);

force_sync_cc_inst : entity work.cc_pulse_sync_1_0
  port map(
    i_clkA                 => i_aximm_clk,
    i_clkA_reset           => i_aximm_reset,
    i_input_pulse_clkA     => force_sync_aximm,
    o_ready_for_pulse_clkA => open,
    o_pulse_ack_clkA       => open,
    i_clkB                 => i_output_clk,
    i_clkB_reset           => i_out_reset,
    o_output_pulse_clkB    => force_sync_oclk
  );

sync_sample_count_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_data_width              => g_sample_cnt_width
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => sync_sample_count_aximm(g_sample_cnt_width-1 downto 0),
    i_data_valid_clkA         => new_sync_sample_count_aximm(0) or new_sync_sample_count_aximm(1),
    o_data_ready_clkA         => open,
    i_clkB                    => i_output_clk,
    i_reset_clkB              => i_out_reset,
    o_data                    => sync_sample_count_oclk,
    o_data_valid              => open
  );


frame_length_init_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_data_width              => frame_length_init_aximm'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => frame_length_init_aximm,
    i_data_valid_clkA         => new_frame_length_aximm,
    o_data_ready_clkA         => open,
    i_clkB                    => i_output_clk,
    i_reset_clkB              => i_out_reset,
    o_data                    => frame_length_init_oclk,
    o_data_valid              => open
  );
frame_length_cc_inst : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_data_width              => frame_length_init_aximm'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => frame_length_aximm,
    i_data_valid_clkA         => new_frame_length_aximm,
    o_data_ready_clkA         => open,
    i_clkB                    => i_output_clk,
    i_reset_clkB              => i_out_reset,
    o_data                    => frame_length_oclk,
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
    pps_error_i                         => pps_error_aximm_clk,
    pps_error_wr_o                      => open,
    Frame_1pps_Error_o                  => open,
    Frame_1pps_Error_i                  => frame_1pps_error_aximm,
    Frame_1pps_Error_wr_o               => open,
    sync_sample_count_o                 => sync_sample_count_aximm,
    sync_sample_count_wr_o              => new_sync_sample_count_aximm,
    Frame_Length_Initial_frame_length_o => frame_length_init_aximm,
    Frame_Length_Frame_Length_o         => frame_length_aximm,
    Frame_Length_wr_o                   => new_frame_length_aximm,
    ForceSync_o                         => open,
    ForceSync_wr_o                      => force_sync_aximm,
    axi_buffer_errors_i                 => axi_buffer_error_aximm,
    axi_buffer_errors_wr_o              => open
  );


end architecture jesd_input_processor_with_aximm_1_0_arch;
