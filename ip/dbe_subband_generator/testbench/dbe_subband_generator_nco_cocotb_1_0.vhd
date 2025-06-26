--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Testbench utilizing a combination of cocotb and vunit which requires a special Python packakge (VCST)
-- VCST TBs don't require the runnr_cfg string generic to operate.
--
-- In this testbench there are 4 processes, 3 of which are managed by the sequencer
--  - Process 0: Sequencer
--  - Process 1: Configurer
--  - Process 2: Generator
--  - Process 3: Analyzer
--  - The indexing on the process_flags_record follows the indexing shown here (i.e. process_flags(1) --> configurer)
--					
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
--library vunit_lib;
--  context vunit_lib.vunit_context;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

--library std;
  use std.textio.all;

library siriushdl;
  use siriushdl.common_tb_package.all;
  use siriushdl.pkg_sirius_axi_def.all;
  use siriushdl.pkg_sirius_def.all;
  use siriushdl.math_nco_package.all;


entity dbe_subband_generator_nco_cocotb_1_0 is
  generic(
    g_samples_wide            : natural := 16;
    g_bits_per_sample         : natural range 8 to 24 := 18;
    g_phase_bits              : natural range 1 to 36 := 36;
    g_lut_depth_log           : natural := 12;
    g_dither_scalar_log       : natural := g_phase_bits-g_lut_depth_log-2+1;
    g_max_phase_dither_bits   : natural := 8
  );
  port (
    -- TB Facilities
    o_init_done                   : out std_logic;
    i_phase_addr                  : in  std_logic_vector(g_lut_depth_log+2-1 downto 0);
    o_sine_rom                    : out std_logic_vector(g_bits_per_sample-1 downto 0);
    o_cosine_rom                  : out std_logic_vector(g_bits_per_sample-1 downto 0);

    --dspclk domain
    input_message_tvalid          : in  std_logic;
    input_message_tdata           : in  std_logic_vector(575 downto 0);
    input_message_tstrb           : in  std_logic_vector(71 downto 0);
    input_message_tkeep           : in  std_logic_vector(71 downto 0);
    input_message_tlast           : in  std_logic;
    input_message_tid             : in  std_logic_vector(0 downto 0);
    input_message_tdest           : in  std_logic_vector(0 downto 0);
    input_message_tuser           : in  std_logic_vector(0 downto 0);
    input_message_tready          : out std_logic;

    --dspclk domain
    output_message_tvalid         : out std_logic;
    output_message_tdata          : out std_logic_vector(575 downto 0);
    output_message_tstrb          : out std_logic_vector(71 downto 0);
    output_message_tkeep          : out std_logic_vector(71 downto 0);
    output_message_tlast          : out std_logic;
    output_message_tid            : out std_logic_vector(0 downto 0);
    output_message_tdest          : out std_logic_vector(0 downto 0);
    output_message_tuser          : out std_logic_vector(0 downto 0);
    output_message_tready         : in  std_logic;

    --dspclk domain
    output_sinusoids_tvalid       : out std_logic;
    output_sinusoids_tdata        : out std_logic_vector(575 downto 0);
    output_sinusoids_tstrb        : out std_logic_vector(71 downto 0);
    output_sinusoids_tkeep        : out std_logic_vector(71 downto 0);
    output_sinusoids_tlast        : out std_logic;
    output_sinusoids_tid          : out std_logic_vector(0 downto 0);
    output_sinusoids_tdest        : out std_logic_vector(0 downto 0);
    output_sinusoids_tuser        : out std_logic_vector(0 downto 0);
    output_sinusoids_tready       : in  std_logic

  );
end entity;

architecture tb of dbe_subband_generator_nco_cocotb_1_0 is
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type t_axi_message_state is (
    idle,
    in_message
  );

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------
  -- Degree of the polynomial used by the PRNG
  constant c_prng_poly_deg : natural := 100;

  -- Returns an SLV[100:0] that contains the primitive polynomial x^100 + x^37 + 1
  -- This polynomial's state has a sequence length of 2^99-1
  function get_prng_poly return std_logic_vector is
    variable v_poly : std_logic_vector(c_prng_poly_deg downto 0);
  begin
    v_poly := (others=>'0');
    v_poly(100) := '1';
    v_poly(37)  := '1';
    v_poly(0)   := '1'; -- Unused in the LFSR but maintained for legibility of the polynomial
    return v_poly;
  end function;

  function get_prng_init_state return slv_array is
    variable v_prng_init_state : slv_array(g_samples_wide-1 downto 0)(c_prng_poly_deg-1 downto 0);
  begin
    -- 16 Random numbers between 1 and 2**c_prng_poly_deg-1 statically assigned for repeatability 
    v_prng_init_state(0)  := x"e87bfcdefa80d65b0b48eebe3";
    v_prng_init_state(1)  := x"8956140c755f18ff78b07a8de";
    v_prng_init_state(2)  := x"fa7d5439136d44c97d87aafe6";
    v_prng_init_state(3)  := x"285dc956f1550abd383a1246e";
    v_prng_init_state(4)  := x"c0ba98abdba6e640b338fd0bb";
    v_prng_init_state(5)  := x"a59d03cd66af22b661890d2d1";
    v_prng_init_state(6)  := x"3965aeb360a95cd364c79701d";
    v_prng_init_state(7)  := x"e4976db98569f3e03bcdb6c6d";
    v_prng_init_state(8)  := x"cd256b5377f74862ceac0c533";
    v_prng_init_state(9)  := x"288248496c22217240d8e51ca";
    v_prng_init_state(10) := x"9e8124885b1f81aa34852b111";
    v_prng_init_state(11) := x"a77eba91786afdbcd973f5aa4";
    v_prng_init_state(12) := x"b899db1ef6ec7087bd4bd6c0e";
    v_prng_init_state(13) := x"1431f30d47397d952479f12d6";
    v_prng_init_state(14) := x"09b187c5d1a2ae64724294e7b";
    v_prng_init_state(15) := x"693e11beb2c3fc94851b6cd3b";
    return v_prng_init_state;
  end function;

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant tb_name : string := "dbe_subband_generator_nco_cocotb_1_0.vhd"; -- @suppress "Unused declaration"

  constant num_processes : natural := 4;
  constant p_0_sequencer : natural := 0; -- @suppress "Unused declaration"
  constant p_1_config    : natural := 1;
  constant p_2_gen       : natural := 2;
  constant p_3_ana       : natural := 3;

  constant num_tests     : natural := 1;

  constant run_test : run_test_array(num_tests-1 downto 0) := (
    0 => true
  );

  constant num_clks : natural := 1;
  constant clk_config : clk_config_array(num_clks-1 downto 0) := (
    0 => (period_ns      => 1.42857 ns, -- 700 MHz
          duty_cycle_pct => 0.50)       -- 50% duty cycle
  );

  constant rst_config : rst_config_record := (
    active_lvl          => '1',
    pre_rst_duration_ns => 10.0 ns,
    rst_duration_ns     => 100.0 ns
  );

  constant c_dither_prng_poly : std_logic_vector(100 downto 0) := get_prng_poly;
  constant c_dither_prng_init_state : slv_array(g_samples_wide-1 downto 0)(c_prng_poly_deg-1 downto 0) := get_prng_init_state;

  constant c_full_sine_rom : signed_array(0 to 2**(g_lut_depth_log+2)-1)(g_bits_per_sample-1 downto 0) := gen_full_sine_rom(g_lut_depth_log+2, g_bits_per_sample);
  constant c_full_cosine_rom : signed_array(0 to 2**(g_lut_depth_log+2)-1)(g_bits_per_sample-1 downto 0) := gen_full_cosine_rom(g_lut_depth_log+2, g_bits_per_sample);
  --------------------------------------------
  --------------------------------------------
  -- Signals
  --------------------------------------------
  --------------------------------------------
  signal clk_slv                     : std_logic_vector(num_clks-1 downto 0);
  signal arst                        : std_logic := rst_config.active_lvl;
  signal clk_arst                    : std_logic_vector(num_clks-1 downto 0) := (others=>rst_config.active_lvl); -- @suppress "Signal clk_arst is never read"
  signal clk_srst                    : std_logic_vector(num_clks-1 downto 0) := (others=>rst_config.active_lvl); -- @suppress "Signal clk_srst is never read"
  signal process_flags               : process_flags_array(num_processes-1 downto 0) := (others=>process_flags_z);
  signal test_flags                  : test_flags_array(num_tests-1 downto 0) := (others=>test_flags_z);

  -- Clock Assignments
  signal dsp_clk                     : std_logic;
  signal dsp_clk_srst                : std_logic;
    
  -- Support Logic 
  signal axi_message_state           : t_axi_message_state := idle;

  -- UUT Signals
  -- Input IF
  signal input_message_rec           : t_axi_s_c_to_w(
                                         tdata(input_message_tdata'range),
                                         tstrb(input_message_tstrb'range),
                                         tkeep(input_message_tkeep'range),
                                         tid(input_message_tid'range),
                                         tdest(input_message_tdest'range),
                                         tuser(input_message_tuser'range)
                                       );
  signal input_message_tready_rec   : t_axi_s_w_to_c;

  -- Output Message IF
  signal output_message_rec         : t_axi_s_c_to_w(
                                        tdata(output_message_tdata'range),
                                        tstrb(output_message_tstrb'range),
                                        tkeep(output_message_tkeep'range),
                                        tid(output_message_tid'range),
                                        tdest(output_message_tdest'range),
                                        tuser(output_message_tuser'range)
                                      );
  signal output_message_tready_rec  : t_axi_s_w_to_c;

  -- Output Sinusoids IF
  signal output_sinusoids_rec         : t_axi_s_c_to_w(
                                        tdata(output_sinusoids_tdata'range),
                                        tstrb(output_sinusoids_tstrb'range),
                                        tkeep(output_sinusoids_tkeep'range),
                                        tid(output_sinusoids_tid'range),
                                        tdest(output_sinusoids_tdest'range),
                                        tuser(output_sinusoids_tuser'range)
                                      );
  signal output_sinusoids_tready_rec  : t_axi_s_w_to_c;

  -- Status Signals
  signal axi_hdr_iff_decim_err      : std_logic; -- @suppress "Signal axi_hdr_iff_decim_err is never read"
  signal serialization_err          : std_logic; -- @suppress "Signal serialization_err is never read"
begin
  -----------------------------
  -- Clocks
  -----------------------------
  g_clks : for i in 0 to num_clks-1 generate
  begin
      p_clk_gen : process
      begin
        clk_gen(clk_config(i), clk_slv(i));
        wait;
      end process;

      p_clk_arst_gen : process(arst, clk_slv(i))
      begin
        if(arst=rst_config.active_lvl) then
          clk_arst(i) <= rst_config.active_lvl;
        elsif(clk_slv(i)'event and clk_slv(i)='1') then
          clk_arst(i) <= not rst_config.active_lvl;
        end if;
      end process;

      p_clk_srst_gen : process(clk_slv(i))
      begin
        if(clk_slv(i)'event and clk_slv(i)='1') then
          clk_srst(i) <= arst;
        end if;
      end process;
  end generate;

  dsp_clk      <= clk_slv(0);
  dsp_clk_srst <= clk_srst(0);

  -----------------------------
  -- Sequencer
  -----------------------------
  p_test_sequencer : process
  begin
    -- Control flow of tests here
    init_all_test_flags(test_flags);
    init_all_process_sequencer_flags(process_flags);
    o_init_done <= '0';
    
    -- Reset
    async_reset(rst_config, arst);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Give user feedback by showing the test is in progress
        test_in_progress(test_select, test_flags);
      
        -- Setup config for the test first
        start_process(p_1_config, process_flags);
        wait_for_process_to_finish(p_1_config, process_flags);

        -- Start the test generator/analyzer
        start_selected_processes((p_2_gen, p_3_ana), process_flags);
        o_init_done <= '1';

        -- Wait for the test case to complete
        wait_for_process_to_finish(p_2_gen, process_flags);
        wait_for_process_to_finish(p_3_ana, process_flags);

        -- Check for errors
        check_test_results(test_select, process_flags, test_flags);

        -- Finish the test
        test_done(test_select, test_flags);
      else
        -- This test was skipped
        test_skipped(test_select, test_flags);
      end if;

      -- Final test reporting
      -- For this testbench, the cocotb Python code manages test results
      --report_on_test(tb_name, test_select, test_flags);
    end loop;

    -- Summarize the results
    -- For this testbench, the cocotb Python code manages test results
    --report_test_summary(tb_name, test_flags);

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Config
  -----------------------------
  p_config : process
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_1_config, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the configurer when to start
        wait_for_process_start(p_1_config, process_flags);

        -- Configurer stimulus

        -- Let the other processes know the configurer has finished
        process_done(p_1_config, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_1_config, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Generator
  -----------------------------
  p_gen : process
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_2_gen, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the generator when to start
        wait_for_process_start(p_2_gen, process_flags);

        -- Generator stimulus

        -- Let the other processes know the generator has finished
        process_done(p_2_gen, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_2_gen, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Analyzer
  -----------------------------
  o_sine_rom <= std_logic_vector(c_full_sine_rom(to_integer(unsigned(i_phase_addr))));
  o_cosine_rom <= std_logic_vector(c_full_cosine_rom(to_integer(unsigned(i_phase_addr))));

  p_ana : process
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_3_ana, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_3_ana, process_flags);

        -- Analyzer stimulus

        -- Let the other processes know the analyzer has finished
        process_done(p_3_ana, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_3_ana, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Supporting Logic
  -----------------------------
  
  -- Output from UUT to cocotb AXI Controller
  -- UUT is always ready so doesn't really matter
  input_message_tready    <= input_message_tready_rec.tready;

  -- Inputs from cocotb AXI Controller
  -- Need to generate a tstart signals (not a part of the AXI standard)
  p_axi_tstart_gen : process(dsp_clk)
  begin
    if (dsp_clk'event and dsp_clk='1') then
      input_message_rec.tvalid  <= input_message_tvalid;
      input_message_rec.tdata   <= input_message_tdata;
      input_message_rec.tstrb   <= input_message_tstrb;
      input_message_rec.tkeep   <= input_message_tkeep;
      input_message_rec.tlast   <= input_message_tlast;
      input_message_rec.tid     <= input_message_tid;
      input_message_rec.tdest   <= input_message_tdest;
      input_message_rec.tuser   <= input_message_tuser;

      -- Assumes messages are longer than 1 word
      case(axi_message_state) is
        when idle =>
          input_message_rec.tstart <= '0'; -- DEFAULT
          if(input_message_tvalid='1') then
            input_message_rec.tstart <= '1';
            axi_message_state <= in_message;
          end if;

        when in_message =>
          input_message_rec.tstart <= '0';
          if(input_message_tvalid='1' and input_message_tlast='1') then
            axi_message_state <= idle;
          end if;
      end case;
    end if;
  end process;

  -- Input from cocotb AXI worker
  -- Ignored by UUT
  -- TB will generate an error if tready is ever deasserted
  output_message_tready_rec.tready <= output_message_tready;
  output_sinusoids_tready_rec.tready <= output_sinusoids_tready;

  -- Outputs from UUT to AXI worker
  output_message_tvalid   <= output_message_rec.tvalid;
  output_message_tdata    <= output_message_rec.tdata;
  output_message_tstrb    <= output_message_rec.tstrb;
  output_message_tkeep    <= output_message_rec.tkeep;
  output_message_tlast    <= output_message_rec.tlast;
  output_message_tid      <= output_message_rec.tid;
  output_message_tdest    <= output_message_rec.tdest;
  output_message_tuser    <= output_message_rec.tuser;

  output_sinusoids_tvalid   <= output_sinusoids_rec.tvalid;
  output_sinusoids_tdata    <= output_sinusoids_rec.tdata;
  output_sinusoids_tstrb    <= output_sinusoids_rec.tstrb;
  output_sinusoids_tkeep    <= output_sinusoids_rec.tkeep;
  output_sinusoids_tlast    <= output_sinusoids_rec.tlast;
  output_sinusoids_tid      <= output_sinusoids_rec.tid;
  output_sinusoids_tdest    <= output_sinusoids_rec.tdest;
  output_sinusoids_tuser    <= output_sinusoids_rec.tuser;


  -----------------------------
  -- UUT
  -----------------------------
  uut : entity siriushdl.dbe_subband_generator_nco_1_0
    generic map(
      g_mult_axi_data_pipe_style => 2,
      g_nco_axi_data_pipe_style  => 2,
      g_samples_wide             => g_samples_wide,
      g_bits_per_sample          => g_bits_per_sample,
      g_phase_bits               => g_phase_bits,
      g_lut_depth_log            => g_lut_depth_log,
      g_dither_scalar_log        => g_dither_scalar_log,
      g_dither_prng_poly         => c_dither_prng_poly,
      g_max_phase_dither_bits    => g_max_phase_dither_bits,
      g_dither_prng_init_state   => c_dither_prng_init_state
    )
    port map(
      -------------------------------
      -- DSP Clock Domain
      -------------------------------
      i_dsp_clk                     => dsp_clk,
      i_dsp_srst                    => dsp_clk_srst,

      -- Input Data IF
      i_data_complex_axi_s          => input_message_rec,
      o_data_complex_axi_s_tready   => input_message_tready_rec,
                                       
      -- Output Data IF
      o_data_complex_axi_s          => output_message_rec,
      i_data_complex_axi_s_tready   => output_message_tready_rec,

      -- Output Data IF
      o_data_sinusoids_axi_s        => output_sinusoids_rec,
      i_data_sinusoids_axi_s_tready => output_sinusoids_tready_rec,

      -- Status
      o_axi_hdr_iff_decim_err       => axi_hdr_iff_decim_err,
      o_serialization_err           => serialization_err
    );

end architecture;
