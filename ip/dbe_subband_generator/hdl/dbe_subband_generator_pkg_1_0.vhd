--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_generator_pkg_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: Dec 30, 2024
-- Description: Constants for the DBE Subband Generator 

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library cern_general_cores;
use cern_general_cores.gencores_pkg;
use cern_general_cores.genram_pkg;
use cern_general_cores.memory_loader_pkg;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

--------------------------------------------------------------------------------
package dbe_subband_generator_pkg_1_0 is
  --Data Packet Header Constants
  -- Data Headers are assumed to be in this format:
  -- 215:192 - FFTScaleSchdule
  -- 191     - channel change_flag '0' when channel is changing '1' when channel is stable inpacket.
  -- 190     - jesd_link_valid  ('1' when jesd link is valid for all cells in packet)
  -- 189:160 - Samples / Packet
  -- 159:152 - Transciver ID1 (Q) 0xFF when not used
  -- 151:144 - FPGA channel number of starting cell in packet1(Q) 0xFF when not used
  -- 143:136 - Transciver ID0 (I)
  -- 135:128 - FPGA channel number of starting cell in packet0(I)
  -- 127:64  - Sample Count of starting cell
  -- 63:32   - SW Provided Epoch Second
  -- 31:00   - StreamNumber of the first data sample in packet (could be changing mid packet bit channel_change_n is '0')
  constant c_dbe_subg_header_width            : integer := 232;
  constant c_dbe_subg_hdr_stream_number_lsb   : integer := 0;
  constant c_dbe_subg_hdr_stream_number_msb   : integer := 31;
  constant c_dbe_subg_hdr_epoch_lsb           : integer := 32;
  constant c_dbe_subg_hdr_epoch_msb           : integer := 63;
  constant c_dbe_subg_hdr_sampnum_lsb         : integer := 64;
  constant c_dbe_subg_hdr_sampnum_msb         : integer := 127;
  constant c_dbe_subg_hdr_fpga_chn_num_0_lsb  : integer := 128;
  constant c_dbe_subg_hdr_fpga_chn_num_0_msb  : integer := 135;
  constant c_dbe_subg_hdr_txcvr_0_lsb         : integer := 136;
  constant c_dbe_subg_hdr_txcvr_0_msb         : integer := 143;
  constant c_dbe_subg_hdr_fpga_chn_num_1_lsb  : integer := 144;
  constant c_dbe_subg_hdr_fpga_chn_num_1_msb  : integer := 151;
  constant c_dbe_subg_hdr_txcvr_1_lsb         : integer := 152;
  constant c_dbe_subg_hdr_txcvr_1_msb         : integer := 159;
  constant c_dbe_subg_hdr_samp_per_pckt_lsb   : integer := 160;
  constant c_dbe_subg_hdr_samp_per_pckt_msb   : integer := 189;
  constant c_dbe_subg_hdr_jesd_link_valid     : integer := 190;
  constant c_dbe_subg_hdr_channel_change_flag : integer := 191;
  constant c_dbe_subg_hdr_fft_scale_sched_lsb : integer := 192;
  constant c_dbe_subg_hdr_fft_scale_sched_msb : integer := 215;
  constant c_dbe_subg_hdr_ifft_scale_sched_lsb: integer := 216;
  constant c_dbe_subg_hdr_ifft_scale_sched_msb: integer := 231;

  type t_dbe_subg_hdr is record
    stream_number       : unsigned((c_dbe_subg_hdr_stream_number_msb-c_dbe_subg_hdr_stream_number_lsb) downto 0);
    epoch               : unsigned((c_dbe_subg_hdr_epoch_msb-c_dbe_subg_hdr_epoch_lsb) downto 0);  
    sample_number       : unsigned((c_dbe_subg_hdr_sampnum_msb-c_dbe_subg_hdr_sampnum_lsb) downto 0);
    fpga_chn0           : unsigned((c_dbe_subg_hdr_fpga_chn_num_0_msb-c_dbe_subg_hdr_fpga_chn_num_0_lsb) downto 0);
    txcvr_id0           : unsigned((c_dbe_subg_hdr_txcvr_0_msb-c_dbe_subg_hdr_txcvr_0_lsb) downto 0);
    fpga_chn1           : unsigned((c_dbe_subg_hdr_fpga_chn_num_1_msb-c_dbe_subg_hdr_fpga_chn_num_1_lsb) downto 0);
    txcvr_id1           : unsigned((c_dbe_subg_hdr_txcvr_1_msb-c_dbe_subg_hdr_txcvr_1_lsb) downto 0);
    samp_per_pckt       : unsigned((c_dbe_subg_hdr_samp_per_pckt_msb-c_dbe_subg_hdr_samp_per_pckt_lsb) downto 0);
    jesd_link_valid     : std_logic;
    channel_change_flag : std_logic;
    fft_scale_schedule  : std_logic_vector(23 downto 0);
    ifft_scale_schedule : std_logic_vector(15 downto 0);

  end record t_dbe_subg_hdr;

  function slv_to_subg_hdr(datain : std_logic_vector(c_dbe_subg_header_width-1 downto 0)) return t_dbe_subg_hdr;
  function subg_hdr_to_slv(subg_hdr : t_dbe_subg_hdr) return std_logic_vector;
      
end package dbe_subband_generator_pkg_1_0;

package body dbe_subband_generator_pkg_1_0 is
  function slv_to_subg_hdr(datain : std_logic_vector(c_dbe_subg_header_width-1 downto 0)) return t_dbe_subg_hdr is
  variable subg_hdr               : t_dbe_subg_hdr;
  begin
    subg_hdr.stream_number        := unsigned(datain(c_dbe_subg_hdr_stream_number_msb downto c_dbe_subg_hdr_stream_number_lsb));
    subg_hdr.epoch                := unsigned(datain(c_dbe_subg_hdr_epoch_msb downto c_dbe_subg_hdr_epoch_lsb));
    subg_hdr.sample_number        := unsigned(datain(c_dbe_subg_hdr_sampnum_msb downto c_dbe_subg_hdr_sampnum_lsb));
    subg_hdr.fpga_chn0            := unsigned(datain(c_dbe_subg_hdr_fpga_chn_num_0_msb downto c_dbe_subg_hdr_fpga_chn_num_0_lsb));
    subg_hdr.txcvr_id0            := unsigned(datain(c_dbe_subg_hdr_txcvr_0_msb downto c_dbe_subg_hdr_txcvr_0_lsb));
    subg_hdr.fpga_chn1            := unsigned(datain(c_dbe_subg_hdr_fpga_chn_num_1_msb downto c_dbe_subg_hdr_fpga_chn_num_1_lsb));
    subg_hdr.txcvr_id1            := unsigned(datain(c_dbe_subg_hdr_txcvr_1_msb downto c_dbe_subg_hdr_txcvr_1_lsb));
    subg_hdr.samp_per_pckt        := unsigned(datain(c_dbe_subg_hdr_samp_per_pckt_msb downto c_dbe_subg_hdr_samp_per_pckt_lsb));
    subg_hdr.jesd_link_valid      := datain(c_dbe_subg_hdr_jesd_link_valid);
    subg_hdr.channel_change_flag  := datain(c_dbe_subg_hdr_channel_change_flag);
    subg_hdr.fft_scale_schedule   := datain(c_dbe_subg_hdr_fft_scale_sched_msb downto c_dbe_subg_hdr_fft_scale_sched_lsb);
    subg_hdr.ifft_scale_schedule  := datain(c_dbe_subg_hdr_ifft_scale_sched_msb downto c_dbe_subg_hdr_ifft_scale_sched_lsb);
    return subg_hdr;
  end function slv_to_subg_hdr;
  function subg_hdr_to_slv(subg_hdr : t_dbe_subg_hdr) return std_logic_vector is
    variable data                   : std_logic_vector(c_dbe_subg_header_width-1 downto 0);
    begin
      data(c_dbe_subg_hdr_stream_number_msb downto c_dbe_subg_hdr_stream_number_lsb)      := std_logic_vector(subg_hdr.stream_number);
      data(c_dbe_subg_hdr_epoch_msb downto c_dbe_subg_hdr_epoch_lsb)                      := std_logic_vector(subg_hdr.epoch);
      data(c_dbe_subg_hdr_sampnum_msb downto c_dbe_subg_hdr_sampnum_lsb)                  := std_logic_vector(subg_hdr.sample_number);

      data(c_dbe_subg_hdr_fpga_chn_num_0_msb downto c_dbe_subg_hdr_fpga_chn_num_0_lsb)    := std_logic_vector(subg_hdr.fpga_chn0);
      data(c_dbe_subg_hdr_txcvr_0_msb downto c_dbe_subg_hdr_txcvr_0_lsb)                  := std_logic_vector(subg_hdr.txcvr_id0);
      data(c_dbe_subg_hdr_fpga_chn_num_1_msb downto c_dbe_subg_hdr_fpga_chn_num_1_lsb)    := std_logic_vector(subg_hdr.fpga_chn1);
      data(c_dbe_subg_hdr_txcvr_1_msb downto c_dbe_subg_hdr_txcvr_1_lsb)                  := std_logic_vector(subg_hdr.txcvr_id1);
      data(c_dbe_subg_hdr_samp_per_pckt_msb downto c_dbe_subg_hdr_samp_per_pckt_lsb)      := std_logic_vector(subg_hdr.samp_per_pckt);
      data(c_dbe_subg_hdr_jesd_link_valid)                                                := subg_hdr.jesd_link_valid;
      data(c_dbe_subg_hdr_channel_change_flag)                                            := subg_hdr.channel_change_flag;
      data(c_dbe_subg_hdr_fft_scale_sched_msb downto c_dbe_subg_hdr_fft_scale_sched_lsb)  := subg_hdr.fft_scale_schedule;
      data(c_dbe_subg_hdr_ifft_scale_sched_msb downto c_dbe_subg_hdr_ifft_scale_sched_lsb):= subg_hdr.ifft_scale_schedule;
      return data;
    end function subg_hdr_to_slv;
end package body dbe_subband_generator_pkg_1_0;


