--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_generator_demo_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: Feb 28, 2025
-- Description: Wraps the subband Generator blocks to form a single channel of subband generator instance
-- 1) Data arrives from the Input Processor
-- 2) Data is temporarily stored into the overlap buffer, allowing data to be repacked into FFTsize packets as well as implementing
--    The required overlap function
-- 3) Data then flows to the FFT itself
-- 4) After the FFT data flows to the Scheduler
-- 5) Finally data flows into a generically specified (typically 4) IFFT processors
-- 6) Data is then combined by an arbitrated mux to generate a single output bus.

--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC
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
use siriushdl.pkg_sirius_avl_def.all;
use siriushdl.dbe_subband_generator_pkg_1_0.all;
use siriushdl.dbe_subband_generator_cheby_1_0_consts_pkg.all;

entity dbe_subband_generator_demo_1_0 is
  generic(
    g_fft_size                            : integer := 8192;
    g_ifft_size                           : integer := 512;
    g_samples_wide                        : integer := 16;
    g_input_bits_per_sample               : integer := 12;
    g_fft_output_bits                     : integer := 18;
    g_num_ifft_blocks                     : integer := 4;

    
    g_overlap_buff_check_headers          : boolean := true;
    g_overlap_buff_obuf_size              : integer := 32;
    g_overlap_buff_cb_depth_log2          : integer := 11;

    g_arbmux_async_fifo                   : boolean := true;
    g_arbmux_data_buffsize                : natural := 1024;
    g_arbmux_meta_buffsize                : natural := 32;
    g_arbmux_data_almost_full_thresh      : natural := 128;
    g_arbmux_meta_almost_full_thresh      : natural := 8

    );
  port(
    i_aximm_clock                         : in std_logic;
    i_aximm_reset                         : in std_logic;
    i_aximm_c_to_w                        : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
    o_aximm_w_to_c                        : out   t_axi_mm_lite32_w_to_c;
  

    i_dsp550_clk                          : in std_logic;
    i_inputmessage_axis_from_input_proc   : in t_axi_s_c_to_w(tdata((2*g_samples_wide*g_input_bits_per_sample)-1 downto 0),tstrb(((2*g_samples_wide*g_input_bits_per_sample)/8)-1 downto 0),tkeep(((2*g_samples_wide*g_input_bits_per_sample)/8)-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
    o_inputmessage_axis_tready            : out t_axi_s_w_to_c;


    i_dsp625_clk                          : in std_logic;
    --debug ports
    o_fftin_debug                         : out t_axi_s_c_to_w(tdata((2*g_samples_wide*g_input_bits_per_sample)-1 downto 0),tstrb(((2*g_samples_wide*g_input_bits_per_sample)/8)-1 downto 0),tkeep(((2*g_samples_wide*g_input_bits_per_sample)/8)-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));

    o_dbg_fftout_tdata                    : out std_logic_vector((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_fftout_tvalid                   : out std_logic;
    o_dbg_fftout_tlast                    : out std_logic;

    o_dbg_ifftproc_in_tdata               : out slv_array(g_num_ifft_blocks-1 downto 0)((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_ifftproc_in_tvalid              : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_ifftproc_in_tlast               : out std_logic_vector(g_num_ifft_blocks-1 downto 0);

    o_dbg_ifftin_axis_tdata               : out slv_array(g_num_ifft_blocks-1 downto 0)((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_ifftin_axis_tvalid              : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_ifftin_axis_tlast               : out std_logic_vector(g_num_ifft_blocks-1 downto 0);

    o_dbg_ifft_axis_tdata                 : out slv_array(g_num_ifft_blocks-1 downto 0)((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_ifft_axis_tvalid                : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_ifft_axis_tlast                 : out std_logic_vector(g_num_ifft_blocks-1 downto 0);

    o_dbg_dec_tdata                       : out slv_array(g_num_ifft_blocks-1 downto 0)((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_dec_tvalid                      : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_dec_tlast                       : out std_logic_vector(g_num_ifft_blocks-1 downto 0);

    o_dbg_nco_tdata                       : out slv_array(g_num_ifft_blocks-1 downto 0)((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_nco_tvalid                      : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_nco_tlast                       : out std_logic_vector(g_num_ifft_blocks-1 downto 0);

    o_dbg_ifftproc_tdata                  : out slv_array(g_num_ifft_blocks-1 downto 0)((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_ifftproc_tvalid                 : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_ifftproc_tlast                  : out std_logic_vector(g_num_ifft_blocks-1 downto 0);

    i_eth_clk                             : in std_logic;
    o_output_axis                         : out t_axi_s_c_to_w(tdata((2*g_samples_wide*g_fft_output_bits)-1 downto 0),tstrb(((2*g_samples_wide*g_fft_output_bits)/8)-1 downto 0),tkeep(((2*g_samples_wide*g_fft_output_bits)/8)-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
    i_output_axis_tready                  : in t_axi_s_w_to_c
 
  );
end entity dbe_subband_generator_demo_1_0;

architecture dbe_subband_generator_demo_1_0_arch of dbe_subband_generator_demo_1_0 is

  constant c_fftin_data_width             : integer := g_samples_wide*2*g_input_bits_per_sample;
  constant c_fftin_tstrb_length           : integer := c_fftin_data_width/8;

  constant c_message_data_width           : integer := g_samples_wide*2*g_fft_output_bits;
  constant c_message_tstrb_length         : integer := c_message_data_width/8;
  -- i_aximm_clock clock domain sigs
  
	signal ctl_reg_packet_size              : std_logic_vector(15 downto 0);
	signal ctl_reg_packet_samples_acked     : std_logic_vector(15 downto 0);
	signal ctl_reg_first_packet_sample_num  : std_logic_vector(63 downto 0);
	signal ctl_reg_fft_scale_schedule       : std_logic_vector(31 downto 0);
  signal ctl_reg_new_overlap_config       : std_logic;
  signal err_ovlap_buffer_axi_clk         : std_logic_vector(31 downto 0) := (others => '0');
  signal fft_errors_axi_clk               : std_logic_vector(31 downto 0) := (others => '0');
  signal fft_overflow_aximm               : std_logic_vector(31 downto 0) := (others => '0');

  signal subconfigram_avl_c_to_w          : t_avl_mm_c_to_w := c_t_avl_mm_c_to_w_init;
  signal subconfigram_avl_w_to_c          : t_avl_mm_w_to_c := c_t_avl_mm_w_to_c_init;
  
  signal schedule_timestamp_axireg        : std_logic_vector(59 downto 0);
  signal schedule_bankid_axireg           : std_logic_vector(3 downto 0);
  signal new_bank_timestamp_axireg        : std_logic_vector(1 downto 0);
  signal scheduler_error_axireg           : std_logic_vector(31 downto 0) := (others => '0');

  signal ifft_proc_error_reg              : slv_array(g_num_ifft_blocks-1 downto 0)(31 downto 0);
  signal ifft_proc_fft_error_reg          : slv_array(g_num_ifft_blocks-1 downto 0)(31 downto 0);
  signal ifft_proc_ovf_error_reg          : slv_array(g_num_ifft_blocks-1 downto 0)(31 downto 0);
  signal ifftproc_aximm_c_to_w            : t_array_axi_mm_lite32_c_to_w(3 downto 0);
  signal ifftproc_aximm_w_to_c            : t_array_axi_mm_lite32_w_to_c(3 downto 0);
  
  signal reset_aximm_c_to_w               : t_axi_mm_lite32_c_to_w;
  signal reset_aximm_w_to_c               : t_axi_mm_lite32_w_to_c;

  signal arb_mux_buffer_error_axi_reg     : std_logic_vector(31 downto 0) := (others => '0');
  -- DSP Clock Sigs
  signal dsp625_reset                     : std_logic;
  signal dsp550_reset                     : std_logic;

  signal err_ovlap_buffer_dsp_clk         : std_logic_vector(9 downto 2) := (others => '0');
  signal axis_to_fft                      : t_axi_s_c_to_w(tdata(c_fftin_data_width-1 downto 0),tstrb(c_fftin_tstrb_length-1 downto 0),tkeep(c_fftin_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
  signal axis_to_fft_tready               : t_axi_s_w_to_c;
  signal fft_axis_out                     : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
  signal fft_axis_out_tready              : t_axi_s_w_to_c;
  signal live_fft_overflow_flag           : std_logic;
  signal live_fft_sample_lost             : std_logic;
  signal sched_to_ifftproc_axis           : t_array_axi_s_c_to_w(g_num_ifft_blocks-1 downto 0)(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
  signal sched_to_ifftproc_tready         : t_array_axi_s_w_to_c(g_num_ifft_blocks-1 downto 0);
  signal ifftproc_axis                    : t_array_axi_s_c_to_w(g_num_ifft_blocks-1 downto 0)(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
  signal ifftproc_axis_tready             : t_array_axi_s_w_to_c(g_num_ifft_blocks-1 downto 0);
  signal arb_mux_buffer_error_dsp_clk     : std_logic_vector((g_num_ifft_blocks+1)*5-1 downto 0) := (others => '0');


  --Eth Clock Domain
  signal eth_reset                        : std_logic;
  signal readcoefI_real : std_logic;
  signal readcoefI_imag : std_logic;
  signal readcoefQ_real : std_logic;
  signal readcoefQ_imag : std_logic;




begin
  assert g_overlap_buff_cb_depth_log2<=16 report "Overlap buffer larger than supported" severity failure;
  overlap_buffer_inst : entity siriushdl.dbe_subband_generator_overlap_buffer_1_0
    generic map(
      g_check_headers                     => g_overlap_buff_check_headers,
      g_samples_wide                      => g_samples_wide,
      g_bits_per_sample                   => g_input_bits_per_sample,
      g_out_buffsize                      => g_overlap_buff_obuf_size,
      g_circular_buffer_depth_log2        => g_overlap_buff_cb_depth_log2
    )   
    port map(   
      i_aximm_clock                       => i_aximm_clock,
      i_aximm_reset                       => i_aximm_reset,
      i_packet_size                       => unsigned(ctl_reg_packet_size(g_overlap_buff_cb_depth_log2-1 downto 0)),
      i_packet_samples_acked              => unsigned(ctl_reg_packet_samples_acked(g_overlap_buff_cb_depth_log2-1 downto 0)),
      i_first_packet_sample_num           => unsigned(ctl_reg_first_packet_sample_num(63-f_log2_ceil(g_samples_wide) downto 0)),
      i_scale_schedule                    => ctl_reg_fft_scale_schedule(15 downto 0),
      i_new_config                        => ctl_reg_new_overlap_config,
      o_cmd_fifo_err                      => err_ovlap_buffer_axi_clk(1 downto 0),
      i_dsp550_clk                        => i_dsp550_clk,
      i_dsp550_reset                      => dsp550_reset,
      i_dsp625_clk                        => i_dsp625_clk,
      i_dsp625_reset                      => dsp625_reset,
      i_inputmessage_axis                 => i_inputmessage_axis_from_input_proc,
      o_inputmessage_axis_tready          => o_inputmessage_axis_tready,
      o_stream_write_error                => err_ovlap_buffer_dsp_clk(2),
      o_of_error                          => err_ovlap_buffer_dsp_clk(7 downto 3),
      o_header_error                      => err_ovlap_buffer_dsp_clk(8),
      o_buffer_error                      => err_ovlap_buffer_dsp_clk(9),
      o_outmessage_axis                   => axis_to_fft,
      i_outmessage_axis_tready            => axis_to_fft_tready
    );
  
 ov_buf_error_cc: for idx in err_ovlap_buffer_dsp_clk'high downto err_ovlap_buffer_dsp_clk'low generate
  begin
    cc_pulse_sync_1_0_inst : entity work.cc_pulse_sync_1_0
      port map(
        i_clkA                 => i_dsp625_clk,
        i_clkA_reset           => dsp625_reset,
        i_input_pulse_clkA     => err_ovlap_buffer_dsp_clk(idx),
        o_ready_for_pulse_clkA => open,
        o_pulse_ack_clkA       => open,
        i_clkB                 => i_aximm_clock,
        i_clkB_reset           => i_aximm_reset,
        o_output_pulse_clkB    => err_ovlap_buffer_axi_clk(idx)
      );
    end generate ov_buf_error_cc;
    

  math_casper_wb_fft_dbe_axi_2_0_inst : entity siriushdl.math_casper_wb_fft_dbe_axi_2_0
    generic map(
      g_do_fft                            => true,
      g_do_dif                            => true,
      g_input_has_tstart                  => true,
      g_bitrevoutput                      => true,
      g_use_fftshift                      => true,
      g_use_seperate                      => false,
      g_input_msb_order                   => false,
      g_output_msb_order                  => false,
      g_wb_factor                         => g_samples_wide,
      g_fft_size                          => g_fft_size,
      g_input_width                       => g_input_bits_per_sample,
      g_output_width                      => g_fft_output_bits,
      g_guard_w                           => 0,
      g_twiddle_width                     => 18,
      g_stage_dat_w                       => 18,
      g_ovflw_behav                       => "SATURATE",
      g_use_round                         => "ROUND",
      g_use_mult_round                    => "ROUND",
      g_meta_fifo_depth                   => 16,
      g_data_buffsize                     => 1024,
      g_data_almost_full_thresh           => 768,
      g_use_tid                           => false,
      g_use_tdest                         => false,
      g_fft_cell_to_capture_ts            => 0
    )
    port map(
      i_aximm_clk                         => i_aximm_clock,
      i_aximm_reset                       => i_aximm_reset,
      o_fft_errors_axi_clk                => fft_errors_axi_clk,
      o_fft_overflow_aximm                => fft_overflow_aximm,
      i_in_clk                            => i_dsp625_clk,
      i_in_reset                          => dsp625_reset,
      i_fft_axis_in                       => axis_to_fft,
      o_fft_axis_in                       => axis_to_fft_tready,
      o_fft_axis_out                      => fft_axis_out,
      i_fft_axis_out                      => fft_axis_out_tready,
      o_live_overflow_flag                => live_fft_overflow_flag,
      o_live_sample_lost                  => live_fft_sample_lost
    );
    o_fftin_debug.tdata   <= axis_to_fft.tdata;
    o_fftin_debug.tvalid  <= axis_to_fft.tvalid and axis_to_fft_tready.tready;
    o_fftin_debug.tdest   <= axis_to_fft.tdest;
    o_fftin_debug.tkeep   <= axis_to_fft.tkeep;
    o_fftin_debug.tid     <= axis_to_fft.tid;
    o_fftin_debug.tlast   <= axis_to_fft.tlast;
    o_fftin_debug.tstart  <= axis_to_fft.tstart;
    o_fftin_debug.tstrb   <= axis_to_fft.tstrb;
    o_fftin_debug.tuser   <= axis_to_fft.tuser;
    o_dbg_fftout_tdata    <= fft_axis_out.tdata;
    o_dbg_fftout_tlast    <= fft_axis_out.tlast;
    o_dbg_fftout_tvalid   <= fft_axis_out.tvalid and fft_axis_out_tready.tready;


  dbe_subband_generator_scheduler_1_0_inst : entity siriushdl.dbe_subband_generator_scheduler_1_0
    generic map(
      g_samples_wide                      => g_samples_wide,
      g_bits_per_sample                   => g_fft_output_bits,
      g_num_ifft_blocks                   => g_num_ifft_blocks
    )
    port map(
      i_aximm_clock                       => i_aximm_clock,
      i_aximm_reset                       => i_aximm_reset,
      i_schedule_timestamp_axireg         => schedule_timestamp_axireg,
      i_schedule_bankid_axireg            => schedule_bankid_axireg(1 downto 0),
      i_new_bank_timestamp_axireg         => new_bank_timestamp_axireg(1),
      o_error                             => scheduler_error_axireg((4*g_num_ifft_blocks) downto 0),
      i_subbandconfig_ram_address         => std_logic_vector(subconfigram_avl_c_to_w.address(f_log2_ceil(c_DBE_SUBBAND_GENERATOR_SUBBANDCONFIGRAM_SIZE)-1 downto 2)),
      o_subbandconfig_ram_readdata        => subconfigram_avl_w_to_c.readdata,
      i_subbandconfig_ram_writedata       => subconfigram_avl_c_to_w.writedata,
      i_subbandconfig_ram_byteenable      => subconfigram_avl_c_to_w.byteenable,
      i_subbandconfig_ram_read            => subconfigram_avl_c_to_w.avl_read,
      i_subbandconfig_ram_write           => subconfigram_avl_c_to_w.avl_write,
      o_subbandconfig_ram_readdatavalid   => subconfigram_avl_w_to_c.readdatavalid,
      o_subbandconfig_ram_waitrequest     => subconfigram_avl_w_to_c.waitrequest,
      i_dsp_clk                           => i_dsp625_clk,
      i_dsp_reset                         => dsp625_reset,
      i_inputmessage_axis                 => fft_axis_out,
      o_inputmessage_axis_tready          => fft_axis_out_tready,
      i_live_overflow_flag                => live_fft_overflow_flag,
      i_live_sample_lost                  => live_fft_sample_lost,
      o_outmessage_axis                   => sched_to_ifftproc_axis,
      i_outmessage_axis_tready            => sched_to_ifftproc_tready
    );
  
  



  ifft_gen : for ifft_proc_idx in 0 to (g_num_ifft_blocks-1) generate
  begin
    o_dbg_ifftproc_in_tdata(ifft_proc_idx)   <= sched_to_ifftproc_axis(ifft_proc_idx).tdata;
    o_dbg_ifftproc_in_tvalid(ifft_proc_idx)  <= sched_to_ifftproc_axis(ifft_proc_idx).tvalid and sched_to_ifftproc_tready(0).tready;
    o_dbg_ifftproc_in_tlast(ifft_proc_idx)   <= sched_to_ifftproc_axis(ifft_proc_idx).tlast;
    o_dbg_ifftproc_tdata(ifft_proc_idx)      <= ifftproc_axis(ifft_proc_idx).tdata;
    o_dbg_ifftproc_tlast(ifft_proc_idx)      <= ifftproc_axis(ifft_proc_idx).tlast;
    o_dbg_ifftproc_tvalid(ifft_proc_idx)     <= ifftproc_axis(ifft_proc_idx).tvalid and ifftproc_axis_tready(ifft_proc_idx).tready;
    dbe_subband_generator_ifft_processor_1_0_inst : entity siriushdl.dbe_subband_generator_ifft_processor_1_0
      generic map(
        g_samples_wide                    => g_samples_wide,
        g_fft_size                        => g_fft_size,
        g_ifft_size                       => g_ifft_size,
        g_bits_per_sample                 => g_fft_output_bits
      )
      port map(
        i_aximm_clk                       => i_aximm_clock,
        i_aximm_reset                     => i_aximm_reset,
        o_error                           => ifft_proc_error_reg(ifft_proc_idx),
        o_fft_error                       => ifft_proc_fft_error_reg(ifft_proc_idx),
        o_fft_ovf_error                   => ifft_proc_ovf_error_reg(ifft_proc_idx),
        i_aximm_c_to_w                    => ifftproc_aximm_c_to_w(ifft_proc_idx),
        o_aximm_w_to_c                    => ifftproc_aximm_w_to_c(ifft_proc_idx),
        i_dsp_clk                         => i_dsp625_clk,
        i_dsp_reset                       => dsp625_reset,
        i_inputmessage_axis               => sched_to_ifftproc_axis(ifft_proc_idx),
        o_inputmessage_axis_tready        => sched_to_ifftproc_tready(ifft_proc_idx),
        o_dbg_ifftin_axis_tdata           => o_dbg_ifftin_axis_tdata(ifft_proc_idx),
        o_dbg_ifftin_axis_tvalid          => o_dbg_ifftin_axis_tvalid(ifft_proc_idx),
        o_dbg_ifftin_axis_tlast           => o_dbg_ifftin_axis_tlast(ifft_proc_idx),
        o_dbg_ifft_axis_tdata             => o_dbg_ifft_axis_tdata(ifft_proc_idx),
        o_dbg_ifft_axis_tvalid            => o_dbg_ifft_axis_tvalid(ifft_proc_idx),
        o_dbg_ifft_axis_tlast             => o_dbg_ifft_axis_tlast(ifft_proc_idx),
        o_dbg_dec_tdata                   => o_dbg_dec_tdata(ifft_proc_idx),
        o_dbg_dec_tvalid                  => o_dbg_dec_tvalid(ifft_proc_idx),
        o_dbg_dec_tlast                   => o_dbg_dec_tlast(ifft_proc_idx),
        o_dbg_nco_tdata                   => o_dbg_nco_tdata(ifft_proc_idx),
        o_dbg_nco_tvalid                  => o_dbg_nco_tvalid(ifft_proc_idx),
        o_dbg_nco_tlast                   => o_dbg_nco_tlast(ifft_proc_idx),
        o_outmessage_axis                 => ifftproc_axis(ifft_proc_idx),
        i_outmessage_axis_tready          => ifftproc_axis_tready(ifft_proc_idx)
      );
    
  end generate ifft_gen;


axis_arb_mux_1_0_inst : entity siriushdl.axis_arb_mux_1_0
  generic map(
    g_num_input_ports                     => g_num_ifft_blocks,
    g_tdata_width                         => g_fft_output_bits*g_samples_wide*2,
    g_tuser_width                         => 1,
    g_tid_width                           => 1,
    g_tdest_width                         => 1,
    g_use_tid                             => FALSE,
    g_use_tuser                           => FALSE,
    g_use_tdest                           => FALSE,
    g_inp_async_fifo                      => (others => True),
    g_inp_data_buffsize                   => (others => (g_ifft_size*4)/g_samples_wide),
    g_inp_meta_buffsize                   => (others => 32),
    g_inp_data_almost_full_thresh         => (others => (g_ifft_size*2)/g_samples_wide),
    g_inp_meta_almost_full_thresh         => (others => 8),
    g_inp_axi_mode_input                  => (others => TRUE),
    g_inp_tstart_exists                   => (others => TRUE),
    g_inp_max_packet_size                 => (others => (g_ifft_size/g_samples_wide)+4),
    g_out_async_fifo                      => g_arbmux_async_fifo,
    g_out_data_buffsize                   => g_arbmux_data_buffsize,
    g_out_meta_buffsize                   => g_arbmux_meta_buffsize,
    g_out_data_almost_full_thresh         => g_arbmux_data_almost_full_thresh,
    g_out_meta_almost_full_thresh         => g_arbmux_meta_almost_full_thresh
  )
  port map(
    i_input_clk                           => (others => i_dsp625_clk),
    i_input_clk_rst                       => (others => dsp625_reset),
    i_input_axis                          => ifftproc_axis,
    o_input_axis_tready                   => ifftproc_axis_tready,
    i_mux_clk                             => i_dsp550_clk,
    i_mux_clk_rst                         => dsp550_reset,
    o_buffer_error                        => arb_mux_buffer_error_dsp_clk,
    i_output_clk                          => i_eth_clk,
    i_output_clk_rst                      => eth_reset,
    o_output_axis                         => o_output_axis,
    i_output_axis_tready                  => i_output_axis_tready
  );

axi_arb_mux_cc_gen : for idx in arb_mux_buffer_error_dsp_clk'high downto arb_mux_buffer_error_dsp_clk'low generate
begin
  cc_pulse_sync_1_0_inst : entity work.cc_pulse_sync_1_0
  port map(
    i_clkA                 => i_dsp550_clk,
    i_clkA_reset           => dsp550_reset,
    i_input_pulse_clkA     => arb_mux_buffer_error_dsp_clk(idx),
    o_ready_for_pulse_clkA => open,
    o_pulse_ack_clkA       => open,
    i_clkB                 => i_aximm_clock,
    i_clkB_reset           => i_aximm_reset,
    o_output_pulse_clkB    => arb_mux_buffer_error_axi_reg(idx)
  );
end generate axi_arb_mux_cc_gen;


reset_gen : entity work.aximm_reset_1_0
  generic map(
    g_pipereset         => (others => 6),
    g_num_reset_outputs => 3
  )
  port map(
    i_aximm_clk         => i_aximm_clock,
    i_aximm_reset       => i_aximm_reset,
    i_aximm_c_to_w      => reset_aximm_c_to_w,
    o_aximm_w_to_c      => reset_aximm_w_to_c,
    i_reset_clk(0)      => i_dsp550_clk,
    i_reset_clk(1)      => i_eth_clk,
    i_reset_clk(2)      => i_dsp625_clk,
    o_reset(0)          => dsp550_reset,
    o_reset(1)          => eth_reset,
    o_reset(2)          => dsp625_reset
  );

assert g_num_ifft_blocks<=4 report "Must regenerate cheby interface if using more than 4 IFFT blocks" severity failure;

dbe_subband_generator_cheby_1_0_inst : entity siriushdl.dbe_subband_generator_cheby_1_0
  port map(
    aclk                                        => i_aximm_clock,
    areset_n                                    => not(i_aximm_reset),
    awvalid                                     => i_aximm_c_to_w.awvalid,
    awready                                     => o_aximm_w_to_c.awready,
    awaddr                                      => std_logic_vector(i_aximm_c_to_w.awaddr(13 downto 2)),
    awprot                                      => i_aximm_c_to_w.awprot,
    wvalid                                      => i_aximm_c_to_w.wvalid,
    wready                                      => o_aximm_w_to_c.wready,
    wdata                                       => i_aximm_c_to_w.wdata,
    wstrb                                       => i_aximm_c_to_w.wstrb,
    bvalid                                      => o_aximm_w_to_c.bvalid,
    bready                                      => i_aximm_c_to_w.bready,
    bresp                                       => o_aximm_w_to_c.bresp,
    arvalid                                     => i_aximm_c_to_w.arvalid,
    arready                                     => o_aximm_w_to_c.arready,
    araddr                                      => std_logic_vector(i_aximm_c_to_w.araddr(13 downto 2)),
    arprot                                      => i_aximm_c_to_w.arprot,
    rvalid                                      => o_aximm_w_to_c.rvalid,
    rready                                      => i_aximm_c_to_w.rready,
    rdata                                       => o_aximm_w_to_c.rdata,
    rresp                                       => o_aximm_w_to_c.rresp,
    DBESubbandGenResetGen_awvalid_o             => reset_aximm_c_to_w.awvalid,
    DBESubbandGenResetGen_awready_i             => reset_aximm_w_to_c.awready,
    unsigned(DBESubbandGenResetGen_awaddr_o)    => reset_aximm_c_to_w.awaddr(2 downto 2),
    DBESubbandGenResetGen_awprot_o              => reset_aximm_c_to_w.awprot,
    DBESubbandGenResetGen_wvalid_o              => reset_aximm_c_to_w.wvalid,
    DBESubbandGenResetGen_wready_i              => reset_aximm_w_to_c.wready,
    DBESubbandGenResetGen_wdata_o               => reset_aximm_c_to_w.wdata,
    DBESubbandGenResetGen_wstrb_o               => reset_aximm_c_to_w.wstrb,
    DBESubbandGenResetGen_bvalid_i              => reset_aximm_w_to_c.bvalid,
    DBESubbandGenResetGen_bready_o              => reset_aximm_c_to_w.bready,
    DBESubbandGenResetGen_bresp_i               => reset_aximm_w_to_c.bresp,
    DBESubbandGenResetGen_arvalid_o             => reset_aximm_c_to_w.arvalid,
    DBESubbandGenResetGen_arready_i             => reset_aximm_w_to_c.arready,
    unsigned(DBESubbandGenResetGen_araddr_o)    => reset_aximm_c_to_w.araddr(2 downto 2),
    DBESubbandGenResetGen_arprot_o              => reset_aximm_c_to_w.arprot,
    DBESubbandGenResetGen_rvalid_i              => reset_aximm_w_to_c.rvalid,
    DBESubbandGenResetGen_rready_o              => reset_aximm_c_to_w.rready,
    DBESubbandGenResetGen_rdata_i               => reset_aximm_w_to_c.rdata,
    DBESubbandGenResetGen_rresp_i               => reset_aximm_w_to_c.rresp,

    OverlapBufferSettings_FFTPacketSize_o       => ctl_reg_packet_size,
    OverlapBufferSettings_FFTPacketSamplesAcked_o => ctl_reg_packet_samples_acked,
    OverlapBufferSettings_wr_o                  => open,
    FirstPacketStartTime_o                      => ctl_reg_first_packet_sample_num,
    FirstPacketStartTime_wr_o                   => open,
    FFTScaleSchedule_o                          => ctl_reg_fft_scale_schedule,
    FFTScaleSchedule_wr_o                       => ctl_reg_new_overlap_config,
    OverlapBufferErrors_i                       => err_ovlap_buffer_axi_clk,
    fft_overflow_i                              => fft_overflow_aximm,
    fft_errors_i                                => fft_errors_axi_clk,
    SchedulerError_i                            => scheduler_error_axireg,
    IFFTProc0ErrorReg_i                         => ifft_proc_error_reg(0),
    IFFTProc0FFTErrorReg_i                      => ifft_proc_fft_error_reg(0),
    IFFTProc0FFTOverflowReg_i                   => ifft_proc_ovf_error_reg(0),
    IFFTProc1ErrorReg_i                         => ifft_proc_error_reg(1),
    IFFTProc1FFTErrorReg_i                      => ifft_proc_fft_error_reg(1),
    IFFTProc1FFTOverflowReg_i                   => ifft_proc_ovf_error_reg(1),
    IFFTProc2ErrorReg_i                         => ifft_proc_error_reg(2),
    IFFTProc2FFTErrorReg_i                      => ifft_proc_fft_error_reg(2),
    IFFTProc2FFTOverflowReg_i                   => ifft_proc_ovf_error_reg(2),
    IFFTProc3ErrorReg_i                         => ifft_proc_error_reg(3),
    IFFTProc3FFTErrorReg_i                      => ifft_proc_fft_error_reg(3),
    IFFTProc3FFTOverflowReg_i                   => ifft_proc_ovf_error_reg(3),
    AXIArbMuxErrors_i                           => arb_mux_buffer_error_axi_reg,

    IQOverflowErrors_i                          => (others => '0'),
    SubbandGenScheduleTimestamp_Timestamp_o     => schedule_timestamp_axireg,
    SubbandGenScheduleTimestamp_BankID_o        => schedule_bankid_axireg,
    SubbandGenScheduleTimestamp_wr_o            => new_bank_timestamp_axireg,

    unsigned(SubbandConfigRam_address_o)        => subconfigram_avl_c_to_w.address(11 downto 2),
    SubbandConfigRam_readdata_i                 => subconfigram_avl_w_to_c.readdata,
    SubbandConfigRam_writedata_o                => subconfigram_avl_c_to_w.writedata,
    SubbandConfigRam_byteenable_o               => subconfigram_avl_c_to_w.byteenable,
    SubbandConfigRam_read_o                     => subconfigram_avl_c_to_w.avl_read,
    SubbandConfigRam_write_o                    => subconfigram_avl_c_to_w.avl_write,
    SubbandConfigRam_readdatavalid_i            => subconfigram_avl_w_to_c.readdatavalid,
    SubbandConfigRam_waitrequest_i              => subconfigram_avl_w_to_c.waitrequest,

    IFFTProcessor0_awvalid_o                    => ifftproc_aximm_c_to_w(0).awvalid,
    IFFTProcessor0_awready_i                    => ifftproc_aximm_w_to_c(0).awready,
    unsigned(IFFTProcessor0_awaddr_o)           => ifftproc_aximm_c_to_w(0).awaddr(3 downto 2),
    IFFTProcessor0_awprot_o                     => ifftproc_aximm_c_to_w(0).awprot,
    IFFTProcessor0_wvalid_o                     => ifftproc_aximm_c_to_w(0).wvalid,
    IFFTProcessor0_wready_i                     => ifftproc_aximm_w_to_c(0).wready,
    IFFTProcessor0_wdata_o                      => ifftproc_aximm_c_to_w(0).wdata,
    IFFTProcessor0_wstrb_o                      => ifftproc_aximm_c_to_w(0).wstrb,
    IFFTProcessor0_bvalid_i                     => ifftproc_aximm_w_to_c(0).bvalid,
    IFFTProcessor0_bready_o                     => ifftproc_aximm_c_to_w(0).bready,
    IFFTProcessor0_bresp_i                      => ifftproc_aximm_w_to_c(0).bresp,
    IFFTProcessor0_arvalid_o                    => ifftproc_aximm_c_to_w(0).arvalid,
    IFFTProcessor0_arready_i                    => ifftproc_aximm_w_to_c(0).arready,
    unsigned(IFFTProcessor0_araddr_o)           => ifftproc_aximm_c_to_w(0).araddr(3 downto 2),
    IFFTProcessor0_arprot_o                     => ifftproc_aximm_c_to_w(0).arprot,
    IFFTProcessor0_rvalid_i                     => ifftproc_aximm_w_to_c(0).rvalid,
    IFFTProcessor0_rready_o                     => ifftproc_aximm_c_to_w(0).rready,
    IFFTProcessor0_rdata_i                      => ifftproc_aximm_w_to_c(0).rdata,
    IFFTProcessor0_rresp_i                      => ifftproc_aximm_w_to_c(0).rresp,

    IFFTProcessor1_awvalid_o                    => ifftproc_aximm_c_to_w(1).awvalid,
    IFFTProcessor1_awready_i                    => ifftproc_aximm_w_to_c(1).awready,
    unsigned(IFFTProcessor1_awaddr_o)           => ifftproc_aximm_c_to_w(1).awaddr(3 downto 2),
    IFFTProcessor1_awprot_o                     => ifftproc_aximm_c_to_w(1).awprot,
    IFFTProcessor1_wvalid_o                     => ifftproc_aximm_c_to_w(1).wvalid,
    IFFTProcessor1_wready_i                     => ifftproc_aximm_w_to_c(1).wready,
    IFFTProcessor1_wdata_o                      => ifftproc_aximm_c_to_w(1).wdata,
    IFFTProcessor1_wstrb_o                      => ifftproc_aximm_c_to_w(1).wstrb,
    IFFTProcessor1_bvalid_i                     => ifftproc_aximm_w_to_c(1).bvalid,
    IFFTProcessor1_bready_o                     => ifftproc_aximm_c_to_w(1).bready,
    IFFTProcessor1_bresp_i                      => ifftproc_aximm_w_to_c(1).bresp,
    IFFTProcessor1_arvalid_o                    => ifftproc_aximm_c_to_w(1).arvalid,
    IFFTProcessor1_arready_i                    => ifftproc_aximm_w_to_c(1).arready,
    unsigned(IFFTProcessor1_araddr_o)           => ifftproc_aximm_c_to_w(1).araddr(3 downto 2),
    IFFTProcessor1_arprot_o                     => ifftproc_aximm_c_to_w(1).arprot,
    IFFTProcessor1_rvalid_i                     => ifftproc_aximm_w_to_c(1).rvalid,
    IFFTProcessor1_rready_o                     => ifftproc_aximm_c_to_w(1).rready,
    IFFTProcessor1_rdata_i                      => ifftproc_aximm_w_to_c(1).rdata,
    IFFTProcessor1_rresp_i                      => ifftproc_aximm_w_to_c(1).rresp,

    IFFTProcessor2_awvalid_o                    => ifftproc_aximm_c_to_w(2).awvalid,
    IFFTProcessor2_awready_i                    => ifftproc_aximm_w_to_c(2).awready,
    unsigned(IFFTProcessor2_awaddr_o)           => ifftproc_aximm_c_to_w(2).awaddr(3 downto 2),
    IFFTProcessor2_awprot_o                     => ifftproc_aximm_c_to_w(2).awprot,
    IFFTProcessor2_wvalid_o                     => ifftproc_aximm_c_to_w(2).wvalid,
    IFFTProcessor2_wready_i                     => ifftproc_aximm_w_to_c(2).wready,
    IFFTProcessor2_wdata_o                      => ifftproc_aximm_c_to_w(2).wdata,
    IFFTProcessor2_wstrb_o                      => ifftproc_aximm_c_to_w(2).wstrb,
    IFFTProcessor2_bvalid_i                     => ifftproc_aximm_w_to_c(2).bvalid,
    IFFTProcessor2_bready_o                     => ifftproc_aximm_c_to_w(2).bready,
    IFFTProcessor2_bresp_i                      => ifftproc_aximm_w_to_c(2).bresp,
    IFFTProcessor2_arvalid_o                    => ifftproc_aximm_c_to_w(2).arvalid,
    IFFTProcessor2_arready_i                    => ifftproc_aximm_w_to_c(2).arready,
    unsigned(IFFTProcessor2_araddr_o)           => ifftproc_aximm_c_to_w(2).araddr(3 downto 2),
    IFFTProcessor2_arprot_o                     => ifftproc_aximm_c_to_w(2).arprot,
    IFFTProcessor2_rvalid_i                     => ifftproc_aximm_w_to_c(2).rvalid,
    IFFTProcessor2_rready_o                     => ifftproc_aximm_c_to_w(2).rready,
    IFFTProcessor2_rdata_i                      => ifftproc_aximm_w_to_c(2).rdata,
    IFFTProcessor2_rresp_i                      => ifftproc_aximm_w_to_c(2).rresp,

    IFFTProcessor3_awvalid_o                    => ifftproc_aximm_c_to_w(3).awvalid,
    IFFTProcessor3_awready_i                    => ifftproc_aximm_w_to_c(3).awready,
    unsigned(IFFTProcessor3_awaddr_o)           => ifftproc_aximm_c_to_w(3).awaddr(3 downto 2),
    IFFTProcessor3_awprot_o                     => ifftproc_aximm_c_to_w(3).awprot,
    IFFTProcessor3_wvalid_o                     => ifftproc_aximm_c_to_w(3).wvalid,
    IFFTProcessor3_wready_i                     => ifftproc_aximm_w_to_c(3).wready,
    IFFTProcessor3_wdata_o                      => ifftproc_aximm_c_to_w(3).wdata,
    IFFTProcessor3_wstrb_o                      => ifftproc_aximm_c_to_w(3).wstrb,
    IFFTProcessor3_bvalid_i                     => ifftproc_aximm_w_to_c(3).bvalid,
    IFFTProcessor3_bready_o                     => ifftproc_aximm_c_to_w(3).bready,
    IFFTProcessor3_bresp_i                      => ifftproc_aximm_w_to_c(3).bresp,
    IFFTProcessor3_arvalid_o                    => ifftproc_aximm_c_to_w(3).arvalid,
    IFFTProcessor3_arready_i                    => ifftproc_aximm_w_to_c(3).arready,
    unsigned(IFFTProcessor3_araddr_o)           => ifftproc_aximm_c_to_w(3).araddr(3 downto 2),
    IFFTProcessor3_arprot_o                     => ifftproc_aximm_c_to_w(3).arprot,
    IFFTProcessor3_rvalid_i                     => ifftproc_aximm_w_to_c(3).rvalid,
    IFFTProcessor3_rready_o                     => ifftproc_aximm_c_to_w(3).rready,
    IFFTProcessor3_rdata_i                      => ifftproc_aximm_w_to_c(3).rdata,
    IFFTProcessor3_rresp_i                      => ifftproc_aximm_w_to_c(3).rresp,

    CalCoefI_awvalid_o                          => open,
    CalCoefI_awready_i                          => '0',
    CalCoefI_awaddr_o                           => open,
    CalCoefI_awprot_o                           => open,
    CalCoefI_wvalid_o                           => open,
    CalCoefI_wready_i                           => '0',
    CalCoefI_wdata_o                            => open,
    CalCoefI_wstrb_o                            => open,
    CalCoefI_bvalid_i                           => '0',
    CalCoefI_bready_o                           => open,
    CalCoefI_bresp_i                            => "00",
    CalCoefI_arvalid_o                          => open,
    CalCoefI_arready_i                          => '0',
    CalCoefI_araddr_o                           => open,
    CalCoefI_arprot_o                           => open,
    CalCoefI_rvalid_i                           => '0',
    CalCoefI_rready_o                           => open,
    CalCoefI_rdata_i                            => x"00000000",
    CalCoefI_rresp_i                            => "00",
    CalCoefQ_awvalid_o                          => open,
    CalCoefQ_awready_i                          => '0',
    CalCoefQ_awaddr_o                           => open,
    CalCoefQ_awprot_o                           => open,
    CalCoefQ_wvalid_o                           => open,
    CalCoefQ_wready_i                           => '0',
    CalCoefQ_wdata_o                            => open,
    CalCoefQ_wstrb_o                            => open,
    CalCoefQ_bvalid_i                           => '0',
    CalCoefQ_bready_o                           => open,
    CalCoefQ_bresp_i                            => "00",
    CalCoefQ_arvalid_o                          => open,
    CalCoefQ_arready_i                          => '0',
    CalCoefQ_araddr_o                           => open,
    CalCoefQ_arprot_o                           => open,
    CalCoefQ_rvalid_i                           => '0',
    CalCoefQ_rready_o                           => open,

    CalCoefQ_rdata_i                            => x"00000000",
    CalCoefQ_rresp_i                            => "00"
  );


end architecture dbe_subband_generator_demo_1_0_arch;

