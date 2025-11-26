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
use siriushdl.dbe_subband_generator_config_ram_cheby_1_0_consts_pkg.all;

--------------------------------------------------------------------------------
package dbe_subband_generator_pkg_1_0 is
  --Data Packet Header Constants
  -- Data Headers are assumed to be in this format:
  
  -- 381:380 - PostIfftDecimation 0 = none (/1), 1= divide by 2, 2= not supported, 3= divide by 4
  -- 379:362 - FinalGain(17 downto 00)   - SW size 32 
  -- 361:346 - SubbandOverlap(15 downto 0) - SW size 16
  -- 345:330 - SubbandCenterIdx(15 downto 0) - SW size 16
  -- 329:322 - NCODither(7 downto 0) - Sw Size 8  (+ lsbs of phase/freq) = 16
  -- 321:286 - NCOPhase(35 downto 0) - SW size 32 (MSW) + 4 (in dither)
  -- 285:250 - NCOFreq(35 downto 0)  - SW Size 32 (MSW) + 4 (in dither)
  -- 249:232 - PostIFFTGain(17 downto 0)  - SW size 32
  -- 231:216 - IFFTMode/IFFTScaleSchedule(9 downto 0)
  -- 215:208 - Ethernet Quantize Bits, actual number of bits to output from quantizer
  -- 207:192 - FFTScaleSchedule(15 downto 0)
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
                     -- Bits 11 downto 00 are replaced by the subband generator scheduler block!
  constant c_dbe_subg_header_width            : integer := 382;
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
  constant c_dbe_subg_hdr_fft_scale_sched_msb : integer := 207;
  constant c_dbe_subg_hdr_ethquantize_lsb     : integer := 208;
  constant c_dbe_subg_hdr_ethquantize_msb     : integer := 215;  
  constant c_dbe_subg_hdr_ifft_scale_sched_lsb: integer := 216;
  constant c_dbe_subg_hdr_ifft_scale_sched_msb: integer := 227;
  constant c_dbe_subg_hdr_ifft_size_lsb       : integer := 228;
  constant c_dbe_subg_hdr_ifft_size_msb       : integer := 231;
  constant c_dbe_subg_hdr_postifft_gain_lsb   : integer := 232;
  constant c_dbe_subg_hdr_postifft_gain_msb   : integer := 249;
  constant c_dbe_subg_hdr_nco_freq_lsb        : integer := 250;
  constant c_dbe_subg_hdr_nco_freq_msb        : integer := 285;
  constant c_dbe_subg_hdr_nco_phase_lsb       : integer := 286;
  constant c_dbe_subg_hdr_nco_phase_msb       : integer := 321;
  constant c_dbe_subg_hdr_nco_dither_lsb      : integer := 322;
  constant c_dbe_subg_hdr_nco_dither_msb      : integer := 329;
  constant c_dbe_subg_hdr_subband_center_lsb  : integer := 330;
  constant c_dbe_subg_hdr_subband_center_msb  : integer := 345;
  constant c_dbe_subg_hdr_subband_overlap_lsb : integer := 346;
  constant c_dbe_subg_hdr_subband_overlap_msb : integer := 361;
  constant c_dbe_subg_hdr_final_gain_lsb      : integer := 362;
  constant c_dbe_subg_hdr_final_gain_msb      : integer := 379;
  constant c_dbe_subg_hdr_postifftdec_lsb     : integer := 380;
  constant c_dbe_subg_hdr_postifftdec_msb     : integer := 381;


-- The Trailer word passes Math Overflow and Fifo Overflow information downstream
  constant c_dbe_subg_footer_width            : integer := 8;
  constant c_dbe_subg_ftr_fft_mathoverflow    : integer := 0;  --BIT0 = MathOverflow, BIT1=SampleLoss
  constant c_dbe_subg_ftr_fft_sampleloss      : integer := 1;
  constant c_dbe_subg_ftr_ifft_mathoverflow   : integer := 2;  --BIT0 = MathOverflow, BIT1=SampleLoss
  constant c_dbe_subg_ftr_ifft_sampleloss     : integer := 3;
  constant c_dbe_subg_ftr_chfilt_mathoverflow : integer := 4;
  constant c_dbe_subg_ftr_chfilt_sampleloss   : integer := 5;
  constant c_dbe_subg_post_nco_mathoverflow   : integer := 6;
  constant c_dbe_subg_post_nco_sampleloss     : integer := 7;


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
    fft_scale_schedule  : std_logic_vector(15 downto 0);
    ifft_scale_schedule : std_logic_vector(11 downto 0);
    ifft_size           : unsigned(3 downto 0);
    post_ifft_gain      : unsigned(17 downto 0);
    nco_freq            : signed(35 downto 0);
    nco_phase           : signed(35 downto 0);
    nco_dither          : unsigned(7 downto 0);
    subband_center_idx  : unsigned(15 downto 0);
    subband_overlap     : unsigned(15 downto 0);
    FinalGain           : unsigned(17 downto 0);
    postifft_dec        : unsigned(1 downto 0);
    ethquantize         : unsigned(7 downto 0);
  end record t_dbe_subg_hdr;

  function slv_to_subg_hdr(datain : std_logic_vector(c_dbe_subg_header_width-1 downto 0)) return t_dbe_subg_hdr;
  function subg_hdr_to_slv(subg_hdr : t_dbe_subg_hdr) return std_logic_vector;

  

-- The Subband Config RAM is written as 32-bit values from software as defined in dbe_subband_generator_cheby_1_0_consts_pkg (and the underlying dbe_subband_generator_config_ram_1_0.cheby)
-- But we read it as 256 bit words.  So these constants convert the indexes using the cheby values
constant c_dbe_subg_config_width                    : integer := 256;
constant c_dbe_subg_config_streamnum_lsb            : integer := c_ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_STREAMNUMBER*8 +c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_STREAMNUMBER_OFFSET;
constant c_dbe_subg_config_streamnum_msb            : integer := c_dbe_subg_config_streamnum_lsb + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_STREAMNUMBER_WIDTH -1;
constant c_dbe_subg_config_ifft_scale_sched_lsb     : integer := c_ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_IFFT_SCALE_SCHEDULE*8+c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_IFFT_SCALE_SCHEDULE_OFFSET;
constant c_dbe_subg_config_ifft_scale_sched_msb     : integer := c_dbe_subg_config_ifft_scale_sched_lsb + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_IFFT_SCALE_SCHEDULE_WIDTH -1;
constant c_dbe_subg_config_ifft_size_lsb            : integer := c_ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_IFFTSIZE*8 + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_IFFTSIZE_OFFSET;
constant c_dbe_subg_config_ifft_size_msb            : integer := c_dbe_subg_config_ifft_size_lsb + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_IFFTSIZE_WIDTH-1;
constant c_dbe_subg_config_postifft_dec_lsb         : integer := c_ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_POSTIFFTDECIMATIONS*8 + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_POSTIFFTDECIMATIONS_OFFSET;
constant c_dbe_subg_config_postifft_dec_msb         : integer := c_dbe_subg_config_postifft_dec_lsb + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_POSTIFFTDECIMATIONS_WIDTH -1;
constant c_dbe_subg_config_enable                   : integer := c_ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_SUBBANDENABLE*0 + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDMODECONFIG_SUBBANDENABLE_OFFSET;
constant c_dbe_subg_config_postifftgain_lsb         : integer := c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_POSTIFFTGAIN_ADDR*8;
constant c_dbe_subg_config_postifftgain_width       : integer := 18; -- Cheby doesn't know the true width
constant c_dbe_subg_config_postifftgain_msb         : integer := c_dbe_subg_config_postifftgain_lsb + c_dbe_subg_config_postifftgain_width -1;
constant c_dbe_subg_config_ncofreq_width            : integer := 36;
constant c_dbe_subg_config_ncofreqmsw_lsb           : integer := c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOFREQ_ADDR*8;
constant c_dbe_subg_config_ncofreqmsw_msb           : integer := c_dbe_subg_config_ncofreqmsw_lsb+31;
constant c_dbe_subg_config_ncofreqlsw_lsb           : integer := c_ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCOFREQLSB*8 + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCOFREQLSB_OFFSET;
constant c_dbe_subg_config_ncofreqlsw_msb           : integer := c_dbe_subg_config_ncofreqlsw_lsb+c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCOFREQLSB_WIDTH-1;
constant c_dbe_subg_config_ncophasemsw_lsb          : integer := c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOPHASE_ADDR*8;
constant c_dbe_subg_config_ncophasemsw_msb          : integer := c_dbe_subg_config_ncophasemsw_lsb+31;
constant c_dbe_subg_config_ncophaselsw_lsb          : integer := c_ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCOPHASELSB*8 + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCOPHASELSB_OFFSET;
constant c_dbe_subg_config_ncophaselsw_msb          : integer := c_dbe_subg_config_ncophaselsw_lsb+c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCOPHASELSB_WIDTH-1;

constant c_dbe_subg_config_ncodither_lsb            : integer := c_ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCODITHER*8+c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCODITHER_OFFSET;
constant c_dbe_subg_config_ncodither_msb            : integer := c_dbe_subg_config_ncodither_lsb + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_NCOCONTROL_NCODITHER_WIDTH-1;

constant c_dbe_subg_config_suboffset_lsb            : integer := c_ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDOFFSETS_SUBBANDCENTERIDX*8 + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDOFFSETS_SUBBANDCENTERIDX_OFFSET;
constant c_dbe_subg_config_suboffset_msb            : integer := c_dbe_subg_config_suboffset_lsb + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDOFFSETS_SUBBANDCENTERIDX_WIDTH -1;
constant c_dbe_subg_config_suboverlap_lsb           : integer := c_ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDOFFSETS_SUBBANDOVERLAP*8 + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDOFFSETS_SUBBANDOVERLAP_OFFSET;
constant c_dbe_subg_config_suboverlap_msb           : integer := c_dbe_subg_config_suboverlap_lsb + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_SUBBANDOFFSETS_SUBBANDOVERLAP_WIDTH -1;
constant c_dbe_subg_config_outputgain_lsb           : integer := c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_OUTPUTGAIN_ADDR*8;
constant c_dbe_subg_config_outputgain_width         : integer := 18; -- Cheby doesn't know the true width
constant c_dbe_subg_config_outputgain_msb           : integer := c_dbe_subg_config_outputgain_lsb+c_dbe_subg_config_outputgain_width-1;
constant c_dbe_subg_config_ethquantize_lsb          : integer := c_ADDR_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_ETHSETTINGS_ETHQUANTIZE*8;
constant c_dbe_subg_config_ethquantize_msb          : integer := c_dbe_subg_config_ethquantize_lsb + c_DBE_SUBBAND_GENERATOR_CONFIG_RAM_SUBBANDCONFIGRAMDESC_0_ETHSETTINGS_ETHQUANTIZE_WIDTH-1;



type t_dbe_subg_config is record
  stream_number       : unsigned((c_dbe_subg_config_streamnum_msb-c_dbe_subg_config_streamnum_lsb) downto 0);
  ifft_scale_schedule : std_logic_vector((c_dbe_subg_config_ifft_scale_sched_msb-c_dbe_subg_config_ifft_scale_sched_lsb) downto 0);
  ifft_size           : unsigned((c_dbe_subg_config_ifft_size_msb-c_dbe_subg_config_ifft_size_lsb) downto 0);
  postifft_dec        : unsigned((c_dbe_subg_config_postifft_dec_msb-c_dbe_subg_config_postifft_dec_lsb) downto 0);
  subband_enable      : std_logic; 
  post_ifft_gain      : unsigned(c_dbe_subg_config_postifftgain_width-1 downto 0);
  nco_freq            : signed((32+(c_dbe_subg_config_ncofreqlsw_msb-c_dbe_subg_config_ncofreqlsw_lsb)) downto 0);
  nco_phase           : signed((32+(c_dbe_subg_config_ncophaselsw_msb-c_dbe_subg_config_ncophaselsw_lsb)) downto 0);
  nco_dither          : unsigned((c_dbe_subg_config_ncodither_msb-c_dbe_subg_config_ncodither_lsb) downto 0);
  subband_center_idx  : unsigned((c_dbe_subg_config_suboffset_msb-c_dbe_subg_config_suboffset_lsb) downto 0);
  subband_overlap     : unsigned((c_dbe_subg_config_suboverlap_msb-c_dbe_subg_config_suboverlap_lsb) downto 0);
  FinalGain           : unsigned(c_dbe_subg_config_outputgain_width-1 downto 0);
  ethquantize         : unsigned((c_dbe_subg_config_ethquantize_msb-c_dbe_subg_config_ethquantize_lsb) downto 0);
end record t_dbe_subg_config;

type t_dbe_subg_config_array is array(natural range <>)    of t_dbe_subg_config;

function slv_to_subg_cfg(datain : std_logic_vector(c_dbe_subg_config_width-1 downto 0)) return t_dbe_subg_config;
function subg_cfg_to_slv(subg_cfg : t_dbe_subg_config) return std_logic_vector;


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
    subg_hdr.ifft_size            := unsigned(datain(c_dbe_subg_hdr_ifft_size_msb downto c_dbe_subg_hdr_ifft_size_lsb));
    subg_hdr.post_ifft_gain       := unsigned(datain(c_dbe_subg_hdr_postifft_gain_msb downto c_dbe_subg_hdr_postifft_gain_lsb));
    subg_hdr.nco_freq             := signed(datain(c_dbe_subg_hdr_nco_freq_msb downto c_dbe_subg_hdr_nco_freq_lsb));
    subg_hdr.nco_phase            := signed(datain(c_dbe_subg_hdr_nco_phase_msb downto c_dbe_subg_hdr_nco_phase_lsb));
    subg_hdr.nco_dither           := unsigned(datain(c_dbe_subg_hdr_nco_dither_msb downto c_dbe_subg_hdr_nco_dither_lsb));
    subg_hdr.subband_center_idx   := unsigned(datain(c_dbe_subg_hdr_subband_center_msb downto c_dbe_subg_hdr_subband_center_lsb));
    subg_hdr.subband_overlap      := unsigned(datain(c_dbe_subg_hdr_subband_overlap_msb downto c_dbe_subg_hdr_subband_overlap_lsb));
    subg_hdr.FinalGain            := unsigned(datain(c_dbe_subg_hdr_final_gain_msb downto c_dbe_subg_hdr_final_gain_lsb));
    subg_hdr.postifft_dec         := unsigned(datain(c_dbe_subg_hdr_postifftdec_msb downto c_dbe_subg_hdr_postifftdec_lsb));
    subg_hdr.ethquantize          := unsigned(datain(c_dbe_subg_hdr_ethquantize_msb downto c_dbe_subg_hdr_ethquantize_lsb));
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
      data(c_dbe_subg_hdr_ifft_size_msb downto c_dbe_subg_hdr_ifft_size_lsb)              := std_logic_vector(subg_hdr.ifft_size);
      data(c_dbe_subg_hdr_postifft_gain_msb downto c_dbe_subg_hdr_postifft_gain_lsb)      := std_logic_vector(subg_hdr.post_ifft_gain);
      data(c_dbe_subg_hdr_nco_freq_msb downto c_dbe_subg_hdr_nco_freq_lsb)                := std_logic_vector(subg_hdr.nco_freq);
      data(c_dbe_subg_hdr_nco_phase_msb downto c_dbe_subg_hdr_nco_phase_lsb)              := std_logic_vector(subg_hdr.nco_phase);
      data(c_dbe_subg_hdr_nco_dither_msb downto c_dbe_subg_hdr_nco_dither_lsb)            := std_logic_vector(subg_hdr.nco_dither);
      data(c_dbe_subg_hdr_subband_center_msb downto c_dbe_subg_hdr_subband_center_lsb)    := std_logic_vector(subg_hdr.subband_center_idx);
      data(c_dbe_subg_hdr_subband_overlap_msb downto c_dbe_subg_hdr_subband_overlap_lsb)  := std_logic_vector(subg_hdr.subband_overlap);
      data(c_dbe_subg_hdr_final_gain_msb downto c_dbe_subg_hdr_final_gain_lsb)            := std_logic_vector(subg_hdr.FinalGain);
      data(c_dbe_subg_hdr_postifftdec_msb downto c_dbe_subg_hdr_postifftdec_lsb)          := std_logic_vector(subg_hdr.postifft_dec);
      data(c_dbe_subg_hdr_ethquantize_msb downto c_dbe_subg_hdr_ethquantize_lsb)          := std_logic_vector(subg_hdr.ethquantize);
      return data;
    end function subg_hdr_to_slv;


  function slv_to_subg_cfg(datain : std_logic_vector(c_dbe_subg_config_width-1 downto 0)) return t_dbe_subg_config is
    variable subg_cfg               : t_dbe_subg_config;
    begin
      subg_cfg.stream_number       := unsigned(datain(c_dbe_subg_config_streamnum_msb downto c_dbe_subg_config_streamnum_lsb));
      subg_cfg.ifft_scale_schedule := datain(c_dbe_subg_config_ifft_scale_sched_msb downto c_dbe_subg_config_ifft_scale_sched_lsb);
      subg_cfg.ifft_size           := unsigned(datain(c_dbe_subg_config_ifft_size_msb downto c_dbe_subg_config_ifft_size_lsb));
      subg_cfg.postifft_dec        := unsigned(datain(c_dbe_subg_config_postifft_dec_msb downto c_dbe_subg_config_postifft_dec_lsb));
      subg_cfg.subband_enable      := datain(c_dbe_subg_config_enable);
      subg_cfg.post_ifft_gain      := unsigned(datain(c_dbe_subg_config_postifftgain_msb downto c_dbe_subg_config_postifftgain_lsb));
      subg_cfg.nco_freq            := signed(datain(c_dbe_subg_config_ncofreqmsw_msb downto c_dbe_subg_config_ncofreqmsw_lsb)) & signed(datain(c_dbe_subg_config_ncofreqlsw_msb downto c_dbe_subg_config_ncofreqlsw_lsb));
      subg_cfg.nco_phase           := signed(datain(c_dbe_subg_config_ncophasemsw_msb downto c_dbe_subg_config_ncophasemsw_lsb)) & signed(datain(c_dbe_subg_config_ncophaselsw_msb downto c_dbe_subg_config_ncophaselsw_lsb));
      subg_cfg.nco_dither          := unsigned(datain(c_dbe_subg_config_ncodither_msb downto c_dbe_subg_config_ncodither_lsb));
      subg_cfg.subband_center_idx  := unsigned(datain(c_dbe_subg_config_suboffset_msb downto c_dbe_subg_config_suboffset_lsb));
      subg_cfg.subband_overlap     := unsigned(datain(c_dbe_subg_config_suboverlap_msb downto c_dbe_subg_config_suboverlap_lsb));
      subg_cfg.FinalGain           := unsigned(datain(c_dbe_subg_config_outputgain_msb downto c_dbe_subg_config_outputgain_lsb));
      subg_cfg.ethquantize         := unsigned(datain(c_dbe_subg_config_ethquantize_msb downto c_dbe_subg_config_ethquantize_lsb));
      return subg_cfg;
    end function slv_to_subg_cfg;

  function subg_cfg_to_slv(subg_cfg : t_dbe_subg_config) return std_logic_vector is
    variable data                   : std_logic_vector(c_dbe_subg_config_width-1 downto 0);
    begin
      data                                                                                            := (others => '0');
      data(c_dbe_subg_config_streamnum_msb downto c_dbe_subg_config_streamnum_lsb)                    := std_logic_vector(subg_cfg.stream_number);
      data(c_dbe_subg_config_ifft_scale_sched_msb downto c_dbe_subg_config_ifft_scale_sched_lsb)      := std_logic_vector(subg_cfg.ifft_scale_schedule);
      data(c_dbe_subg_config_ifft_size_msb downto c_dbe_subg_config_ifft_size_lsb)                    := std_logic_vector(subg_cfg.ifft_size);
      data(c_dbe_subg_config_postifft_dec_msb downto c_dbe_subg_config_postifft_dec_lsb)              := std_logic_vector(subg_cfg.postifft_dec);
      data(c_dbe_subg_config_enable)                                                                  := subg_cfg.subband_enable;
      data(c_dbe_subg_config_postifftgain_msb downto c_dbe_subg_config_postifftgain_lsb)              := std_logic_vector(subg_cfg.post_ifft_gain);
      data(c_dbe_subg_config_ncofreqmsw_msb downto c_dbe_subg_config_ncofreqmsw_lsb)                  := std_logic_vector(subg_cfg.nco_freq((32+(c_dbe_subg_config_ncofreqlsw_msb-c_dbe_subg_config_ncofreqlsw_lsb)) downto (c_dbe_subg_config_ncofreqlsw_msb-c_dbe_subg_config_ncofreqlsw_lsb+1)));
      data(c_dbe_subg_config_ncofreqlsw_msb downto c_dbe_subg_config_ncofreqlsw_lsb)                  := std_logic_vector(subg_cfg.nco_freq((c_dbe_subg_config_ncofreqlsw_msb-c_dbe_subg_config_ncofreqlsw_lsb) downto 0));
      data(c_dbe_subg_config_ncophasemsw_msb downto c_dbe_subg_config_ncophasemsw_lsb)                := std_logic_vector(subg_cfg.nco_phase((32+(c_dbe_subg_config_ncophaselsw_msb-c_dbe_subg_config_ncophaselsw_lsb)) downto (c_dbe_subg_config_ncophaselsw_msb-c_dbe_subg_config_ncophaselsw_lsb+1)));
      data(c_dbe_subg_config_ncophaselsw_msb downto c_dbe_subg_config_ncophaselsw_lsb)                := std_logic_vector(subg_cfg.nco_phase((c_dbe_subg_config_ncophaselsw_msb-c_dbe_subg_config_ncophaselsw_lsb) downto 0));
      data(c_dbe_subg_config_ncodither_msb downto c_dbe_subg_config_ncodither_lsb)                    := std_logic_vector(subg_cfg.nco_dither);
      data(c_dbe_subg_config_suboffset_msb downto c_dbe_subg_config_suboffset_lsb)                    := std_logic_vector(subg_cfg.subband_center_idx);
      data(c_dbe_subg_config_suboverlap_msb downto c_dbe_subg_config_suboverlap_lsb)                  := std_logic_vector(subg_cfg.subband_overlap);
      data(c_dbe_subg_config_outputgain_msb downto c_dbe_subg_config_outputgain_lsb)                  := std_logic_vector(subg_cfg.FinalGain);
      data(c_dbe_subg_config_ethquantize_msb downto c_dbe_subg_config_ethquantize_lsb)                := std_logic_vector(subg_cfg.ethquantize);
      return data;
    end function subg_cfg_to_slv;
end package body dbe_subband_generator_pkg_1_0;


