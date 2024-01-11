--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   tb_jesd_input_processor_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: Jan 11, 2024
-- Description: Test Bench for the JESD Input Processor
--------------------------------------------------------------------------------
-- Copyright NRAO 1/11/2024
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;

library vunit_lib; 
context vunit_lib.vunit_context;
context vunit_lib.vc_context;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;


entity tb_jesd_input_processor_1_0 is
	generic (
    g_pps_length_sel              : integer := 0;
    g_input_samples_wide          : integer := 40;
    g_sample_width                : integer := 12;
    g_output_samples_wide         : integer := 16;
    g_mult_frame_phase            : integer := 0;
    g_num_mult_frames_to_send     : integer := 40000;
    runner_cfg : string);
end entity tb_jesd_input_processor_1_0;


architecture tb_jesd_input_processor_1_0_arch of tb_jesd_input_processor_1_0 is
signal end_sim          : std_logic                             := '0';
signal reset_jclk       : std_logic;
signal jclk             : std_logic;
signal jdata            : std_logic_vector((g_input_samples_wide*g_sample_width)-1 downto 0);
signal jdata_valid      : std_logic;
signal cmd_valid        : std_logic;
signal pps              : std_logic;
signal oclk             : std_logic;
signal reset_oclk       : std_logic;


signal axis_out_tready  : t_axi_s_w_to_c;
constant c_tstrb_length      : integer := integer(ceil(real(g_output_samples_wide*(g_sample_width+1))/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
signal axis_out         : t_axi_s_c_to_w(tdata((g_output_samples_wide*(g_sample_width+1))-1 downto 0),tstrb(c_tstrb_length-1 downto 0),tkeep(c_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0)); -- @suppress "signal axis_out is never read"
signal error_oclk       : std_logic_vector(5 downto 0);
signal error_oclk_d1    : std_logic_vector(5 downto 0) := "000000";
signal pps_error_flag   : std_logic;
signal pps_error        : signed(31 downto 0);
signal validated_pps    : std_logic;
signal error_jclk       : std_logic_vector(1 downto 0);
signal error_jclk_d1    : std_logic_vector(1 downto 0) := "00";

signal matrix           : slv_array(g_output_samples_wide-1 downto 0)(g_sample_width downto 0);
signal matrix_valid     : std_logic;
begin

jclk_proc : process
-- Generate a 200MHz clock
begin
  jclk <= '0';
  wait for 2.5 ns;
  jclk <= '1';
  wait for 2.5 ns;
  jclk <= '0';
  if end_sim='1' then
    wait;
  end if;
end process jclk_proc;

oclk_proc : process
-- Generate a 500MHz clock
begin
  oclk <= '0';
  wait for 1 ns;
  oclk <= '1';
  wait for 1 ns;
  oclk <= '0';
  if end_sim='1' then
    wait;
  end if;
end process oclk_proc;

uut : entity work.jesd_input_processor_1_0
  generic map(
    g_1pps_error_threshold => 4,
    g_input_samples_wide   => g_input_samples_wide,
    g_sample_width         => g_sample_width,
    g_output_samples_wide  => g_output_samples_wide
  )
  port map(
    i_j204_rx_rst           => reset_jclk,
    i_j204_rx_clk           => jclk,
    i_j204c_rx_avst_data    => jdata,
    i_j204c_rx_avst_valid   => jdata_valid,
    o_j204c_rx_avst_ready   => open,
    i_j204c_rx_cmd_data     => (others => '0'),
    i_j204c_rx_cmd_valid    => cmd_valid,
    o_j204c_rx_cmd_ready    => open,
    i_length_of_second_reg  => to_unsigned(200000,32),   --assuming a 200MHz clock, program for 1000pps (1mS pps repeat)
    i_second_delay_time_reg => to_unsigned(199968,32),
    o_pps_error_flag        => pps_error_flag,
    o_pps_error             => pps_error,
    o_validated_pps         => validated_pps,
    o_frame_error           => error_jclk(0),
    o_pps_arrival_frame     => open,
    o_predata_fifo_ovf      => error_jclk(1),
    i_pps_no_clock          => pps,
    i_output_clk            => oclk,
    i_out_reset             => reset_oclk,
    o_controller_axis       => axis_out,
    i_controller_axis       => axis_out_tready,
    o_width_adapt_error     => error_oclk(0),
    o_preout_fifo_ovf       => error_oclk(1),
    o_predata_fifo_uf       => error_oclk(2),
    o_out_fifo_ovf          => error_oclk(3),
    o_data_fifo_uf          => error_oclk(4),
    o_data_fifo_ovf         => error_oclk(5)
  );

-- for now let's not test Tready
axis_out_tready.tready <= '1';


pps_gen : process
begin
  --assume 10% duty cycle with settings as is...
  -- Use 1ms instead of 1hz eg this is really a 1000pps, instead of 1pps.
  pps <= '0';
  wait for 100 us;
  pps <= '1';
  wait for 100 us;
  pps <= '0';
  case g_pps_length_sel is
    when 0 =>
      wait for 800 us;
    when 1 =>
      --cause some postive error, that doesn't cause an error to occur
      wait for 800010 ns; -- the pps is too long, by 10ns, this won't cause an error here, but will cause pps_error to become positive by ~2 cycles
    when 2 =>
      --cause some negative error, that doesn't cause an error to occur
      wait for 799985 ns; -- the pps is too short by 15ns;this won't cause an error here, but will cause pps_error to become negative by ~3 cycles
    when 3 =>
      -- cause significant positive error by waiting 900us (100uS too long)
      wait for 900 us;
    when 4 =>
      -- cause significant negative error by waiting 750uS (50uS too short)
      wait for 750 us;
    when others =>
      report "Unknown pps length sel" severity failure;
  end case;
  if end_sim='1' then
    wait;
  end if;
end process pps_gen;

pps_error_disp : process (jclk)
begin
  if rising_edge(jclk) then
    if validated_pps='1' then
      report "PPS Received!  PPS Error = " & integer'image(to_integer(pps_error)) & " Error Flag = " & std_logic'image(pps_error_flag);
    end if;
    if reset_jclk='0' then
      error_jclk_d1 <= error_jclk;
      if error_jclk /= error_jclk_d1 then
        if unsigned(error_jclk)>0 then
          report "Error JCLK changed and is currently 0x" & to_hstring(error_jclk) severity warning;
        elsif unsigned(error_jclk_d1)>0 then
          report "Error JCLK cleared!" severity warning;
        end if;
      end if;
    end if;
  end if;
end process pps_error_disp;

oclk_error_disp : process(oclk)
begin
  if rising_edge(oclk) then
    if reset_oclk='0' then
      error_oclk_d1 <= error_oclk;
      if error_oclk /= error_oclk_d1 then
        if unsigned(error_oclk)>0 then
          report "Error OCLK changed and is currently 0x" & to_hstring(error_oclk) severity warning;
        elsif unsigned(error_oclk_d1)>0 then
          report "Error OCLK cleared!" severity warning;
        end if;
      end if;
    end if;
  end if;
end process oclk_error_disp;


main_proc : process
variable fidx       : integer := 0;
variable jdata_temp : std_logic_vector(jdata'length-1 downto 0);
variable sample     : std_logic_vector(g_sample_width-1 downto 0);
variable temp_slv   : std_logic_vector(31 downto 0);
begin
  end_sim  <= '0';
	test_runner_setup(runner, runner_cfg);
	while test_suite loop
    reset_oclk                  <= '1';
    reset_jclk                  <= '1';
    jdata                       <= (others => '0');
    jdata_valid                 <= '0';
    cmd_valid                   <= '0';
    wait for 1 us;
    wait until rising_edge(jclk);
    reset_jclk                  <= '0';
    wait for 100 us;
    wait until rising_edge(oclk);
    reset_oclk                  <= '0';
    if run("Basic_JESD_InputTest") then
      fidx                      := 0;
      wait for 10 us; -- simulate some time for the links to stabilize
      wait until rising_edge(jclk);
      for multiframes in 0 to g_num_mult_frames_to_send-1 loop
        for idx in 0 to 31 loop
          if idx=g_mult_frame_phase then
            cmd_valid           <= '1';
          else
            cmd_valid           <= '0';
          end if;
          jdata_temp            := (others => '0');
          temp_slv              := std_logic_vector(to_unsigned(fidx,32));
          for sidx in g_input_samples_wide-1 downto 0 loop
            sample(5 downto 0)  := std_logic_vector(to_unsigned(sidx,6));
            sample(g_sample_width-1 downto 6) := temp_slv(g_sample_width-7 downto 0); -- grab the lower 6 bits of the frame count. [or whatever number fills up the sample width).
            jdata_temp          := jdata_temp(jdata_temp'length-g_sample_width-1 downto 0)  & sample;
          end loop;
          jdata                 <= jdata_temp;
          jdata_valid           <= '1';
          wait until rising_edge(jclk);
          jdata_valid           <= '0';
          fidx                  := fidx + 1;
        end loop;
      end loop;
      wait for 10 us;
    end if;
  end loop;
  end_sim <= '1';
  test_runner_cleanup(runner); -- Simulation ends here
  wait;
end process main_proc;

matrix_valid <= axis_out.tvalid;
convert_to_matrix_process : process(all)
variable sidx : integer;
begin
  sidx := axis_out.tdata'length-1;
  for sample_out in 0 to g_output_samples_wide-1 loop
    matrix(sample_out) <= axis_out.tdata(sidx downto sidx-g_sample_width);
    sidx := sidx - (g_sample_width+1);
  end loop;
end process convert_to_matrix_process;


end architecture tb_jesd_input_processor_1_0_arch;
