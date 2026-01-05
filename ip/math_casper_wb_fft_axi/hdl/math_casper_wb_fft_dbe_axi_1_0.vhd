--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_casper_wb_fft_dbe_axi_1_0
-- Created by: Matthew Schiller
-- Created on: Feb 27, 2024
-- Description: 
-- Includes the buffer the SiriusHDL dbe_subband_generator_overlap_buffer_1_0 block to allow for proper FFT framing
-- Accepts input data in DBE JESD format (header, but no footer)
-- Uses an AXI Register to get FFTscale schedule and inserts it into the header (Via the overlap buffer block)
-- Outputs data with NO header or Footer


--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use ieee.math_real.all;
use work.math_casper_wb_fft_dbe_axi_cheby_1_0_consts_pkg.all;
use siriushdl.dbe_subband_generator_pkg_1_0.all;

entity math_casper_wb_fft_dbe_axi_1_0 is
  Generic
  (
    g_do_fft                    : boolean := true;  --set to false to execute an IFFT
    g_do_dif                    : boolean := true;  --WHen True = do Decimation in Frequency, when False = Do Decimation in Time.
    g_input_has_tstart          : boolean := false;
    g_bitrevoutput              : boolean := true;  -- set to true to apply bit-revorder on output
    g_use_fftshift              : boolean := false; -- when true outputs will be equivalent to matlab fftshift(fft())
    --g_use_seperate              : boolean := false;
    --g_input_msb_order           : boolean := true;  -- When true inputs are S0S1S2S3 packed (eg oldest samples is highest bits), when false inputs are S3S2S1S0 packed (latest sample is in highest bit)
    --g_output_msb_order          : boolean := true;  -- When true outputs are S0S1S2S3 packed (eg oldest samples is highest bits), when false inputs are S3S2S1S0 packed (latest sample is in highest bit)
    
    g_wb_factor                 : integer := 16;    -- how many samples arrive in parallel
    g_fft_size                  : integer := 8192;
    g_input_width               : integer := 12;
    g_output_width              : integer := 18;
    --g_guard_w                   : integer range 0 to 32     := 2;
    g_twiddle_width             : integer range 1 to 32     := 18;
    g_stage_dat_w               : integer range 1 to 32     := 18;
    g_do_rounding               : boolean := true;
    g_do_saturation             : boolean := true;

    g_meta_fifo_depth           : integer := 16; -- this should >= the maximum latency/g_fft_size of the fft, typically thats like 4 
    g_data_buffsize             : integer := 1024; -- The FFT can not be stopped, 
                                                         --so it could be necessary to make this as large as the 2x(fft_size/g_wb_factor), 
                                                         -- smaller sizes should work if the down stream logic doesn't routinely use Tready
    
    g_data_almost_full_thresh   : integer := 768; -- 1.5*g_fftsize (while g_data_buff_size=2xg_fft_size) is probably the safest, but again in many use cases a much smaller bufer is possible.
    g_async_fifo                : boolean := true  -- set to false if i_in_clk is connected to the same clock as i_out_clk, otherwise true.

    
  );
  Port
  (
    i_aximm_clk                   : in    std_logic;
    i_aximm_reset                 : in    std_logic; -- positive asserted reset!
    i_aximm_c_to_w                : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
    o_aximm_w_to_c                : out   t_axi_mm_lite32_w_to_c;

    
    
    
    i_in_clk                    : in std_logic;
    i_in_reset                  : in std_logic; -- @suppress "Unused port: i_in_reset is not used in siriushdl.math_casper_wb_fft_dbe_axi_1_0(math_casper_wb_fft_dbe_axi_1_0_arch)"
    
    -- This will generally come from a register upstream

    i_fft_axis_in               : in t_axi_s_c_to_w;  -- axis worker in from the DBE input processor, must have headers, but no footers
    o_fft_axis_in               : out t_axi_s_w_to_c; -- Tready out to DBE input processor
    


    -- Errors on i_in_clk


    i_out_clk                   : in std_logic;
    --i_out_reset                 : in std_logic;
    -- No headers or footers on output!!!!! This is really designed only for NCI processing on DBE
    o_fft_axis_out              : out t_axi_s_c_to_w;
    i_fft_axis_out              : in t_axi_s_w_to_c



  );
end math_casper_wb_fft_dbe_axi_1_0;

architecture math_casper_wb_fft_dbe_axi_1_0_arch of math_casper_wb_fft_dbe_axi_1_0 is
--constant c_tuser_width            : integer := 192+32;
constant c_jesd_in_dlen          : integer := 2*g_wb_factor*(g_input_width);
constant c_jesd_in_tstrb_len     : integer := integer(ceil(real(c_jesd_in_dlen)/8.0));
signal data_to_fft_axis           : t_axi_s_c_to_w(tdata(c_jesd_in_dlen-1 downto 0),tstrb(c_jesd_in_tstrb_len-1 downto 0),tkeep(c_jesd_in_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal data_to_fft_axis_tready    : t_axi_s_w_to_c;
signal scale_sched_aximm          : std_logic_vector(31 downto 0);
--signal scale_sched_inclk          : std_logic_vector(31 downto 0);
--signal scale_sched_inclk_d1       : std_logic_vector(31 downto 0);
--signal scale_sched_inclk_d2       : std_logic_vector(31 downto 0);

signal new_scale_sched_aximm      : std_logic;
--signal inclk_error                : std_logic_vector(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_DATA_FIFO_OVFB_OFFSET downto c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_PREBUF_META_FIFO_OVF_OFFSET);
--signal oclk_error                 : std_logic_vector(c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_META_FIFO_UFB_OFFSET downto c_MATH_CASPER_WB_FFT_DBE_AXI_FFT_ERRORS_FFT_OUT_FIFO_OVFB_OFFSET);
signal fft_errors                 : std_logic_vector(31 downto 0) := (others => '0');
signal fft_overflow_aximm         : std_logic_vector(31 downto 0) := (others => '0');
signal in_reset                   : std_logic;
signal in_reset_p2					      : std_logic;
signal in_reset_p1                : std_logic;
signal out_reset                  : std_logic;
signal out_reset_p1               : std_logic;
signal out_reset_p2               : std_logic;
signal reset_aximm_c_to_w         : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal reset_aximm_w_to_c         : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;


  constant c_do_ifftshift : boolean := not(g_do_fft) and g_use_fftshift;
  constant c_do_fftshift  : boolean := g_do_fft and g_use_fftshift;
  signal samp_lost_error : std_logic_vector(31 downto 0);
  signal math_overflow_error : std_logic_vector(31 downto 0);
  constant c_jesd_out_dlen          : integer := 2*g_wb_factor*(g_output_width);
  constant c_jesd_out_tstrb_len     : integer := integer(ceil(real(c_jesd_out_dlen)/8.0));
  signal fft_axis_out               : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tuser(0 downto 0),tid(0 downto 0),tdest(0 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0));
  
  
  -- AXI Buffer signals
  signal buffer_input               : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tuser(0 downto 0),tid(0 downto 0),tdest(0 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0));
  signal buffer_input_ready         : t_axi_s_w_to_c;

signal stored_tstart     : std_logic := '0';



begin


-- We use the input buffer but hard code it to use the FFTsize and not actually overlap.
  overlap_buffer_inst : entity siriushdl.dbe_subband_generator_overlap_buffer_1_0
    generic map(
      g_check_headers                     => true,
      g_samples_wide                      => g_wb_factor,
      g_bits_per_sample                   => g_input_width,
      g_out_buffsize                      => 32,
      g_circular_buffer_depth_log2        => 12
    )   
    port map(   
      i_aximm_clock                       => i_aximm_clk,
      i_aximm_reset                       => i_aximm_reset,
      i_packet_size                       => to_unsigned(g_fft_size/g_wb_factor,12),
      i_packet_samples_acked              => to_unsigned(g_fft_size/g_wb_factor,12),
      i_first_packet_sample_num           => to_unsigned(0,(64-f_log2_ceil(g_wb_factor))),
      i_scale_schedule                    => scale_sched_aximm(15 downto 0),
      i_new_config                        => new_scale_sched_aximm,
      o_cmd_fifo_err                      => open,
      i_dsp550_clk                        => i_in_clk,
      i_dsp550_reset                      => in_reset,
      i_dsp625_clk                        => i_in_clk,
      i_dsp625_reset                      => in_reset,
      i_inputmessage_axis                 => i_fft_axis_in,
      o_inputmessage_axis_tready          => o_fft_axis_in,
      o_stream_write_error                => open,
      o_of_error                          => open,
      o_header_error                      => open,
      o_buffer_error                      => open,
      o_outmessage_axis                   => data_to_fft_axis,
      i_outmessage_axis_tready            => data_to_fft_axis_tready
    );





assert g_do_dif report "math_casper_wb_fft_dbe_axi_1_0: Does not support dit mode yet" severity Failure;
assert g_input_has_tstart report "math_casper_wb_fft_dbe_axi_1_0: Input MUST have tstart" severity Failure;

math_fft_par_engine_1_0_inst : entity work.math_fft_par_engine_1_0
  generic map(
    g_is_xilinx                      => False,
    g_fftsize                        => f_log2_ceil(g_fft_size),
    g_data_in_width                  => g_input_width,
    g_data_out_width                 => g_output_width,
    g_axibuf_data_buffsize           => g_data_buffsize,
    g_axibuf_meta_buffsize           => g_meta_fifo_depth,
    g_axibuf_data_almost_full_thresh => g_data_almost_full_thresh,
    g_axibuf_meta_almost_full_thresh => g_meta_fifo_depth/2,
    g_axibuf_axi_mode_output         => true,
    g_do_bitrevorder_output          => g_bitrevoutput,
    g_do_fftshift_output             => c_do_fftshift,
    g_do_ifftshift_input             => c_do_ifftshift,
    g_stagein_width                  => (others => g_stage_dat_w),
    g_stageout_width                 => (others => g_stage_dat_w),
    g_twiddle_width                  => (others => g_twiddle_width),
    g_bits_to_round_off              => (others => 0),
    g_use_footer                     => true,
    g_do_ifft                        => not(g_do_fft),
    g_do_rounding                    => g_do_rounding,
    g_do_saturation                  => g_do_saturation,
    g_use_async                      => g_async_fifo,
    g_wb_factor                      => g_wb_factor/2
  )
  port map(
    i_clk                 => i_in_clk,
    i_reset               => in_reset,
    o_samp_lost_error     => samp_lost_error,
    o_math_overflow_error => math_overflow_error,
    i_in_axi_c_to_w       => data_to_fft_axis,
    o_in_axi_w_to_c       => data_to_fft_axis_tready,
    i_out_clk             => i_out_clk,
    i_out_clk_reset       => out_reset,
    o_out_axi_c_to_w      => fft_axis_out,
    i_out_axi_w_to_c      => buffer_input_ready
  );

remove_header_footer : process (i_out_clk)
variable dcount          : integer range 0 to (g_fft_size / g_wb_factor)+2 := 0; 
begin
  if rising_edge(i_out_clk) then
    buffer_input          <= fft_axis_out;
    buffer_input.tvalid   <= fft_axis_out.tvalid and buffer_input_ready.tready;
    if dcount>(g_fft_size / g_wb_factor)
    then
      -- ignore any extra samples after a tlast
      buffer_input.tvalid <= '0';
    end if;
    if fft_axis_out.tlast='1' then
      buffer_input.tvalid <= '0';
    end if;
    if fft_axis_out.tvalid='1' and buffer_input_ready.tready='1' then
      dcount              := dcount + 1;
    end if;
    if fft_axis_out.tstart='1' and fft_axis_out.tvalid='1' and buffer_input_ready.tready='1' then
      buffer_input.tvalid <= '0';
      dcount              := 0; 
      stored_tstart       <= '1';
    end if;
    if stored_tstart='1' and fft_axis_out.tvalid='1' and buffer_input_ready.tready='1' then
      buffer_input.tstart <= '1';
      stored_tstart       <= '0';
    else
      buffer_input.tstart <= '0';
    end if;
    if dcount=(g_fft_size / g_wb_factor) then
      buffer_input.tlast  <= '1';
    else
      buffer_input.tlast  <= '0';
    end if;
  end if;
end process remove_header_footer;
    



-- AXI Buffer instantiation
output_axis_buffer : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => 32,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => 8,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => false,
    g_axi_mode_output         => true,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => (g_fft_size / g_wb_factor),
    g_use_meta_fifo           => false,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk               => i_out_clk,
    i_axis_wreset             => out_reset,
    i_w00_axis                => buffer_input,
    o_w00_axis                => buffer_input_ready,
    o_meta_fifo_ovf           => open,
    o_data_fifo_ovf           => open,
    i_axis_cclk               => i_out_clk,
    i_axis_creset             => out_reset,
    o_c00_axis                => o_fft_axis_out,
    i_c00_axis                => i_fft_axis_out,
    o_out_fifo_ovf            => open,
    o_data_fifo_uf            => open,
    o_meta_fifo_uf            => open,
    i_read_packet             => '1'
  );



reset_pipe_inclk_proc : process (i_in_clk)
begin
   if rising_edge(i_in_clk) then
      in_reset_p1 <= in_reset_p2;
      in_reset    <= in_reset_p1;
   end if;
end process reset_pipe_inclk_proc;
reset_pipe_outclk_proc : process (i_out_clk)
begin
   if rising_edge(i_out_clk) then
      out_reset_p1  <= out_reset_p2;
      out_reset     <= out_reset_p1;
   end if;
end process reset_pipe_outclk_proc;
  
reset_gen : entity siriushdl.aximm_reset_1_0
  generic map(
    g_pipereset => (0=> 4, 1=>4, others => 0),
    g_num_reset_outputs => 2
  )
  port map(
    i_aximm_clk    => i_aximm_clk,
    i_aximm_reset  => i_aximm_reset,
    i_aximm_c_to_w => reset_aximm_c_to_w,
    o_aximm_w_to_c => reset_aximm_w_to_c,
    i_reset_clk(0) => i_in_clk,
    i_reset_clk(1) => i_out_clk,
    o_reset(0)     => in_reset_p2,
    o_reset(1)     => out_reset_p2
  );
axi_mm_interface_inst : entity work.math_casper_wb_fft_dbe_axi_cheby_1_0
  port map(
    aclk                                => i_aximm_clk,
    areset_n                            => not(i_aximm_reset),
    awvalid                             => i_aximm_c_to_w.awvalid,
    awready                             => o_aximm_w_to_c.awready,
    awaddr                              => std_logic_vector(i_aximm_c_to_w.awaddr(4 downto 2)),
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
    araddr                              => std_logic_vector(i_aximm_c_to_w.araddr(4 downto 2)),
    arprot                              => i_aximm_c_to_w.arprot,
    rvalid                              => o_aximm_w_to_c.rvalid,
    rready                              => i_aximm_c_to_w.rready,
    rdata                               => o_aximm_w_to_c.rdata,
    rresp                               => o_aximm_w_to_c.rresp,
    FFTReset_awvalid_o                  => reset_aximm_c_to_w.awvalid,
    FFTReset_awready_i                  => reset_aximm_w_to_c.awready,
    unsigned(FFTReset_awaddr_o)         => reset_aximm_c_to_w.awaddr(2 downto 2),
    FFTReset_awprot_o                   => reset_aximm_c_to_w.awprot,
    FFTReset_wvalid_o                   => reset_aximm_c_to_w.wvalid,
    FFTReset_wready_i                   => reset_aximm_w_to_c.wready,
    FFTReset_wdata_o                    => reset_aximm_c_to_w.wdata,
    FFTReset_wstrb_o                    => reset_aximm_c_to_w.wstrb,
    FFTReset_bvalid_i                   => reset_aximm_w_to_c.bvalid,
    FFTReset_bready_o                   => reset_aximm_c_to_w.bready,
    FFTReset_bresp_i                    => reset_aximm_w_to_c.bresp,
    FFTReset_arvalid_o                  => reset_aximm_c_to_w.arvalid,
    FFTReset_arready_i                  => reset_aximm_w_to_c.arready,
    unsigned(FFTReset_araddr_o)         => reset_aximm_c_to_w.araddr(2 downto 2),
    FFTReset_arprot_o                   => reset_aximm_c_to_w.arprot,
    FFTReset_rvalid_i                   => reset_aximm_w_to_c.rvalid,
    FFTReset_rready_o                   => reset_aximm_c_to_w.rready,
    FFTReset_rdata_i                    => reset_aximm_w_to_c.rdata,
    FFTReset_rresp_i                    => reset_aximm_w_to_c.rresp,
    ScaleSched_o                        => scale_sched_aximm,
    ScaleSched_wr_o                     => new_scale_sched_aximm,
    fft_overflow_i                      => fft_overflow_aximm,
    fft_errors_i                        => fft_errors
  );

fft_error_inclk_cc_gen : for idx in 0 to samp_lost_error'length-1 generate
  signal err_reg    : std_logic;
  signal err_reg_d1 : std_logic;
begin
  buf_inclk_error : process (i_in_clk)
  begin
    if rising_edge(i_in_clk) then
      err_reg     <= samp_lost_error(idx);
      err_reg_d1  <= err_reg;
    end if;
  end process buf_inclk_error;

  inclk_buf_error_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_in_clk,
      i_clkA_reset           => in_reset,
      i_input_pulse_clkA     => err_reg_d1,
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => fft_errors(idx)
    );
end generate;


fft_ov_cc_gen : for idx in 0 to math_overflow_error'length-1 generate
  signal overflow_temp  : std_logic;
  signal overflow_temp_d1 : std_logic;
  signal overflow_in_temp_d1 : std_logic;
  signal overflow_in_temp_d2 : std_logic;
  signal cc_ready       : std_logic; 
begin
  prep_error_proc : process (i_in_clk)
  begin
    if rising_edge(i_in_clk) then
      overflow_in_temp_d1         <= math_overflow_error(idx);
      overflow_in_temp_d2         <= overflow_in_temp_d1;
      if cc_ready='1' then 
        overflow_temp             <= overflow_in_temp_d2;
      else
        overflow_temp             <= '0';
      end if;
      overflow_temp_d1            <= overflow_temp;
    end if;
  end process prep_error_proc;


  --overflow_temp <= fft_overflow_in_clk(idx) when cc_ready='1' else '0'; -- we might miss some overflows, but we won't error and should catch the first overflow.
  fft_ov_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_in_clk,
      i_clkA_reset           => in_reset,
      i_input_pulse_clkA     => overflow_temp_d1,
      o_ready_for_pulse_clkA => cc_ready,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => fft_overflow_aximm(idx)
    );
end generate;




end architecture math_casper_wb_fft_dbe_axi_1_0_arch;