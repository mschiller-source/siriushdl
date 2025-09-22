--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Implements up to a 51 x 36 multiplier using Intel Agilex variable precision DSP blocks.
-- An optional mod 2**g_output_width is performed if g_output_width < g_inputA_width + g_inputB_width.
-- If g_output_width > g_inputA_width + g_inputB_width, the outputs bits above g_inputA_width + g_inputB_width will be 0.
-- Latency and utilization are controlled through g_output_width as well. Consult the table below:
--
--    DSP blocks  |  Latency  |  g_output_width range
--    -----------------------------------------------
--         1      |     5     |        1 - 17
--         2      |     9     |            18
--         3      |    13     |       19 - 34
--         4      |    17     |            35
--         5      |    21     |       36 - 52
--         6      |    25     |       53 - 87
--
-- Algorithm
--    1. Break up the inputs into pieces
--        p_final = (a[50:34] & a[33:17] & a[16:0]) x (b[35:18] & b[17:0])
--
--    2. Create 6 partial products
--        a[16:0]  x b[17:0]  = ab0[34:0] << 0  = p0[34:0]
--        a[33:17] x b[17:0]  = ab1[34:0] << 17 = p1[51:0] (of which only [51:17] has significance)
--        b[35:18] x a[16:0]  = ab2[34:0] << 18 = p2[52:0] (of which only [52:18] has significance)
--        a[50:34] x b[17:0]  = ab3[34:0] << 34 = p3[68:0] (of which only [68:34] has significance)
--        b[35:18] x a[33:17] = ab4[34:0] << 35 = p4[69:0] (of which only [69:35] has significance)
--        a[50:34] x b[35:18] = ab5[34:0] << 52 = p5[86:0] (of which only [86:52] has significance)
--
--    4. Add partial products that overlap in significance
--        p0[34:17]   is added to p1[51:17] = p_i1[52:17] (36 bits)
--        p_i1[52:18] is added to p2[52:18] = p_i2[53:18]    .
--        p_i2[53:34] is added to p3[68:34] = p_i3[69:34]    .
--        p_i3[69:35] is added to p4[69:35] = p_i4[70:35]    .
--        p_i4[70:52] is added to p5[86:52] = p_i5[87:52]    .
--
--        Note: the actual product will be on the range [86:0] even though p_i5 assigns bit 87
--
--    5. Assign outputs
--        p0[16:0]    is used directly as p_final[16:0]
--        p_i1[17]    is used directly as p_final[17]
--        p_i2[33:18] is used directly as p_final[33:18]
--        p_i3[34]    is used directly as p_final[34]
--        p_i4[51:35] is used directly as p_final[51:35]
--        p_i5[86:52] is used directly as p_final[86:52]
--
--  Implementation
--    Map these steps to a DSP pipeline using Intel Agilex variable precision DSP blocks
--    Some steps above can be combined using a multiply and add function of the DSP blocks
--
--        Stage 0: (a[16:0] x b[17:0]) = p0[34:0] (4 clocks of latency)
--
--        Stage 1 a/b input slices must be delayed by 4 clocks 
--        Stage 1: p1(a[33:17] x b[17:0])  + p0[34:17] = p_i1[52:17] (4 clocks of latency)
--
--        Stage 2 a/b input slices must be delayed by 8 clocks 
--        Stage 2: p2(b[35:18] x a[16:0])  + p_i1[51:18] = p_i2[53:18] (4 clocks of latency)
--
--        Stage 3 a/b input slices must be delayed by 12 clocks 
--        Stage 3: p3(a[50:34] x b[17:0])  + p_i2[53:34] = p_i3[69:34] (4 clocks of latency)
--
--        Stage 4 a/b input slices must be delayed by 16 clocks 
--        Stage 4: p4(b[35:18] x a[33:17])  + p_i3[69:35] = p_i4[70:35] (4 clocks of latency)
--
--        Stage 5 a/b input slices must be delayed by 20 clocks 
--        Stage 5: p5(a[50:34] x b[35:18])  + p_i4[70:52] = p_i5[87:52] (4 clocks of latency)
--  
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.all;

entity math_mult_wide_1_0 is
  generic(
    g_inputA_width : natural range 1 to 51;
    g_inputB_width : natural range 1 to 36;
    g_output_width : natural range 1 to 87;
    g_pipe_width   : natural := 1
  );
  port(
    i_clk          : in  std_logic;
    
    i_dataA        : in  unsigned(g_inputA_width-1 downto 0);
    i_dataB        : in  unsigned(g_inputB_width-1 downto 0);
    i_data_valid   : in  std_logic;
    i_pipe         : in  std_logic_vector(g_pipe_width-1 downto 0) := (others => '0');
        
    o_data         : out unsigned(g_output_width-1 downto 0);
    o_data_valid   : out std_logic;
    o_pipe         : out std_logic_vector(g_pipe_width-1 downto 0)
  );
end entity math_mult_wide_1_0;

architecture rtl of math_mult_wide_1_0 is

  --------------------------------------------
  -- Functions
  --------------------------------------------
  function f_get_stages(output_width : natural) return boolean_array is
    variable v_stage_gen    : boolean_array(5 downto 0) := (others=>false);
  begin
    -- Always generate the first stage
    v_stage_gen(0) := true;

    if(output_width>17) then
      v_stage_gen(1) := true;
    end if;

    if(output_width>18) then
      v_stage_gen(2) := true;
    end if;

    if(output_width>34) then
      v_stage_gen(3) := true;
    end if;

    if(output_width>35) then
      v_stage_gen(4) := true;
    end if;

    if(output_width>52) then
      v_stage_gen(5) := true;
    end if;

    return v_stage_gen;
  end function;

  function f_get_pipe_latency(stage_gen : boolean_array) return natural is
  begin
    if(stage_gen(5)) then
      return 24+1;
    elsif(stage_gen(4)) then
      return 20+1;
    elsif(stage_gen(3)) then
      return 16+1;
    elsif(stage_gen(2)) then
      return 12+1;
    elsif(stage_gen(1)) then
      return 8+1;
    else
      return 4+1;
    end if;
  end function;


  --------------------------------------------
  -- Constants
  --------------------------------------------
  constant c_max_supported_stages : natural := 6;
  constant c_stage_gen            : boolean_array(c_max_supported_stages-1 downto 0) := f_get_stages(g_output_width);
  constant c_max_pipe_lat         : natural := f_get_pipe_latency((0 to c_max_supported_stages-1 => true));
  constant c_real_pipe_lat        : natural := f_get_pipe_latency(c_stage_gen);

  --------------------------------------------
  -- Signals
  --------------------------------------------
  -- Input Pipes
  signal pipe_d             : slv_array(c_max_pipe_lat-1 downto 0)(g_pipe_width-1 downto 0);
  signal data_valid_pipe    : std_logic_vector(c_max_pipe_lat-1 downto 0);
  signal a_50_34_pipe       : unsigned_array(c_max_pipe_lat-1 downto 0)(50 downto 34);
  signal a_33_17_pipe       : unsigned_array(c_max_pipe_lat-1 downto 0)(33 downto 17);
  signal a_16_0_pipe        : unsigned_array(c_max_pipe_lat-1 downto 0)(16 downto 0);
  signal b_35_18_pipe       : unsigned_array(c_max_pipe_lat-1 downto 0)(35 downto 18);
  signal b_17_0_pipe        : unsigned_array(c_max_pipe_lat-1 downto 0)(17 downto 0);

  -- Output Pipes
  signal p0_pipe            : unsigned_array(c_max_pipe_lat-1 downto 4)(34 downto 0);
  signal p_i1_pipe          : unsigned_array(c_max_pipe_lat-1 downto 4)(52 downto 17);
  signal p_i2_pipe          : unsigned_array(c_max_pipe_lat-1 downto 4)(53 downto 18);
  signal p_i3_pipe          : unsigned_array(c_max_pipe_lat-1 downto 4)(69 downto 34);
  signal p_i4_pipe          : unsigned_array(c_max_pipe_lat-1 downto 4)(70 downto 35);
  signal p_i5_pipe          : unsigned_array(c_max_pipe_lat-1 downto 4)(87 downto 52);

  -- Intermediates
  signal p0_34_17           : unsigned(34 downto 17);
  signal p_i1_52_18         : unsigned(52 downto 18);
  signal p_i2_53_34         : unsigned(53 downto 34);
  signal p_i3_69_35         : unsigned(69 downto 35);
  signal p_i4_70_52         : unsigned(70 downto 52);
  signal p_i5_86_52         : unsigned(86 downto 52); -- @suppress "Signal p_i5_86_52 is never read"

  signal o_data_max         : unsigned(86 downto 0);
begin
  p_data_pipe : process(i_clk)
  begin
    if(i_clk'event and i_clk='1') then
      data_valid_pipe(0)                     <= i_data_valid;
      data_valid_pipe(c_max_pipe_lat-1 downto 1) <= data_valid_pipe(c_max_pipe_lat-2 downto 0);

      pipe_d(0) <= i_pipe;
      pipe_d(c_max_pipe_lat-1 downto 1) <= pipe_d(c_max_pipe_lat-2 downto 0);

      if(g_inputA_width>34) then
        a_50_34_pipe(0) <= resize(i_dataA(i_dataA'left downto 34),a_50_34_pipe(0)'length);
      else -- g_inputA_width<=34
        a_50_34_pipe(0) <= to_unsigned(0, a_50_34_pipe(0)'length);
      end if;
      a_50_34_pipe(c_max_pipe_lat-1 downto 1) <= a_50_34_pipe(c_max_pipe_lat-2 downto 0);

      if(g_inputA_width>17) then
        a_33_17_pipe(0) <= resize(i_dataA(i_dataA'left downto 17),a_33_17_pipe(0)'length);
      else -- g_inputA_width<=17
        a_33_17_pipe(0) <= to_unsigned(0, a_33_17_pipe(0)'length);
      end if;
      a_33_17_pipe(c_max_pipe_lat-1 downto 1) <= a_33_17_pipe(c_max_pipe_lat-2 downto 0);

      a_16_0_pipe(0) <= resize(i_dataA(i_dataA'left downto 0),a_16_0_pipe(0)'length);
      a_16_0_pipe(c_max_pipe_lat-1 downto 1) <= a_16_0_pipe(c_max_pipe_lat-2 downto 0);

      if(g_inputB_width>18) then
        b_35_18_pipe(0) <= resize(i_dataB(i_dataB'left downto 18),b_35_18_pipe(0)'length);
      else -- g_inputB_width<=17
        b_35_18_pipe(0) <= to_unsigned(0, b_35_18_pipe(0)'length);
      end if;
      b_35_18_pipe(c_max_pipe_lat-1 downto 1) <= b_35_18_pipe(c_max_pipe_lat-2 downto 0);

      b_17_0_pipe(0) <= resize(i_dataB(i_dataB'left downto 0),b_17_0_pipe(0)'length);
      b_17_0_pipe(c_max_pipe_lat-1 downto 1) <= b_17_0_pipe(c_max_pipe_lat-2 downto 0);

      p0_pipe(c_max_pipe_lat-1 downto 5)   <= p0_pipe(c_max_pipe_lat-2 downto 4);
      p_i1_pipe(c_max_pipe_lat-1 downto 9) <= p_i1_pipe(c_max_pipe_lat-2 downto 8);
      p_i2_pipe(c_max_pipe_lat-1 downto 13) <= p_i2_pipe(c_max_pipe_lat-2 downto 12);
      p_i3_pipe(c_max_pipe_lat-1 downto 17) <= p_i3_pipe(c_max_pipe_lat-2 downto 16);
      p_i4_pipe(c_max_pipe_lat-1 downto 21) <= p_i4_pipe(c_max_pipe_lat-2 downto 20);

      -- Output
      o_data_valid <= data_valid_pipe(c_real_pipe_lat-1);
      o_pipe       <= pipe_d(c_real_pipe_lat-1);

      if(c_stage_gen(5)) then
        o_data_max(86 downto 52) <= p_i5_pipe(c_real_pipe_lat-1)(86 downto 52);
      else
        o_data_max(86 downto 52) <= (others=>'0');
      end if;

      if(c_stage_gen(4)) then
        o_data_max(51 downto 35) <= p_i4_pipe(c_real_pipe_lat-1)(51 downto 35);
      else
        o_data_max(51 downto 35) <= (others=>'0');
      end if;

      if(c_stage_gen(3)) then
        o_data_max(34) <= p_i3_pipe(c_real_pipe_lat-1)(34);
      else
        o_data_max(34) <= '0';
      end if;

      if(c_stage_gen(2)) then
        o_data_max(33 downto 18) <= p_i2_pipe(c_real_pipe_lat-1)(33 downto 18);
      else
        o_data_max(33 downto 18) <= p_i2_pipe(c_real_pipe_lat-1)(33 downto 18);
      end if;

      if(c_stage_gen(1)) then
        o_data_max(17) <= p_i1_pipe(c_real_pipe_lat-1)(17);
      else
        o_data_max(17) <= '0';
      end if;

      if(c_stage_gen(0)) then
        o_data_max(16 downto 0) <= p0_pipe(c_real_pipe_lat-1)(16 downto 0);
      else
        o_data_max(16 downto 0) <= (others=>'0');
      end if;

    end if;
  end process;

  -- Restrict output as requested
  o_data <= resize(o_data_max,g_output_width);

  stage_0_gen : if c_stage_gen(0) generate
  begin
    stage_0 : entity siriushdl.math_mult_2_0
      generic map(
        g_unsigned        => true,
        g_inputA_width    => 17,
        g_inputB_width    => 18,
        g_pipe_width      => 1
      )
      port map(
        i_clk             => i_clk,

        i_dataA_signed    => (others=>'0'),
        i_dataB_signed    => (others=>'0'),
        i_dataA_unsigned  => a_16_0_pipe(0),
        i_dataB_unsigned  => b_17_0_pipe(0),
        i_data_valid      => data_valid_pipe(0),
        i_pipe(0)         => '0',

        o_data_signed     => open,
        o_data_unsigned   => p0_pipe(4),
        o_data_valid      => open,
        o_pipe            => open
      );

    p0_34_17 <= resize(p0_pipe(4)(34 downto 17),p0_34_17'length);
  else generate
    p0_pipe(4) <= (others=>'0');
  end generate;

  stage_1_gen : if c_stage_gen(1) generate
  begin
    stage_1 : entity siriushdl.math_mult_add_1_0
      generic map(
        g_unsigned        => true,
        g_inputA_width    => 17,
        g_inputB_width    => 18,
        g_inputC_width    => 18,
        g_output_width    => 36,
        g_pipe_width      => 1
      )
      port map(
        i_clk             => i_clk,

        i_dataA_signed    => (others=>'0'),
        i_dataB_signed    => (others=>'0'),
        i_dataC_signed    => (others=>'0'),
        i_dataA_unsigned  => a_33_17_pipe(4),
        i_dataB_unsigned  => b_17_0_pipe(4),
        i_dataC_unsigned  => p0_34_17,
        i_data_valid      => data_valid_pipe(4),
        i_pipe(0)         => '0',

        o_data_signed     => open,
        o_data_unsigned   => p_i1_pipe(8),
        o_data_valid      => open,
        o_pipe            => open
      );

    p_i1_52_18 <= resize(p_i1_pipe(8)(52 downto 18),p_i1_52_18'length);
  else generate
    p_i1_pipe(8) <= (others=>'0');
  end generate;

  stage_2_gen : if c_stage_gen(2) generate
  begin
    stage_2 : entity siriushdl.math_mult_add_1_0
      generic map(
        g_unsigned        => true,
        g_inputA_width    => 17,
        g_inputB_width    => 18,
        g_inputC_width    => 35,
        g_output_width    => 36,
        g_pipe_width      => 1
      )
      port map(
        i_clk             => i_clk,

        i_dataA_signed    => (others=>'0'),
        i_dataB_signed    => (others=>'0'),
        i_dataC_signed    => (others=>'0'),
        i_dataA_unsigned  => a_16_0_pipe(8),
        i_dataB_unsigned  => b_35_18_pipe(8),
        i_dataC_unsigned  => p_i1_52_18,
        i_data_valid      => data_valid_pipe(8),
        i_pipe(0)         => '0',

        o_data_signed     => open,
        o_data_unsigned   => p_i2_pipe(12),
        o_data_valid      => open,
        o_pipe            => open
      );

    p_i2_53_34 <= resize(p_i2_pipe(12)(53 downto 34),p_i2_53_34'length);
  else generate
    p_i2_pipe(12) <= (others=>'0');
  end generate;

  stage_3_gen : if c_stage_gen(3) generate
  begin
    stage_3 : entity siriushdl.math_mult_add_1_0
      generic map(
        g_unsigned        => true,
        g_inputA_width    => 17,
        g_inputB_width    => 18,
        g_inputC_width    => 20,
        g_output_width    => 36,
        g_pipe_width      => 1
      )
      port map(
        i_clk             => i_clk,

        i_dataA_signed    => (others=>'0'),
        i_dataB_signed    => (others=>'0'),
        i_dataC_signed    => (others=>'0'),
        i_dataA_unsigned  => a_50_34_pipe(12),
        i_dataB_unsigned  => b_17_0_pipe(12),
        i_dataC_unsigned  => p_i2_53_34,
        i_data_valid      => data_valid_pipe(12),
        i_pipe(0)         => '0',

        o_data_signed     => open,
        o_data_unsigned   => p_i3_pipe(16),
        o_data_valid      => open,
        o_pipe            => open
      );

    p_i3_69_35 <= resize(p_i3_pipe(16)(69 downto 35),p_i3_69_35'length);
  else generate
    p_i3_pipe(16) <= (others=>'0');
  end generate;

  stage_4_gen : if c_stage_gen(4) generate
  begin
    stage_4 : entity siriushdl.math_mult_add_1_0
      generic map(
        g_unsigned        => true,
        g_inputA_width    => 17,
        g_inputB_width    => 18,
        g_inputC_width    => 35,
        g_output_width    => 36,
        g_pipe_width      => 1
      )
      port map(
        i_clk             => i_clk,

        i_dataA_signed    => (others=>'0'),
        i_dataB_signed    => (others=>'0'),
        i_dataC_signed    => (others=>'0'),
        i_dataA_unsigned  => a_33_17_pipe(16),
        i_dataB_unsigned  => b_35_18_pipe(16),
        i_dataC_unsigned  => p_i3_69_35,
        i_data_valid      => data_valid_pipe(16),
        i_pipe(0)         => '0',

        o_data_signed     => open,
        o_data_unsigned   => p_i4_pipe(20),
        o_data_valid      => open,
        o_pipe            => open
      );

    p_i4_70_52 <= resize(p_i4_pipe(20)(70 downto 52),p_i4_70_52'length);
  else generate
    p_i4_pipe(20) <= (others=>'0');
  end generate;

  stage_5_gen : if c_stage_gen(5) generate
  begin
    stage_5 : entity siriushdl.math_mult_add_1_0
      generic map(
        g_unsigned        => true,
        g_inputA_width    => 17,
        g_inputB_width    => 18,
        g_inputC_width    => 19,
        g_output_width    => 36,
        g_pipe_width      => 1
      )
      port map(
        i_clk             => i_clk,

        i_dataA_signed    => (others=>'0'),
        i_dataB_signed    => (others=>'0'),
        i_dataC_signed    => (others=>'0'),
        i_dataA_unsigned  => a_50_34_pipe(20),
        i_dataB_unsigned  => b_35_18_pipe(20),
        i_dataC_unsigned  => p_i4_70_52,
        i_data_valid      => data_valid_pipe(20),
        i_pipe(0)         => '0',

        o_data_signed     => open,
        o_data_unsigned   => p_i5_pipe(24),
        o_data_valid      => open,
        o_pipe            => open
      );

    p_i5_86_52 <= resize(p_i5_pipe(24)(86 downto 52),p_i5_86_52'length);
  else generate
    p_i5_pipe(24) <= (others=>'0');
  end generate;

end architecture;
