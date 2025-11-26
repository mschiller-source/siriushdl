--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  math_casper_wb_fft_dbe_axi_2_0
-- Created by: Matthew Schiller
-- Created on: Jan 6, 2025
-- Description: Converts the DBE Axi "message" format to the FFT format using TUSER
-- Generates a sample counter in Tuser as required by the math_casper_wb_fft_axi_1_0 block
-- Converts back from the Tuser format to the AXI message format.
-- Assumption: AXI Message length is already the FFT size! (eg via dbe_message_resize_1_0  inside the dbe_input_processor_1_0, or via the overlap buffer)


--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use ieee.math_real.all;
use work.math_casper_wb_fft_dbe_axi_error_consts_pkg_2_0.all; 
use siriushdl.dbe_subband_generator_pkg_1_0.all;

entity math_casper_wb_fft_dbe_axi_2_0 is
  Generic
  (
    g_do_fft                    : boolean := true;  --set to false to execute an IFFT
    g_do_dif                    : boolean := true;  --WHen True = do Decimation in Frequency, when False = Do Decimation in Time.
    g_input_has_tstart          : boolean := false;
    g_bitrevoutput              : boolean := true;  -- set to true to apply bit-revorder on output
    g_use_fftshift              : boolean := false; -- when true outputs will be equivalent to matlab fftshift(fft())
    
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
    
    g_data_almost_full_thresh   : integer := 768 -- 1.5*g_fftsize (while g_data_buff_size=2xg_fft_size) is probably the safest, but again in many use cases a much smaller bufer is possible.

                                              
    
  );
  Port
  (

    
    i_aximm_clk                 : in    std_logic;
    i_aximm_reset               : in    std_logic; -- positive asserted reset!    
    o_fft_errors_axi_clk        : out   std_logic_vector(31 downto 0);
    o_fft_overflow_aximm        : out   std_logic_vector(31 downto 0);
    i_in_clk                    : in std_logic;
    i_in_reset                  : in std_logic;
    
    -- This will generally come from a register upstream

    i_fft_axis_in               : in t_axi_s_c_to_w;  -- axis worker in from the DBE input processor TUSER is NOT forwarded.
    o_fft_axis_in               : out t_axi_s_w_to_c; -- Tready out to DBE input processor
    



    o_fft_axis_out              : out t_axi_s_c_to_w;
    i_fft_axis_out              : in t_axi_s_w_to_c;

    o_live_overflow_flag        : out std_logic;
    o_live_sample_lost          : out std_logic
  );
end math_casper_wb_fft_dbe_axi_2_0;

architecture math_casper_wb_fft_dbe_axi_2_0_arch of math_casper_wb_fft_dbe_axi_2_0 is


  constant c_do_ifftshift : boolean := not(g_do_fft) and g_use_fftshift;
  constant c_do_fftshift  : boolean := g_do_fft and g_use_fftshift;
  signal samp_lost_error : std_logic_vector(31 downto 0);
  signal math_overflow_error : std_logic_vector(31 downto 0);

begin
assert g_do_dif report "math_casper_wb_fft_dbe_axi_2_0: DIT mode not implmeneted" severity FAILURE;
assert g_input_has_tstart report "math_casper_wb_fft_dbe_axi_2_0: Input Must have tstart" severity FAILURE;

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
    g_use_async                      => false,
    g_wb_factor                      => g_wb_factor/2
  )
  port map(
    i_clk                           => i_in_clk,
    i_reset                         => i_in_reset,
    o_samp_lost_error               => samp_lost_error,
    o_math_overflow_error           => math_overflow_error,
    i_in_axi_c_to_w                 => i_fft_axis_in,
    o_in_axi_w_to_c                 => o_fft_axis_in,
    i_out_clk                       => i_in_clk,
    i_out_clk_reset                 => i_in_reset,
    o_out_axi_c_to_w                => o_fft_axis_out,
    i_out_axi_w_to_c                => i_fft_axis_out
  );

live_error_proc : process (i_in_clk)
begin
  if rising_edge(i_in_clk) then
    o_live_sample_lost      <= '0';
    o_live_overflow_flag    <= '0';
    if unsigned(samp_lost_error)>0 then
      o_live_sample_lost    <= '1';
    end if;
    if unsigned(math_overflow_error)>0 then
      o_live_overflow_flag  <= '1';
    end if;
  end if;
end process live_error_proc;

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
      i_clkA_reset           => i_in_reset,
      i_input_pulse_clkA     => err_reg_d1,
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => o_fft_errors_axi_clk(idx)
    );
end generate;

fft_math_error_inclk_cc_gen : for idx in 0 to math_overflow_error'length-1 generate
  signal err_reg    : std_logic;
  signal err_reg_d1 : std_logic;
begin
  buf_inclk_error : process (i_in_clk)
  begin
    if rising_edge(i_in_clk) then
      err_reg     <= math_overflow_error(idx);
      err_reg_d1  <= err_reg;
    end if;
  end process buf_inclk_error;

  inclk_buf_error_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_in_clk,
      i_clkA_reset           => i_in_reset,
      i_input_pulse_clkA     => err_reg_d1,
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => o_fft_overflow_aximm(idx)
    );
end generate;


end architecture math_casper_wb_fft_dbe_axi_2_0_arch;