-- vsg_off
--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_fft_par_engine_1_0 (Submodule of math_fft_wb)
-- Created by: Matthew Schiller
-- Created on: October 29, 2025
-- Description: 


--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.math_fft_pkg_1_0.all;
use siriushdl.dbe_subband_generator_pkg_1_0.all;

entity math_fft_par_engine_1_0 is
  generic (
    g_is_xilinx               : boolean := False;  -- When true= a Xilinx (versal) is targeted, when false = an Intel AgileX is targeted
    g_fftsize                 : integer := 14;    -- Max FFT size implemented at this stage
    g_data_in_width           : integer := 12;
    g_data_out_width          : integer := 18;
    

    -- axi buffer output settings
    g_axibuf_data_buffsize           : natural := 64;
    g_axibuf_meta_buffsize           : natural := 32;
    g_axibuf_data_almost_full_thresh : natural := 16;    -- setting this below 8 could cause problems depending on your clock rates and input/output data patterns
    g_axibuf_meta_almost_full_thresh : natural := 16;    -- setting this below 8 could cause problems depending on your clock rates and input/output data patterns

    g_axibuf_axi_mode_output         : boolean := true; -- When false the input Tready act list a wait signal and the down stream host is assumed to accept N extra valids after tready.name, otherwise a skid buffer is used.



    g_do_bitrevorder_output   : boolean := true;   -- WHen true data will output in groups of g_wb_factor*2, eg if g_wb_factor=4; clk0 will be 0,1,2,3,4,5,6,8; clk1 will be freq cell, 8,9,10,11,12,13,14,15 etc.
    g_do_fftshift_output      : boolean := true;   -- When true FFTshift will occur to put DC in the center cell instead of the first cell.
    g_do_ifftshift_input      : boolean := false;   -- when true AND g_do_ifft is true, freq cells will be fftshifted on the input.


    g_stagein_width           : integer_array(g_fftsize downto 0) := (others => 18);
    g_stageout_width          : integer_array(g_fftsize downto 0) := (others => 18);
    g_twiddle_width           : integer_array(g_fftsize downto 0) := (others => 18);
    g_bits_to_round_off       : integer_array(g_fftsize downto 0) := (others => 0);
    g_use_footer              : boolean := false;
    g_do_ifft                 : boolean := false;
    g_do_rounding             : boolean := True;
    g_do_saturation           : boolean := True;
    g_use_async               : boolean := false;
    g_wb_factor               : integer := 16      -- Number of parallel butterflies/inputs, must be power of 2 eg 1,2,4,8,16,32.
  );
  port (
    i_clk                     : in  std_logic;
    i_reset                   : in  std_logic;

    o_samp_lost_error         : out std_logic_vector(31 downto 0);
    o_math_overflow_error     : out std_logic_vector(31 downto 0);
    


    -- data order is always
    -- S0 (oldest sample) in least signicant word
    -- and newest samples in most significant word
    -- Mid-way through the bus the data is assumed to shift to "half" way through the previous stage

    i_in_axi_c_to_w           : in t_axi_s_c_to_w(tdata((g_data_in_width*g_wb_factor*4)-1 downto 0),tuser(0 downto 0),tid(0 downto 0),tdest(0 downto 0),tstrb(integer(ceil(real(g_data_in_width*g_wb_factor*4)/8.0))-1 downto 0),tkeep(integer(ceil(real(g_data_in_width*g_wb_factor*4)/8.0))-1 downto 0));
    o_in_axi_w_to_c           : out t_axi_s_w_to_c;


    i_out_clk                 : in std_logic; -- can be the same as i_clk, when g_use_async=false;
    i_out_clk_reset           : in std_logic;
    o_out_axi_c_to_w          : out t_axi_s_c_to_w(tdata((g_data_out_width*g_wb_factor*4)-1 downto 0),tuser(0 downto 0),tid(0 downto 0),tdest(0 downto 0),tstrb(integer(ceil(real(g_data_out_width*g_wb_factor*4)/8.0))-1 downto 0),tkeep(integer(ceil(real(g_data_out_width*g_wb_factor*4)/8.0))-1 downto 0));
    i_out_axi_w_to_c          : in t_axi_s_w_to_c
  );
end entity math_fft_par_engine_1_0;


architecture math_fft_par_engine_1_0_arch of math_fft_par_engine_1_0 is

constant c_max_datawidth  : integer   := maximum(g_data_in_width,maximum(g_data_out_width,maximum(maxintarray(g_stagein_width),maxintarray(g_stageout_width))));

signal tready_int         : t_axi_s_w_to_c;
signal stageA_real        : signed_array(g_wb_factor-1 downto 0)(c_max_datawidth-1 downto 0);
signal stageA_imag        : signed_array(g_wb_factor-1 downto 0)(c_max_datawidth-1 downto 0);
signal stageB_real        : signed_array(g_wb_factor-1 downto 0)(c_max_datawidth-1 downto 0);
signal stageB_imag        : signed_array(g_wb_factor-1 downto 0)(c_max_datawidth-1 downto 0);

signal stage_valid        : std_logic;
signal stage_start        : std_logic;
signal stage_last         : std_logic;
signal scale_enV          : unsigned(15 downto 0);

signal sample_loss        : std_logic_vector(g_fftsize+1 downto 0) := (others => '0');
signal math_overflow      : std_logic_vector(g_fftsize+1 downto 0) := (others => '0');


signal terminal_I_in            : signed_array(2*g_wb_factor-1 downto 0)(c_max_datawidth-1 downto 0);
signal terminal_Q_in            : signed_array(2*g_wb_factor-1 downto 0)(c_max_datawidth-1 downto 0);
signal terminal_datain_valid    : std_logic;
signal terminal_pipe_in         : std_logic_vector(1 downto 0);
signal terminal_pipe_out        : std_logic_vector(1 downto 0);

signal hdr_fifo_wren            : std_logic;
signal hdr_fifo_rden            : std_logic;
signal hdr_rdata                : std_logic_vector(c_dbe_subg_header_width-1 downto 0);
signal hdr_rvalid               : std_logic;
signal hdr_fifo_empty           : std_logic;

signal ftr_fifo_wren            : std_logic;
signal ftr_fifo_rden            : std_logic;
signal ftr_rdata                : std_logic_vector(c_dbe_subg_footer_width-1 downto 0);
signal ftr_rvalid               : std_logic;
signal ftr_fifo_empty           : std_logic;


constant c_dataoutsize_iq       : integer := 2*g_data_out_width;
signal terminal_I_out           : signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
signal terminal_Q_out           : signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
signal terminal_out_valid       : std_logic;

signal datafifo_wr_data         : std_logic_vector(4*g_wb_factor*g_data_out_width+1 downto 0);
signal data_fifo_rden           : std_logic;
signal data_fifo_rdata          : std_logic_vector(4*g_wb_factor*g_data_out_width+1 downto 0);
signal data_fifo_rvalid         : std_logic;
signal data_fifo_empty          : std_logic;


type t_header_state is (gen_header,gen_data,gen_footer);
signal header_state             : t_header_state;
signal footer_data              : std_logic_vector(c_dbe_subg_footer_width-1 downto 0);

constant c_axidata_widthout     : integer := g_data_out_width*g_wb_factor*4;
constant c_axistrb_widthout     : integer := integer(ceil(real(c_axidata_widthout)/8.0));
signal axi_to_buf               : t_axi_s_c_to_w( tdata(c_axidata_widthout-1 downto 0),
                                                  tuser(0 downto 0),
                                                  tid(0 downto 0),
                                                  tdest(0 downto 0),
                                                  tstrb(c_axistrb_widthout-1 downto 0),
                                                  tkeep(c_axistrb_widthout-1 downto 0));
signal data_fifo_pipe_in        : std_logic_vector(1 downto 0);
signal data_fifo_pipe_out       : std_logic_vector(1 downto 0);
alias send_header               : std_logic is data_fifo_pipe_out(0);
alias send_footer               : std_logic is data_fifo_pipe_out(1);
alias send_header_to_fifo       : std_logic is data_fifo_pipe_in(0);
alias send_footer_to_fifo       : std_logic is data_fifo_pipe_in(1);

constant c_data_fifo_size       : integer := 64;
signal data_fifo_count          : unsigned(f_log2_ceil(c_data_fifo_size) downto 0);
signal data_fifo_rden_d1        : std_logic;
signal data_fifo_rden_d2        : std_logic;
signal tready_from_buf          : t_axi_s_w_to_c;
signal fifo_overflow            : std_logic_vector(2 downto 0);
signal axis_buf_err             : std_logic_vector(2 downto 0);


signal terminal_scale_schedule  : std_logic_vector(f_log2_ceil(g_wb_factor*2)-1 downto 0);

signal data_from_bitrevramI     : signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
signal data_from_bitrevramQ     : signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
signal data_from_bitrevram_valid: std_logic;
signal data_from_bitrevram_start: std_logic;
signal data_from_bitrevram_last: std_logic;

signal fftshiftI                : signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
signal fftshiftQ                : signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
signal fftshift_valid           : std_logic;
signal fftshift_start           : std_logic;
signal fftshift_last            : std_logic;

signal reorderI                 : signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
signal reorderQ                 : signed_array(2*g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
signal reorder_valid            : std_logic;
signal reorder_start            : std_logic;
signal reorder_last             : std_logic;

constant c_par_parallel_datawidth_log2 : integer := f_log2_ceil(g_wb_factor)+1;

signal par_dbg_stageI           : signed_tensor(c_par_parallel_datawidth_log2 downto 0)((2**c_par_parallel_datawidth_log2)-1 downto 0)(c_max_datawidth-1 downto 0); -- @suppress "Signal par_dbg_stageI is never read"
signal par_dbg_stageQ           : signed_tensor(c_par_parallel_datawidth_log2 downto 0)((2**c_par_parallel_datawidth_log2)-1 downto 0)(c_max_datawidth-1 downto 0); -- @suppress "Signal par_dbg_stageQ is never read"
signal par_dbe_stage_data_valid : std_logic_vector(c_par_parallel_datawidth_log2 downto 0); -- @suppress "Signal par_dbe_stage_data_valid is never read"
signal par_dbg_stage_start      : std_logic_vector(c_par_parallel_datawidth_log2 downto 0); -- @suppress "Signal par_dbg_stage_start is never read"
signal par_dbg_stage_last       : std_logic_vector(c_par_parallel_datawidth_log2 downto 0); -- @suppress "Signal par_dbg_stage_last is never read"
signal toggle_abcd_out_dbg      : integer range 0 to 3; -- @suppress "Signal toggle_abcd_out_dbg is never read"
signal toggle_abcd_dbg          : integer range 0 to 3; -- @suppress "Signal toggle_abcd_dbg is never read"
signal reorder_fifo_err         : std_logic_vector(4 downto 0);
signal axis_buf_err_cclk        : std_logic_vector(1 downto 0);
begin
  assert c_axidata_widthout>c_dbe_subg_header_width report "data Must be longer than the header width" severity failure;

o_in_axi_w_to_c <= tready_int;
math_fft_pipe_1_0_inst : entity work.math_fft_pipe_1_0
  generic map(
    g_is_xilinx          => g_is_xilinx,
    g_fftsize            => g_fftsize,
    g_data_in_width      => g_data_in_width,
    g_data_max_width     => c_max_datawidth,
    g_do_ifftshift_input => g_do_ifftshift_input,
    g_stagein_width      => g_stagein_width,
    g_stageout_width     => g_stageout_width,
    g_twiddle_width      => g_twiddle_width,
    g_bits_to_round_off  => g_bits_to_round_off,
    g_use_footer         => g_use_footer,
    g_do_ifft            => g_do_ifft,
    g_do_rounding        => g_do_rounding,
    g_do_saturation      => g_do_saturation,
    g_wb_factor          => g_wb_factor
  )
  port map(
    i_clk              => i_clk,
    i_reset            => i_reset,
    i_in_axi_c_to_w    => i_in_axi_c_to_w,
    o_in_axi_w_to_c    => tready_int,
    o_stage_dataA_real => stageA_real,
    o_stage_dataA_imag => stageA_imag,
    o_stage_dataB_real => stageB_real,
    o_stage_dataB_imag => stageB_imag,
    o_stage_start      => stage_start,
    o_stage_last       => stage_last,
    o_stage_valid      => stage_valid,
    o_scale_sched      => scale_enV,
    o_sample_loss      => sample_loss(g_fftsize+1 downto f_log2_ceil(g_wb_factor*2)),
    o_math_overflow    => math_overflow(g_fftsize+1 downto f_log2_ceil(g_wb_factor*2))
  );


  
-- Data from the pipe stage Should always be in pairs at this point:
-- eg:
-- ya should be samples 0 and 1
-- yb should be samples 2 and 3

-- The good news is there should never be a break between samples 0 and 1 (or 2 and 3 on yb)
-- But the next block wants that data to be presented like this:
-- xa = 0 2
-- xb = 1 3

-- To accomplish that we need to capture the data in the first cycle and then do a mini butterfly like swap on the channels.

par_demux_proc : process(i_clk)

-- The A samples will be generated first on the output
variable terminal_Ia        : signed_array(4*g_wb_factor-1 downto 0)(c_max_datawidth-1 downto 0);
variable terminal_Qa        : signed_array(4*g_wb_factor-1 downto 0)(c_max_datawidth-1 downto 0);
-- The B samples will be generated second on the output.
variable terminal_Ib        : signed_array(4*g_wb_factor-1 downto 0)(c_max_datawidth-1 downto 0);
variable terminal_Qb        : signed_array(4*g_wb_factor-1 downto 0)(c_max_datawidth-1 downto 0);
variable terminal_valida    : std_logic_vector(3 downto 0);
variable terminal_validb    : std_logic_vector(3 downto 0);
variable terminal_starta    : std_logic_vector(3 downto 0);
variable terminal_lastb     : std_logic_vector(3 downto 0);
variable toggle_abcd        : integer range 0 to 3;
variable toggle_abcd_out    : integer range 0 to 3;
variable scale_sched_latch  : std_logic_vector(terminal_scale_schedule'length-1 downto 0);

begin
  if rising_edge(i_clk) then


    toggle_abcd_dbg         <= toggle_abcd;
    if stage_valid='1' then
      if stage_start='1' then
        scale_sched_latch           := std_logic_vector(scale_enV(f_log2_ceil(g_wb_factor*2)-1 downto 0));
      end if;
      terminal_valida(toggle_abcd)  := '1';
      terminal_validb(toggle_abcd)  := '1';
      terminal_starta(toggle_abcd)  := stage_start;
      terminal_lastb(toggle_abcd)   := stage_last;
      for pidx in 0 to g_wb_factor-1 loop
        terminal_Ia(pidx+toggle_abcd*g_wb_factor)   := stageA_real(pidx);
        terminal_Ib(pidx+toggle_abcd*g_wb_factor)   := stageB_real(pidx);
        terminal_Qa(pidx+toggle_abcd*g_wb_factor)   := stageA_imag(pidx);
        terminal_Qb(pidx+toggle_abcd*g_wb_factor)   := stageB_imag(pidx);
      end loop;
      if toggle_abcd=3 then
        toggle_abcd := 0;
      else 
        toggle_abcd := toggle_abcd + 1;
      end if;
    end if;
    terminal_datain_valid       <= '0';
    toggle_abcd_out_dbg         <= toggle_abcd_out;
    case toggle_abcd_out is 
      when 0 =>
        if terminal_valida(1 downto 0)="11" then -- input data is ready!
          terminal_I_in         <= terminal_Ia(2*g_wb_factor-1 downto 0);
          terminal_Q_in         <= terminal_Qa(2*g_wb_factor-1 downto 0);
          terminal_datain_valid <= '1';
          terminal_pipe_in      <= '0' & (terminal_starta(1) or terminal_starta(0));
          terminal_valida(1 downto 0) := "00";
          toggle_abcd_out       := toggle_abcd_out + 1;
          if terminal_starta(1) or terminal_starta(0) then
            terminal_scale_schedule <= scale_sched_latch;
          end if;
        end if;
      when 1 =>
        if terminal_validb(1 downto 0)="11" then 
          terminal_I_in         <= terminal_Ib(2*g_wb_factor-1 downto 0);
          terminal_Q_in         <= terminal_Qb(2*g_wb_factor-1 downto 0);
          terminal_datain_valid <= '1';
          terminal_pipe_in      <= (terminal_lastb(1) or terminal_lastb(0)) & '0';
          terminal_validb(1 downto 0) := "00";
          toggle_abcd_out       := toggle_abcd_out + 1;
        end if;
      when 2 =>
        if terminal_valida(3 downto 2)="11" then -- input data is ready!
          terminal_I_in         <= terminal_Ia(4*g_wb_factor-1 downto 2*g_wb_factor);
          terminal_Q_in         <= terminal_Qa(4*g_wb_factor-1 downto 2*g_wb_factor);
          terminal_datain_valid <= '1';
          terminal_pipe_in      <= '0' & (terminal_starta(3) or terminal_starta(2));
          terminal_valida(3 downto 2) := "00";
          toggle_abcd_out       := toggle_abcd_out + 1;
          if terminal_starta(1) or terminal_starta(0) then
            terminal_scale_schedule <= scale_sched_latch;
          end if;
        end if;
      when 3 =>
        if terminal_validb(3 downto 2)="11" then -- input data is ready!
          terminal_I_in         <= terminal_Ib(4*g_wb_factor-1 downto 2*g_wb_factor);
          terminal_Q_in         <= terminal_Qb(4*g_wb_factor-1 downto 2*g_wb_factor);
          terminal_datain_valid <= '1';
          terminal_pipe_in      <= (terminal_lastb(3) or terminal_lastb(2)) & '0';
          terminal_validb(3 downto 2) := "00";
          toggle_abcd_out       := 0;
        end if;
    end case;
    if i_reset='1' then
      terminal_valida     := (others => '0');
      terminal_validb     := (others => '0');
      toggle_abcd_out     := 0;
      toggle_abcd         := 0;
    end if;
    
  end if;
end process par_demux_proc;


--terminal_datain_valid   <= stage_valid(f_log2_ceil(g_wb_factor*2));
--terminal_pipe_in        <= stage_last(f_log2_ceil(g_wb_factor*2)) & stage_start(f_log2_ceil(g_wb_factor*2));

--term_iq_gen : for pidx in 0 to g_wb_factor-1 generate
--begin
--    terminal_I_in(pidx)             <= stageA_real(f_log2_ceil(g_wb_factor*2))(pidx);
--    terminal_Q_in(pidx)             <= stageA_imag(f_log2_ceil(g_wb_factor*2))(pidx);
--    terminal_I_in(pidx+g_wb_factor) <= stageB_real(f_log2_ceil(g_wb_factor*2))(pidx);
--    terminal_Q_in(pidx+g_wb_factor) <= stageB_imag(f_log2_ceil(g_wb_factor*2))(pidx);
--end generate term_iq_gen;


terminal_stage : entity work.math_fft_par_stage_1_0
  generic map(
    g_is_xilinx               => g_is_xilinx,
    g_parallel_datawidth_log2 => c_par_parallel_datawidth_log2,
    g_data_width              => c_max_datawidth,
    g_output_width            => g_data_out_width,
    g_max_datawidth           => c_max_datawidth,
    g_stagein_width           => g_stagein_width(f_log2_ceil(g_wb_factor*2) downto 0),
    g_stageout_width          => g_stageout_width(f_log2_ceil(g_wb_factor*2) downto 0),
    g_twiddle_width           => g_twiddle_width(f_log2_ceil(g_wb_factor*2) downto 0),
    g_bits_to_round_off       => g_bits_to_round_off(f_log2_ceil(g_wb_factor*2) downto 0),
    g_do_rounding             => g_do_rounding,
    g_do_saturation           => g_do_saturation,
    g_pipe_width              => terminal_pipe_in'length,
    g_do_ifft                 => g_do_ifft,
    g_do_dif                  => true
  )
  port map(
    i_clk                     => i_clk,
    i_reset                   => i_reset,
    i_data_real               => terminal_I_in,
    i_data_imag               => terminal_Q_in,
    i_data_valid              => terminal_datain_valid,
    i_pipe                    => terminal_pipe_in,
    i_scale_schedule          => terminal_scale_schedule,
    o_dbg_stageI              => par_dbg_stageI,
    o_dbg_stageQ              => par_dbg_stageQ,
    o_dbe_stage_data_valid    => par_dbe_stage_data_valid,
    o_dbg_stage_start         => par_dbg_stage_start,
    o_dbg_stage_last          => par_dbg_stage_last,
    o_data_real               => terminal_I_out,
    o_data_imag               => terminal_Q_out,
    o_data_valid              => terminal_out_valid,
    o_pipe                    => terminal_pipe_out,
    o_saturated               => math_overflow(f_log2_ceil(g_wb_factor*2) downto 0) 
  );
sample_loss(f_log2_ceil(g_wb_factor*2)-1 downto 0) <= (others => '0');

bitrevorder_gen : if g_do_bitrevorder_output generate
begin

  math_fft_bitrevorder_1_0_inst : entity work.math_fft_bitrevorder_1_0
    generic map(
      g_fftsize        => g_fftsize,
      g_wb_factor      => g_wb_factor,
      g_data_out_width => g_data_out_width
    )
    port map(
      i_clk          => i_clk,
      i_reset        => i_reset,
      i_datainI      => terminal_I_out,
      i_datainQ      => terminal_Q_out,
      i_datain_valid => terminal_out_valid,
      i_datain_start => terminal_pipe_out(0),
      i_datain_last  => terminal_pipe_out(1),
      o_dataI        => data_from_bitrevramI,
      o_dataQ        => data_from_bitrevramQ,
      o_data_valid   => data_from_bitrevram_valid,
      o_data_start   => data_from_bitrevram_start,
      o_data_last    => data_from_bitrevram_last
    );
  


else generate
begin
  data_from_bitrevramI      <= terminal_I_out;
  data_from_bitrevramQ      <= terminal_Q_out;
  data_from_bitrevram_valid <= terminal_out_valid;
  data_from_bitrevram_start <= terminal_pipe_out(0);
  data_from_bitrevram_last  <= terminal_pipe_out(1);
end generate bitrevorder_gen;





fftshift_gen : if g_do_fftshift_output and g_do_ifft=FALSE generate
begin
  assert g_do_bitrevorder_output report "Can only fftshift when in normal order!" severity failure;
  -- FFTshifting is trivial as long as the g_wb_factor>1 (so there is at least two busses after the terminal stage)
  -- Basically we just need to swap the upper and lower half of channels
  fftshift_valid    <= data_from_bitrevram_valid;
  fftshift_start    <= data_from_bitrevram_start;
  fftshift_last     <= data_from_bitrevram_last;
  fftshift_lgen : for pidx in  0 to (g_wb_factor*2-1) generate
  begin
    fftshiftI(pidx) <= data_from_bitrevramI(fft_shift(pidx,f_log2_ceil(g_wb_factor*2)));
    fftshiftQ(pidx) <= data_from_bitrevramQ(fft_shift(pidx,f_log2_ceil(g_wb_factor*2)));
  end generate fftshift_lgen;
else generate
begin
  fftshift_valid    <= data_from_bitrevram_valid;
  fftshift_start    <= data_from_bitrevram_start;
  fftshift_last     <= data_from_bitrevram_last;
  fftshiftI         <= data_from_bitrevramI;
  fftshiftQ         <= data_from_bitrevramQ;
end generate fftshift_gen;

--If we are bitrevordering, we also want to reorder the data so that cells close in frequency are close in time.
reorder_gen : if g_do_bitrevorder_output generate
begin
  math_fft_output_reorder_1_0_inst : entity work.math_fft_output_reorder_1_0
    generic map(
      g_fftsize             => g_fftsize,
      g_output_width        => g_data_out_width,
      g_wb_factor           => 2*g_wb_factor
    )
    port map(
      i_in_clk        => i_clk,
      i_in_reset      => i_reset,
      i_datainI       => fftshiftI,
      i_datainQ       => fftshiftQ,
      i_datain_en     => fftshift_valid,
      i_datain_start  => fftshift_start,
      i_datain_last   => fftshift_last,
      o_dataI         => reorderI,
      o_dataQ         => reorderQ,
      o_data_en       => reorder_valid,
      o_data_start    => reorder_start,
      o_data_last     => reorder_last,
      o_fifo_error    => reorder_fifo_err
    );
else generate
begin
    reorderI      <= fftshiftI;
    reorderQ      <= fftshiftQ;
    reorder_valid <= fftshift_valid;
    reorder_start <= fftshift_start;
    reorder_last  <= fftshift_last;
    reorder_fifo_err <= (others => '0');
end generate reorder_gen;




hdr_fifo_wren <= i_in_axi_c_to_w.tstart and i_in_axi_c_to_w.tvalid and tready_int.tready;
header_fifo : entity work.fifo_sync_1_0
  generic map(
    g_data_width             => c_dbe_subg_header_width,
    g_pipe_width             => 1,
    g_size                   => 16,
    g_show_ahead             => false,
    g_almost_empty_threshold => 2,
    g_almost_full_threshold  => 2
  )
  port map(
    i_clk            => i_clk,
    i_reset          => i_reset,
    i_wr_data        => i_in_axi_c_to_w.tdata(c_dbe_subg_header_width-1 downto 0),
    i_wren           => hdr_fifo_wren,
    i_rden           => hdr_fifo_rden,
    i_rd_pipe        => "0",
    o_rd_data        => hdr_rdata,
    o_rddata_valid   => hdr_rvalid,
    o_rd_pipe        => open,
    o_empty          => hdr_fifo_empty,
    o_full           => open,
    o_almost_empty   => open,
    o_almost_full    => open,
    o_count          => open,
    o_fifo_overflow  => fifo_overflow(0),
    o_fifo_underflow => open
  );
gen_footer_fifo : if g_use_footer generate
  ftr_fifo_wren <= i_in_axi_c_to_w.tlast and i_in_axi_c_to_w.tvalid and tready_int.tready;
  footer_fifo : entity work.fifo_sync_1_0
    generic map(
      g_data_width             => c_dbe_subg_footer_width,
      g_pipe_width             => 1,
      g_size                   => 16,
      g_show_ahead             => false,
      g_almost_empty_threshold => 2,
      g_almost_full_threshold  => 2
    )
    port map(
      i_clk            => i_clk,
      i_reset          => i_reset,
      i_wr_data        => i_in_axi_c_to_w.tdata(c_dbe_subg_footer_width-1 downto 0),
      i_wren           => ftr_fifo_wren,
      i_rden           => ftr_fifo_rden,
      i_rd_pipe        => "0",
      o_rd_data        => ftr_rdata,
      o_rddata_valid   => ftr_rvalid,
      o_rd_pipe        => open,
      o_empty          => ftr_fifo_empty,
      o_full           => open,
      o_almost_empty   => open,
      o_almost_full    => open,
      o_count          => open,
      o_fifo_overflow  => fifo_overflow(1),
      o_fifo_underflow => open
    );
  else generate
    fifo_overflow(1)  <= '0';
    ftr_fifo_empty    <= '1';
    ftr_rvalid        <= '0';
    ftr_rdata         <= (others => '0');
  end generate gen_footer_fifo;

  
fifo_wr_data_gen : for pidx in 0 to g_wb_factor-1 generate
begin
  datafifo_wr_data(pidx*(c_dataoutsize_iq)+(2*g_data_out_width)-1 downto pidx*(c_dataoutsize_iq)+g_data_out_width)  <= std_logic_vector(reorderI(pidx));
  datafifo_wr_data(pidx*(c_dataoutsize_iq)+(g_data_out_width)-1 downto pidx*(c_dataoutsize_iq))                 <= std_logic_vector(reorderQ(pidx));
  datafifo_wr_data((c_dataoutsize_iq*g_wb_factor)+pidx*(c_dataoutsize_iq)+(2*g_data_out_width)-1 downto (c_dataoutsize_iq*g_wb_factor)+pidx*(c_dataoutsize_iq)+g_data_out_width) <= std_logic_vector(reorderI(pidx+g_wb_factor));
  datafifo_wr_data((c_dataoutsize_iq*g_wb_factor)+pidx*(c_dataoutsize_iq)+(g_data_out_width)-1 downto (c_dataoutsize_iq*g_wb_factor)+pidx*(c_dataoutsize_iq))  <= std_logic_vector(reorderQ(pidx+g_wb_factor));
end generate fifo_wr_data_gen;
datafifo_wr_data(datafifo_wr_data'length-1)       <= reorder_last;  --last flag
datafifo_wr_data(datafifo_wr_data'length-2)       <= reorder_start;  --start flag


data_fifo : entity work.fifo_sync_1_0
  generic map(
    g_data_width              => datafifo_wr_data'length,
    g_pipe_width              => data_fifo_pipe_in'length,
    g_size                    => c_data_fifo_size,
    g_show_ahead              => false,
    g_almost_empty_threshold  => 32,
    g_almost_full_threshold   => 32
  )
  port map(
    i_clk                     => i_clk,
    i_reset                   => i_reset,
    i_wr_data                 => datafifo_wr_data,
    i_wren                    => reorder_valid,
    i_rden                    => data_fifo_rden,
    i_rd_pipe                 => data_fifo_pipe_in,
    o_rd_data                 => data_fifo_rdata,
    o_rddata_valid            => data_fifo_rvalid,
    o_rd_pipe                 => data_fifo_pipe_out,
    o_empty                   => data_fifo_empty,
    o_full                    => open,
    o_almost_empty            => open,
    o_almost_full             => open,
    o_count                   => data_fifo_count,
    o_fifo_overflow           => fifo_overflow(2),
    o_fifo_underflow          => open
  );


output_msg_gen : process (i_clk)
variable header_ready     : std_logic;
variable wait_for_header  : std_logic;
variable footer_ready     : std_logic;
variable wait_for_footer  : std_logic;
variable data_read_count  : unsigned(g_fftsize downto 0);
variable sampleloss_latch : std_logic;
variable math_overflow_latch : std_logic;
begin
  if rising_edge(i_clk) then
    -- We read the header and footer fifos as soon as possible, so reading these is not controlled by the state machine.
    hdr_fifo_rden         <= '0';
    if header_ready='0' and wait_for_header='0' and hdr_fifo_empty='0' then
      wait_for_header     := '1';
      hdr_fifo_rden       <= '1';
    end if;
    if hdr_rvalid='1' then
      header_ready        := '1';
      wait_for_header     := '0';
      -- Note we don't change the header, so we don't register it here and will use it directly to form the output message at the appropriate time.
    end if;

    ftr_fifo_rden         <= '0';
    if footer_ready='0' and wait_for_footer='0' and ftr_fifo_empty='0' then
      wait_for_footer     := '1';
      ftr_fifo_rden       <= '1';
    end if;
    if ftr_rvalid='1' then
      footer_ready        := '1';
      wait_for_footer     := '0';
      footer_data         <= ftr_rdata;
    end if;
    axi_to_buf.tstart     <= '0';
    axi_to_buf.tvalid     <= '0';
    axi_to_buf.tlast      <= '0';
    axi_to_buf.tuser      <= (others => '0');
    axi_to_buf.tid        <= (others => '0');
    axi_to_buf.tdest      <= (others => '0');
    axi_to_buf.tkeep      <= (others => '1');
    axi_to_buf.tstrb      <= (others => '1');
    if send_footer='1' then
      axi_to_buf.tlast                                      <= '1';
      
      if g_use_footer then
        axi_to_buf.tvalid                                     <= '1';
        axi_to_buf.tdata                                      <= (others => '0');
        axi_to_buf.tdata(c_dbe_subg_footer_width-1 downto 0)  <= footer_data;
        if g_do_ifft then
          axi_to_buf.tdata(c_dbe_subg_ftr_ifft_mathoverflow)  <= footer_data(c_dbe_subg_ftr_ifft_mathoverflow) or math_overflow_latch;
          axi_to_buf.tdata(c_dbe_subg_ftr_ifft_sampleloss)    <= footer_data(c_dbe_subg_ftr_ifft_sampleloss) or sampleloss_latch;
          math_overflow_latch                                 := '0';
          sampleloss_latch                                    := '0';
        else
          axi_to_buf.tdata(c_dbe_subg_ftr_fft_mathoverflow)   <= footer_data(c_dbe_subg_ftr_fft_mathoverflow) or math_overflow_latch;
          axi_to_buf.tdata(c_dbe_subg_ftr_fft_sampleloss)     <= footer_data(c_dbe_subg_ftr_fft_sampleloss) or sampleloss_latch;
          math_overflow_latch                                 := '0';
          sampleloss_latch                                    := '0';
        end if;
      else
        -- we still trigger this flag, but it's on the last data sample instead.
        if data_fifo_rvalid='1' then
          axi_to_buf.tvalid                                     <= '1';
          axi_to_buf.tdata                                      <= data_fifo_rdata(axi_to_buf.tdata'length-1 downto 0);
        end if;
      end if;
      -- need to handle errors here..
      footer_ready                                          := '0';
    end if;
    if send_header='1' then
      axi_to_buf.tstart                                     <= '1';
      axi_to_buf.tvalid                                     <= '1';
    
      axi_to_buf.tdata                                      <= (others => '0');
      axi_to_buf.tdata(hdr_rdata'length-1 downto 0)         <= hdr_rdata;
      header_ready                                          := '0';
    end if;
    if data_fifo_rvalid='1' then
      axi_to_buf.tvalid                                     <= '1';
      axi_to_buf.tdata                                      <= data_fifo_rdata(axi_to_buf.tdata'length-1 downto 0);
    end if;
    data_fifo_rden                                          <= '0';
    data_fifo_rden_d1                                       <= data_fifo_rden;
    data_fifo_rden_d2                                       <= data_fifo_rden_d1;
    send_header_to_fifo                                     <= '0';
    send_footer_to_fifo                                     <= '0';
    case header_state is
      when gen_header =>
        -- wait in this state until a header is available
        if header_ready = '1' then
          send_header_to_fifo                               <= '1';
          header_state                                      <= gen_data;
          data_read_count                                   := (others => '0');
        end if;

      when gen_data =>
        if tready_from_buf.tready='1' then
          if data_fifo_count>4 then
            data_fifo_rden                                    <= '1';
            data_read_count                                   := data_read_count + 1;
          elsif data_fifo_rden='0' and data_fifo_rden_d1='0' and data_fifo_rden_d2='0' then
            if data_fifo_empty='0' then
              data_fifo_rden                                  <= '1';
              data_read_count                                 := data_read_count + 1;
            end if;
          end if;
        end if;
        if data_read_count=(2**(g_fftsize-f_log2_ceil(2*g_wb_factor))) then
          if g_use_footer then
            header_state                                    <= gen_footer;
          else
            send_footer_to_fifo                             <= '1'; -- set the last flag, even though this is a data word
            header_state                                    <= gen_header;
          end if;
        end if;
      when gen_footer =>
        if footer_ready='1' then
          send_footer_to_fifo                               <= '1';
          header_state                                      <= gen_header;
        end if;
    end case;
    if unsigned(sample_loss)>0 then
      sampleloss_latch                                      := '1';
    end if;
    if unsigned(math_overflow)>0 then
      math_overflow_latch                                   := '1';
    end if;
    if axis_buf_err/="000" then
      sampleloss_latch                                      := '1';
    end if;
    if fifo_overflow/="000" then
      sampleloss_latch                                      := '1';
    end if;
  
    o_samp_lost_error                                       <= (others => '0');
    o_samp_lost_error(15 downto 0)                          <= std_logic_vector(resize(unsigned(sample_loss),16));
    o_samp_lost_error(18 downto 16)                         <= axis_buf_err;
    o_samp_lost_error(21 downto 19)                         <= fifo_overflow;
    o_samp_lost_error(26 downto 22)                         <= reorder_fifo_err;
    --o_samp_lost_error(31 downto 27)                         <= (others => '0'); -- unused bits.

    o_math_overflow_error                                   <= (others => '0');
    o_math_overflow_error(15 downto 0)                      <= std_logic_vector(resize(unsigned(math_overflow),16));     
    if i_reset='1' then
      header_ready        := '0';
      wait_for_header     := '0';
      wait_for_footer     := '0';
      footer_ready        := '0';
    end if;
  end if;
end process output_msg_gen;
axis_buffer_1_0_inst : entity work.axis_buffer_1_0
  generic map(
    g_data_buffsize           => g_axibuf_data_buffsize,
    g_meta_buffsize           => g_axibuf_meta_buffsize,
    g_data_almost_full_thresh => g_axibuf_data_almost_full_thresh,
    g_meta_almost_full_thresh => g_axibuf_meta_almost_full_thresh,
    g_axi_mode_input          => false,
    g_axi_mode_output         => g_axibuf_axi_mode_output,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => ((2**g_fftsize)/g_wb_factor)+2,
    g_use_meta_fifo           => false,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false,
    g_async_fifo              => g_use_async
  )
  port map(
    i_axis_wclk               => i_clk,
    i_axis_wreset             => i_reset,
    i_w00_axis                => axi_to_buf,
    o_w00_axis                => tready_from_buf,
    o_meta_fifo_ovf           => open,
    o_data_fifo_ovf           => axis_buf_err(0),
    i_axis_cclk               => i_out_clk,
    i_axis_creset             => i_out_clk_reset,
    o_c00_axis                => o_out_axi_c_to_w,
    i_c00_axis                => i_out_axi_w_to_c,
    o_out_fifo_ovf            => axis_buf_err_cclk(0),
    o_data_fifo_uf            => axis_buf_err_cclk(1),
    o_meta_fifo_uf            => open,
    i_read_packet             => '1'
  );

axibuferr_cclk_cc_gen : for idx in 0 to axis_buf_err_cclk'length-1 generate
  signal err_reg    : std_logic;
  signal err_reg_d1 : std_logic;
begin
  buf_inclk_error : process (i_clk)
  begin
    if rising_edge(i_clk) then
      err_reg     <= axis_buf_err_cclk(idx);
      err_reg_d1  <= err_reg;
    end if;
  end process buf_inclk_error;

  inclk_buf_error_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_out_clk,
      i_clkA_reset           => i_out_clk_reset,
      i_input_pulse_clkA     => err_reg_d1,
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_clk,
      i_clkB_reset           => i_reset,
      o_output_pulse_clkB    => axis_buf_err(idx+1)
    );
end generate axibuferr_cclk_cc_gen;        

end architecture math_fft_par_engine_1_0_arch;