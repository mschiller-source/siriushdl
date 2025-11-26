--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_generator_overlap_buffer_cocotb_1_0
-- Created by: Matthew Schiller
-- Created on: Jan 2, 2025
-- Description: Wraps the overlap buffer for processing with cocotb
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;


entity dbe_subband_generator_overlap_buffer_cocotb_1_0 is
  generic(
      -- these are not generic in testbench, only the default 16/12 are tested
      --g_check_headers                 : boolean := false;
      --g_samples_wide                  : integer range 8 to 32 := 16;
      --g_bits_per_sample               : integer range 8 to 16 := 12;
      g_out_buffsize                  : integer := 32;
      g_circular_buffer_depth_log2    : integer range 10 to 12 := 12   --Buffer is 2**g_circular_buffer_depth_log2 (typically 1024) deep, which can contain 2**g_circular_buffer_depth_log2*g_samples_wide samples
    
  );
  port(
     
      dsp_reset                     : in std_logic;
      error                         : out std_logic_vector(8 downto 0);
      conf_packet_size              : in std_logic_vector(g_circular_buffer_depth_log2-1 downto 0);
      conf_packet_samples_acked     : in std_logic_vector(g_circular_buffer_depth_log2-1 downto 0);
      conf_first_packet_sample_num  : in std_logic_vector(59 downto 0);
      conf_new_config               : in std_logic;
      conf_fft_scale_sched          : in std_logic_vector(31 downto 0);

      --dspclk domain
      input_message_tvalid          : in std_logic;
      input_message_tdata           : in std_logic_vector(383 downto 0);
      input_message_tstrb           : in std_logic_vector(47 downto 0);
      input_message_tkeep           : in std_logic_vector(47 downto 0);
      --input_message_tstart          : in std_logic; generated internally
      input_message_tlast           : in std_logic;
      input_message_tid             : in std_logic_vector(0 downto 0);
      input_message_tdest           : in std_logic_vector(0 downto 0);
      input_message_tuser           : in std_logic_vector(0 downto 0);
      input_message_tready          : out std_logic;

      --dspclk domain
      output_message_tvalid         : out std_logic;
      output_message_tdata          : out std_logic_vector(383 downto 0);
      output_message_tstrb          : out std_logic_vector(47 downto 0);
      output_message_tkeep          : out std_logic_vector(47 downto 0);
      --output_message_tstart         : out std_logic;
      output_message_tlast          : out std_logic;
      output_message_tid            : out std_logic_vector(0 downto 0);
      output_message_tdest          : out std_logic_vector(0 downto 0);
      output_message_tuser          : out std_logic_vector(0 downto 0);
      output_message_tready         : in std_logic


  );
end entity dbe_subband_generator_overlap_buffer_cocotb_1_0;

architecture dbe_subband_generator_overlap_buffer_cocotb_1_0_arch of dbe_subband_generator_overlap_buffer_cocotb_1_0 is

signal dsp_clk    : std_logic;
signal dsp625_clk : std_logic;
signal dsp_reset625 : std_logic;
signal aximm_clk  : std_logic;
signal test_done  : std_logic := '0';  -- @suppress "Signal test_done is never written"

signal input_message_tstart     : std_logic := '1';
signal input_message_tready_int : std_logic;
signal out_tstart : std_logic; -- @suppress "Signal out_tstart is never read"
signal input_message_tvalid_dc  : std_logic;
signal input_message_tlast_dc   : std_logic;
signal input_message_tdata_dc   : std_logic_vector(383 downto 0);
signal input_message_tdest_dc   : std_logic_vector(0 downto 0);
signal input_message_tid_dc     : std_logic_vector(0 downto 0);
signal input_message_tkeep_dc   : std_logic_vector(47 downto 0);
signal input_message_tstrb_dc   : std_logic_vector(47 downto 0);
signal input_message_tuser_dc   : std_logic_vector(0 downto 0);
signal conf_packet_size_dc      : std_logic_vector(g_circular_buffer_depth_log2-1 downto 0);
signal conf_packet_samples_acked_dc : std_logic_vector(g_circular_buffer_depth_log2-1 downto 0);
signal conf_first_packet_sample_num_dc : std_logic_vector(59 downto 0);
signal conf_new_config_dc       : std_logic;
signal conf_fft_scale_sched_dc  : std_logic_vector(31 downto 0);
begin
  dsp_clk_gen : process
  begin
    dsp_clk <= '0';
    wait for 937.5 ps;  --533.333 MHz clock 
    dsp_clk <= '1';
    wait for 937.5 ps;
    if test_done='1' then
      wait;
    end if;
  end process dsp_clk_gen;

  dsp625_clk_gen : process
  begin
    dsp625_clk <= '0';
    wait for 633.3333 ps;  --600MHz clock 
    dsp625_clk <= '1';
    wait for 633.3333 ps;
    if test_done='1' then
      wait;
    end if;
  end process dsp625_clk_gen;


  aximm_clk_gen : process
  begin
    aximm_clk <= '0';
    wait for 5 ns;
    aximm_clk <= '1';
    wait for 5 ns;
    if test_done='1' then
      wait;
    end if;
  end process aximm_clk_gen;

  input_message_tready    <= input_message_tready_int after 0.1 ps;
  input_message_tvalid_dc <= input_message_tvalid  after 0.1 ps;
  input_message_tlast_dc  <= input_message_tlast after 0.1 ps;
  input_message_tdata_dc  <= input_message_tdata  after 0.1 ps;
  input_message_tdest_dc  <= input_message_tdest after 0.1 ps;
  input_message_tid_dc    <= input_message_tid after 0.1 ps;
  input_message_tkeep_dc  <= input_message_tkeep after 0.1 ps;
  input_message_tstrb_dc  <= input_message_tstrb after 0.1 ps;
  input_message_tuser_dc  <= input_message_tuser after 0.1 ps;
  inp_message_start_gen : process (dsp_clk)
  begin
    if rising_edge(dsp_clk) then
      if input_message_tvalid_dc='1' and input_message_tready_int='1' then
        input_message_tstart <= '0';
        if input_message_tlast_dc='1' then
          input_message_tstart <= '1';
        end if;
      end if;
    end if;
  end process inp_message_start_gen;

dsp_reset625_proc : process (dsp625_clk, dsp_reset)
begin
  if dsp_reset='1' then
    dsp_reset625 <= '1';
  elsif dsp625_clk'event and dsp625_clk='1' then
    dsp_reset625 <= '0';
  end if;
end process dsp_reset625_proc;
conf_packet_size_dc             <= conf_packet_size after 0.1 ps;
conf_packet_samples_acked_dc    <= conf_packet_samples_acked after 0.1 ps;
conf_first_packet_sample_num_dc <= conf_first_packet_sample_num after 0.1 ps;
conf_new_config_dc              <= conf_new_config after 0.1 ps;
conf_fft_scale_sched_dc         <= conf_fft_scale_sched after 0.1 ps;
sb_inp_buffer : entity work.dbe_subband_generator_overlap_buffer_1_0
  generic map(
    g_check_headers                     => True,
    g_samples_wide                      => 16,
    g_bits_per_sample                   => 12,
    g_out_buffsize                      => g_out_buffsize,
    g_circular_buffer_depth_log2        => g_circular_buffer_depth_log2
  )
  port map(
    i_dsp625_clk                        => dsp625_clk,
    i_dsp625_reset                      => dsp_reset625,
    i_inputmessage_axis.tvalid          => input_message_tvalid_dc,
    i_inputmessage_axis.tdata           => input_message_tdata_dc,
    i_inputmessage_axis.tdest           => input_message_tdest_dc,
    i_inputmessage_axis.tid             => input_message_tid_dc,
    i_inputmessage_axis.tkeep           => input_message_tkeep_dc,
    i_inputmessage_axis.tlast           => input_message_tlast_dc,
    i_inputmessage_axis.tstart          => input_message_tstart,
    i_inputmessage_axis.tstrb           => input_message_tstrb_dc,
    i_inputmessage_axis.tuser           => input_message_tuser_dc,
    o_inputmessage_axis_tready.tready   => input_message_tready_int,
    i_packet_size                       => unsigned(conf_packet_size_dc),
    i_packet_samples_acked              => unsigned(conf_packet_samples_acked_dc),
    i_first_packet_sample_num           => unsigned(conf_first_packet_sample_num_dc),
    --i_last_packet_sample_num            => unsigned(conf_last_packet_sample_num),
    i_new_config                        => conf_new_config_dc,
    o_stream_write_error                => error(0),
    o_of_error                          => error(5 downto 1),
    o_cmd_fifo_err                      => error(7 downto 6),
    o_header_error                      => error(8),
    o_outmessage_axis.tvalid            => output_message_tvalid,
    o_outmessage_axis.tdata             => output_message_tdata,
    o_outmessage_axis.tdest             => output_message_tdest,
    o_outmessage_axis.tid               => output_message_tid,
    o_outmessage_axis.tkeep             => output_message_tkeep,
    o_outmessage_axis.tlast             => output_message_tlast,
    o_outmessage_axis.tstart            => out_tstart,
    o_outmessage_axis.tstrb             => output_message_tstrb,
    o_outmessage_axis.tuser             => output_message_tuser,
    i_outmessage_axis_tready.tready     => output_message_tready,

    i_aximm_clock                       => aximm_clk,
    i_aximm_reset                       => dsp_reset,
    i_scale_schedule                    => conf_fft_scale_sched_dc(15 downto 0),
    o_buffer_error                      => open,
    i_dsp550_clk                        => dsp_clk,
    i_dsp550_reset                      => dsp_reset
  );










end architecture dbe_subband_generator_overlap_buffer_cocotb_1_0_arch;

