--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_dbe_proto_top_1_0
-- Created by: Matthew Schiller
-- Created on: Feb 29, 2024
-- Description: Basic Test for DBE top
-- Associated Python generates a noisy sinewave and saves to a test file
-- VHDL reads the test file and generates JESD "input" data
-- (the testbench skips the actual Intel JESD204C core and presents data to the dbe_input_processor)
-- Data is then recovered, processed by the FFT and NCI processor
-- and then data is read back out of the Software registers
-- Read data is then saved to a file for post processing in python
-- Python implements an FFT and NCI model to verify the data
--------------------------------------------------------------------------------
-- Copyright NRAO 2/29/2024
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

library vunit_lib; 
context vunit_lib.vunit_context;
context vunit_lib.vc_context;
library siriushdl;

use siriushdl.dbe_input_processor_cheby_1_0_consts_pkg.all;
use siriushdl.jesd_input_processor_with_aximm_cheby_1_0_consts_pkg.all;

entity tb_dbe_proto_top_1_0 is
	generic (
    runner_cfg : string);
end entity tb_dbe_proto_top_1_0;

architecture tb_dbe_proto_top_1_0_arch of tb_dbe_proto_top_1_0 is
signal jclk                     : std_logic;
signal oclk                     : std_logic;
signal end_sim                  : std_logic;
signal pps                      : std_logic;
constant c_jesd_input_mux_cnt   : integer := 1;
constant c_input_processor_cnt  : integer := 2;
constant c_input_samples_wide   : integer := 40;
constant c_sample_Width         : integer := 12;
constant c_output_samples_wide  : integer := 16;

signal jdata                    : slv_array((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0)((c_input_samples_wide*c_sample_Width)-1 downto 0);
signal jdata_valid              : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0);
signal jdata_tready             : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0); 
signal jdata_link_ready         : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0) := (others => '0');
signal cmd_valid                : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0) := (others => '0');
signal cmd_data                 : slv_array((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0)(23 downto 0);
signal cmd_tready               : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0); 

signal aximm_clk              : std_logic;
signal aximm_reset            : std_logic;
signal aximm_c_to_w           : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c           : t_axi_mm_lite32_w_to_c;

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
-- Generate a 625Mhz clock
begin
  oclk <= '0';
  wait for 0.8 ns;
  oclk <= '1';
  wait for 0.8 ns;
  oclk <= '0';
  if end_sim='1' then
    wait;
  end if;
end process oclk_proc;

clkA_gen : process
begin
  aximm_clk <= '0';
  wait for 5 nS;
  aximm_clk <= '1';
  wait for 5 nS;
  if end_sim='1' then
    wait;
  end if;
end process clkA_gen;


uut : entity work.dbe_proto_top_1_0
  generic map(
    g_jesd_input_mux_cnt  => c_jesd_input_mux_cnt,
    g_input_processor_cnt => c_input_processor_cnt,
    g_is_xilinx           => false,
    g_fft_size            => 8192,
    g_input_samples_wide  => c_input_samples_wide,
    g_sample_width        => c_sample_Width,
    g_output_samples_wide => c_output_samples_wide
  )
  port map(
    i_pps_no_clock        => pps,
    i_j204_rx_clk         => jclk,
    --i_j204_rx_rst         => i_j204_rx_rst,
    i_j204c_rx_avst_data  => jdata,
    i_j204c_rx_avst_valid => jdata_valid,
    o_j204c_rx_avst_ready => jdata_tready,
    i_j204c_link_ready    => jdata_link_ready,
    i_j204c_rx_cmd_data   => cmd_data,
    i_j204c_rx_cmd_valid  => cmd_valid,
    o_j204c_rx_cmd_ready  => cmd_tready,
    i_aximm_clk           => aximm_clk,
    i_aximm_reset         => aximm_reset,
    i_aximm_c_to_w        => aximm_c_to_w,
    o_aximm_w_to_c        => aximm_w_to_c,
    i_dsp_clk             => oclk
  );




end architecture tb_dbe_proto_top_1_0_arch;
