-- vsg_off
--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_fft_butterfly_1_0 (Submodule of math_fft_sp)
-- Created by: Matthew Schiller
-- Created on: December 30, 2022
-- Description: Implemented an FFT butterfly for DIF,DIT, forward or reverse
-- Implementes the following math operation in a fully pipelined fashion
-- The higher module is responsible for providing the correct data to implement
-- an FFT.  Eg in DIF mode this would typically calculate data in this order:
-- 
-- xa = x[n]
-- xb = x[n+fftsize/2]
--
-- DIT mode
-- temp = (xb*Wkn)
-- Ya = xa + temp
-- Yb = xa - temp

-- Where Wkn = twiddle factor = e^((-2*pi*j*k)/n)
-- and N = the size of the current FFT (eg stage)
-- (In inverse mode the twiddle factor is conjugated)
-- (Any scaling must be done in the rounding logic)
-- DIF mode 

--  Ya = (xa+xb);
--  Yb = Wkn*(xa - xb)
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


library siriushdl;
use siriushdl.pkg_sirius_def.all;

entity math_fft_butterfly_1_0 is
  generic (
    g_is_xilinx               : boolean;  -- When true= a Xilinx (versal) is targeted, when false = an Intel AgileX is targeted
    g_data_width              : integer range 1 to 18;  -- Max Datawidth is 17 bits in DIF mode
    g_twiddle_width           : integer range 1 to 19;  -- Twiddle factors are defined as S1.<g_twiddle_width-2>  Since they are nearly fractional bits the result will
                                                        -- typically be rounded off 
    g_altiq_format            : boolean := false;       -- when true, I/Q is time-multiplexed and Xa_real is processed as a seperate channel doing its own FFT.
    g_do_rounding             : boolean;
    g_do_saturation           : boolean;
    g_output_width            : integer range 1 to 25;  -- Typically this wants to be g_data_width, but you can saturate off bits using this.
    g_bits_to_round_off       : integer range -5 to 5; -- 0 = /1, -2 = x4, -1=x2, while 1=/2 2=/4 etc.
    g_pipe_width              : natural := 1;
    g_do_dif                  : boolean := false --when true a DIF butterfly is generated, when false a DIT butterfly is generated

    );

  port(
    i_clk                     : in  std_logic;
    i_reset                   : in  std_logic;
    
    i_xa_real                 : in  signed(g_data_width-1 downto 0);
    i_xa_imag                 : in  signed(g_data_width-1 downto 0); -- ignored if g_altiq_format=True
    i_xb_real                 : in  signed(g_data_width-1 downto 0);
    i_xb_imag                 : in  signed(g_data_width-1 downto 0);
    i_twiddleI                : in  signed(g_twiddle_width-1 downto 0);
    i_twiddleQ                : in  signed(g_twiddle_width-1 downto 0);
    i_scale_en                : in  std_logic; -- when '1' will scale output by /2, when '0' will not scale output.
    i_imag_real_n             : in  std_logic;                       -- when in g_altiq_format=true, '0' = real, '1' = imag.  Real should flow first as per diagrrams in math_complex_mult_altid_dual.

    i_data_valid              : in  std_logic;  -- when g_use_timemultiplexed_IQ=false this is only pipelined through and does not affect logic.
    i_pipe                    : in  std_logic_vector(g_pipe_width-1 downto 0) := (others => '0');
    
    
    o_ya_data_real            : out signed(g_output_width-1 downto 0);
    o_ya_data_imag            : out signed(g_output_width-1 downto 0);
    o_yb_data_real            : out signed(g_output_width-1 downto 0);
    o_yb_data_imag            : out signed(g_output_width-1 downto 0);

    o_imag_real_n             : out std_logic; -- when 0 output is "real" (I) when '1' output is "imag" (Q).  Basically TLAST for each pair.
    o_data_valid              : out std_logic;
    o_pipe                    : out std_logic_vector(g_pipe_width-1 downto 0);
    o_iq_sequence_error       : out std_logic;
    o_saturated               : out std_logic_vector(3 downto 0)
  );
end entity math_fft_butterfly_1_0;

architecture math_fft_butterfly_1_0_arch of math_fft_butterfly_1_0 is

signal ya_real_preround_toresize : std_logic_vector(g_twiddle_width-1+g_data_width downto 0);
signal ya_imag_preround_toresize : std_logic_vector(g_twiddle_width-1+g_data_width downto 0);

signal ya_real_preround     : signed (g_data_width+g_twiddle_width+1 downto 0);
signal ya_imag_preround     : signed (g_data_width+g_twiddle_width+1 downto 0);
signal yb_real_preround     : signed (g_data_width+g_twiddle_width+1 downto 0);
signal yb_imag_preround     : signed (g_data_width+g_twiddle_width+1 downto 0);

signal preround_pipe        : std_logic_vector(g_pipe_width+1 downto 0);
signal postround_pipe       : std_logic_vector(g_pipe_width+1 downto 0);
constant c_zero_fractional  : std_logic_vector(g_twiddle_width-2 downto 0) := (others => '0'); -- equivalent to the fractional bits introduced by twiddle factors.
--signal ya_real_post_scale   : signed (g_data_width+g_twiddle_width+1 downto 0);
--signal ya_imag_post_scale   : signed (g_data_width+g_twiddle_width+1 downto 0);
--signal yb_real_post_scale   : signed (g_data_width+g_twiddle_width+1 downto 0);
--signal yb_imag_post_scale   : signed (g_data_width+g_twiddle_width+1 downto 0);
signal preround_scale       : std_logic;
--signal post_scale_pipe      : std_logic_vector(g_pipe_width+1 downto 0);
begin

dif_butterflygen : if g_do_dif generate
-- in DIF mode
-- 
--  Ya = (xa+xb);
--  Yb = Wkn*(xa - xb)
signal sumI               : signed (g_data_width downto 0);  -- remember in altIQ mode these are channel 0/channel 1 because I/Q are time-multiplexed!
signal sumQ               : signed (g_data_width downto 0);
signal diffI              : signed (g_data_width downto 0);  -- remember in altIQ mode these are channel 0/channel 1 because I/Q are time-multiplexed!
signal diffQ              : signed (g_data_width downto 0);
signal cmult_pipe_in      : std_logic_vector((g_data_width+1)*2 + g_pipe_width downto 0);
signal cmult_pipe_out     : std_logic_vector((g_data_width+1)*2 + g_pipe_width downto 0);
signal sd_pipe            : std_logic_vector(g_pipe_width downto 0);

signal imag_real_n        : std_logic;
signal data_valid         : std_logic;
signal twiddleI           : signed(g_twiddle_width-1 downto 0);
signal twiddleQ           : signed(g_twiddle_width-1 downto 0);


begin
  --assert g_data_width<=17 report "Data width must be 17 or smaller in DIF mode" severity note;
  sum_diff_proc : process (i_clk)
  begin
    if rising_edge(i_clk) then

      --calculate (xa+xb)

      imag_real_n   <= '0';
      sd_pipe       <= i_pipe & i_scale_en;
      data_valid    <= i_data_valid;
      twiddleI      <= i_twiddleI;
      twiddleQ      <= i_twiddleQ;
      if i_data_valid='1' then
        --Sum/Diff both grow by 1 bit to allow for rollover protection here.
        sumI        <= resize(i_xa_real,sumI'length) + i_xb_real;  
        --if these are time multiplexed in g_altiq_format=true, then these are two locked channels and this should still work as expected.
        sumQ        <= resize(i_xa_imag,sumQ'length) + i_xb_imag;  -- Both I values will arrive at the same clock and then both Q, so these adder will still get what we need.
        diffI       <= resize(i_xa_real,diffI'length) - i_xb_real;
        diffQ       <= resize(i_xa_imag,diffQ'length) - i_xb_imag;
        imag_real_n <= i_imag_real_n;
      end if;
    end if;
  end process sum_diff_proc;

  -- Sums flow through the complex multiplier to arrive aligned with multiplied data
  -- On the output we'll have to add zeros to set the fractional points correctly.
  cmult_pipe_in <= std_logic_vector(sumQ) & std_logic_vector(sumI) & sd_pipe;

  altiq_cmult_gen : if g_altiq_format generate
  begin
    altiq_cmult_inst : entity siriushdl.math_complex_mult_altiq_dual_1_0
      generic map(
        g_is_xilinx         => g_is_xilinx,
        g_inputA_width      => g_data_width+1,
        g_inputB_width      => g_twiddle_width,
        g_pipe_width        => cmult_pipe_in'length
      )
      port map(
        i_clk               => i_clk,
        i_reset             => i_reset,
        i_dataA(0)          => diffI,
        i_dataA(1)          => diffQ,
        i_dataB(0)          => twiddleI,
        i_dataB(1)          => twiddleQ,
        i_time_mult_flag    => imag_real_n,
        i_data_valid        => data_valid,
        i_pipe              => cmult_pipe_in,
        o_data(0)           => yb_real_preround,
        o_data(1)           => yb_imag_preround,
        o_time_mult_flag    => preround_pipe(g_pipe_width),
        o_data_valid        => preround_pipe(g_pipe_width+1),
        o_pipe              => cmult_pipe_out,
        o_iq_sequence_error => o_iq_sequence_error
      );
      
  else generate
    preround_pipe(g_pipe_width) <= '0'; -- we aren't alternating I/Q!

    cmult_normal_mode_inst : entity siriushdl.math_complex_mult_1_0
      generic map(
        g_is_xilinx    => g_is_xilinx,
        g_inputA_width => g_data_width+1, 
        g_inputB_width => g_twiddle_width,
        g_conjB        => false,
        g_pipe_width   => cmult_pipe_in'length
      )
      port map(
        i_clk        => i_clk,
        i_dataA_real => diffI, -- typically S18.0 (g_data_width=18)
        i_dataA_imag => diffQ, -- Typically S18.0 
        i_dataB_real => twiddleI, -- Typically S0.17
        i_dataB_imag => twiddleQ, -- Typically S0.17
        i_data_valid => data_valid,
        i_pipe       => cmult_pipe_in,
        o_data_real  => yb_real_preround, --S20.17
        o_data_imag  => yb_imag_preround, --S20.17
        o_data_valid => preround_pipe(g_pipe_width+1),
        o_pipe       => cmult_pipe_out
      );
      o_iq_sequence_error <= '0';
  end generate altiq_cmult_gen;
  
  preround_pipe(g_pipe_width-1 downto 0) <= cmult_pipe_out(g_pipe_width downto 1);
  preround_scale <= cmult_pipe_out(0);
  ya_real_preround_toresize <= cmult_pipe_out(g_data_width+g_pipe_width+1 downto g_pipe_width+1) & c_zero_fractional; 
  ya_imag_preround_toresize <= cmult_pipe_out(cmult_pipe_out'length-1 downto (g_data_width+g_pipe_width+2)) & c_zero_fractional;
  ya_real_preround          <= resize(signed(ya_real_preround_toresize),ya_real_preround'length);
  ya_imag_preround          <= resize(signed(ya_imag_preround_toresize),ya_imag_preround'length);           
end generate dif_butterflygen;

dit_butterflygen : if g_do_dif=false generate
-- DIT mode
-- temp = (xb*Wkn)
-- Ya = xa + temp
-- Yb = xa - temp
signal tempI                : signed (g_data_width+g_twiddle_width downto 0);
signal tempQ                : signed (g_data_width+g_twiddle_width downto 0);
signal cmult_pipe_in        : std_logic_vector((g_data_width)*2 + g_pipe_width downto 0);
signal cmult_pipe_out       : std_logic_vector((g_data_width)*2 + g_pipe_width+2 downto 0);

signal tempXA_real_toresize : std_logic_vector (g_data_width+g_twiddle_width-1 downto 0);
signal tempXA_imag_toresize : std_logic_vector (g_data_width+g_twiddle_width-1 downto 0);
signal tempXA_real          : signed (g_data_width+g_twiddle_width downto 0);
signal tempXA_imag          : signed (g_data_width+g_twiddle_width downto 0);
begin
  -- in DIT mode we pass Xa through the cmult pipe
  cmult_pipe_in <= std_logic_vector(i_xa_imag) & std_logic_vector(i_xa_real) & i_pipe & i_scale_en;

  altiq_cmult_gen : if g_altiq_format generate
  begin
    altiq_cmult_inst : entity siriushdl.math_complex_mult_altiq_dual_1_0
      generic map(
        g_is_xilinx         => g_is_xilinx,
        g_inputA_width      => g_twiddle_width,
        g_inputB_width      => g_data_width,
        g_pipe_width        => cmult_pipe_in'length
      )
      port map(
        i_clk               => i_clk,
        i_reset             => i_reset,
        i_dataA(0)          => i_twiddleI,
        i_dataA(1)          => i_twiddleQ,
        i_dataB(0)          => i_xb_real,
        i_dataB(1)          => i_xb_imag,
        i_time_mult_flag    => i_imag_real_n,
        i_data_valid        => i_data_valid,
        i_pipe              => cmult_pipe_in,
        o_data(0)           => tempI,
        o_data(1)           => tempQ,
        o_time_mult_flag    => cmult_pipe_out(cmult_pipe_out'length-2),
        o_data_valid        => cmult_pipe_out(cmult_pipe_out'length-1),
        o_pipe              => cmult_pipe_out(cmult_pipe_out'length-3 downto 0),
        o_iq_sequence_error => o_iq_sequence_error
      );
      
  else generate

    cmult_normal_mode_inst : entity siriushdl.math_complex_mult_1_0
      generic map(
        g_is_xilinx    => g_is_xilinx,
        g_inputA_width => g_twiddle_width, 
        g_inputB_width => g_data_width,
        g_conjB        => false,
        g_pipe_width   => cmult_pipe_in'length
      )
      port map(
        i_clk        => i_clk,
        i_dataA_real => i_twiddleI,
        i_dataA_imag => i_twiddleQ,
        i_dataB_real => i_xb_real,
        i_dataB_imag => i_xb_imag,
        i_data_valid => i_data_valid,
        i_pipe       => cmult_pipe_in,
        o_data_real  => tempI,
        o_data_imag  => tempQ,
        o_data_valid => cmult_pipe_out(cmult_pipe_out'length-1),
        o_pipe       => cmult_pipe_out(cmult_pipe_out'length-3 downto 0)
      );
    o_iq_sequence_error <= '0';
    cmult_pipe_out(cmult_pipe_out'length-2) <= '0'; -- time mult flag is zero in this case.
  end generate altiq_cmult_gen;
  -- Temp should have grown Sxx.<g_twiddle_width-1>
  -- So we need to align the fractional bits for the final add to work properly.
  tempXA_real_toresize                                      <= cmult_pipe_out(g_pipe_width+g_data_width+1 downto g_pipe_width+1) & c_zero_fractional; -- @suppress "Incorrect array size in assignment: expected (<g_twiddle_width - 2>) but was (<g_data_width + g_twiddle_width - 2>)"
  tempXA_imag_toresize                                      <= cmult_pipe_out(cmult_pipe_out'length-1 downto g_pipe_width+g_data_width+2) & c_zero_fractional;
  tempXA_real                                               <= resize(signed(tempXA_real_toresize),tempXA_real'length);
  tempXA_imag                                               <= resize(signed(tempXA_imag_toresize),tempXA_imag'length);

  final_add_sub : process (i_clk)
  begin
    if rising_edge(i_clk) then
      ya_real_preround    <= resize(tempXA_real,ya_real_preround'length) + tempI;
      ya_imag_preround    <= resize(tempXA_imag,ya_real_preround'length) + tempQ;
      yb_real_preround    <= resize(tempXA_real,ya_real_preround'length) - tempI;
      yb_imag_preround    <= resize(tempXA_imag,ya_real_preround'length) - tempQ;
      preround_scale      <= cmult_pipe_out(0);
      preround_pipe       <= cmult_pipe_out(preround_pipe'length downto 1);
    end if;
  end process final_add_sub;

end generate dit_butterflygen;

      



ya_round_real_rs_inst : entity siriushdl.math_round_sat_1_0
  generic map(
    g_input_int_width   => (ya_real_preround'length-1)-((g_twiddle_width-1) + g_bits_to_round_off),
    g_input_frac_width  => ((g_twiddle_width-1) + g_bits_to_round_off), -- normally we want to round off the twiddle fractional width g_twiddle_width-2, but we might be doing scaling. so that'll change the number of assumed fractional bits.
    g_output_int_width  => g_output_width-1,
    g_output_frac_width => 0,
    g_do_saturate       => g_do_saturation,
    g_do_rounding       => g_do_rounding,
    g_pipe_width        => preround_pipe'length
  )
  port map(
    i_clk               => i_clk,
    i_data              => ya_real_preround,
    i_pipe              => preround_pipe,
    i_div2_en           => preround_scale,
    o_data              => o_ya_data_real,
    o_pipe              => postround_pipe,
    o_saturated         => o_saturated(0)
  );
-- all pipes go through ya_round_real...
o_data_valid  <= postround_pipe(postround_pipe'length-1);
o_pipe        <= postround_pipe(o_pipe'length-1 downto 0);
o_imag_real_n <= postround_pipe(postround_pipe'length-2);

ya_round_imag_rs_inst : entity siriushdl.math_round_sat_1_0
  generic map(
    g_input_int_width   => (ya_imag_preround'length-1)-((g_twiddle_width-1) + g_bits_to_round_off),
    g_input_frac_width  => ((g_twiddle_width-1) + g_bits_to_round_off), -- normally we want to round off the twiddle fractional width g_twiddle_width-2, but we might be doing scaling. so that'll change the number of assumed fractional bits.
    g_output_int_width  => g_output_width-1,
    g_output_frac_width => 0,
    g_do_saturate       => g_do_saturation,
    g_do_rounding       => g_do_rounding,
    g_pipe_width        => 1
  )
  port map(
    i_clk               => i_clk,
    i_data              => ya_imag_preround,
    i_pipe              => "0",
    i_div2_en           => preround_scale,
    o_data              => o_ya_data_imag,
    o_pipe              => open,
    o_saturated         => o_saturated(1)
  );

yb_round_real_rs_inst : entity siriushdl.math_round_sat_1_0
  generic map(
    g_input_int_width   => (yb_real_preround'length-1)-((g_twiddle_width-1) + g_bits_to_round_off),
    g_input_frac_width  => ((g_twiddle_width-1) + g_bits_to_round_off), -- normally we want to round off the twiddle fractional width g_twiddle_width-2, but we might be doing scaling. so that'll change the number of assumed fractional bits.
    g_output_int_width  => g_output_width-1,
    g_output_frac_width => 0,
    g_do_saturate       => g_do_saturation,
    g_do_rounding       => g_do_rounding,
    g_pipe_width        => 1
  )
  port map(
    i_clk               => i_clk,
    i_data              => yb_real_preround,
    i_pipe              => "0",
    i_div2_en           => preround_scale,
    o_data              => o_yb_data_real,
    o_pipe              => open,
    o_saturated         => o_saturated(2)
  );
yb_round_imag_rs_inst : entity siriushdl.math_round_sat_1_0
  generic map(
    g_input_int_width   => (yb_imag_preround'length-1)-((g_twiddle_width-1) + g_bits_to_round_off),
    g_input_frac_width  => ((g_twiddle_width-1) + g_bits_to_round_off), -- normally we want to round off the twiddle fractional width g_twiddle_width-2, but we might be doing scaling. so that'll change the number of assumed fractional bits.
    g_output_int_width  => g_output_width-1,
    g_output_frac_width => 0,
    g_do_saturate       => g_do_saturation,
    g_do_rounding       => g_do_rounding,
    g_pipe_width        => 1
  )
  port map(
    i_clk               => i_clk,
    i_data              => yb_imag_preround,
    i_pipe              => "0",
    i_div2_en           => preround_scale,
    o_data              => o_yb_data_imag,
    o_pipe              => open,
    o_saturated         => o_saturated(3)
  );

end architecture math_fft_butterfly_1_0_arch;
