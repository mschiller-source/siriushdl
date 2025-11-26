--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_fft_pipe_1_0 (Submodule of math_fft_wb)
-- Created by: Matthew Schiller
-- Created on: October 29, 2025
-- Description: This is a wrapper for all the pipe stages of the parrell fft.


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

entity math_fft_pipe_1_0 is
  generic(
    g_is_xilinx               : boolean := False;  -- When true= a Xilinx (versal) is targeted, when false = an Intel AgileX is targeted
    g_fftsize                 : integer := 14;    -- Max FFT size implemented at this stage
    g_data_in_width           : integer := 12;
    g_data_max_width          : integer := 18;
    g_do_ifftshift_input      : boolean := false;   -- when true AND g_do_ifft is true, freq cells will be fftshifted on the input.


    g_stagein_width           : integer_array(g_fftsize downto 0) := (others => 18);
    g_stageout_width          : integer_array(g_fftsize downto 0) := (others => 18);
    g_twiddle_width           : integer_array(g_fftsize downto 0) := (others => 18);
    g_bits_to_round_off       : integer_array(g_fftsize downto 0) := (others => 0);
    g_use_footer              : boolean := true;
    g_do_ifft                 : boolean := false;
    g_do_rounding             : boolean := True;
    g_do_saturation           : boolean := True;
    g_wb_factor               : integer := 16 

  );
  port(
    i_clk   : in std_logic;
    i_reset : in std_logic;

    i_in_axi_c_to_w           : in t_axi_s_c_to_w(tdata((g_data_in_width*g_wb_factor*4)-1 downto 0),tuser(0 downto 0),tid(0 downto 0),tdest(0 downto 0),tstrb(integer(ceil(real(g_data_in_width*g_wb_factor*4)/8.0))-1 downto 0),tkeep(integer(ceil(real(g_data_in_width*g_wb_factor*4)/8.0))-1 downto 0));
    o_in_axi_w_to_c           : out t_axi_s_w_to_c;

    o_stage_dataA_real        : out signed_array(g_wb_factor-1 downto 0)(g_data_max_width-1 downto 0);
    o_stage_dataA_imag        : out signed_array(g_wb_factor-1 downto 0)(g_data_max_width-1 downto 0);
    o_stage_dataB_real        : out signed_array(g_wb_factor-1 downto 0)(g_data_max_width-1 downto 0);
    o_stage_dataB_imag        : out signed_array(g_wb_factor-1 downto 0)(g_data_max_width-1 downto 0);
    o_stage_start             : out std_logic;
    o_stage_last              : out std_logic;
    o_stage_valid             : out std_logic;
    o_scale_sched             : out unsigned(15 downto 0);

    o_sample_loss             : out std_logic_vector(g_fftsize+1 downto f_log2_ceil(g_wb_factor*2)) := (others => '0');
    o_math_overflow           : out std_logic_vector(g_fftsize+1 downto f_log2_ceil(g_wb_factor*2)) := (others => '0')
  );
end entity math_fft_pipe_1_0;

architecture math_fft_pipe_1_0_arch of math_fft_pipe_1_0 is
signal tready_int       : std_logic;
signal input_data_valid : std_logic; 
signal stage_start_latched : std_logic;
signal stage_input_data_count : unsigned(g_fftsize downto 0);

signal stageA_real        : signed_tensor(g_fftsize downto f_log2_ceil(g_wb_factor*2))(g_wb_factor-1 downto 0)(g_data_max_width-1 downto 0);
signal stageA_imag        : signed_tensor(g_fftsize downto f_log2_ceil(g_wb_factor*2))(g_wb_factor-1 downto 0)(g_data_max_width-1 downto 0);
signal stageB_real        : signed_tensor(g_fftsize downto f_log2_ceil(g_wb_factor*2))(g_wb_factor-1 downto 0)(g_data_max_width-1 downto 0);
signal stageB_imag        : signed_tensor(g_fftsize downto f_log2_ceil(g_wb_factor*2))(g_wb_factor-1 downto 0)(g_data_max_width-1 downto 0);

signal stage_valid        : std_logic_vector(g_fftsize downto f_log2_ceil(g_wb_factor*2));
signal stage_start        : std_logic_vector(g_fftsize downto f_log2_ceil(g_wb_factor*2));
signal stage_last         : std_logic_vector(g_fftsize downto f_log2_ceil(g_wb_factor*2));
signal scale_enV          : unsigned(15 downto 0);
signal stage_scale        : unsigned_array(g_fftsize downto f_log2_ceil(g_wb_factor*2))(15 downto 0);

begin

  tready_int              <= '1'; -- always ready..
  o_in_axi_w_to_c.tready  <= tready_int;
  input_data_valid        <= i_in_axi_c_to_w.tvalid and tready_int;

  reg_inputs : process(i_clk)
  variable temp_dword : std_logic_vector((g_data_in_width*2)-1 downto 0);
  begin
    if rising_edge(i_clk) then
      for idx in 0 to (g_wb_factor-1) loop
        temp_dword                          := i_in_axi_c_to_w.tdata(((temp_dword'length)*(idx+1))-1 downto (temp_dword'length)*(idx));
        stageA_real(g_fftsize)(idx)         <= resize(signed(temp_dword(g_data_in_width*2-1 downto g_data_in_width)),g_data_max_width);
        stageA_imag(g_fftsize)(idx)         <= resize(signed(temp_dword(g_data_in_width-1 downto 0)),g_data_max_width);
        temp_dword                          := i_in_axi_c_to_w.tdata(((temp_dword'length)*(idx+g_wb_factor+1))-1 downto (temp_dword'length)*(idx+g_wb_factor));
        stageB_real(g_fftsize)(idx)         <= resize(signed(temp_dword(g_data_in_width*2-1 downto g_data_in_width)),g_data_max_width);
        stageB_imag(g_fftsize)(idx)         <= resize(signed(temp_dword(g_data_in_width-1 downto 0)),g_data_max_width);  
      end loop;
      -- we need to skip the header and footer
      stage_start(g_fftsize)                <= '0';
      stage_valid(g_fftsize)                <= '0';
      stage_last(g_fftsize)                 <= '0';
      if input_data_valid = '1' then
        stage_valid(g_fftsize)              <= '1'; -- but will be overridden below for header/footer
        stage_input_data_count              <= stage_input_data_count + 1;
        if i_in_axi_c_to_w.tstart='1' then
          stage_start_latched               <= '1';
          stage_valid(g_fftsize)            <= '0';
          stage_input_data_count            <= (others => '0');
          o_sample_loss(g_fftsize+1)        <= '0';
          -- while we parse this from the header, we aren't "safe" in how we do it.  This means we could have weird results if this changes dynamically without pauses in data
          -- ToDo: Fix in Version 2?
          if g_do_ifft then
            scale_enV                       <= resize(unsigned(i_in_axi_c_to_w.tdata(c_dbe_subg_hdr_ifft_scale_sched_msb downto c_dbe_subg_hdr_ifft_scale_sched_lsb)),16);
          else
            scale_enV                       <= resize(unsigned(i_in_axi_c_to_w.tdata(c_dbe_subg_hdr_fft_scale_sched_msb downto c_dbe_subg_hdr_fft_scale_sched_lsb)),16);
          end if;
        end if;
        if stage_start_latched='1' then
          stage_start(g_fftsize)            <= '1';
          stage_start_latched               <= '0';
        end if;

        if g_use_footer then
          -- we generate out own last flag based on a counter because otherwise the footer arrives too late
          if stage_input_data_count=((2**(g_fftsize - f_log2_ceil(g_wb_factor*2)))-1) then
            stage_last(g_fftsize)             <= '1';
          end if;
          if i_in_axi_c_to_w.tlast='1' then
            stage_valid(g_fftsize)           <= '0';
            if stage_input_data_count/=(2**(g_fftsize - f_log2_ceil(g_wb_factor*2))) then
              o_sample_loss(g_fftsize+1)      <= '1';
            end if;
          end if;
        else
          if i_in_axi_c_to_w.tlast='1' then
            stage_last(g_fftsize)             <= '1';
            if stage_input_data_count/=((2**(g_fftsize - f_log2_ceil(g_wb_factor*2)))-1) then
              o_sample_loss(g_fftsize+1)      <= '1';
            end if;
          end if;
        end if;
        
      end if;
      if i_reset='1' then
        stage_input_data_count              <= (others => '0');
        o_sample_loss(g_fftsize+1)          <= '0';
        o_math_overflow(g_fftsize+1)        <= '0';
      end if;
    end if;
  end process reg_inputs;



stage_scale(g_fftsize) <= scale_enV; -- default to the parsed value for the input stage

-- To save space in the stages don't support header and footer around the stages.
stage_gen : for stage in g_fftsize-1 downto f_log2_ceil(g_wb_factor*2) generate
signal stageinA_real : signed_array(g_wb_factor-1 downto 0)(g_stagein_width(stage)-1 downto 0);
signal stageinA_imag : signed_array(g_wb_factor-1 downto 0)(g_stagein_width(stage)-1 downto 0);
signal stageinB_real : signed_array(g_wb_factor-1 downto 0)(g_stagein_width(stage)-1 downto 0);
signal stageinB_imag : signed_array(g_wb_factor-1 downto 0)(g_stagein_width(stage)-1 downto 0);

signal stageoutA_real : signed_array(g_wb_factor-1 downto 0)(g_stageout_width(stage)-1 downto 0);
signal stageoutA_imag : signed_array(g_wb_factor-1 downto 0)(g_stageout_width(stage)-1 downto 0);
signal stageoutB_real : signed_array(g_wb_factor-1 downto 0)(g_stageout_width(stage)-1 downto 0);
signal stageoutB_imag : signed_array(g_wb_factor-1 downto 0)(g_stageout_width(stage)-1 downto 0);

signal scale_en_to_stage    : std_logic_vector(15 downto 0);
signal scale_en_from_stage  : std_logic_vector(15 downto 0);

begin
  stageinA_real       <= resize_signedarray(stageA_real(stage+1),g_stagein_width(stage));
  stageinA_imag       <= resize_signedarray(stageA_imag(stage+1),g_stagein_width(stage));
  stageinB_real       <= resize_signedarray(stageB_real(stage+1),g_stagein_width(stage));
  stageinB_imag       <= resize_signedarray(stageB_imag(stage+1),g_stagein_width(stage));

  stageA_real(stage)  <= resize_signedarray(stageoutA_real,g_data_max_width);
  stageA_imag(stage)  <= resize_signedarray(stageoutA_imag,g_data_max_width);
  stageB_real(stage)  <= resize_signedarray(stageoutB_real,g_data_max_width);
  stageB_imag(stage)  <= resize_signedarray(stageoutB_imag,g_data_max_width);
  scale_en_to_stage   <= std_logic_vector(stage_scale(stage+1));
  stage_scale(stage)  <= resize(unsigned(scale_en_from_stage),16);

  pipe_fft_stage : entity work.math_fft_stage_1_0
    generic map(
      g_is_xilinx      => g_is_xilinx,
      g_buf_size       => 0, -- Buffers are always at least 256 deep.
      g_stage_num      => stage-f_log2_ceil(g_wb_factor),
      g_scale_sched_bit => stage,
      g_fft_size       => g_fftsize,
      g_first_stage    => (stage=g_fftsize-1),
      g_do_ifftshift   => g_do_ifftshift_input,
      g_data_in_width  => g_stagein_width(stage),
      g_data_out_width => g_stageout_width(stage),
      g_twiddle_width  => g_twiddle_width(stage),
      g_bits_to_round_off => g_bits_to_round_off(stage),
      g_do_ifft        => g_do_ifft,
      g_do_rounding    => g_do_rounding,
      g_do_saturation  => g_do_saturation,
      g_wb_factor      => g_wb_factor
    )
    port map(
      i_clk           => i_clk,
      i_reset         => i_reset,
      i_xa_real       => stageinA_real,
      i_xa_imag       => stageinA_imag,
      i_xb_real       => stageinB_real,
      i_xb_imag       => stageinB_imag,
      i_data_valid    => stage_valid(stage+1),
      i_data_start    => stage_start(stage+1),
      i_data_last     => stage_last(stage+1),
      i_scale_sched   => scale_en_to_stage,
      o_ya_real       => stageoutA_real,
      o_ya_imag       => stageoutA_imag,
      o_yb_real       => stageoutB_real,
      o_yb_imag       => stageoutB_imag,
      o_data_valid    => stage_valid(stage),
      o_data_start    => stage_start(stage),
      o_data_last     => stage_last(stage),
      o_scale_sched   => scale_en_from_stage,
      o_sample_loss   => o_sample_loss(stage+1),
      o_math_overflow => o_math_overflow(stage+1)
    );
  
  
end generate stage_gen;  

o_stage_dataA_real <= stageA_real(f_log2_ceil(g_wb_factor*2));
o_stage_dataA_imag <= stageA_imag(f_log2_ceil(g_wb_factor*2));
o_stage_dataB_real <= stageB_real(f_log2_ceil(g_wb_factor*2));
o_stage_dataB_imag <= stageB_imag(f_log2_ceil(g_wb_factor*2));
o_stage_start      <= stage_start(f_log2_ceil(g_wb_factor*2));
o_stage_last       <= stage_last(f_log2_ceil(g_wb_factor*2));
o_stage_valid      <= stage_valid(f_log2_ceil(g_wb_factor*2));
o_scale_sched      <= stage_scale(f_log2_ceil(g_wb_factor*2));

end architecture math_fft_pipe_1_0_arch;


