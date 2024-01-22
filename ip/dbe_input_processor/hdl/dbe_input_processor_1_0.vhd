--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_input_processor_1_0
-- Created by: Matthew Schiller
-- Created on: Jan 19, 2024
-- Description: Wrapper to combine multiple JESD Input Processor and implement the channel mux
-- AXI-mm-Lite registers are also implemented in this block to monitor the JESD Input Processors
-- For the prototype this block will implement just two jesd_input_processors
-- But long term additional processors will be supported to scale up the full DBE implementation expected to be as many as (5).

--------------------------------------------------------------------------------
-- Copyright NRAO 1/19/2024
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity dsp_input_processor_1_0 is
  generic (
      g_jesd_adcs                   : integer := 2;
      g_out_buff_size               : integer := 1024; -- should be >=2x the g_max_packet_size, but the units are g_output_Samples_wide, so this programs 16,384 samples of storage with default genertics.
      g_max_packet_size             : integer range 1 to 32768 := 512;  -- max packet size in g_output_samples_wide units.. eg this is 8192 with defaults.
      g_1pps_error_threshold        : integer := 4; -- if there is more than 4 cycles of error, assume the 1pps is broken and assert an error output;
      g_sample_cnt_width            : integer := 48;
      g_input_samples_wide          : integer := 40;
      g_sample_width                : integer := 12;
      g_output_samples_wide         : integer := 16

  );
  port(
      -- no defined clock
      i_pps_no_clock                : in std_logic;
      -- i_j204_rx_clk clock domain!
			i_j204_rx_rst                 : in  std_logic_vector(g_jesd_adcs-1 downto 0);             -- 
      -- note this block will work best if the RxLink and RxFrame clk are the same we don't support seperate clocks for avst and cmd
      -- That should be possible if the JESD core is operating in the mode that has those the same frequency
			i_j204_rx_clk                 : in  std_logic_vector(g_jesd_adcs-1 downto 0);             -- 200MHz "Frame" Clock (8GSPS) or 175MHz (7GSPS)


			i_j204c_rx_avst_data          : in  slv_array(g_jesd_adcs-1 downto 0)((g_input_samples_wide*g_sample_width)-1 downto 0);                     
      -- ADC12SJ5200RF JMODE 30 uses a 240/256 format with "tail bits"
      -- Therefore this is a full 64/66 frame across eight lanes.
      -- 12.375Gbps data x 8 lanes = 99Gbit/sec *64/66 = 96gbit/sec
      -- Note it's assumed that this has the oldest sample in the lowest bits.  eg 11:0 = the oldest sample.
			i_j204c_rx_avst_valid         : in  std_logic_vector(g_jesd_adcs-1 downto 0);                                          -- valid
			o_j204c_rx_avst_ready         : out std_logic_vector(g_jesd_adcs-1 downto 0);             -- ready
      i_j204c_link_ready            : in  std_logic_vector(g_jesd_adcs-1 downto 0);
			i_j204c_rx_cmd_data           : in  slv_array(g_jesd_adcs-1 downto 0)(23 downto 0);                      -- CMD data comes in once every MultiBlock -- @suppress "Unused port: i_j204c_rx_cmd_data is not used in siriushdl.jesd_input_processor_1_0(jesd_input_processor_1_0_arch)"
			i_j204c_rx_cmd_valid          : in  std_logic_vector(g_jesd_adcs-1 downto 0);                                          -- valid
			o_j204c_rx_cmd_ready          : out std_logic_vector(g_jesd_adcs-1 downto 0);             -- ready

      i_aximm_clk                   : in    std_logic;
      i_aximm_reset                 : in    std_logic; -- positive asserted reset!
      i_aximm_c_to_w                : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
      o_aximm_w_to_c                : out   t_axi_mm_lite32_w_to_c;
    

      i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 625MHz
      i_dsp_reset                   : in std_logic;
      o_dspA_axis                   : out t_axi_s_c_to_w;
      i_dspA_axis_tready            : in t_axi_s_w_to_c;
      o_dspB_axis                   : out t_axi_s_c_to_w;
      i_dspB_axis_tready            : in t_axi_s_w_to_c
  );
end entity dsp_input_processor_1_0;

architecture dsp_input_processor_1_0_arch of dsp_input_processor_1_0 is
signal jesd_axis                    : t_array_axi_s_c_to_w(g_jesd_adcs-1 downto 0);
signal jesd_axis_tready             : t_array_axi_s_w_to_c(g_jesd_adcs-1 downto 0);
begin
  jesd_input_gen : for channelidx in 0 to g_jesd_adcs-1 generate
  begin
 
    jesd_input_inst : entity work.jesd_input_processor_1_0
      generic map(
        g_out_buff_size         => g_out_buff_size,
        g_max_packet_size       => g_max_packet_size,
        g_1pps_error_threshold  => g_1pps_error_threshold,
        g_channel_num           => channelidx,
        g_sample_cnt_width      => g_sample_cnt_width,
        g_input_samples_wide    => g_input_samples_wide,
        g_sample_width          => g_sample_width,
        g_output_samples_wide   => g_output_samples_wide
      )
      port map(
        i_j204_rx_rst           => i_j204_rx_rst(channelidx),
        i_j204_rx_clk           => i_j204_rx_clk(channelidx),
        i_j204c_rx_avst_data    => i_j204c_rx_avst_data(channelidx),
        i_j204c_rx_avst_valid   => i_j204c_rx_avst_valid(channelidx),
        o_j204c_rx_avst_ready   => o_j204c_rx_avst_ready(channelidx),
        i_j204c_link_ready      => i_j204c_link_ready(channelidx),
        i_j204c_rx_cmd_data     => i_j204c_rx_cmd_data(channelidx),
        i_j204c_rx_cmd_valid    => i_j204c_rx_cmd_valid(channelidx),
        o_j204c_rx_cmd_ready    => o_j204c_rx_cmd_ready(channelidx),
        i_length_of_second_reg  => i_length_of_second_reg,
        i_second_delay_time_reg => i_second_delay_time_reg,
        o_pps_error_flag        => o_pps_error_flag,
        o_pps_error             => o_pps_error,
        o_validated_pps         => o_validated_pps,
        o_pps_arrival_frame     => o_pps_arrival_frame,
        o_frame_error           => o_frame_error,
        o_predata_fifo_ovf      => o_predata_fifo_ovf,
        i_pps_no_clock          => i_pps_no_clock,


        i_output_clk            => i_dsp_clk,
        i_out_reset             => i_dsp_reset,
        i_force_sync            => i_force_sync,
        i_sample_at_sync        => i_sample_at_sync,
        i_frame_length_init     => i_frame_length_init,
        i_frame_length          => i_frame_length,
        o_width_adapt_error     => o_width_adapt_error,
        o_preout_fifo_ovf       => o_preout_fifo_ovf,
        o_predata_fifo_uf       => o_predata_fifo_uf,
        o_width_out_fifo_ovf    => o_width_out_fifo_ovf,
        o_width_data_fifo_uf    => o_width_data_fifo_uf,
        o_width_data_fifo_ovf   => o_width_data_fifo_ovf,
        o_outmeta_fifo_ov       => o_outmeta_fifo_ov,
        o_outdata_fifo_ovf      => o_outdata_fifo_ovf,
        o_jesd_axis             => jesd_axis(channelidx),
        i_jesd_axis             => jesd_axis_tready(channelidx),
        o_outdata_fifo_uf       => o_outdata_fifo_uf,
        o_outdataout_fifo_ovf   => o_outdataout_fifo_ovf,
        o_outmeta_fifo_uf       => o_outmeta_fifo_uf
      );
  end generate jesd_input_gen;

end architecture dsp_input_processor_1_0_arch;
