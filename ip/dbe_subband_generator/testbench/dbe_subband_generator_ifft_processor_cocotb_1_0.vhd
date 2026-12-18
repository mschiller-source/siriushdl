--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_generator_ifft_processor_cocotb_1_0
-- Created by: Matthew Schiller
-- Created on: Feb 13, 2025
-- Description: Wraps the IFFT Processor for CocoTB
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
use siriushdl.pkg_sirius_avl_def.all;
use siriushdl.dbe_subband_generator_cheby_1_0_consts_pkg.all;
use siriushdl.math_fft_pkg_1_0.all;
use siriushdl.pkg_testbench_def.all;
use siriushdl.math_nco_package.all;
use std.textio.all;


entity dbe_subband_generator_ifft_processor_cocotb_1_0 is
  generic(
    g_fft_size             : integer := 8192;
    g_ifft_size            : integer := 512;
    g_lut_depth_log        : natural := 12;
    g_bits_per_sample      : integer := 18;
    g_get_twiddle_files    : boolean := true;
    -- Directory for the twiddle tables this testbench writes and the Python model reads. run.py sets it to a
    -- directory in the VUnit output path; all tests of a run share the tables.
    g_twiddle_file_dir    : string := "."
  );
  port(

      i_phase_addr                  : in  std_logic_vector(g_lut_depth_log+2-1 downto 0);
      o_sine_rom                    : out std_logic_vector(g_bits_per_sample-1 downto 0);
      o_cosine_rom                  : out std_logic_vector(g_bits_per_sample-1 downto 0);


      aximm_reset          : in std_logic;
      aximm_awvalid        : in    std_logic;
      aximm_awready        : out   std_logic;
      aximm_awaddr         : in    std_logic_vector(13 downto 0);
      aximm_awprot         : in    std_logic_vector(2 downto 0);
      aximm_wvalid         : in    std_logic;
      aximm_wready         : out   std_logic;
      aximm_wdata          : in    std_logic_vector(31 downto 0);
      aximm_wstrb          : in    std_logic_vector(3 downto 0);
      aximm_bvalid         : out   std_logic;
      aximm_bready         : in    std_logic;
      aximm_bresp          : out   std_logic_vector(1 downto 0);
      aximm_arvalid        : in    std_logic;
      aximm_arready        : out   std_logic;
      aximm_araddr         : in    std_logic_vector(13 downto 0);
      aximm_arprot         : in    std_logic_vector(2 downto 0);
      aximm_rvalid         : out   std_logic;
      aximm_rready         : in    std_logic;
      aximm_rdata          : out   std_logic_vector(31 downto 0);
      aximm_rresp          : out   std_logic_vector(1 downto 0);

      --dspclk domain
      input_message_tvalid          : in std_logic;
      input_message_tdata           : in std_logic_vector(575 downto 0);
      input_message_tstrb           : in std_logic_vector(71 downto 0);
      input_message_tkeep           : in std_logic_vector(71 downto 0);
      --input_message_tstart          : in std_logic; generated internally
      input_message_tlast           : in std_logic;
      input_message_tid             : in std_logic_vector(0 downto 0);
      input_message_tdest           : in std_logic_vector(0 downto 0);
      input_message_tuser           : in std_logic_vector(0 downto 0);
      input_message_tready          : out std_logic;

      --dspclk domain
      output_message_tvalid         : out std_logic;
      output_message_tdata          : out std_logic_vector(575 downto 0);
      output_message_tstrb          : out std_logic_vector(71 downto 0);
      output_message_tkeep          : out std_logic_vector(71 downto 0);
      --output_message_tstart         : out std_logic;
      output_message_tlast          : out std_logic;
      output_message_tid            : out std_logic_vector(0 downto 0);
      output_message_tdest          : out std_logic_vector(0 downto 0);
      output_message_tuser          : out std_logic_vector(0 downto 0);
      output_message_tready         : in std_logic

  );
end entity dbe_subband_generator_ifft_processor_cocotb_1_0;

architecture dbe_subband_generator_ifft_processor_cocotb_1_0_arch of dbe_subband_generator_ifft_processor_cocotb_1_0 is
signal dsp_clk                                : std_logic;
signal dsp_reset                              : std_logic;
signal aximm_clk                              : std_logic;
signal test_done                              : std_logic := '0';  -- @suppress "Signal test_done is never written"

signal input_message_tstart                   : std_logic := '1';
signal input_message_tready_int               : std_logic;
signal out_tstart                             : std_logic; -- @suppress "Signal out_tstart is never read"
constant c_message_data_width                 : integer := 576;
constant c_message_tstrb_length               : integer := c_message_data_width/8;


signal outmessage                             : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0)); 
signal outmessage_ready                       : t_axi_s_w_to_c;


constant c_full_sine_rom : signed_array(0 to 2**(g_lut_depth_log+2)-1)(g_bits_per_sample-1 downto 0) := gen_full_sine_rom(g_lut_depth_log+2, g_bits_per_sample);
constant c_full_cosine_rom : signed_array(0 to 2**(g_lut_depth_log+2)-1)(g_bits_per_sample-1 downto 0) := gen_full_cosine_rom(g_lut_depth_log+2, g_bits_per_sample);

signal reset_aximm_c_to_w                     : t_axi_mm_lite32_c_to_w;
signal reset_aximm_w_to_c                     : t_axi_mm_lite32_w_to_c;
signal error                                  : std_logic_vector(95 downto 0);


signal ifftproc_aximm_c_to_w            : t_array_axi_mm_lite32_c_to_w(3 downto 0);
signal ifftproc_aximm_w_to_c            : t_array_axi_mm_lite32_w_to_c(3 downto 0);


begin

  o_sine_rom <= std_logic_vector(c_full_sine_rom(to_integer(unsigned(i_phase_addr))));
  o_cosine_rom <= std_logic_vector(c_full_cosine_rom(to_integer(unsigned(i_phase_addr))));

  dsp_clk_gen : process
  begin
    dsp_clk <= '0';
    wait for 840.336 ps;  --595 clock 
    dsp_clk <= '1';
    wait for 840.336 ps;
    if test_done='1' then
      wait;
    end if;
  end process dsp_clk_gen;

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

  input_message_tready <= input_message_tready_int;
  inp_message_start_gen : process (dsp_clk)
  begin
    if rising_edge(dsp_clk) then
      if input_message_tvalid='1' and input_message_tready_int='1' then
        input_message_tstart <= '0';
        if input_message_tlast='1' then
          input_message_tstart <= '1';
        end if;
      end if;
    end if;
  end process inp_message_start_gen;


  twid_gen : if g_get_twiddle_files generate
  begin
      
    twid_genproc : process
    constant c_twiddle_width    : integer := 18;
    variable fftsize : integer;
    variable twidI              : signed (c_twiddle_width-1 downto 0);
    variable twidQ              : signed (c_twiddle_width-1 downto 0);
    --variable twidIR             : REAL;
    --variable twidQR             : REAL;
    variable line_var           : line;
    variable temp_number        : integer;
    file text_file              : text;
    begin
      for stageidx in 0 to 16 loop
        fftsize := 2**stageidx;
        if not(file_exists(g_twiddle_file_dir & "/twiddlepkg_twidth" & integer'image(c_twiddle_width) & "_fftsize" & integer'image(fftsize) & ".txt")) then         
          file_open(text_file,g_twiddle_file_dir & "/twiddlepkg_twidth" & integer'image(c_twiddle_width) & "_fftsize" & integer'image(fftsize) & ".txt",WRITE_MODE);
          --file_open(textR_file,output_path & "/" & "twiddlepkgR_twidth" & integer'image(g_twiddle_width) & "_fftsize" & integer'image(fftsize) & ".txt",WRITE_MODE);

          report "FFTsize = " & integer'image(fftsize) & " Twiddle Width = " & integer'image(c_twiddle_width) severity note;
          for k in 0 to fftsize-1 loop
            --gen_twiddle_factor(k: integer; fftsize: integer; constant twiddle_width : integer; constant do_ifft : boolean; constant gen_real : boolean)
              twidI           := gen_twiddle_factor(k,fftsize,c_twiddle_width,false,true);
              --twidIR          := gen_twiddle_factor_real(k,0,stageidx,1,g_twiddle_width,false,true);
              temp_number     := to_integer(twidI);
              write(line_var,temp_number);
              writeline(text_file,line_var);
              --write(line_var,twidIR);
              --writeline(textR_file,line_var);
              twidQ           := gen_twiddle_factor(k,fftsize,c_twiddle_width,false,false);
              --twidQR          := gen_twiddle_factor_real(k,0,stageidx,1,g_twiddle_width,false,false);
              temp_number     := to_integer(twidQ);
              write(line_var,temp_number);
              writeline(text_file,line_var);
              --write(line_var,twidQR);
              --writeline(textR_file,line_var);
          end loop;
          file_close(text_file);
        else
          report "Skipping Twiddle file generation for fftsize="  & integer'image(fftsize) severity note;
        end if;
        fftsize := 2**stageidx;
        if not(file_exists(g_twiddle_file_dir & "/twiddlepkg_twidth" & integer'image(c_twiddle_width) & "_ifftsize" & integer'image(fftsize) & ".txt")) then
          
          file_open(text_file,g_twiddle_file_dir & "/twiddlepkg_twidth" & integer'image(c_twiddle_width) & "_ifftsize" & integer'image(fftsize) & ".txt",WRITE_MODE);
          --file_open(textR_file,output_path & "/" & "twiddlepkgR_twidth" & integer'image(g_twiddle_width) & "_fftsize" & integer'image(fftsize) & ".txt",WRITE_MODE);

          report "IFFTsize = " & integer'image(fftsize) & " Twiddle Width = " & integer'image(c_twiddle_width) severity note;
          for k in 0 to fftsize-1 loop
              twidI           := gen_twiddle_factor(k,fftsize,c_twiddle_width,true,true);
              --twidIR          := gen_twiddle_factor_real(k,0,stageidx,1,g_twiddle_width,false,true);
              temp_number     := to_integer(twidI);
              write(line_var,temp_number);
              writeline(text_file,line_var);
              --write(line_var,twidIR);
              --writeline(textR_file,line_var);
              twidQ           := gen_twiddle_factor(k,fftsize,c_twiddle_width,true,false);
              --twidQR          := gen_twiddle_factor_real(k,0,stageidx,1,g_twiddle_width,false,false);
              temp_number     := to_integer(twidQ);
              write(line_var,temp_number);
              writeline(text_file,line_var);
              --write(line_var,twidQR);
              --writeline(textR_file,line_var);
          end loop;    
          file_close(text_file);
        else
          report "Skipping Twiddle file generation for fftsize="  & integer'image(fftsize) severity note;
        end if;
      end loop;
      wait;
    end process twid_genproc;
  end generate twid_gen;


reset_gen : entity work.aximm_reset_1_0
  generic map(
    g_pipereset         => (others => 4),
    g_num_reset_outputs => 1
  )
  port map(
    i_aximm_clk    => aximm_clk,
    i_aximm_reset  => aximm_reset,
    i_aximm_c_to_w => reset_aximm_c_to_w,
    o_aximm_w_to_c => reset_aximm_w_to_c,
    i_reset_clk(0) => dsp_clk,
    o_reset(0)     => dsp_reset
  );

cheby_inst : entity work.dbe_subband_generator_cheby_1_0
  port map(
    aclk                                        => aximm_clk,
    areset_n                                    => not(aximm_reset),
    awvalid                                     => aximm_awvalid,
    awready                                     => aximm_awready,
    awaddr                                      => aximm_awaddr(aximm_awaddr'length-1 downto 2),
    awprot                                      => aximm_awprot,
    wvalid                                      => aximm_wvalid,
    wready                                      => aximm_wready,
    wdata                                       => aximm_wdata,
    wstrb                                       => aximm_wstrb,
    bvalid                                      => aximm_bvalid,
    bready                                      => aximm_bready,
    bresp                                       => aximm_bresp,
    arvalid                                     => aximm_arvalid,
    arready                                     => aximm_arready,
    araddr                                      => aximm_araddr(aximm_araddr'length-1 downto 2),
    arprot                                      => aximm_arprot,
    rvalid                                      => aximm_rvalid,
    rready                                      => aximm_rready,
    rdata                                       => aximm_rdata,
    rresp                                       => aximm_rresp,
    DBESubbandGenResetGen_awvalid_o             => reset_aximm_c_to_w.awvalid,
    DBESubbandGenResetGen_awready_i             => reset_aximm_w_to_c.awready,
    unsigned(DBESubbandGenResetGen_awaddr_o)    => reset_aximm_c_to_w.awaddr(2 downto 2),
    DBESubbandGenResetGen_awprot_o              => reset_aximm_c_to_w.awprot,
    DBESubbandGenResetGen_wvalid_o              => reset_aximm_c_to_w.wvalid,
    DBESubbandGenResetGen_wready_i              => reset_aximm_w_to_c.wready,
    DBESubbandGenResetGen_wdata_o               => reset_aximm_c_to_w.wdata,
    DBESubbandGenResetGen_wstrb_o               => reset_aximm_c_to_w.wstrb,
    DBESubbandGenResetGen_bvalid_i              => reset_aximm_w_to_c.bvalid,
    DBESubbandGenResetGen_bready_o              => reset_aximm_c_to_w.bready,
    DBESubbandGenResetGen_bresp_i               => reset_aximm_w_to_c.bresp,
    DBESubbandGenResetGen_arvalid_o             => reset_aximm_c_to_w.arvalid,
    DBESubbandGenResetGen_arready_i             => reset_aximm_w_to_c.arready,
    unsigned(DBESubbandGenResetGen_araddr_o)    => reset_aximm_c_to_w.araddr(2 downto 2),
    DBESubbandGenResetGen_arprot_o              => reset_aximm_c_to_w.arprot,
    DBESubbandGenResetGen_rvalid_i              => reset_aximm_w_to_c.rvalid,
    DBESubbandGenResetGen_rready_o              => reset_aximm_c_to_w.rready,
    DBESubbandGenResetGen_rdata_i               => reset_aximm_w_to_c.rdata,
    DBESubbandGenResetGen_rresp_i               => reset_aximm_w_to_c.rresp,

    SubbandGenScheduleTimestamp_Timestamp_o     => open,
    SubbandGenScheduleTimestamp_BankID_o        => open,
    SubbandGenScheduleTimestamp_wr_o            => open,
    SubbandConfigRam_address_o                  => open,
    SubbandConfigRam_readdata_i                 => (others => '0'),
    SubbandConfigRam_writedata_o                => open,
    SubbandConfigRam_byteenable_o               => open,
    SubbandConfigRam_read_o                     => open,
    SubbandConfigRam_write_o                    => open,
    SubbandConfigRam_readdatavalid_i            => '0',
    SubbandConfigRam_waitrequest_i              => '0',

    OverlapBufferSettings_FFTPacketSize_o       => open,
    OverlapBufferSettings_FFTPacketSamplesAcked_o => open,
    OverlapBufferSettings_wr_o                  => open,
    FirstPacketStartTime_o                      => open,
    FirstPacketStartTime_wr_o                   => open,
    FFTScaleSchedule_o                          => open,
    FFTScaleSchedule_wr_o                       => open,
    OverlapBufferErrors_i                       => (others => '0'),
    fft_overflow_i                              => (others => '0'),
    fft_errors_i                                => (others => '0'),
    SchedulerError_i                            => (others => '0'),
    IFFTProc0ErrorReg_i                         => (others => '0'),
    IFFTProc0FFTErrorReg_i                      => (others => '0'),
    IFFTProc0FFTOverflowReg_i                   => (others => '0'),
    IFFTProc1ErrorReg_i                         => (others => '0'),
    IFFTProc1FFTErrorReg_i                      => (others => '0'),
    IFFTProc1FFTOverflowReg_i                   => (others => '0'),
    IFFTProc2ErrorReg_i                         => (others => '0'),
    IFFTProc2FFTErrorReg_i                      => (others => '0'),
    IFFTProc2FFTOverflowReg_i                   => (others => '0'),
    IFFTProc3ErrorReg_i                         => (others => '0'),
    IFFTProc3FFTErrorReg_i                      => (others => '0'),
    IFFTProc3FFTOverflowReg_i                   => (others => '0'),
    AXIArbMuxErrors_i                           => (others => '0'),
    IFFTProcessor0_awvalid_o                    => ifftproc_aximm_c_to_w(0).awvalid,
    IFFTProcessor0_awready_i                    => ifftproc_aximm_w_to_c(0).awready,
    unsigned(IFFTProcessor0_awaddr_o)           => ifftproc_aximm_c_to_w(0).awaddr(3 downto 2),
    IFFTProcessor0_awprot_o                     => ifftproc_aximm_c_to_w(0).awprot,
    IFFTProcessor0_wvalid_o                     => ifftproc_aximm_c_to_w(0).wvalid,
    IFFTProcessor0_wready_i                     => ifftproc_aximm_w_to_c(0).wready,
    IFFTProcessor0_wdata_o                      => ifftproc_aximm_c_to_w(0).wdata,
    IFFTProcessor0_wstrb_o                      => ifftproc_aximm_c_to_w(0).wstrb,
    IFFTProcessor0_bvalid_i                     => ifftproc_aximm_w_to_c(0).bvalid,
    IFFTProcessor0_bready_o                     => ifftproc_aximm_c_to_w(0).bready,
    IFFTProcessor0_bresp_i                      => ifftproc_aximm_w_to_c(0).bresp,
    IFFTProcessor0_arvalid_o                    => ifftproc_aximm_c_to_w(0).arvalid,
    IFFTProcessor0_arready_i                    => ifftproc_aximm_w_to_c(0).arready,
    unsigned(IFFTProcessor0_araddr_o)           => ifftproc_aximm_c_to_w(0).araddr(3 downto 2),
    IFFTProcessor0_arprot_o                     => ifftproc_aximm_c_to_w(0).arprot,
    IFFTProcessor0_rvalid_i                     => ifftproc_aximm_w_to_c(0).rvalid,
    IFFTProcessor0_rready_o                     => ifftproc_aximm_c_to_w(0).rready,
    IFFTProcessor0_rdata_i                      => ifftproc_aximm_w_to_c(0).rdata,
    IFFTProcessor0_rresp_i                      => ifftproc_aximm_w_to_c(0).rresp,

    IFFTProcessor1_awvalid_o                    => ifftproc_aximm_c_to_w(1).awvalid,
    IFFTProcessor1_awready_i                    => ifftproc_aximm_w_to_c(1).awready,
    unsigned(IFFTProcessor1_awaddr_o)           => ifftproc_aximm_c_to_w(1).awaddr(3 downto 2),
    IFFTProcessor1_awprot_o                     => ifftproc_aximm_c_to_w(1).awprot,
    IFFTProcessor1_wvalid_o                     => ifftproc_aximm_c_to_w(1).wvalid,
    IFFTProcessor1_wready_i                     => ifftproc_aximm_w_to_c(1).wready,
    IFFTProcessor1_wdata_o                      => ifftproc_aximm_c_to_w(1).wdata,
    IFFTProcessor1_wstrb_o                      => ifftproc_aximm_c_to_w(1).wstrb,
    IFFTProcessor1_bvalid_i                     => ifftproc_aximm_w_to_c(1).bvalid,
    IFFTProcessor1_bready_o                     => ifftproc_aximm_c_to_w(1).bready,
    IFFTProcessor1_bresp_i                      => ifftproc_aximm_w_to_c(1).bresp,
    IFFTProcessor1_arvalid_o                    => ifftproc_aximm_c_to_w(1).arvalid,
    IFFTProcessor1_arready_i                    => ifftproc_aximm_w_to_c(1).arready,
    unsigned(IFFTProcessor1_araddr_o)           => ifftproc_aximm_c_to_w(1).araddr(3 downto 2),
    IFFTProcessor1_arprot_o                     => ifftproc_aximm_c_to_w(1).arprot,
    IFFTProcessor1_rvalid_i                     => ifftproc_aximm_w_to_c(1).rvalid,
    IFFTProcessor1_rready_o                     => ifftproc_aximm_c_to_w(1).rready,
    IFFTProcessor1_rdata_i                      => ifftproc_aximm_w_to_c(1).rdata,
    IFFTProcessor1_rresp_i                      => ifftproc_aximm_w_to_c(1).rresp,

    IFFTProcessor2_awvalid_o                    => ifftproc_aximm_c_to_w(2).awvalid,
    IFFTProcessor2_awready_i                    => ifftproc_aximm_w_to_c(2).awready,
    unsigned(IFFTProcessor2_awaddr_o)           => ifftproc_aximm_c_to_w(2).awaddr(3 downto 2),
    IFFTProcessor2_awprot_o                     => ifftproc_aximm_c_to_w(2).awprot,
    IFFTProcessor2_wvalid_o                     => ifftproc_aximm_c_to_w(2).wvalid,
    IFFTProcessor2_wready_i                     => ifftproc_aximm_w_to_c(2).wready,
    IFFTProcessor2_wdata_o                      => ifftproc_aximm_c_to_w(2).wdata,
    IFFTProcessor2_wstrb_o                      => ifftproc_aximm_c_to_w(2).wstrb,
    IFFTProcessor2_bvalid_i                     => ifftproc_aximm_w_to_c(2).bvalid,
    IFFTProcessor2_bready_o                     => ifftproc_aximm_c_to_w(2).bready,
    IFFTProcessor2_bresp_i                      => ifftproc_aximm_w_to_c(2).bresp,
    IFFTProcessor2_arvalid_o                    => ifftproc_aximm_c_to_w(2).arvalid,
    IFFTProcessor2_arready_i                    => ifftproc_aximm_w_to_c(2).arready,
    unsigned(IFFTProcessor2_araddr_o)           => ifftproc_aximm_c_to_w(2).araddr(3 downto 2),
    IFFTProcessor2_arprot_o                     => ifftproc_aximm_c_to_w(2).arprot,
    IFFTProcessor2_rvalid_i                     => ifftproc_aximm_w_to_c(2).rvalid,
    IFFTProcessor2_rready_o                     => ifftproc_aximm_c_to_w(2).rready,
    IFFTProcessor2_rdata_i                      => ifftproc_aximm_w_to_c(2).rdata,
    IFFTProcessor2_rresp_i                      => ifftproc_aximm_w_to_c(2).rresp,

    IFFTProcessor3_awvalid_o                    => ifftproc_aximm_c_to_w(3).awvalid,
    IFFTProcessor3_awready_i                    => ifftproc_aximm_w_to_c(3).awready,
    unsigned(IFFTProcessor3_awaddr_o)           => ifftproc_aximm_c_to_w(3).awaddr(3 downto 2),
    IFFTProcessor3_awprot_o                     => ifftproc_aximm_c_to_w(3).awprot,
    IFFTProcessor3_wvalid_o                     => ifftproc_aximm_c_to_w(3).wvalid,
    IFFTProcessor3_wready_i                     => ifftproc_aximm_w_to_c(3).wready,
    IFFTProcessor3_wdata_o                      => ifftproc_aximm_c_to_w(3).wdata,
    IFFTProcessor3_wstrb_o                      => ifftproc_aximm_c_to_w(3).wstrb,
    IFFTProcessor3_bvalid_i                     => ifftproc_aximm_w_to_c(3).bvalid,
    IFFTProcessor3_bready_o                     => ifftproc_aximm_c_to_w(3).bready,
    IFFTProcessor3_bresp_i                      => ifftproc_aximm_w_to_c(3).bresp,
    IFFTProcessor3_arvalid_o                    => ifftproc_aximm_c_to_w(3).arvalid,
    IFFTProcessor3_arready_i                    => ifftproc_aximm_w_to_c(3).arready,
    unsigned(IFFTProcessor3_araddr_o)           => ifftproc_aximm_c_to_w(3).araddr(3 downto 2),
    IFFTProcessor3_arprot_o                     => ifftproc_aximm_c_to_w(3).arprot,
    IFFTProcessor3_rvalid_i                     => ifftproc_aximm_w_to_c(3).rvalid,
    IFFTProcessor3_rready_o                     => ifftproc_aximm_c_to_w(3).rready,
    IFFTProcessor3_rdata_i                      => ifftproc_aximm_w_to_c(3).rdata,
    IFFTProcessor3_rresp_i                      => ifftproc_aximm_w_to_c(3).rresp,

    CalCoefI_awvalid_o                          => open,
    CalCoefI_awready_i                          => '0',
    CalCoefI_awaddr_o                           => open,
    CalCoefI_awprot_o                           => open,
    CalCoefI_wvalid_o                           => open,
    CalCoefI_wready_i                           => '0',
    CalCoefI_wdata_o                            => open,
    CalCoefI_wstrb_o                            => open,
    CalCoefI_bvalid_i                           => '0',
    CalCoefI_bready_o                           => open,
    CalCoefI_bresp_i                            => "00",
    CalCoefI_arvalid_o                          => open,
    CalCoefI_arready_i                          => '0',
    CalCoefI_araddr_o                           => open,
    CalCoefI_arprot_o                           => open,
    CalCoefI_rvalid_i                           => '0',
    CalCoefI_rready_o                           => open,
    CalCoefI_rdata_i                            => x"00000000",
    CalCoefI_rresp_i                            => "00",
    CalCoefQ_awvalid_o                          => open,
    CalCoefQ_awready_i                          => '0',
    CalCoefQ_awaddr_o                           => open,
    CalCoefQ_awprot_o                           => open,
    CalCoefQ_wvalid_o                           => open,
    CalCoefQ_wready_i                           => '0',
    CalCoefQ_wdata_o                            => open,
    CalCoefQ_wstrb_o                            => open,
    CalCoefQ_bvalid_i                           => '0',
    CalCoefQ_bready_o                           => open,
    CalCoefQ_bresp_i                            => "00",
    CalCoefQ_arvalid_o                          => open,
    CalCoefQ_arready_i                          => '0',
    CalCoefQ_araddr_o                           => open,
    CalCoefQ_arprot_o                           => open,
    CalCoefQ_rvalid_i                           => '0',
    CalCoefQ_rready_o                           => open,

    CalCoefQ_rdata_i                            => x"00000000",
    CalCoefQ_rresp_i                            => "00",

    IQOverflowErrors_i                          => x"00000000"
  );

check_error : process(aximm_clk)

begin
  if rising_edge(aximm_clk) then
    if aximm_reset='0' then
      assert unsigned(error)=0 report" Unexpected Error Asserted 0x" & to_hstring(error) severity failure;
    end if;
  end if;
end process check_error;

dbe_subband_ifft_processor_1_0_inst : entity siriushdl.dbe_subband_generator_ifft_processor_1_0
  generic map(
    g_samples_wide                    => 16,
    g_fft_size                        => g_fft_size,
    g_ifft_size                       => g_ifft_size,
    g_bits_per_sample                 => g_bits_per_sample
  )
  port map(
    i_aximm_clk                       => aximm_clk,
    i_aximm_reset                     => aximm_reset,
    o_error                           => error(31 downto 0),
    o_fft_error                       => error(63 downto 32),
    o_fft_ovf_error                   => error(95 downto 64),

    i_aximm_c_to_w                    => ifftproc_aximm_c_to_w(0),
    o_aximm_w_to_c                    => ifftproc_aximm_w_to_c(0),
    --i_subbandconfig_ram_address       => std_logic_vector(subconfigram_avl_c_to_w.address(f_log2_ceil(c_DBE_SUBBAND_GENERATOR_SUBBANDCONFIGRAM_SIZE)-1 downto 2)),
    --#o_subbandconfig_ram_readdata      => subconfigram_avl_w_to_c.readdata,
    --#i_subbandconfig_ram_writedata     => subconfigram_avl_c_to_w.writedata,
    --i_subbandconfig_ram_byteenable    => subconfigram_avl_c_to_w.byteenable,
    --i_subbandconfig_ram_read          => subconfigram_avl_c_to_w.avl_read,
    --i_subbandconfig_ram_write         => subconfigram_avl_c_to_w.avl_write,
    --o_subbandconfig_ram_readdatavalid => subconfigram_avl_w_to_c.readdatavalid,
    --o_subbandconfig_ram_waitrequest   => subconfigram_avl_w_to_c.waitrequest,
    i_dsp_clk                         => dsp_clk,
    i_dsp_reset                       => dsp_reset,
    i_inputmessage_axis.tvalid        => input_message_tvalid,
    i_inputmessage_axis.tdata         => input_message_tdata,
    i_inputmessage_axis.tdest         => input_message_tdest,
    i_inputmessage_axis.tid           => input_message_tid,
    i_inputmessage_axis.tkeep         => input_message_tkeep,
    i_inputmessage_axis.tlast         => input_message_tlast,
    i_inputmessage_axis.tstart        => input_message_tstart,
    i_inputmessage_axis.tstrb         => input_message_tstrb,
    i_inputmessage_axis.tuser         => input_message_tuser,
    o_inputmessage_axis_tready.tready => input_message_tready_int,

    o_dbg_ifftin_axis_tdata           => open,
    o_dbg_ifftin_axis_tvalid          => open,
    o_dbg_ifftin_axis_tlast           => open,
    o_dbg_ifft_axis_tdata             => open,
    o_dbg_ifft_axis_tvalid            => open,
    o_dbg_ifft_axis_tlast             => open,
    o_dbg_dec_tdata                   => open,
    o_dbg_dec_tvalid                  => open,
    o_dbg_dec_tlast                   => open,
    o_dbg_nco_tdata                   => open,
    o_dbg_nco_tvalid                  => open,
    o_dbg_nco_tlast                   => open,
    o_outmessage_axis                 => outmessage,
    i_outmessage_axis_tready          => outmessage_ready

  );

  output_message_tvalid  <= outmessage.tvalid;
  output_message_tdata   <= outmessage.tdata;
  output_message_tdest   <= outmessage.tdest;
  output_message_tid     <= outmessage.tid;
  output_message_tkeep   <= outmessage.tkeep;
  output_message_tlast   <= outmessage.tlast;
  out_tstart             <= outmessage.tstart;
  output_message_tstrb   <= outmessage.tstrb;
  output_message_tuser   <= outmessage.tuser;

  outmessage_ready.tready <= output_message_tready;


end architecture dbe_subband_generator_ifft_processor_cocotb_1_0_arch;

