--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  math_complex_mult_altiq_dual_1_0
-- Created by: Matthew Schiller
-- Created on: December 29, 2022
-- Description: Implements a complex multiplier
-- Features
-- Input A = 19 bits or less (Intel =19, Xilinx = 18)
-- Input B = 18 bits or less 
--
-- Inputs can be are time-multiplexed I then Q
-- Intended for use with Intel AGILEX DSPs in Intel mode and Versal Premium in Xilinx MOde
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
--
--
-- Interface:
--                   ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┆┌──┐  ┌──┐  ┌──┐  ┆┌──┐  ┌──┐  ┌──┐  ┌──┐  ┆┌──┐  ┌──┐  ┌──┐
--i_clk            : ┘  └──┘  └──┘  └──┘  └──┘  └──┆┘  └──┘  └──┘  └──┆┘  └──┘  └──┘  └──┘  └──┆┘  └──┘  └──┘  └──
--                   xxxxxxxxxxxx╱    ╲╱    ╲xxxxxx┆xxxxxxxxxxxxxxxxxx┆xxxxxx╱    ╲╱    ╲xxxxxx┆xxxxxxxxxxxxxxxxxx
--i_dataA(n)       : xxxxxxxxxxxx╲AI1 ╱╲AQ1 ╱xxxxxx┆xxxxxxxxxxxxxxxxxx┆xxxxxx╲AI2 ╱╲AQ2 ╱xxxxxx┆xxxxxxxxxxxxxxxxxx
--                   xxxxxxxxxxxx╱    ╲╱    ╲xxxxxx┆xxxxxxxxxxxxxxxxxx┆xxxxxx╱    ╲╱    ╲xxxxxx┆xxxxxxxxxxxxxxxxxx
--i_dataB(n)       : xxxxxxxxxxxx╲BI1 ╱╲BQ1 ╱xxxxxx┆xxxxxxxxxxxxxxxxxx┆xxxxxx╲BI2 ╱╲BQ2 ╱xxxxxx┆xxxxxxxxxxxxxxxxxx
--                   ┐           ┌───────────┐     ┆                  ┆      ┌───────────┐     ┆
--i_data_valid     : ────────────┘           └─────┆──────────────────┆──────┘           └─────┆──────────────────
--                   ┐                 ┌─────┐     ┆                  ┆            ┌─────┐     ┆
--i_time_mult_flag : ──────────────────┘     └─────┆──────────────────┆────────────┘     └─────┆──────────────────
--
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆╱    ╲╱    ╲xxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx┆╱    ╲╱    ╲xxxxxx
--o_data(n)        : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆╲OI1 ╱╲OQ1 ╱xxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx┆╲OI2 ╱╲OQ2 ╱xxxxxx
--                   ┐                             ┆┌───────────┐     ┆                        ┆┌───────────┐
--o_data_valid     : ──────────────────────────────┆┘           └─────┆────────────────────────┆┘           └─────
--                   ┐                             ┆      ┌─────┐     ┆                        ┆      ┌─────┐
--o_time_mult_flag : ──────────────────────────────┆──────┘     └─────┆────────────────────────┆──────┘     └─────


--
-- Note: The I/Q pairs MUST occur as pairs  It's an error to provide I and then drop the valid between I/Q
-- The multiplier will assert an error if this occurs and will produce invalid data.
-- Data on Channel 0 and 1 must arrives together
-- Note The pipeline delay is not constant depending on the xilinx/intel flag.  Xilinx has longer delay.


library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
--library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;

entity math_complex_mult_altiq_dual_1_0 is
  generic (
    g_is_xilinx               : boolean;  -- When true= a Xilinx (versal) is targeted, when false = an Intel AgileX is targeted
    -- Xilinx has ~2 cycles more latency than Intel.  Be sure to use the pipe input/output to match delay on any signals as needed

    g_inputA_width            : integer range 1 to 19;  
    g_inputB_width            : integer range 1 to 18;
    g_pipe_width              : natural := 1

    );
  
  port(
    i_clk                     : in  std_logic;
    i_reset                   : in  std_logic; -- Assert for 8 cycles to be sure Multiplier is completely cleared.
    
    i_dataA                   : in  signed_array(1 downto 0)(g_inputA_width-1 downto 0);  --Ch0/1 operrand A I/Q, eg a/b in (a+bj) * (c+dj)
    i_dataB                   : in  signed_array(1 downto 0)(g_inputB_width-1 downto 0);  --Ch0/1 operrand B I/Q, eg c/d in (a+bj) * (c+dj)
    i_time_mult_flag          : in  std_logic;  -- when '0' input is "real" on time multiplexed inputs, when '1' input is imaginary.  Ignored if  g_use_timemultiplexed_IQ=false
    i_data_valid              : in  std_logic;  -- when g_use_timemultiplexed_IQ=false this is only pipelined through and does not affect logic.
    i_pipe                    : in  std_logic_vector(g_pipe_width-1 downto 0) := (others => '0');
    
    
    o_data                    : out signed_array(1 downto 0)(g_inputA_width+g_inputB_width downto 0);

    o_time_mult_flag          : out std_logic;
    o_data_valid              : out std_logic; -- when 0 output is "real" (I) when '1' output is "imag" (Q).  Basically TLAST for each pair.
    o_pipe                    : out std_logic_vector(g_pipe_width-1 downto 0);

    o_iq_sequence_error       : out std_logic
  );
end entity math_complex_mult_altiq_dual_1_0;

architecture math_complex_mult_altiq_dual_1_0_arch of math_complex_mult_altiq_dual_1_0 is
signal dataA_real                 : signed_array(1 downto 0)(g_inputA_width-1 downto 0);
signal dataB_real                 : signed_array(1 downto 0)(g_inputB_width-1 downto 0);
signal dataA_real_d1              : signed_array(1 downto 0)(g_inputA_width-1 downto 0);
signal dataB_real_d1              : signed_array(1 downto 0)(g_inputB_width-1 downto 0);
signal dataA_imag_d1              : signed_array(1 downto 0)(g_inputA_width-1 downto 0);
signal dataB_imag_d1              : signed_array(1 downto 0)(g_inputB_width-1 downto 0);
signal data_valid                 : std_logic;
signal data_valid_d1              : std_logic;
signal stage_flag                 : std_logic;
signal multin0A                   : signed_array(1 downto 0)(g_inputA_width-1 downto 0);
signal multin1A                   : signed_array(1 downto 0)(g_inputA_width-1 downto 0);
signal multin0B                   : signed_array(1 downto 0)(g_inputB_width-1 downto 0);
signal multin1B                   : signed_array(1 downto 0)(g_inputB_width-1 downto 0);
signal multin_stage               : std_logic;
signal multin_valid               : std_logic;
signal multin_pipeD               : slv_array(2 downto 0)(g_pipe_width-1 downto 0);
signal multin_pipe                : std_logic_vector(g_pipe_width-1 downto 0);
begin

reorder_shift_register : process (i_clk)
variable real_data_latched : std_logic := '0';
begin
  if rising_edge(i_clk) then
    o_iq_sequence_error       <= '0';
    data_valid                <= i_data_valid;
    data_valid_d1             <= data_valid;
    dataA_real_d1             <= dataA_real;
    dataB_real_d1             <= dataB_real;
    stage_flag                <= not stage_flag;
    multin_pipeD              <= multin_pipeD(multin_pipeD'length-2 downto 0) & i_pipe;
    if i_data_valid='1' then
      
      -- pipe 0;
      if i_time_mult_flag='0' then
        if real_data_latched = '1' then
          o_iq_sequence_error <= '1';
        end if;
        dataA_real            <= i_dataA;
        dataB_real            <= i_dataB;
        real_data_latched     := '1';
        
      else
        -- Pipeline the real data
        -- pipe 1;
        if real_data_latched='0' then
          o_iq_sequence_error <= '1';
        end if;
        real_data_latched     := '0';
        dataA_imag_d1         <= i_dataA;
        dataB_imag_d1         <= i_dataB;
        stage_flag            <= '0'; -- force this to the correct state so that we serialize the data as expected.
      end if;
    else
      if real_data_latched = '1' then
        o_iq_sequence_error   <= '1';
        real_data_latched     := '0';
      end if;
    end if;
    multin_valid              <= '0';
    if data_valid_d1='1' then
      if g_is_xilinx=false then
        -- in Intel mode we present the data twice to the DSPs see Generate below for timing diagram
        if stage_flag = '0' then
          multin_stage          <= '0';
          multin_valid          <= '1';
          multin0A              <= dataA_real_d1;
          multin0B              <= dataB_real_d1;
          multin1A              <= dataA_imag_d1;
          multin1B              <= dataB_imag_d1;
        else
          multin_stage          <= '1';
          multin_valid          <= '1';
          multin0A              <= dataA_real_d1;
          multin0B              <= dataB_imag_d1;
          multin1A              <= dataA_imag_d1;
          multin1B              <= dataB_real_d1;
        end if;
      else
        -- in Xilinx Mode we actually use the DSPComplex, since it's already optimally using 2x multipliers
        -- But since it can process 2x the data we pack data to use a single no multiplexed cmplex mult
        -- So instead of presenting the same data once, we only use multinXX(0)
        -- and pack all the data in, but we use the stage_flag to alternate between Ch0 and Ch1
        if stage_flag='0' then
          multin_stage          <= '0';
          multin_valid          <= '1';
          multin0A(0)           <= dataA_real_d1(0);
          multin0B(0)           <= dataB_real_d1(0);
          multin1A(0)           <= dataA_imag_d1(0);
          multin1B(0)           <= dataB_imag_d1(0);
        else
          multin_stage          <= '1';
          multin_valid          <= '1';
          multin0A(0)           <= dataA_real_d1(1);
          multin0B(0)           <= dataB_real_d1(1);
          multin1A(0)           <= dataA_imag_d1(1);
          multin1B(0)           <= dataB_imag_d1(1);
        end if;
      end if;  
    end if;
    if i_reset='1' then
      stage_flag                <= '0';
      data_valid                <= '0';
      data_valid_d1             <= '0';
      multin_valid              <= '0';
      multin_stage              <= '0';
      o_iq_sequence_error       <= '0';
      real_data_latched         := '0';
    end if;
  end if;
end process reorder_shift_register;
multin_pipe                   <= multin_pipeD(multin_pipeD'length-1);

versal_generate_tm_gen : if g_is_xilinx generate
signal versal_pipe_in       : std_logic_vector(g_pipe_width downto 0);
signal versal_multout_pipe  : std_logic_vector(g_pipe_width downto 0);
signal versal_pipe_delay    : std_logic_vector(g_pipe_width-1 downto 0);
signal versal_multout_stage : std_logic;
signal versal_mult_real     : signed(g_inputA_width+g_inputB_width downto 0);
signal versal_mult_imag     : signed(g_inputA_width+g_inputB_width downto 0);
signal multout_tempA        : signed(g_inputA_width+g_inputB_width downto 0);
signal multout_tempB        : signed(g_inputA_width+g_inputB_width downto 0);

signal versal_mult_valid    : std_logic;
begin
-- In Versal mode the reorder shift register time-multiplexes data onto a single multin channel which we then pass to the non-time multiplexed
-- complex multiplier to do the processing.
-- We'll then need to serialize the output again.  because the serialization is CH0Ch1, instead of I/Q
--                   ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┆┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐
--i_clk            : ┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──┆┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──
--                   xxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxx╱    ╲╱    ╲xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--i_dataA(0)       : xxxxxxxxxxxx╲AI1 ╱╲AQ1 ╱xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxx╲AI3 ╱╲AQ3 ╱xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--                   xxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxx╱    ╲╱    ╲xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--i_dataB(0)       : xxxxxxxxxxxx╲BI1 ╱╲BQ1 ╱xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxx╲BI3 ╱╲BQ3 ╱xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--                   xxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxx╱    ╲╱    ╲xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--i_dataA(1)       : xxxxxxxxxxxx╲AI2 ╱╲AQ2 ╱xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxx╲AI4 ╱╲AQ4 ╱xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--                   xxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxx╱    ╲╱    ╲xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--i_dataB(1)       : xxxxxxxxxxxx╲BI2 ╱╲BQ2 ╱xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxx╲BI4 ╱╲BQ4 ╱xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--                               ┌───────────┐                             ┆      ┌───────────┐
--i_data_valid     : ────────────┘           └─────────────────────────────┆──────┘           └─────────────────────────────
--                                     ┌─────┐                             ┆            ┌─────┐
--i_time_mult_flag : ──────────────────┘     └─────────────────────────────┆────────────┘     └─────────────────────────────
--
--                                                       ┌─────┐           ┆                              ┌─────┐
--MultIn_Stage     : ────────────────────────────────────┘     └───────────┆──────────────────────────────┘     └───────────
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx
--MultIn0A(0)      : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╲AI1 ╱╲AI2 ╱xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╲AI3 ╱╲AI4 ╱xxxxxxxxxxxx
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx
--MultIn0B(0)      : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╲BI1 ╱╲BI2 ╱xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╲BI3 ╱╲BI4 ╱xxxxxxxxxxxx
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx
--MultIn1A(0)      : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╲AQ1 ╱╲AQ2 ╱xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╲AQ3 ╱╲AQ4 ╱xxxxxxxxxxxx
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx
--MultIn1B(0)      : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╲BQ1 ╱╲BQ2 ╱xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╲BQ3 ╱╲BQ4 ╱xxxxxxxxxxxx
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--MultIn0A(1)      : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--MultIn0B(1)      : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--MultIn1A(1)      : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--MultIn1B(1)      : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx



versal_pipe_in <= multin_stage & multin_pipe;
cmult_xilinx : entity siriushdl.math_complex_mult_1_0
  generic map(
    g_is_xilinx    => g_is_xilinx,
    g_inputA_width => g_inputA_width,
    g_inputB_width => g_inputB_width,
    g_conjB        => false,
    g_pipe_width   => versal_pipe_in'length
  )
  port map(
    i_clk        => i_clk,
    i_dataA_real => multin0A(0),
    i_dataA_imag => multin1A(0),
    i_dataB_real => multin0B(0),
    i_dataB_imag => multin1B(0),
    i_data_valid => multin_valid,
    i_pipe       => versal_pipe_in,
    o_data_real  => versal_mult_real,
    o_data_imag  => versal_mult_imag,
    o_data_valid => versal_mult_valid,
    o_pipe       => versal_multout_pipe
  );
  versal_multout_stage  <= versal_multout_pipe(g_pipe_width);

versal_reserialize : process (i_clk)
variable tempA_valid : std_logic := '0';
variable tempB_valid : std_logic := '0';
begin
  if rising_edge(i_clk) then
    -- Data is Altenating Ch0/CH1 but we need to alternate I/Q
    o_data_valid      <= '0';
    versal_pipe_delay <= versal_multout_pipe(g_pipe_width-1 downto 0);
    o_pipe            <= versal_pipe_delay;
    o_time_mult_flag  <= '0';
    if tempA_valid='1' and tempB_valid='1' then
      -- we already had stored data for imaginary from the previous data sample and need to output it.
      o_data(0)       <= multout_tempB; -- output channel 0 imag
      o_data(1)       <= multout_tempA;
      tempA_valid     := '0';
      tempB_valid     := '0';
      o_data_valid    <= '1';
      o_time_mult_flag<= '1';
    end if;
    if versal_mult_valid='1' then
      if versal_multout_stage='0' then
        -- the imaginary part could come out here, but will be handled above if needed
        multout_tempA     <= versal_mult_real; -- Store channel 0 real
        multout_tempB     <= versal_mult_imag; -- store channel 0 imag;

        tempA_valid       := '1';
        tempB_valid       := '1';
      else
        -- we can now output both real parts, this overrides logic above that writes imaginary
        -- we force the flags still high.
        o_time_mult_flag  <= '0';
        o_data_valid      <= '1';
        o_data(0)         <= multout_tempA;
        o_data(1)         <= versal_mult_real;
        multout_tempA     <= versal_mult_imag;
        tempA_valid       := '1';
        tempB_valid       := '1'; 
      end if;
    end if;
    if i_reset='1' then
      tempA_valid         := '0';
      tempB_valid         := '0';
      o_data_valid        <= '0';
      o_time_mult_flag    <= '0';
    end if;
  end if;
end process versal_reserialize;

      

end generate versal_generate_tm_gen;

agilex_generate_tm_gen : if g_is_xilinx=false generate
  -- In time mult mode we serialize the use of 2 DSPs to implement the standard multiplication
  -- Iout = AI*BI - AQ*BQ
  -- Qout = AI*BQ + BI*AQ
  --
  -- Because of the differences in Intel Vs Xilinx the way the serialization
  -- Occurs differs
  -- In Intel we target Multiplier-Adder Sum Mode
  -- As documented at https://www.intel.com/content/www/us/en/docs/programmable/683037/21-2/multiplier-adder-sum-mode.html
  --
  -- In this mode we need to present all the terms that get added together to form the Iout first
  -- and then all the terms that generate the Qoutput
  -- There fore the 2 multipliers are processing BOTH I and Q in time multiplexed way
  -- The output gets presummed before the output register
  -- 
  --
  -- we need a LUT based data reorder process to fix up the data to look like this:
  -- (Note this is actually done above.)
--                   ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┆┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐  ┌──┐
--i_clk            : ┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──┆┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──┘  └──
--                   xxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxx╱    ╲╱    ╲xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--i_dataA(n)       : xxxxxxxxxxxx╲AI1 ╱╲AQ1 ╱xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxx╲AI2 ╱╲AQ2 ╱xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--                   xxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxx╱    ╲╱    ╲xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--i_dataB(n)       : xxxxxxxxxxxx╲BI1 ╱╲BQ1 ╱xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx┆xxxxxx╲BI2 ╱╲BQ2 ╱xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
--                               ┌───────────┐                             ┆      ┌───────────┐
--i_data_valid     : ────────────┘           └─────────────────────────────┆──────┘           └─────────────────────────────
--                                     ┌─────┐                             ┆            ┌─────┐
--i_time_mult_flag : ──────────────────┘     └─────────────────────────────┆────────────┘     └─────────────────────────────
--
--                                                       ┌─────┐           ┆                              ┌─────┐
--MultIn_Stage     : ────────────────────────────────────┘     └───────────┆──────────────────────────────┘     └───────────
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx
--MultIn0A(n)      : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╲AI1 ╱╲AI1 ╱xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╲AI2 ╱╲AI2 ╱xxxxxxxxxxxx
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx
--MultIn0B(n)      : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╲BI1 ╱╲BQ1 ╱xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╲BI2 ╱╲BQ2 ╱xxxxxxxxxxxx
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx
--MultIn1A(n)      : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╲AQ1 ╱╲AQ1 ╱xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╲AQ2 ╱╲AQ2 ╱xxxxxxxxxxxx
--                   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╱    ╲╱    ╲xxxxxxxxxxxx
--MultIn1B(n)      : xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx╲BQ1 ╱╲BI1 ╱xxxxxxxxxxxx┆xxxxxxxxxxxxxxxxxxxxxxxx╲BQ2 ╱╲BI2 ╱xxxxxxxxxxxx
--
--

signal multin0A_d1                    : signed_array(1 downto 0)(g_inputA_width-1 downto 0);
signal multin1A_d1                    : signed_array(1 downto 0)(g_inputA_width-1 downto 0);
signal multin0B_d1                    : signed_array(1 downto 0)(g_inputB_width-1 downto 0);
signal multin1B_d1                    : signed_array(1 downto 0)(g_inputB_width-1 downto 0);
signal multin0A_d2                    : signed_array(1 downto 0)(g_inputA_width-1 downto 0);
signal multin1A_d2                    : signed_array(1 downto 0)(g_inputA_width-1 downto 0);
signal multin0B_d2                    : signed_array(1 downto 0)(g_inputB_width-1 downto 0);
signal multin1B_d2                    : signed_array(1 downto 0)(g_inputB_width-1 downto 0);
signal multin0A_d3                    : signed_array(1 downto 0)(g_inputA_width-1 downto 0);
signal multin1A_d3                    : signed_array(1 downto 0)(g_inputA_width-1 downto 0);
signal multin0B_d3                    : signed_array(1 downto 0)(g_inputB_width-1 downto 0);
signal multin1B_d3                    : signed_array(1 downto 0)(g_inputB_width-1 downto 0);
signal stage_d                        : std_logic_vector(2 downto 0);
signal agilex_pipe                    : slv_array(2 downto 0)(g_pipe_width downto 0);
signal multa                          : signed_array(1 downto 0)(g_inputA_width+g_inputB_width-1 downto 0);
signal multb                          : signed_array(1 downto 0)(g_inputA_width+g_inputB_width-1 downto 0);
begin

  -- show these as async to help tools recognize that they are the same regardless of add/sub.
  multa(0)                              <= multin0A_d3(0)*multin0B_d3(0);
  multa(1)                              <= multin0A_d3(1)*multin0B_d3(1);
  multb(0)                              <= multin1A_d3(0)*multin1B_d3(0);
  multb(1)                              <= multin1A_d3(1)*multin1B_d3(1);
  agilex_dsp : process (i_clk)
  begin
    if rising_edge(i_clk) then
      agilex_pipe(0)                    <= multin_valid & multin_pipe;
      agilex_pipe(2 downto 1)           <= agilex_pipe(1 downto 0); 
      stage_d                           <= stage_d(1 downto 0) & multin_stage;
      multin0A_d1                       <= multin0A;
      multin1A_d1                       <= multin1A;
      multin0B_d1                       <= multin0B;
      multin1B_d1                       <= multin1B;
      
      multin0A_d2                       <= multin0A_d1;
      multin1A_d2                       <= multin1A_d1;
      multin0B_d2                       <= multin0B_d1;
      multin1B_d2                       <= multin1B_d1;

      multin0A_d3                       <= multin0A_d2;
      multin1A_d3                       <= multin1A_d2;
      multin0B_d3                       <= multin0B_d2;
      multin1B_d3                       <= multin1B_d2;
    
      o_time_mult_flag                  <= stage_d(2);
      o_data_valid                      <= agilex_pipe(2)(g_pipe_width);
      o_pipe                            <= agilex_pipe(2)(g_pipe_width-1 downto 0);
      for idx in 0 to 1 loop
        if stage_d(2)='0' then
          -- the real part subtracts
          o_data(idx)                   <= resize(multa(idx),g_inputA_width+g_inputB_width+1) - resize(multb(idx),g_inputA_width+g_inputB_width+1);
        else
          -- the imaginary part adds
          o_data(idx)                   <= resize(multa(idx),g_inputA_width+g_inputB_width+1) + resize(multb(idx),g_inputA_width+g_inputB_width+1);
        end if;                      
      end loop;
      if i_reset='1' then
        o_data_valid        <= '0';
        o_time_mult_flag    <= '0';
      end if;
    end if;
  end process agilex_dsp;

end generate agilex_generate_tm_gen;




        
          

end architecture math_complex_mult_altiq_dual_1_0_arch;
