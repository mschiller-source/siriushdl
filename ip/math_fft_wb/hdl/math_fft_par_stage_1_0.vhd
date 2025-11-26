--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_fft_stage0_1_0 (Submodule of math_fft_sp)
-- Created by: Matthew Schiller
-- Created on: Jan 6, 2023
-- Description: Implements either the last stage of a DIF FFT or the first Stage of a DIT FFT
-- When the fftsize=number of wires we have to implement a direct application
-- of the FFT flowgraph because memory is no longer necessary and instead what we
-- want is fully pipelined butterfly units that operate together to generate
-- an fft of size number of data lines.

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.math_fft_pkg_1_0.all;


entity math_fft_par_stage_1_0 is
  generic (
    g_is_xilinx               : boolean;  -- When true= a Xilinx (versal) is targeted, when false = an Intel AgileX is targeted
    g_parallel_datawidth_log2 : integer range 0 to 5;   -- support upto 32 parallel busses, also defines the size FFT this block processes internally.
    g_data_width              : integer;  -- Max Datawidth is 17 bits in DIF mode, this is the max possible width for any stage
    g_output_width            : integer range 1 to 25;  -- Typically this wants to be g_data_width but you can get extra bits from a stage using this if desired (But the stage width would need to be as large)
    g_max_datawidth           : integer range 1 to 25;
    
    
    
    g_stagein_width           : integer_array(g_parallel_datawidth_log2 downto 0);  -- stage 0 is a trivial stage with no butterfly!
    g_stageout_width          : integer_array(g_parallel_datawidth_log2 downto 0);  -- stage 0 is a trivial stage with no butterfly!
    g_twiddle_width           : integer_array(g_parallel_datawidth_log2 downto 0);  -- stage 0 is a trivial stage with no butterfly!
    g_bits_to_round_off       : integer_array(g_parallel_datawidth_log2 downto 0);  -- stage 0 is a trivial stage with no butterfly!

    --g_overflow_pipe_bit       : integer; -- we place a copy of the staturated bit here (or'ed in to the existing bit)
    --g_pipe_tlast_bit          : integer;
    g_do_rounding             : boolean; -- Rounding and saturation must be all on or all off for all stages
    g_do_saturation           : boolean; -- Rounding and saturation must be all on or all off for all stages
    
    g_pipe_width              : natural := 1;    -- used for all stages.
    g_do_ifft                 : boolean := false;
    g_do_dif                  : boolean := false --when true a DIF butterflies are generated, when false a DIT butterflies are generated

    );

  port(
    i_clk                     : in  std_logic;
    i_reset                   : in  std_logic;
    
    i_data_real               : in  signed_array((2**g_parallel_datawidth_log2)-1 downto 0)(g_data_width-1 downto 0);
    i_data_imag               : in  signed_array((2**g_parallel_datawidth_log2)-1 downto 0)(g_data_width-1 downto 0); -- ignored if g_altiq_format=True
    i_data_valid              : in std_logic;
    
    i_pipe                    : in std_logic_vector(g_pipe_width-1 downto 0); -- for debug logic assumes pipe0=start and pipe1=last
    i_scale_schedule          : in std_logic_vector(g_parallel_datawidth_log2-1 downto 0);

    -- These go to the higher level to allow the stage to be accessed by the testbench
    o_dbg_stageI              : out signed_tensor(g_parallel_datawidth_log2 downto 0)((2**g_parallel_datawidth_log2)-1 downto 0)(g_max_datawidth-1 downto 0);
    o_dbg_stageQ              : out signed_tensor(g_parallel_datawidth_log2 downto 0)((2**g_parallel_datawidth_log2)-1 downto 0)(g_max_datawidth-1 downto 0);
    o_dbe_stage_data_valid    : out std_logic_vector(g_parallel_datawidth_log2 downto 0);
    o_dbg_stage_start         : out std_logic_vector(g_parallel_datawidth_log2 downto 0);
    o_dbg_stage_last          : out std_logic_vector(g_parallel_datawidth_log2 downto 0);
   
    o_data_real               : out signed_array((2**g_parallel_datawidth_log2)-1 downto 0)(g_output_width-1 downto 0);
    o_data_imag               : out signed_array((2**g_parallel_datawidth_log2)-1 downto 0)(g_output_width-1 downto 0);

    o_data_valid              : out std_logic;
    o_pipe                    : out std_logic_vector(g_pipe_width-1 downto 0);

    o_saturated               : out std_logic_vector(g_parallel_datawidth_log2 downto 0)
  );
end entity math_fft_par_stage_1_0;

architecture math_fft_par_stage_1_0_arch of math_fft_par_stage_1_0 is

-- determine how big our intermediate values should be by finding the max possible data width across all combinations
constant c_max_datawidth  : integer   := g_max_datawidth; --maximum(g_data_width,maximum(g_output_width,maximum(maxintarray(g_stagein_width),maxintarray(g_stageout_width))));
--type t_stage_array is array(natural range <>) of signed_array((2**g_parallel_datawidth_log2)-1 downto 0)(c_max_datawidth-1 downto 0);
--signal stageI             : t_stage_array(g_parallel_datawidth_log2+1 downto 0);
--signal stageQ             : t_stage_array(g_parallel_datawidth_log2+1 downto 0);
signal stageI             : signed_tensor(g_parallel_datawidth_log2+1 downto 0)((2**g_parallel_datawidth_log2)-1 downto 0)(g_max_datawidth-1 downto 0);
signal stageQ             : signed_tensor(g_parallel_datawidth_log2+1 downto 0)((2**g_parallel_datawidth_log2)-1 downto 0)(g_max_datawidth-1 downto 0);


signal saturated_flag     : std_logic_vector(g_parallel_datawidth_log2 downto 0);
signal stage_data_valid   : std_logic_vector(g_parallel_datawidth_log2+1 downto 0);
constant c_pipe_width     : integer := g_pipe_width+i_scale_schedule'length+1;
signal stage_pipe         : slv_array(g_parallel_datawidth_log2+1 downto 0)(c_pipe_width-1 downto 0);



begin

-- don't send the trivial stage..
o_dbg_stageI <= stageI(stageI'length-1 downto 1);
o_dbg_stageQ <= stageQ(stageQ'length-1 downto 1);
o_dbe_stage_data_valid  <= stage_data_valid(stage_data_valid'length-1 downto 1);
dbg_gen : for idx in 0 to g_parallel_datawidth_log2 generate
begin
  o_dbg_stage_start(idx)  <= stage_pipe(idx+1)(i_scale_schedule'length+1);
  o_dbg_stage_last(idx)   <= stage_pipe(idx+1)(i_scale_schedule'length+2);
end generate dbg_gen;

-- This block assumes we are in the terminal condition which occurs on DIT mode at the FIRST N stages of the FFT
-- and in DIF mode in the LAST N stages of the FFT (that will be handled by the higher level wrapper)
-- What this block needs to do is process ALL the remaining stages using only wire muxing to implement the flow graph.
-- This block only understands upto 32 parallel wires so it can generate upto a size 32 fft(ifft)
-- This also means we no longer need memory to store the upper lower halves or twiddle factor roms
-- Twiddle factors become constants to the butterfly, and we grab the data directly from the wires to do indexing
dif_terminal_gen : if g_do_dif generate
begin
  -- grab the input data;
  stageI(g_parallel_datawidth_log2+1)             <= resize_signedarray(i_data_real,c_max_datawidth);
  stageQ(g_parallel_datawidth_log2+1)             <= resize_signedarray(i_data_imag,c_max_datawidth);
  stage_data_valid(g_parallel_datawidth_log2+1)   <= i_data_valid;
  stage_pipe(g_parallel_datawidth_log2+1)         <= i_pipe & i_scale_schedule & "0"; -- never scale the trivial stage.

  -- Generate the Output data
  output_data_proc : process (i_clk)
  begin
    if rising_edge(i_clk) then
      o_data_real                                 <= resize_signedarray(stageI(0),g_output_width);
      o_data_imag                                 <= resize_signedarray(stageQ(0),g_output_width);
      o_data_valid                                <= stage_data_valid(0);
      o_saturated                                 <= saturated_flag;
      o_pipe                                      <= stage_pipe(0)(c_pipe_width-1 downto i_scale_schedule'length+1); 
      if i_reset='1' then
        o_data_valid                              <= '0';
      end if;
    end if;
  end process output_data_proc;
       

  dif_terminal_stage_gen : for stage in g_parallel_datawidth_log2 downto 0 generate
    -- the actual butterfly may have a different datawidth let's declare some specific stage signals we can resize into/outof.
    signal stage_data_inI     : signed_array((2**g_parallel_datawidth_log2)-1 downto 0)(g_stagein_width(stage)-1 downto 0);
    signal stage_data_outI    : signed_array((2**g_parallel_datawidth_log2)-1 downto 0)(g_stagein_width(stage)-1 downto 0);
    signal stage_data_inQ     : signed_array((2**g_parallel_datawidth_log2)-1 downto 0)(g_stageout_width(stage)-1 downto 0);
    signal stage_data_outQ    : signed_array((2**g_parallel_datawidth_log2)-1 downto 0)(g_stageout_width(stage)-1 downto 0);
    signal stage_valid_in     : std_logic;
    signal stage_valid_outV   : std_logic_vector((2**(g_parallel_datawidth_log2-1))-1 downto 0);
    signal stage_valid_out    : std_logic;
    signal stage_pipe_in      : std_logic_vector(c_pipe_width-1 downto 0);
    signal stage_pipe_outV    : slv_array((2**(g_parallel_datawidth_log2-1))-1 downto 0)(c_pipe_width-1 downto 0);
    signal stage_pipe_out     : std_logic_vector(c_pipe_width-1 downto 0);
    signal butterfly_saturated  : std_logic_vector((2**(g_parallel_datawidth_log2+1))-1 downto 0);
    signal scale_en           : std_logic;
  begin
    stage_data_inI            <= resize_signedarray(stageI(stage+1),g_stagein_width(stage)); --- Our input data comes from the stage with a higher number
    stage_data_inQ            <= resize_signedarray(stageQ(stage+1),g_stagein_width(stage)); --- Our input data comes from the stage with a higher number
    stageI(stage)             <= resize_signedarray(stage_data_outI,c_max_datawidth); -- we provide data to the next stage
    stageQ(stage)             <= resize_signedarray(stage_data_outQ,c_max_datawidth); -- we provide data to the next stage
    stage_valid_in            <= stage_data_valid(stage+1);
    stage_valid_out           <= stage_valid_outV(0);
    stage_data_valid(stage)   <= stage_valid_out; 
    stage_pipe_in             <= stage_pipe(stage+1);
    stage_pipe_out            <= stage_pipe_outV(0);
    stage_pipe(stage)         <= stage_pipe_out;
    scale_en                  <= stage_pipe_in(stage);
    
    par_stage_blk : block
    begin
      trivial_casegen : if stage = 0 generate
        -- Just pass our data/pipe/valid/out;
        -- This case doesn't use a butterfly and is just the terminal case FFT size 1 = Data in.
        stage_data_outI         <= resize_signedarray(stage_data_inI,g_stageout_width(stage));
        stage_data_outQ         <= resize_signedarray(stage_data_inQ,g_stageout_width(stage));
        stage_valid_outV(0)     <= stage_valid_in;
        stage_pipe_outV(0)      <= stage_pipe_in;
        saturated_flag(0)       <= '0';
        assert g_stageout_width(stage)>=g_stagein_width(stage) report "FFTstage0:Stage0: Output width not >= input width possible roll-over" severity failure; 
        assert g_stageout_width(stage)<=g_output_width report "FFTstage0:Stage0: Output width not <= output width of wrapper" severity failure;

      else generate
        
        sat_flag_proc : process (i_clk)
        begin
          if rising_edge(i_clk) then
            saturated_flag(stage)   <= or(butterfly_saturated);
            
          end if;
        end process sat_flag_proc;

        -- here we compare our output width to the next stage's input width
        -- normally these should be the same, but if the user did something wrong we need inputwidth >= outwidth to avoid an uncontrolled rollover
        assert g_stagein_width(stage-1)>=g_stageout_width(stage) report "FFTstage0:StageN: Output width of stage " & integer'image(stage) & " exceed input width of stage " & integer'image(stage-1)  severity failure;
        -- Because we are actively doing logic here we need not check for saturation of g_stageout_width(stage) vs g_stagein_width(stage)
        -- That will be verified by the actual butterflies and asserted at runtime if it's a problem.
        -- It's a real stage and we need butterflies!
        dif_butterfly_gen : for butidx in 0 to (2**(g_parallel_datawidth_log2-1))-1 generate
          
        begin
          dif_butterflyinst : entity siriushdl.math_fft_butterfly_1_0
            generic map(
              g_is_xilinx         => g_is_xilinx,
              g_data_width        => g_stagein_width(stage),
              g_twiddle_width     => g_twiddle_width(stage),
              g_altiq_format      => FALSE, -- we don't currently support altI/Q format, but version 2.0 might =c)
              g_do_rounding       => g_do_rounding,
              g_do_saturation     => g_do_saturation,
              g_output_width      => g_stageout_width(stage),
              g_bits_to_round_off => g_bits_to_round_off(stage),
              g_pipe_width        => c_pipe_width,
              g_do_dif            => g_do_dif
            )
            port map(
              i_clk               => i_clk,
              i_reset             => i_reset,
              i_xa_real           => stage_data_inI(gen_terminal_idxA(2**(stage),butidx,2**g_parallel_datawidth_log2)),
              i_xa_imag           => stage_data_inQ(gen_terminal_idxA(2**(stage),butidx,2**g_parallel_datawidth_log2)),
              i_xb_real           => stage_data_inI(gen_terminal_idxB(2**(stage),butidx,2**g_parallel_datawidth_log2)),
              i_xb_imag           => stage_data_inQ(gen_terminal_idxB(2**(stage),butidx,2**g_parallel_datawidth_log2)),
              i_twiddleI          => gen_twiddle_factor(butidx,2**(stage-1),g_twiddle_width(stage),g_do_ifft,TRUE),  -- gen_twiddle_factor(k: integer; fftsize: integer; constant twiddle_width : integer; constant do_ifft : boolean; constant gen_real : boolean)
              i_twiddleQ          => gen_twiddle_factor(butidx,2**(stage-1),g_twiddle_width(stage),g_do_ifft,FALSE),
              i_scale_en          => scale_en,
              i_imag_real_n       => '0', -- not used  because g_altiq_format = false;
              i_data_valid        => stage_valid_in,
              i_pipe              => stage_pipe_in,
              o_ya_data_real      => stage_data_outI(gen_terminal_idxA(2**(stage),butidx,2**g_parallel_datawidth_log2)),
              o_ya_data_imag      => stage_data_outQ(gen_terminal_idxA(2**(stage),butidx,2**g_parallel_datawidth_log2)),
              o_yb_data_real      => stage_data_outI(gen_terminal_idxB(2**(stage),butidx,2**g_parallel_datawidth_log2)),
              o_yb_data_imag      => stage_data_outQ(gen_terminal_idxB(2**(stage),butidx,2**g_parallel_datawidth_log2)),
              o_imag_real_n       => open,
              o_data_valid        => stage_valid_outV(butidx),
              o_pipe              => stage_pipe_outV(butidx),
              o_iq_sequence_error => open, -- this can't happen because g_altiq_Format = false./
              o_saturated         => butterfly_saturated((butidx+1)*4-1 downto (butidx*4))
            );
        end generate dif_butterfly_gen;
      end generate trivial_casegen;
    end block par_stage_blk;
  end generate dif_terminal_stage_gen;
else generate --- DIT Case

end generate dif_terminal_gen;
      


      






end architecture math_fft_par_stage_1_0_arch;
