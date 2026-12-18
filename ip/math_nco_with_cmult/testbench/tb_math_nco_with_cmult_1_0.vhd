--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--
--------------------------------------------------------------------------------
--
-- Unit name:  tb_math_nco_with_cmult_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: Testbench for math_nco_with_cmult_1_0
-- Two instances with different generics run the same tests side by side:
--   config 0 : 18 bit samples, 36 bit phase, 2**12 deep quarter wave table,
--              up to 8 dither bits (the sizes the subband generator uses)
--   config 1 : 12 bit samples, 24 bit phase, 2**8 deep quarter wave table,
--              up to 4 dither bits
-- Every output sample is checked against a reference that is computed here
-- with ieee.math_real, with A = 2**(bits-1)-1 the amplitude of the table:
--   * sine/cosine without dither: the block uses the top lut_depth_log+2 bits
--     of the phase (it truncates), so the reference is A*sin and A*cos of that
--     truncated phase. Allowed error 0.51 LSB (the table is rounded to nearest).
--   * sine/cosine with dither: A*sin and A*cos of the full phase. Allowed error
--     is the largest phase offset the enabled dither bits can add plus one
--     table step, times the slope A, plus 1 LSB.
--   * data out, check 1: (data in) * (cosine + j sine) / 2**(bits-1) with the
--     sine/cosine the block reports, rounded to nearest and saturated to the
--     sample width. Allowed error 0.5 LSB (the rounding).
--   * data out, check 2 (no dither only): the same product with the reference
--     sine/cosine. Allowed error 1.51 LSB (0.5 from the rounding of the result
--     and up to 0.5 from each of the rounded sine and cosine).
--   * o_data_valid and o_pipe are i_data_valid and i_pipe 17 clocks later.
--------------------------------------------------------------------------------
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

library vunit_lib;
context vunit_lib.vunit_context;

library osvvm;
use osvvm.RandomPkg.all;

library siriushdl;
use siriushdl.pkg_sirius_def.all;

entity tb_math_nco_with_cmult_1_0 is
  generic (
    runner_cfg : string);
end entity tb_math_nco_with_cmult_1_0;

architecture tb_math_nco_with_cmult_1_0_arch of tb_math_nco_with_cmult_1_0 is
type t_nco_cfg is record
  bits_per_sample   : natural;
  phase_accum_bits  : natural;
  lut_depth_log     : natural;
  dither_scalar_log : natural;
  max_dither_bits   : natural;
  pipe_width        : natural;
end record t_nco_cfg;
type t_nco_cfg_array is array (natural range <>) of t_nco_cfg;
constant c_cfg : t_nco_cfg_array(0 to 1) := (
  0 => (bits_per_sample => 18, phase_accum_bits => 36, lut_depth_log => 12, dither_scalar_log => 23, max_dither_bits => 8, pipe_width => 8),
  1 => (bits_per_sample => 12, phase_accum_bits => 24, lut_depth_log => 8,  dither_scalar_log => 13, max_dither_bits => 4, pipe_width => 3));

-- Clocks from an input to its output
constant c_latency          : integer := 17;
constant c_clk_period       : time := 10 ns;

-- Primitive polynomial x^100 + x^37 + 1 for the dither generator, as used by
-- the subband generator, with a different start state for each instance
constant c_prng_poly        : std_logic_vector(100 downto 0) := (100 => '1', 37 => '1', 0 => '1', others => '0');
constant c_prng_init_state  : slv_array(0 to 1)(99 downto 0) := (
  0 => x"e87bfcdefa80d65b0b48eebe3",
  1 => x"8956140c755f18ff78b07a8de");

-- Tests, selected by main and run by the stimulus process of each instance
constant c_test_none        : integer := 0;
constant c_test_table       : integer := 1;
constant c_test_accum       : integer := 2;
constant c_test_reload      : integer := 3;
constant c_test_cmult       : integer := 4;
constant c_test_dither      : integer := 5;
constant c_test_reset       : integer := 6;

type t_data_mode is (data_random, data_full_scale_real, data_corners);

signal test_done            : std_logic := '0';
signal clk                  : std_logic := '0';
signal test_id              : integer := c_test_none;
signal stim_done            : std_logic_vector(c_cfg'range) := (others => '0');
signal num_sent             : integer_array(c_cfg'range) := (others => 0);
signal num_checked          : integer_array(c_cfg'range) := (others => 0);
signal num_saturated        : integer_array(c_cfg'range) := (others => 0);
signal num_dither_moved     : integer_array(c_cfg'range) := (others => 0);

function unsigned_to_real(value : unsigned) return real is
  variable result : real := 0.0;
begin
  for idx in value'range loop -- most significant bit first
    result := result*2.0;
    if value(idx)='1' then
      result := result + 1.0;
    end if;
  end loop;
  return result;
end function unsigned_to_real;

begin

  clk_gen : process
  begin
    clk <= '0';
    wait for c_clk_period/2;
    clk <= '1';
    wait for c_clk_period/2;
    if test_done='1' then
      wait;
    end if;
  end process clk_gen;

  main : process
    procedure run_test(constant id : integer) is
    begin
      test_id <= id;
      wait until rising_edge(clk) and (and stim_done)='1';
      for cfg in c_cfg'range loop
        -- every sample that went in must have come out and been checked
        check_equal(num_checked(cfg),num_sent(cfg),result("config " & integer'image(cfg) & ": number of output samples"));
        check(num_sent(cfg)>0,"config " & integer'image(cfg) & ": the test sent no samples");
        info("config " & integer'image(cfg) & ": " & integer'image(num_checked(cfg)) & " samples checked, " &
          integer'image(num_saturated(cfg)) & " saturated, " & integer'image(num_dither_moved(cfg)) & " moved by dither");
      end loop;
      test_id <= c_test_none;
      wait until rising_edge(clk) and (or stim_done)='0';
    end procedure run_test;
  begin
    test_runner_setup(runner, runner_cfg);
    info("Random seed = " & integer'image(integer'(get_seed(runner_cfg))));

    while test_suite loop
      test_done <= '0';
      if run("sine_cosine_full_table") then
        -- Steps the phase through every address of the table in all four
        -- quadrants, first on the table points and then just below the next
        -- point (the phase must be truncated, not rounded). Includes the points
        -- 0, pi/2, pi and 3pi/2, which the block handles apart from the table.
        run_test(c_test_table);
      elsif run("phase_accumulation") then
        -- The phase starts at i_start_phase and advances by i_phase_inc for each
        -- valid sample only: random start phases and increments (positive and
        -- negative frequencies), gaps in i_data_valid, increments far below the
        -- table resolution, increment 0 and roll over of the accumulator.
        run_test(c_test_accum);
      elsif run("config_reload_back_to_back") then
        -- Time division multiplexing: short bursts, each with a new start phase
        -- and increment, i_load_config directly after the last sample of the
        -- burst before and the first sample directly after i_load_config.
        run_test(c_test_reload);
      elsif run("complex_multiply_and_saturation") then
        -- Random data and data in the corners of the input range, where the
        -- product is larger than the output range and must saturate.
        run_test(c_test_cmult);
        for cfg in c_cfg'range loop
          check(num_saturated(cfg)>50,"config " & integer'image(cfg) & ": the test did not make the output saturate");
        end loop;
      elsif run("phase_dither") then
        -- Each setting of i_dither_bit_enable: the outputs must stay within the
        -- error the enabled dither can cause, and must really be moved by it.
        run_test(c_test_dither);
      elsif run("reset_mid_burst") then
        -- i_dsp_srst in the middle of a burst: o_data_valid must go and stay low
        -- and the next burst must be correct from its first sample.
        run_test(c_test_reset);
      end if;
    end loop;

    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  gen_cfg : for cfg in c_cfg'range generate
    constant c_bits           : natural := c_cfg(cfg).bits_per_sample;
    constant c_pbits          : natural := c_cfg(cfg).phase_accum_bits;
    constant c_lut            : natural := c_cfg(cfg).lut_depth_log;
    constant c_scalar         : natural := c_cfg(cfg).dither_scalar_log;
    constant c_dbits          : natural := c_cfg(cfg).max_dither_bits;
    constant c_pipe           : natural := c_cfg(cfg).pipe_width;
    constant c_name           : string  := "config " & integer'image(cfg) & ": ";
    -- phase accumulator bits below the table address: one table step is 2**c_step_log
    constant c_step_log       : natural := c_pbits-c_lut-2;
    constant c_table_points   : natural := 2**(c_lut+2);
    constant c_amp            : real := real(2**(c_bits-1)-1);
    constant c_scale          : real := real(2**(c_bits-1));
    constant c_max            : real := real(2**(c_bits-1)-1);
    constant c_min            : real := -real(2**(c_bits-1));
    -- expected values travel from the stimulus to the checker in this queue
    constant queue            : queue_t := new_queue;

    signal srst               : std_logic := '1';
    signal load_config        : std_logic := '0';
    signal start_phase        : unsigned(c_pbits-1 downto 0) := (others => '0');
    signal phase_inc          : unsigned(c_pbits-1 downto 0) := (others => '0');
    signal dither_bit_enable  : unsigned(c_dbits-1 downto 0) := (others => '0');
    signal in_valid           : std_logic := '0';
    signal in_real            : signed(c_bits-1 downto 0) := (others => '0');
    signal in_imag            : signed(c_bits-1 downto 0) := (others => '0');
    signal in_pipe            : std_logic_vector(c_pipe-1 downto 0) := (others => '0');
    signal out_valid          : std_logic;
    signal out_cosine         : signed(c_bits-1 downto 0);
    signal out_real           : signed(c_bits-1 downto 0);
    signal out_sine           : signed(c_bits-1 downto 0);
    signal out_imag           : signed(c_bits-1 downto 0);
    signal out_pipe           : std_logic_vector(c_pipe-1 downto 0);
  begin

    uut : entity siriushdl.math_nco_with_cmult_1_0
      generic map(
        g_bits_per_sample        => c_bits,
        g_phase_accum_bits       => c_pbits,
        g_lut_depth_log          => c_lut,
        g_dither_scalar_log      => c_scalar,
        g_dither_prng_poly       => c_prng_poly,
        g_dither_prng_init_state => c_prng_init_state(cfg),
        g_max_phase_dither_bits  => c_dbits,
        g_pipe_width             => c_pipe
      )
      port map(
        i_dsp_clk           => clk,
        i_dsp_srst          => srst,
        i_load_config       => load_config,
        i_start_phase       => start_phase,
        i_phase_inc         => phase_inc,
        i_dither_bit_enable => dither_bit_enable,
        i_data_valid        => in_valid,
        i_data_real         => in_real,
        i_data_imag         => in_imag,
        i_pipe              => in_pipe,
        o_data_valid        => out_valid,
        o_data_cosine       => out_cosine,
        o_data_real         => out_real,
        o_data_sine         => out_sine,
        o_data_imag         => out_imag,
        o_pipe              => out_pipe
      );

    stim : process
      variable rnd          : RandomPType;
      variable sent         : integer := 0;
      variable moved_before : integer;
      variable v_start      : unsigned(c_pbits-1 downto 0);
      variable v_inc        : unsigned(c_pbits-1 downto 0);
      variable v_dither     : unsigned(c_dbits-1 downto 0);

      procedure wait_clks(constant num : natural) is
      begin
        for idx in 1 to num loop
          in_pipe <= rnd.RandSlv(c_pipe);
          wait until rising_edge(clk);
        end loop;
      end procedure wait_clks;

      -- Loads a configuration, then sends num_samples samples and queues what
      -- the checker needs to know about each of them.
      --   clks_before_data : idle clocks between i_load_config and the first sample
      --   max_gap          : up to this many idle clocks (random) between samples
      procedure send_burst(
        constant burst_start_phase  : unsigned(c_pbits-1 downto 0);
        constant burst_phase_inc    : unsigned(c_pbits-1 downto 0);
        constant burst_dither       : unsigned(c_dbits-1 downto 0);
        constant num_samples        : natural;
        constant clks_before_data   : natural;
        constant max_gap            : natural;
        constant data_mode          : t_data_mode) is
        variable phase        : unsigned(c_pbits-1 downto 0) := burst_start_phase;
        variable v_real       : signed(c_bits-1 downto 0);
        variable v_imag       : signed(c_bits-1 downto 0);
        variable dither_bits  : natural := 0;
      begin
        -- the block uses the highest enabled dither bit: n+1 random bits for bit n
        for idx in 0 to c_dbits-1 loop
          if burst_dither(idx)='1' then
            dither_bits := idx+1;
          end if;
        end loop;
        load_config       <= '1';
        start_phase       <= burst_start_phase;
        phase_inc         <= burst_phase_inc;
        dither_bit_enable <= burst_dither;
        in_valid          <= '0';
        wait_clks(1);
        load_config       <= '0';
        -- The start phase is only to be used together with i_load_config, so it
        -- is changed right after. i_phase_inc and i_dither_bit_enable are held
        -- for the whole burst: the block reads them for every sample.
        start_phase       <= not burst_start_phase;
        wait_clks(clks_before_data);
        for idx in 1 to num_samples loop
          case data_mode is
            when data_random =>
              v_real := signed(rnd.RandSlv(c_bits));
              v_imag := signed(rnd.RandSlv(c_bits));
            when data_full_scale_real =>
              -- 1 + 0j as near as the format allows: the output is the sinusoid
              v_real := to_signed(2**(c_bits-1)-1,c_bits);
              v_imag := to_signed(0,c_bits);
            when data_corners =>
              -- largest magnitudes: most negative or most positive value
              v_real := to_signed(2**(c_bits-1)-1,c_bits);
              if rnd.RandInt(0,1)=1 then
                v_real := to_signed(-(2**(c_bits-1)),c_bits);
              end if;
              v_imag := to_signed(2**(c_bits-1)-1,c_bits);
              if rnd.RandInt(0,1)=1 then
                v_imag := to_signed(-(2**(c_bits-1)),c_bits);
              end if;
          end case;
          in_valid <= '1';
          in_real  <= v_real;
          in_imag  <= v_imag;
          push(queue,std_ulogic_vector(phase));
          push(queue,to_integer(v_real));
          push(queue,to_integer(v_imag));
          push(queue,dither_bits);
          sent     := sent + 1;
          num_sent(cfg) <= sent;
          wait_clks(1);
          in_valid <= '0';
          if max_gap>0 then
            wait_clks(rnd.RandInt(0,max_gap));
          end if;
          phase    := phase + burst_phase_inc;
        end loop;
      end procedure send_burst;

      -- 2**c_step_log is one step of the table
      function table_steps(constant steps : natural) return unsigned is
      begin
        return shift_left(to_unsigned(steps,c_pbits),c_step_log);
      end function table_steps;
    begin
      -- Reproducible per test seed from VUnit, a different stream for each instance
      rnd.InitSeed(integer'(get_seed(runner_cfg,"config" & integer'image(cfg))));
      srst <= '1';
      wait_clks(5);
      srst <= '0';
      wait_clks(3*c_latency);
      loop
        if test_id=c_test_none then
          wait until test_id/=c_test_none;
        end if;
        wait until rising_edge(clk);

        case test_id is
          when c_test_table =>
            -- on the table points, one more than a full turn
            send_burst(table_steps(0),table_steps(1),to_unsigned(0,c_dbits),c_table_points+8,0,0,data_full_scale_real);
            -- one count below the next table point
            send_burst(table_steps(1)-1,table_steps(1),to_unsigned(0,c_dbits),c_table_points+8,3,0,data_full_scale_real);
            -- backwards (negative frequency), 3 table points per sample
            send_burst(table_steps(0),0-table_steps(3),to_unsigned(0,c_dbits),c_table_points/3+8,1,0,data_full_scale_real);

          when c_test_accum =>
            for burst in 1 to 30 loop
              v_start := unsigned(rnd.RandSlv(c_pbits));
              v_inc   := unsigned(rnd.RandSlv(c_pbits));
              send_burst(v_start,v_inc,to_unsigned(0,c_dbits),rnd.RandInt(50,300),rnd.RandInt(0,3),(burst mod 3)*2,data_random);
            end loop;
            -- increment 0: the phase must stay where it started
            send_burst(unsigned(rnd.RandSlv(c_pbits)),to_unsigned(0,c_pbits),to_unsigned(0,c_dbits),50,0,2,data_random);
            -- increment +1 and -1 count, far below the table step, starting 100
            -- counts from a table point: the output must change at sample 100
            -- and not before
            send_burst(table_steps(rnd.RandInt(1,c_table_points-1))-100,to_unsigned(1,c_pbits),to_unsigned(0,c_dbits),200,0,1,data_random);
            send_burst(table_steps(rnd.RandInt(1,c_table_points-1))+100,0-to_unsigned(1,c_pbits),to_unsigned(0,c_dbits),200,0,1,data_random);
            -- roll over of the accumulator from the last table point to the first, and back
            send_burst(0-table_steps(10),table_steps(1)+5,to_unsigned(0,c_dbits),40,2,1,data_random);
            send_burst(table_steps(10),0-table_steps(1)-5,to_unsigned(0,c_dbits),40,2,1,data_random);

          when c_test_reload =>
            for burst in 1 to 200 loop
              v_start := unsigned(rnd.RandSlv(c_pbits));
              v_inc   := unsigned(rnd.RandSlv(c_pbits));
              send_burst(v_start,v_inc,to_unsigned(0,c_dbits),rnd.RandInt(1,20),0,0,data_random);
            end loop;

          when c_test_cmult =>
            for burst in 1 to 10 loop
              v_start := unsigned(rnd.RandSlv(c_pbits));
              v_inc   := unsigned(rnd.RandSlv(c_pbits));
              send_burst(v_start,v_inc,to_unsigned(0,c_dbits),300,0,burst mod 2,data_random);
              send_burst(v_start,v_inc,to_unsigned(0,c_dbits),100,0,burst mod 2,data_corners);
            end loop;
            -- corners with the sinusoid on a diagonal, where the product is largest
            send_burst(table_steps(c_table_points/8),table_steps(c_table_points/4),to_unsigned(0,c_dbits),100,0,0,data_corners);

          when c_test_dither =>
            -- one enable bit at a time, then combinations (the highest bit decides)
            for setting in 1 to c_dbits+2 loop
              v_dither := (others => '0');
              if setting<=c_dbits then
                v_dither(setting-1) := '1';
              elsif setting=c_dbits+1 then
                v_dither := (others => '1');
              else
                v_dither(1 downto 0) := "11";
              end if;
              v_start := unsigned(rnd.RandSlv(c_pbits));
              v_inc   := unsigned(rnd.RandSlv(c_pbits));
              moved_before := num_dither_moved(cfg);
              send_burst(v_start,v_inc,v_dither,400,0,setting mod 2,data_random);
              wait_clks(2*c_latency);
              -- The dither is a signed number of n bits, scaled by 2**c_scalar.
              -- When it can reach a full table step it must have changed some of
              -- the 400 sine/cosine values.
              if setting>=2 or c_scalar>=c_step_log then
                check(num_dither_moved(cfg)>moved_before,c_name & "dither setting 0x" & to_hstring(v_dither) & " did not change the sinusoid");
              end if;
              info(c_name & "dither setting 0x" & to_hstring(v_dither) & " moved " & integer'image(num_dither_moved(cfg)-moved_before) & " of 400 samples");
            end loop;
            -- dither off again: the sinusoid must be exact again
            moved_before := num_dither_moved(cfg);
            send_burst(v_start,v_inc,to_unsigned(0,c_dbits),400,0,0,data_random);
            wait_clks(2*c_latency);
            check_equal(num_dither_moved(cfg),moved_before,result(c_name & "samples moved by dither with dither off"));

          when c_test_reset =>
            v_start := unsigned(rnd.RandSlv(c_pbits));
            v_inc   := unsigned(rnd.RandSlv(c_pbits));
            send_burst(v_start,v_inc,to_unsigned(0,c_dbits),40,0,0,data_random);
            -- reset while the last samples of the burst are still inside
            srst <= '1';
            wait_clks(2*c_latency);
            check_equal(out_valid,'0',result(c_name & "o_data_valid during reset"));
            -- the samples that were inside are lost: forget them
            flush(queue);
            sent := num_checked(cfg);
            num_sent(cfg) <= sent;
            srst <= '0';
            for idx in 1 to 3*c_latency loop
              wait_clks(1);
              check_equal(out_valid,'0',result(c_name & "o_data_valid after reset without new data"));
            end loop;
            send_burst(not v_start,v_inc,to_unsigned(0,c_dbits),100,0,1,data_random);

          when others =>
            check_failed(c_name & "unknown test");
        end case;

        wait_clks(3*c_latency); -- let the last samples come out
        stim_done(cfg) <= '1';
        wait until test_id=c_test_none;
        stim_done(cfg) <= '0';
      end loop;
    end process stim;

    checker : process (clk)
      variable valid_hist   : std_logic_vector(c_latency downto 1) := (others => '0');
      variable pipe_hist    : slv_array(c_latency downto 1)(c_pipe-1 downto 0);
      variable warm         : natural := 0;
      variable phase        : unsigned(c_pbits-1 downto 0);
      variable in_r, in_i   : real;
      variable dither_bits  : natural;
      variable theta        : real;
      variable ref_cos      : real;
      variable ref_sin      : real;
      variable dit_cos      : real;
      variable dit_sin      : real;
      variable tolerance    : real;
      variable o_cos, o_sin : real;
      variable o_r, o_i     : real;
      variable prod_r       : real;
      variable prod_i       : real;
      variable checked      : integer := 0;
      variable saturated    : integer := 0;
      variable moved        : integer := 0;

      function saturate(value : real) return real is
      begin
        return realmax(c_min,realmin(c_max,value));
      end function saturate;

      procedure check_near(constant got : real; constant expected : real; constant tol : real; constant what : string) is
      begin
        -- only build the message when the check fails: this runs for every sample
        if not (abs(got-expected) <= tol) then
          check_failed(c_name & what & " of sample " & integer'image(checked) & " is " & real'image(got) & ", expected " & real'image(expected) &
            " +/- " & real'image(tol) & " (phase 0x" & to_hstring(phase) & ", data " & real'image(in_r) & " " & real'image(in_i) &
            ", dither bits " & integer'image(dither_bits) & ")");
        end if;
      end procedure check_near;
    begin
      if rising_edge(clk) then
        if srst='1' then
          warm       := 0;
          valid_hist := (others => '0');
        else
          if warm<2*c_latency then
            -- the valid pipeline inside the block is still filling after reset
            warm := warm + 1;
          else
            if out_valid/=valid_hist(c_latency) then
              check_failed(c_name & "o_data_valid is not i_data_valid " & integer'image(c_latency) & " clocks later");
            end if;
            if out_valid='1' then
              if out_pipe/=pipe_hist(c_latency) then
                check_failed(c_name & "o_pipe is 0x" & to_hstring(out_pipe) & ", expected i_pipe of " & integer'image(c_latency) &
                  " clocks ago, 0x" & to_hstring(pipe_hist(c_latency)));
              end if;
              if is_empty(queue) then
                check_failed(c_name & "output sample without an input sample");
              else
                phase       := unsigned(pop_std_ulogic_vector(queue));
                in_r        := real(pop_integer(queue));
                in_i        := real(pop_integer(queue));
                dither_bits := pop_integer(queue);
                o_cos       := real(to_integer(out_cosine));
                o_sin       := real(to_integer(out_sine));
                o_r         := real(to_integer(out_real));
                o_i         := real(to_integer(out_imag));

                -- Sinusoid of the truncated phase: what the block makes without dither
                theta   := MATH_2_PI*real(to_integer(phase(c_pbits-1 downto c_step_log)))/real(c_table_points);
                ref_cos := c_amp*cos(theta);
                ref_sin := c_amp*sin(theta);
                if dither_bits=0 then
                  check_near(o_cos,ref_cos,0.51,"o_data_cosine");
                  check_near(o_sin,ref_sin,0.51,"o_data_sine");
                  -- Product with the reference sinusoid
                  check_near(o_r,saturate((in_r*ref_cos - in_i*ref_sin)/c_scale),1.51,"o_data_real (reference sinusoid)");
                  check_near(o_i,saturate((in_r*ref_sin + in_i*ref_cos)/c_scale),1.51,"o_data_imag (reference sinusoid)");
                else
                  -- The dither is a signed number of dither_bits bits times
                  -- 2**c_scalar, so it moves the phase by at most
                  -- 2**(dither_bits-1+c_scalar) counts, and the truncation to the
                  -- table by one table step more. The slope of A*sin is at most A.
                  theta     := MATH_2_PI*unsigned_to_real(phase)/(2.0**c_pbits);
                  dit_cos   := c_amp*cos(theta);
                  dit_sin   := c_amp*sin(theta);
                  tolerance := c_amp*MATH_2_PI*(2.0**(dither_bits-1+c_scalar) + 2.0**c_step_log)/(2.0**c_pbits) + 1.0;
                  check_near(o_cos,dit_cos,tolerance,"o_data_cosine with dither");
                  check_near(o_sin,dit_sin,tolerance,"o_data_sine with dither");
                end if;
                if abs(o_cos-ref_cos)>0.51 or abs(o_sin-ref_sin)>0.51 then
                  moved := moved + 1;
                end if;

                -- Product with the sinusoid the block reports for this sample
                prod_r := (in_r*o_cos - in_i*o_sin)/c_scale;
                prod_i := (in_r*o_sin + in_i*o_cos)/c_scale;
                check_near(o_r,saturate(prod_r),0.5,"o_data_real");
                check_near(o_i,saturate(prod_i),0.5,"o_data_imag");
                if prod_r>c_max+0.5 or prod_r<c_min-0.5 or prod_i>c_max+0.5 or prod_i<c_min-0.5 then
                  saturated := saturated + 1;
                end if;

                checked := checked + 1;
                num_checked(cfg)      <= checked;
                num_saturated(cfg)    <= saturated;
                num_dither_moved(cfg) <= moved;
              end if;
            end if;
          end if;
          valid_hist := valid_hist(c_latency-1 downto 1) & in_valid;
          for idx in c_latency downto 2 loop
            pipe_hist(idx) := pipe_hist(idx-1);
          end loop;
          pipe_hist(1) := in_pipe;
        end if;
      end if;
    end process checker;
  end generate gen_cfg;

end architecture tb_math_nco_with_cmult_1_0_arch;
