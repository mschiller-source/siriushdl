--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Math NCO with Complex Multiply
--  - This block supports time division multiplexing which allows multiple clients to use the same data pipeline.
--
--  - The input data config must be loaded via i_load_config at least one clock cycle before the first cycle with data valid.
--    All config data associated with the interface is registered and used until the next i_load_config.
--    The phase provided on the i_start_phase port is used for the first sample provided on the first data valid.
--    Subsequent samples use the accumulated phase in conjunction with the phase increment provided on i_phase_inc.
--
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use ieee.math_real.floor;
  use ieee.math_real.ceil;
  use ieee.math_real.math_pi;
  use ieee.math_real.sin;
  use ieee.math_real.cos;

--library std;
  use std.textio.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.all;
  use siriushdl.pkg_sirius_axi_def.all;
  use siriushdl.math_nco_package.all;

entity math_nco_with_cmult_1_0 is
  generic (
    g_bits_per_sample        : natural range 8 to 24;
    g_phase_accum_bits       : natural;
    g_lut_depth_log          : natural;
    g_dither_scalar_log      : natural;
    g_dither_prng_poly       : std_logic_vector;
    g_dither_prng_init_state : std_logic_vector;
    g_max_phase_dither_bits  : natural;
    g_pipe_width             : natural
  );
  port (
    -- Clock/Reset
    i_dsp_clk                      : in  std_logic;
    i_dsp_srst                     : in  std_logic;

    -- Input Data Config
    i_load_config                  : in  std_logic;
    i_start_phase                  : in  unsigned(g_phase_accum_bits-1 downto 0);
    i_phase_inc                    : in  unsigned(g_phase_accum_bits-1 downto 0);
    i_dither_bit_enable            : in  unsigned(g_max_phase_dither_bits-1 downto 0);

    -- Input Data
    i_data_valid                   : in  std_logic;
    i_data_real                    : in  signed(g_bits_per_sample-1 downto 0);
    i_data_imag                    : in  signed(g_bits_per_sample-1 downto 0);
    i_pipe                         : in  std_logic_vector(g_pipe_width-1 downto 0);

    -- Output Data IF
    o_data_valid                   : out std_logic;
    o_data_cosine                  : out signed(g_bits_per_sample-1 downto 0);
    o_data_real                    : out signed(g_bits_per_sample-1 downto 0);
    o_data_sine                    : out signed(g_bits_per_sample-1 downto 0);
    o_data_imag                    : out signed(g_bits_per_sample-1 downto 0);
    o_pipe                         : out std_logic_vector(g_pipe_width-1 downto 0)
  );
end entity;

architecture rtl of math_nco_with_cmult_1_0 is
  --------------------------------------------
  -- Constants
  --------------------------------------------
  constant c_pipe_lat : natural := 17;

  constant c_quad_0_to_pi_d_2      : unsigned(1 downto 0) := "00";
  constant c_quad_pi_d_2_to_pi     : unsigned(1 downto 0) := "01";
  constant c_quad_pi_to_3_pi_d_2   : unsigned(1 downto 0) := "10";
  constant c_quad_3_pi_d_2_to_2_pi : unsigned(1 downto 0) := "11";

  constant c_quarter_sine_rom : signed_array(0 to 2**g_lut_depth_log-1)(g_bits_per_sample-1 downto 0) := gen_quarter_sine_rom(g_lut_depth_log, g_bits_per_sample);

  --------------------------------------------
  -- Signals
  --------------------------------------------

  -- Pipelines
  signal load_config_pipe                : std_logic_vector(c_pipe_lat-1 downto 0);
  signal start_phase_pipe                : unsigned_array(c_pipe_lat-1 downto 0)(g_phase_accum_bits-1 downto 0);
  signal phase_inc_pipe                  : unsigned_array(c_pipe_lat-1 downto 0)(g_phase_accum_bits-1 downto 0);
  signal dither_bit_enable_pipe          : unsigned_array(c_pipe_lat-1 downto 0)(g_max_phase_dither_bits-1 downto 0);
  signal pipe_reg                        : slv_array(c_pipe_lat-1 downto 0)(g_pipe_width-1 downto 0);

  signal data_valid_pipe                 : std_logic_vector(c_pipe_lat-1 downto 0);
  signal phase_quadrant_pipe             : unsigned_array(c_pipe_lat-1 downto 2)(1 downto 0);
  signal phase_residual_pipe             : unsigned_array(c_pipe_lat-1 downto 2)(g_lut_depth_log-1 downto 0);
  signal phase_residual_slv              : std_logic_vector(g_lut_depth_log downto 0);
  signal data_cosine_pipe                : signed_array(c_pipe_lat-1 downto 0)(g_bits_per_sample-1 downto 0);
  signal data_sine_pipe                  : signed_array(c_pipe_lat-1 downto 0)(g_bits_per_sample-1 downto 0);

  signal data_real_pipe                  : signed_array(c_pipe_lat-1 downto 0)(g_bits_per_sample-1 downto 0);
  signal data_imag_pipe                  : signed_array(c_pipe_lat-1 downto 0)(g_bits_per_sample-1 downto 0);


  -- Assigned in Stage 0
  signal phase_inc_skip                  : std_logic;
  signal phase_reg                       : unsigned(g_phase_accum_bits-1 downto 0);
  signal phase_reg_slv                   : std_logic_vector(g_phase_accum_bits downto 0);

  -- Assigned in Stage 1
  signal phase_reg_dithered              : signed(g_phase_accum_bits downto 0);
  signal phase_reg_dithered_mod          : signed(g_phase_accum_bits-1 downto 0);

  -- Assigned in Stage 2

  -- Assigned in Stage 3
  signal sine_phase_lu                   : signed(g_lut_depth_log downto 0);
  signal cosine_phase_lu                 : signed(g_lut_depth_log downto 0);

  -- Assigned in Stage 6
  signal data_sine_reg                   : signed(g_bits_per_sample-1 downto 0);
  signal data_cosine_reg                 : signed(g_bits_per_sample-1 downto 0);

  ------------------------------
  -- Dither PRNG
  ------------------------------
  signal dither_prng_rand_valid          : std_logic; -- @suppress "Signal dither_prng_rand_valid is never read"
  signal dither_prng_rand                : std_logic_vector(g_max_phase_dither_bits-1 downto 0);
  signal dither_prng_rand_signed         : signed_array(g_max_phase_dither_bits downto 1)(g_phase_accum_bits downto 0);
  signal dither_prng_next_state          : std_logic_vector(g_dither_prng_poly'high-1 downto 0); -- @suppress "Signal dither_prng_next_state is never read"
  signal dither_prng_lfsr_state_err_dsp  : std_logic; -- @suppress "Signal dither_prng_lfsr_state_err_dsp is never read"

  ------------------------------
  -- Sine LUT
  ------------------------------
  signal sine_lut_addr_reg               : unsigned(g_lut_depth_log-1 downto 0);
  signal cosine_lut_addr_reg             : unsigned(g_lut_depth_log-1 downto 0);
  signal sine_lut_rd_data                : signed(g_bits_per_sample-1 downto 0);
  signal cosine_lut_rd_data              : signed(g_bits_per_sample-1 downto 0);
  signal sine_lut_rd_data_reg            : signed(g_bits_per_sample-1 downto 0);
  signal cosine_lut_rd_data_reg          : signed(g_bits_per_sample-1 downto 0);

  ------------------------------
  -- Complex Multiplier
  ------------------------------
  signal cmult_data_real                 : signed(2*g_bits_per_sample downto 0);
  signal cmult_data_imag                 : signed(2*g_bits_per_sample downto 0);
  signal cmult_data_valid                : std_logic;

  ------------------------------
  -- Rounding
  ------------------------------
  signal round_data_real                 : signed(g_bits_per_sample-1 downto 0);
  signal round_data_real_sat             : std_logic; -- @suppress "Signal round_data_real_sat is never read"
  signal round_data_real_valid           : std_logic; 
  signal round_data_imag                 : signed(g_bits_per_sample-1 downto 0);
  signal round_data_imag_sat             : std_logic; -- @suppress "Signal round_data_imag_sat is never read"
  signal round_data_imag_valid           : std_logic;  -- @suppress "Signal round_data_imag_valid is never read"
begin

  -------------------------------
  -- NCO
  -------------------------------
  -- Process Description:
  --  - Pipelines for non-control data
  --  - Process doesn't use a reset to reduce logic and reset line fan-out
  --  - Values from these pipelines must be qualified by a control signal
  --    such as load_config_pipe(*) and data_valid_pipe(*)
  p_data_pipelines : process(i_dsp_clk)
  begin
    if(i_dsp_clk'event and i_dsp_clk='1') then
      -- Config Pipelines
      start_phase_pipe(0)       <= i_start_phase;
      phase_inc_pipe(0)         <= i_phase_inc;
      dither_bit_enable_pipe(0) <= i_dither_bit_enable;

      start_phase_pipe(c_pipe_lat-1 downto 1)       <= start_phase_pipe(c_pipe_lat-2 downto 0);
      phase_inc_pipe(c_pipe_lat-1 downto 1)         <= phase_inc_pipe(c_pipe_lat-2 downto 0);
      dither_bit_enable_pipe(c_pipe_lat-1 downto 1) <= dither_bit_enable_pipe(c_pipe_lat-2 downto 0);

      -- Data Pipelines
      if(i_data_valid='1') then
        data_real_pipe(0)  <= i_data_real;
        data_imag_pipe(0)  <= i_data_imag;
      end if;

      data_real_pipe(c_pipe_lat-1 downto 1)  <= data_real_pipe(c_pipe_lat-2 downto 0);
      data_imag_pipe(c_pipe_lat-1 downto 1)  <= data_imag_pipe(c_pipe_lat-2 downto 0);

      phase_quadrant_pipe(c_pipe_lat-1 downto 3)  <= phase_quadrant_pipe(c_pipe_lat-2 downto 2);
      phase_residual_pipe(c_pipe_lat-1 downto 3)  <= phase_residual_pipe(c_pipe_lat-2 downto 2);

      pipe_reg(0) <= i_pipe;
      pipe_reg(c_pipe_lat-1 downto 1) <= pipe_reg(c_pipe_lat-2 downto 0);

      data_sine_pipe(8) <= data_sine_reg;
      data_sine_pipe(c_pipe_lat-1 downto 9)   <= data_sine_pipe(c_pipe_lat-2 downto 8);

      data_cosine_pipe(8) <= data_cosine_reg;
      data_cosine_pipe(c_pipe_lat-1 downto 9) <= data_cosine_pipe(c_pipe_lat-2 downto 8);
    end if;
  end process;

  -- Process Description:
  --  - Implements data processing pipeline of the NCO 
  p_nco_ops : process(i_dsp_clk)
    procedure reset is
    begin
      -- Pipelines
      load_config_pipe               <= (others=>'0');
      data_valid_pipe                <= (others=>'0');
      -- Assigned in Stage 0
      phase_inc_skip                 <= '1';
      phase_reg                      <= (others=>'0');
      -- Assigned in Stage 1
      phase_reg_dithered             <= (others=>'0');
      -- Assigned in Stage 2
      sine_phase_lu                  <= (others=>'0');
      cosine_phase_lu                <= (others=>'0');
    end procedure;
  begin
    if(i_dsp_clk'event and i_dsp_clk='1') then
      if(i_dsp_srst='1') then
        reset;
      else
        ------------------------------
        -- Pipelines
        ------------------------------
        load_config_pipe(0) <= i_load_config;
        load_config_pipe(c_pipe_lat-1 downto 1) <= load_config_pipe(c_pipe_lat-2 downto 0);

        data_valid_pipe(0) <= i_data_valid;
        data_valid_pipe(c_pipe_lat-1 downto 1) <= data_valid_pipe(c_pipe_lat-2 downto 0);

        ------------------------------
        -- Stage 0
        ------------------------------
        -- Accumulate phase based on data valid
        if(load_config_pipe(0)='1') then
          phase_inc_skip <= '1';
          phase_reg <= start_phase_pipe(0);
        elsif(data_valid_pipe(0)='1') then
          -- i_load_config occurs at least one cycle before the first i_data_valid
          -- Need to use the pre-calculated starting phase for the first sample and THEN start incrementing
          phase_inc_skip <= '0';
          if(phase_inc_skip='0') then
            phase_reg <= phase_reg + phase_inc_pipe(0);
          end if;
        end if;

        ------------------------------
        -- Stage 1
        ------------------------------
        -- dither_prng has a latency of 1 clock
        if(data_valid_pipe(1)='1') then
          if(dither_bit_enable_pipe(1) = to_unsigned(0,g_max_phase_dither_bits)) then
            -- Dithering is disabled
            phase_reg_dithered <= signed(phase_reg_slv);
          else
            -- Dithering is enabled
            for phase_dither_en_bits in 1 to g_max_phase_dither_bits loop
              if(dither_bit_enable_pipe(1)(phase_dither_en_bits-1) = '1') then
                --if(g_dither_scalar_log=0) then
                --  phase_reg_dithered(g_phase_accum_bits-1 downto phase_dither_en_bits) <= phase_reg(g_phase_accum_bits-1 downto phase_dither_en_bits);
                --  phase_reg_dithered(phase_dither_en_bits-1 downto 0)                  <= dither_prng_rand_unsigned(phase_dither_en_bits-1 downto 0);
                --else
                --  phase_reg_dithered(g_phase_accum_bits-1 downto g_dither_scalar_log+phase_dither_en_bits)  <= phase_reg(g_phase_accum_bits-1 downto g_dither_scalar_log+phase_dither_en_bits);
                --  phase_reg_dithered(g_dither_scalar_log+phase_dither_en_bits-1 downto g_dither_scalar_log) <= dither_prng_rand_unsigned(phase_dither_en_bits-1 downto 0);
                --  phase_reg_dithered(g_dither_scalar_log-1 downto 0)                                        <= phase_reg(g_dither_scalar_log-1 downto 0);
                --end if;
                phase_reg_dithered <= signed(phase_reg_slv) + dither_prng_rand_signed(phase_dither_en_bits);
              end if;
            end loop;
          end if;
        end if;

        ------------------------------
        -- Stage 2
        ------------------------------
        -- Form the addresses for the lookup table.
        -- The lookup table will be loaded with a sine wave from 0 to pi/2.
        --
        -- The quadrants will be represented as follows:
        --    00 --> 0 to pi/2
        --    01 --> pi/2 to pi
        --    10 --> pi to 3pi/2
        --    11 --> 3pi/2 to 2pi
        --
        -- phase_residual_slv is type signed but preprended with '0' such that it is always a positive value
        -- For each new quadrant of the sine, phase_residual_slv jumps from the high value to the lowest
        --
        -- For a sine lookup, the address is calculated as follows using signed arithmatic:
        --    00 --> 0 to pi/2    --> 0 + phase_residual
        --    01 --> pi/2 to pi   --> 0 - phase_residual
        --    10 --> pi to 3pi/2  --> 0 + phase_residual (LU results subtracted from 0 in later stage)
        --    11 --> 3pi/2 to 2pi --> 0 - phase_residual (LU results subtracted from 0 in later stage)
        --
        -- For a cosine lookup, the address is calculated as follows using signed arithmatic:
        --    00 --> 0 to pi/2    --> 0 - phase_residual
        --    01 --> pi/2 to pi   --> 0 + phase_residual (LU results subtracted from 0 in later stage)
        --    10 --> pi to 3pi/2  --> 0 - phase_residual (LU results subtracted from 0 in later stage)
        --    11 --> 3pi/2 to 2pi --> 0 + phase_residual
        if(data_valid_pipe(2)='1') then
          if(phase_quadrant_pipe(2) = c_quad_0_to_pi_d_2) then
            sine_phase_lu   <= signed(phase_residual_slv);
            cosine_phase_lu <= 0 - signed(phase_residual_slv);

          elsif(phase_quadrant_pipe(2) = c_quad_pi_d_2_to_pi) then
            sine_phase_lu   <= 0 - signed(phase_residual_slv);
            cosine_phase_lu <= signed(phase_residual_slv);

          elsif(phase_quadrant_pipe(2) = c_quad_pi_to_3_pi_d_2) then
            -- Note: phase_reg is unsigned so halfwawy through the upper bit is '1'
            --       When converting the phase_residual to a 
            sine_phase_lu   <= signed(phase_residual_slv);
            cosine_phase_lu <= 0 - signed(phase_residual_slv);

          else
            sine_phase_lu   <= 0 - signed(phase_residual_slv);
            cosine_phase_lu <= signed(phase_residual_slv);
          end if;
        end if;

        -- LUT result valid in Stage 6

        ------------------------------
        -- Stage 6
        ------------------------------
        -- Quadrant correct
        if(data_valid_pipe(6)='1') then
          -- Sine correction
          if(phase_quadrant_pipe(6)=c_quad_pi_d_2_to_pi and phase_residual_pipe(6)=0) then
            data_sine_reg <= to_signed(2**(g_bits_per_sample-1)-1,g_bits_per_sample);
          elsif(phase_quadrant_pipe(6)=c_quad_3_pi_d_2_to_2_pi and phase_residual_pipe(6)=0) then
            data_sine_reg <= to_signed(-1*(2**(g_bits_per_sample-1)-1),g_bits_per_sample);
          else
            -- Sine is positive from 0 to pi
            -- Sine is negative from pi to 2pi
            if(phase_quadrant_pipe(6)=c_quad_0_to_pi_d_2 or
               phase_quadrant_pipe(6)=c_quad_pi_d_2_to_pi) then
              -- Add LU value to 0
              data_sine_reg <= sine_lut_rd_data_reg;
            else
              -- Subtract LU value from 0. This is the same as multiplying LU value by -1.
              -- For 2s complement signed numbers a positive value can be inverted and adding 1 to simplify multiplying by -1.
              -- This LUT only contains positive values of the sine function but the logic to multiply a negative number
              -- by -1 (subtract 1 and invert) is maintained for completeness. For a LUT value of 0, these negation tricks
              -- don't work so 0 must be excluded from the operation. 
              if(sine_lut_rd_data_reg=0) then
                data_sine_reg <= (others=>'0');
              elsif(sine_lut_rd_data_reg(sine_lut_rd_data_reg'left)='0') then
                data_sine_reg <= not(sine_lut_rd_data_reg) + 1;
              else -- sine_lut_rd_data_reg(sine_lut_rd_data_reg'left)='1'
                data_sine_reg <= not(sine_lut_rd_data_reg-1);
              end if;
            end if;
          end if;

          -- Cosine correction
          if(phase_quadrant_pipe(6)=c_quad_0_to_pi_d_2 and phase_residual_pipe(6)=0) then
            data_cosine_reg <= to_signed(2**(g_bits_per_sample-1)-1,g_bits_per_sample);
          elsif(phase_quadrant_pipe(6)=c_quad_pi_to_3_pi_d_2 and phase_residual_pipe(6)=0) then
            data_cosine_reg <= to_signed(-1*(2**(g_bits_per_sample-1)-1),g_bits_per_sample);
          else
            -- Cocosine is positive from 0 to pi/2 and 3pi/2 to 2pi
            -- Cocosine is negative from pi/2 to 3pi/2
            if(phase_quadrant_pipe(6)=c_quad_0_to_pi_d_2 or
               phase_quadrant_pipe(6)=c_quad_3_pi_d_2_to_2_pi) then
              -- Add LU value to 0
              data_cosine_reg <= cosine_lut_rd_data_reg;
            else
              -- Subtract LU value from 0. This is the same as multiplying LU value by -1.
              -- For 2s complement signed numbers a positive value can be inverted and adding 1 to simplify multiplying by -1.
              -- This LUT only contains positive values of the sine function but the logic to multiply a negative number
              -- by -1 (subtract 1 and invert) is maintained for completeness. For a LUT value of 0, these negation tricks
              -- don't work so 0 must be excluded from the operation. 
              if(cosine_lut_rd_data_reg=0) then
                data_cosine_reg <= (others=>'0');
              elsif(cosine_lut_rd_data_reg(cosine_lut_rd_data_reg'left)='0') then
                data_cosine_reg <= not(cosine_lut_rd_data_reg) + 1;
              else -- cosine_lut_rd_data_reg(cosine_lut_rd_data_reg'left)='1'
                data_cosine_reg <= not(cosine_lut_rd_data_reg-1);
              end if;
            end if;
          end if;
        end if;
      end if;
    end if;
  end process;

  phase_reg_slv <= "0" & std_logic_vector(phase_reg);
  phase_reg_dithered_mod <= phase_reg_dithered(g_phase_accum_bits-1 downto 0);

  phase_quadrant_pipe(2) <= unsigned(std_logic_vector(phase_reg_dithered_mod(g_phase_accum_bits-1 downto g_phase_accum_bits-2)));
  phase_residual_pipe(2) <= unsigned(std_logic_vector(phase_reg_dithered_mod(g_phase_accum_bits-3 downto g_phase_accum_bits-3-g_lut_depth_log+1)));
  -- Only use the most significant portion of the phase residual which aligns with the size of the LUT address size
  -- Resize to be converted to a signed number for LUT address calculations as well
  phase_residual_slv     <= "0" & std_logic_vector(phase_reg_dithered(g_phase_accum_bits-3 downto g_phase_accum_bits-3-g_lut_depth_log+1));

  -------------------------------
  -- PRNG
  -------------------------------
  dither_prng : entity siriushdl.pseudo_random_gen_1_0
    generic map(
      g_poly        => g_dither_prng_poly,
      g_output_bits => g_max_phase_dither_bits,
      g_init_state  => g_dither_prng_init_state
    )
    port map(
      -- Clock+Reset
      i_clk             => i_dsp_clk,
      i_srst            => i_dsp_srst,

      -- Config IF
      i_load_state      => '0',
      i_state           => (others=>'0'),

      -- Random IF
      i_rand_req        => data_valid_pipe(0),
      o_rand_valid      => dither_prng_rand_valid,
      o_rand            => dither_prng_rand,
      o_next_state      => dither_prng_next_state,

      -- Status
      o_lfsr_state_err  => dither_prng_lfsr_state_err_dsp
    );

  -- Convert to signed and scale according to the scalar
  gen_rand_phase : for num_rand_phase_bits in 1 to g_max_phase_dither_bits generate
    constant c_dither_scalar : std_logic_vector(g_dither_scalar_log-1 downto 0) := (others=>'0');
    signal dither_prng_rand_mult : std_logic_vector(g_max_phase_dither_bits+g_dither_scalar_log-1 downto 0);
    signal dither_prng_rand_mult_trimmed : std_logic_vector(dither_prng_rand_mult'left-(g_max_phase_dither_bits-num_rand_phase_bits) downto 0);
  begin
      dither_prng_rand_mult <= dither_prng_rand & c_dither_scalar;
      dither_prng_rand_mult_trimmed <= dither_prng_rand_mult(dither_prng_rand_mult'left-(g_max_phase_dither_bits-num_rand_phase_bits) downto 0);
      dither_prng_rand_signed(num_rand_phase_bits) <= resize(signed(dither_prng_rand_mult_trimmed),g_phase_accum_bits+1);
  end generate;

  -------------------------------
  -- Sine LUT
  -------------------------------
  p_quarter_sine_rom : process(i_dsp_clk)
  begin
    if(i_dsp_clk'event and i_dsp_clk='1') then
      -- Address regs
      sine_lut_addr_reg   <= unsigned(sine_phase_lu(g_lut_depth_log-1 downto 0));
      cosine_lut_addr_reg <= unsigned(cosine_phase_lu(g_lut_depth_log-1 downto 0));

      -- RAM output
      sine_lut_rd_data   <= c_quarter_sine_rom(to_integer(sine_lut_addr_reg));
      cosine_lut_rd_data <= c_quarter_sine_rom(to_integer(cosine_lut_addr_reg));

      -- Read data regs
      sine_lut_rd_data_reg   <= sine_lut_rd_data;
      cosine_lut_rd_data_reg <= cosine_lut_rd_data;

    end if;
  end process;

  -------------------------------
  -- Complex Mult
  -------------------------------
  -- 6 clocks of delay
  cmult : entity siriushdl.math_complex_mult_1_0
    generic map(
      g_is_xilinx     => false,
      g_inputA_width  => g_bits_per_sample,
      g_inputB_width  => g_bits_per_sample,
      g_conjB         => false,
      g_pipe_width    => 1
    )
    port map(
      i_clk           => i_dsp_clk,

      i_dataA_real    => data_real_pipe(7),
      i_dataA_imag    => data_imag_pipe(7),
      i_dataB_real    => data_cosine_reg,
      i_dataB_imag    => data_sine_reg,
      i_data_valid    => data_valid_pipe(7),
      i_pipe          => "0",

      o_data_real     => cmult_data_real,
      o_data_imag     => cmult_data_imag,
      o_data_valid    => cmult_data_valid,
      o_pipe          => open
    );

  -- Note: math_complex_mult outputs g_inputA_width + g_inputB_width + 1 bits.
  --       Normal multiply would require g_inputA_width + g_inputB_width  bits but this is a complex multiply.
  --       (a+bj)*(c+dj) = (a*c + b*d) + (a*d + b*c)j
  --       There are multiplies and additions in the final results of each real/imag component.
  --       The addition therefore adds 1 bit to the final output.
  --       In an ideal system data_real/imag are quadrature samples of the same signal due to the implementation architecture.
  --       Similarly, the data_sine/cosine are in quadrature as well. This limits the range of the complex mult output.
  --       E.g. if the real data is 1 and the cosine input data is 1, the imaginary data and sine data are necessarily 0
  --       However, due to non-ideal effects of the system, the data may not be in perfect quadrature which means the sum
  --       due to complex multiply may yield a value slightly greater than 1. This necessitates a saturation block.

  -- Since the sine LUT contains a signed values, there are only g_bits_per_sample-1 fractional bits.
  -- 3 clocks of delay
  real_round : entity siriushdl.math_round_sat_1_0
    generic map(
      g_input_int_width   => g_bits_per_sample+1,
      g_input_frac_width  => g_bits_per_sample-1,
      g_output_int_width  => g_bits_per_sample-1,
      g_output_frac_width => 0,
      g_do_saturate       => true,
      g_do_rounding       => true,
      g_pipe_width        => 1
    )
    port map(
      i_clk               => i_dsp_clk,

      i_data              => cmult_data_real,
      i_div2_en           => '0',
      i_pipe(0)           => cmult_data_valid,

      o_data              => round_data_real,
      o_pipe(0)           => round_data_real_valid,

      -- Error Flags
      o_saturated         => round_data_real_sat
    );

  imag_round : entity siriushdl.math_round_sat_1_0
    generic map(
      g_input_int_width   => g_bits_per_sample+1,
      g_input_frac_width  => g_bits_per_sample-1,
      g_output_int_width  => g_bits_per_sample-1,
      g_output_frac_width => 0,
      g_do_saturate       => true,
      g_do_rounding       => true,
      g_pipe_width        => 1
    )
    port map(
      i_clk               => i_dsp_clk,

      i_data              => cmult_data_imag,
      i_div2_en           => '0',
      i_pipe(0)           => cmult_data_valid,

      o_data              => round_data_imag,
      o_pipe(0)           => round_data_imag_valid,

      -- Error Flags
      o_saturated         => round_data_imag_sat
    );

    o_data_valid   <= round_data_real_valid; -- _real_valid and _imag_valid should be the same
    o_data_cosine  <= data_cosine_pipe(c_pipe_lat-1);
    o_data_real    <= round_data_real;
    o_data_sine    <= data_sine_pipe(c_pipe_lat-1);
    o_data_imag    <= round_data_imag;
    o_pipe         <= pipe_reg(c_pipe_lat-1);
  
end architecture;
