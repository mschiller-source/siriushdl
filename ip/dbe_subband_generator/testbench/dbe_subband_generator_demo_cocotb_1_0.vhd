--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_generator_demo_cocotb_1_0
-- Created by: Matthew Schiller
-- Created on: March 6th, 2025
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
entity dbe_subband_generator_demo_cocotb_1_0 is
  generic(
    g_fft_size                      : integer := 8192;
    g_ifft_size                     : integer := 512;
    g_lut_depth_log                 : natural := 12;
    g_bits_per_sample               : integer := 18;
    g_get_twiddle_files             : boolean := true;
    -- Directory for the twiddle tables this testbench writes and the Python model reads. run.py sets it to a
    -- directory in the VUnit output path; all tests of a run share the tables.
    g_twiddle_file_dir             : string := "."
  );          
  port(
      i_phase_addr                  : in  std_logic_vector(g_lut_depth_log+2-1 downto 0);
      o_sine_rom                    : out std_logic_vector(g_bits_per_sample-1 downto 0);
      o_cosine_rom                  : out std_logic_vector(g_bits_per_sample-1 downto 0);

    

      aximm_reset                   : in std_logic;
      aximm_awvalid                 : in    std_logic;
      aximm_awready                 : out   std_logic;
      aximm_awaddr                  : in    std_logic_vector(15 downto 0);
      aximm_awprot                  : in    std_logic_vector(2 downto 0);
      aximm_wvalid                  : in    std_logic;
      aximm_wready                  : out   std_logic;
      aximm_wdata                   : in    std_logic_vector(31 downto 0);
      aximm_wstrb                   : in    std_logic_vector(3 downto 0);
      aximm_bvalid                  : out   std_logic;
      aximm_bready                  : in    std_logic;
      aximm_bresp                   : out   std_logic_vector(1 downto 0);
      aximm_arvalid                 : in    std_logic;
      aximm_arready                 : out   std_logic;
      aximm_araddr                  : in    std_logic_vector(15 downto 0);
      aximm_arprot                  : in    std_logic_vector(2 downto 0);
      aximm_rvalid                  : out   std_logic;
      aximm_rready                  : in    std_logic;
      aximm_rdata                   : out   std_logic_vector(31 downto 0);
      aximm_rresp                   : out   std_logic_vector(1 downto 0);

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
      output_message_tdata          : out std_logic_vector(575 downto 0);
      output_message_tstrb          : out std_logic_vector(71 downto 0);
      output_message_tkeep          : out std_logic_vector(71 downto 0);
      --output_message_tstart         : out std_logic;
      output_message_tlast          : out std_logic;
      output_message_tid            : out std_logic_vector(0 downto 0);
      output_message_tdest          : out std_logic_vector(0 downto 0);
      output_message_tuser          : out std_logic_vector(0 downto 0);
      output_message_tready         : in std_logic;


      fftin_tdata                   : out std_logic_vector(383 downto 0);
      fftin_tvalid                  : out std_logic;
      fftin_tid                     : out std_logic_vector(0 downto 0);
      fftin_tdest                   : out std_logic_vector(0 downto 0);
      fftin_tuser                   : out std_logic_vector(0 downto 0);      
      fftin_tkeep                   : out std_logic_vector(47 downto 0);
      fftin_tstrb                   : out std_logic_vector(47 downto 0);
      fftin_tlast                   : out std_logic;
      

      dbg_fftout_tdata              : out std_logic_vector(575 downto 0);
      dbg_fftout_tvalid             : out std_logic;
      dbg_fftout_tlast              : out std_logic;


      dbg_ifftproc0_in_tdata        : out std_logic_vector(575 downto 0);
      dbg_ifftproc0_in_tvalid       : out std_logic;
      dbg_ifftproc0_in_tlast        : out std_logic;
      dbg_ifftproc1_in_tdata        : out std_logic_vector(575 downto 0);
      dbg_ifftproc1_in_tvalid       : out std_logic;
      dbg_ifftproc1_in_tlast        : out std_logic;  
      dbg_ifftproc2_in_tdata        : out std_logic_vector(575 downto 0);
      dbg_ifftproc2_in_tvalid       : out std_logic;
      dbg_ifftproc2_in_tlast        : out std_logic;
      dbg_ifftproc3_in_tdata        : out std_logic_vector(575 downto 0);
      dbg_ifftproc3_in_tvalid       : out std_logic;
      dbg_ifftproc3_in_tlast        : out std_logic;

      dbg_ifftin0_axis_tdata        : out std_logic_vector(575 downto 0);
      dbg_ifftin0_axis_tvalid       : out std_logic;
      dbg_ifftin0_axis_tlast        : out std_logic;
      dbg_ifftin1_axis_tdata        : out std_logic_vector(575 downto 0);
      dbg_ifftin1_axis_tvalid       : out std_logic;
      dbg_ifftin1_axis_tlast        : out std_logic;
      dbg_ifftin2_axis_tdata        : out std_logic_vector(575 downto 0);
      dbg_ifftin2_axis_tvalid       : out std_logic;
      dbg_ifftin2_axis_tlast        : out std_logic;
      dbg_ifftin3_axis_tdata        : out std_logic_vector(575 downto 0);
      dbg_ifftin3_axis_tvalid       : out std_logic;
      dbg_ifftin3_axis_tlast        : out std_logic;

      dbg_ifft0_axis_tdata          : out std_logic_vector(575 downto 0);
      dbg_ifft0_axis_tvalid         : out std_logic;
      dbg_ifft0_axis_tlast          : out std_logic;
      dbg_ifft1_axis_tdata          : out std_logic_vector(575 downto 0);
      dbg_ifft1_axis_tvalid         : out std_logic;
      dbg_ifft1_axis_tlast          : out std_logic;
      dbg_ifft2_axis_tdata          : out std_logic_vector(575 downto 0);
      dbg_ifft2_axis_tvalid         : out std_logic;
      dbg_ifft2_axis_tlast          : out std_logic;
      dbg_ifft3_axis_tdata          : out std_logic_vector(575 downto 0);
      dbg_ifft3_axis_tvalid         : out std_logic;
      dbg_ifft3_axis_tlast          : out std_logic;


      dbg_dec0_tdata                : out std_logic_vector(575 downto 0);
      dbg_dec0_tvalid               : out std_logic;
      dbg_dec0_tlast                : out std_logic;
      dbg_dec1_tdata                : out std_logic_vector(575 downto 0);
      dbg_dec1_tvalid               : out std_logic;
      dbg_dec1_tlast                : out std_logic;
      dbg_dec2_tdata                : out std_logic_vector(575 downto 0);
      dbg_dec2_tvalid               : out std_logic;
      dbg_dec2_tlast                : out std_logic;
      dbg_dec3_tdata                : out std_logic_vector(575 downto 0);
      dbg_dec3_tvalid               : out std_logic;
      dbg_dec3_tlast                : out std_logic;

      dbg_nco0_tdata                : out std_logic_vector(575 downto 0);
      dbg_nco0_tvalid               : out std_logic;
      dbg_nco0_tlast                : out std_logic;
      dbg_nco1_tdata                : out std_logic_vector(575 downto 0);
      dbg_nco1_tvalid               : out std_logic;
      dbg_nco1_tlast                : out std_logic;
      dbg_nco2_tdata                : out std_logic_vector(575 downto 0);
      dbg_nco2_tvalid               : out std_logic;
      dbg_nco2_tlast                : out std_logic;
      dbg_nco3_tdata                : out std_logic_vector(575 downto 0);
      dbg_nco3_tvalid               : out std_logic;
      dbg_nco3_tlast                : out std_logic;

      
      dbg_ifftproc0_tdata           : out std_logic_vector(575 downto 0);
      dbg_ifftproc0_tvalid          : out std_logic;
      dbg_ifftproc0_tlast           : out std_logic;
      dbg_ifftproc1_tdata           : out std_logic_vector(575 downto 0);
      dbg_ifftproc1_tvalid          : out std_logic;
      dbg_ifftproc1_tlast           : out std_logic;
      dbg_ifftproc2_tdata           : out std_logic_vector(575 downto 0);
      dbg_ifftproc2_tvalid          : out std_logic;
      dbg_ifftproc2_tlast           : out std_logic;
      dbg_ifftproc3_tdata           : out std_logic_vector(575 downto 0);
      dbg_ifftproc3_tvalid          : out std_logic;
      dbg_ifftproc3_tlast           : out std_logic


  );
end entity dbe_subband_generator_demo_cocotb_1_0;

architecture dbe_subband_generator_demo_cocotb_1_0_arch of dbe_subband_generator_demo_cocotb_1_0 is
signal dsp_clk                                : std_logic;
signal aximm_clk                              : std_logic;
signal test_done                              : std_logic := '0';  -- @suppress "Signal test_done is never written"

signal input_message_tstart                   : std_logic := '1';
signal fftin_tstart                           : std_logic; -- @suppress "Signal fftin_tstart is never read"
signal input_message_tready_int               : std_logic;
signal out_tstart                             : std_logic; -- @suppress "Signal out_tstart is never read"
constant c_message_data_width                 : integer := 576;
constant c_message_tstrb_length               : integer := c_message_data_width/8;


signal outmessage                             : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0)); 
signal outmessage_ready                       : t_axi_s_w_to_c;


signal axirdaddr                              : unsigned(31 downto 0);
signal axiwraddr                              : unsigned(31 downto 0);

--alias ifft_out0r                             is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(0).dbe_subband_generator_ifft_processor_1_0_inst.fft_axis_out : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0))>>;
--alias ifft_out1r                             is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(1).dbe_subband_generator_ifft_processor_1_0_inst.fft_axis_out : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0))>>;
--alias ifft_out2r                             is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(2).dbe_subband_generator_ifft_processor_1_0_inst.fft_axis_out : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0))>>;
--alias ifft_out3r                             is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(3).dbe_subband_generator_ifft_processor_1_0_inst.fft_axis_out : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0))>>;

--alias sched_to_ifftproc_axis                 is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.sched_to_ifftproc_axis : t_array_axi_s_c_to_w(3 downto 0)(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0))>>;
--alias sched_to_ifftproc_tready               is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.sched_to_ifftproc_tready : t_array_axi_s_w_to_c(3 downto 0)>>;

--alias ifft_in0r                              is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(0).dbe_subband_generator_ifft_processor_1_0_inst.message_to_ifft : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0))>>;
--alias ifft_in1r                              is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(1).dbe_subband_generator_ifft_processor_1_0_inst.message_to_ifft : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0))>>;
--alias ifft_in2r                              is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(2).dbe_subband_generator_ifft_processor_1_0_inst.message_to_ifft : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0))>>;
--alias ifft_in3r                              is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(3).dbe_subband_generator_ifft_processor_1_0_inst.message_to_ifft : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0))>>;

--alias ifft_out0_tr                           is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(0).dbe_subband_generator_ifft_processor_1_0_inst.fft_axis_out_tready : t_axi_s_w_to_c>>;
--alias ifft_out1_tr                           is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(1).dbe_subband_generator_ifft_processor_1_0_inst.fft_axis_out_tready : t_axi_s_w_to_c>>;
--alias ifft_out2_tr                           is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(2).dbe_subband_generator_ifft_processor_1_0_inst.fft_axis_out_tready : t_axi_s_w_to_c>>;
--alias ifft_out3_tr                           is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(3).dbe_subband_generator_ifft_processor_1_0_inst.fft_axis_out_tready : t_axi_s_w_to_c>>;

--alias ifft_in0_tr                           is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(0).dbe_subband_generator_ifft_processor_1_0_inst.message_to_ifft_tready : t_axi_s_w_to_c>>;
--alias ifft_in1_tr                           is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(1).dbe_subband_generator_ifft_processor_1_0_inst.message_to_ifft_tready : t_axi_s_w_to_c>>;
--alias ifft_in2_tr                           is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(2).dbe_subband_generator_ifft_processor_1_0_inst.message_to_ifft_tready : t_axi_s_w_to_c>>;
--alias ifft_in3_tr                           is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.ifft_gen(3).dbe_subband_generator_ifft_processor_1_0_inst.message_to_ifft_tready : t_axi_s_w_to_c>>;
--constant c_fftin_data_width               : integer := 384;
--constant c_fftin_tstrb_length             : integer := c_fftin_data_width/8;

--alias fftinr                                is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.axis_to_fft : t_axi_s_c_to_w(tdata(c_fftin_data_width-1 downto 0),tstrb(c_fftin_tstrb_length-1 downto 0),tkeep(c_fftin_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0))>>;
--alias fftin_tr                              is <<signal .dbe_subband_generator_demo_cocotb_1_0.uut.axis_to_fft_tready : t_axi_s_w_to_c>>;
constant c_full_sine_rom : signed_array(0 to 2**(g_lut_depth_log+2)-1)(g_bits_per_sample-1 downto 0) := gen_full_sine_rom(g_lut_depth_log+2, g_bits_per_sample);
constant c_full_cosine_rom : signed_array(0 to 2**(g_lut_depth_log+2)-1)(g_bits_per_sample-1 downto 0) := gen_full_cosine_rom(g_lut_depth_log+2, g_bits_per_sample);

begin
  o_sine_rom <= std_logic_vector(c_full_sine_rom(to_integer(unsigned(i_phase_addr))));
  o_cosine_rom <= std_logic_vector(c_full_cosine_rom(to_integer(unsigned(i_phase_addr))));

  dsp_clk_gen : process
  begin
    if g_fft_size=8192 then
      dsp_clk <= '0';
      wait for 689.655 ps;  --725MHz clock 
      dsp_clk <= '1';
      wait for 689.655 ps;
      if test_done='1' then
        wait;
      end if;
    else
      dsp_clk <= '0';
      wait for 840.336 ps;  --595 clock 
      dsp_clk <= '1';
      wait for 840.336 ps;
      if test_done='1' then
        wait;
      end if;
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

  axirdaddr <= resize(unsigned(aximm_araddr),32);
  axiwraddr <= resize(unsigned(aximm_awaddr),32);
uut: entity work.dbe_subband_generator_demo_1_0
  generic map(
    g_fft_size                                        => g_fft_size,
    g_ifft_size                                       => g_ifft_size,
    g_samples_wide                                    => 16,
    g_input_bits_per_sample                           => 12,
    g_fft_output_bits                                 => g_bits_per_sample,
    g_num_ifft_blocks                                 => 4,
    g_overlap_buff_check_headers                      => true,
    g_overlap_buff_obuf_size                          => 32,
    g_overlap_buff_cb_depth_log2                      => 12,
    g_arbmux_async_fifo                               => true,
    g_arbmux_data_buffsize                            => 1024,
    g_arbmux_meta_buffsize                            => 32,
    g_arbmux_data_almost_full_thresh                  => 128,
    g_arbmux_meta_almost_full_thresh                  => 8
  )
  port map(
    i_aximm_clock                                     => not(aximm_clk), --riviera seems to be having delta cycle issues, invert the clock
    i_aximm_reset                                     => aximm_reset,
    i_aximm_c_to_w.awvalid                            => aximm_awvalid,
    i_aximm_c_to_w.awaddr                             => axiwraddr,
    i_aximm_c_to_w.awprot                             => aximm_awprot,
    i_aximm_c_to_w.wvalid                             => aximm_wvalid,
    i_aximm_c_to_w.wdata                              => aximm_wdata,
    i_aximm_c_to_w.wstrb                              => aximm_wstrb,
    i_aximm_c_to_w.bready                             => aximm_bready,
    i_aximm_c_to_w.arvalid                            => aximm_arvalid,
    i_aximm_c_to_w.araddr                             => axirdaddr,
    i_aximm_c_to_w.arprot                             => aximm_arprot,
    i_aximm_c_to_w.rready                             => aximm_rready,
    o_aximm_w_to_c.awready                            => aximm_awready,
    o_aximm_w_to_c.wready                             => aximm_wready,
    o_aximm_w_to_c.bvalid                             => aximm_bvalid,
    o_aximm_w_to_c.bresp                              => aximm_bresp,
    o_aximm_w_to_c.arready                            => aximm_arready,
    o_aximm_w_to_c.rvalid                             => aximm_rvalid,
    o_aximm_w_to_c.rdata                              => aximm_rdata,
    o_aximm_w_to_c.rresp                              => aximm_rresp,
    i_dsp550_clk                                      => dsp_clk,
    i_dsp625_clk                                      => dsp_clk,

    i_inputmessage_axis_from_input_proc.tvalid        => input_message_tvalid,
    i_inputmessage_axis_from_input_proc.tdata         => input_message_tdata,
    i_inputmessage_axis_from_input_proc.tdest         => input_message_tdest,
    i_inputmessage_axis_from_input_proc.tid           => input_message_tid,
    i_inputmessage_axis_from_input_proc.tkeep         => input_message_tkeep,
    i_inputmessage_axis_from_input_proc.tlast         => input_message_tlast,
    i_inputmessage_axis_from_input_proc.tstart        => input_message_tstart,
    i_inputmessage_axis_from_input_proc.tstrb         => input_message_tstrb,
    i_inputmessage_axis_from_input_proc.tuser         => input_message_tuser,
    o_inputmessage_axis_tready.tready                 => input_message_tready_int,


    o_fftin_debug.tvalid                              => fftin_tvalid,
    o_fftin_debug.tdata                               => fftin_tdata,
    o_fftin_debug.tdest                               => fftin_tdest,
    o_fftin_debug.tid                                 => fftin_tid,
    o_fftin_debug.tkeep                               => fftin_tkeep,
    o_fftin_debug.tlast                               => fftin_tlast,
    o_fftin_debug.tstart                              => fftin_tstart,
    o_fftin_debug.tstrb                               => fftin_tstrb,
    o_fftin_debug.tuser                               => fftin_tuser,

    o_dbg_fftout_tdata                                => dbg_fftout_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_fftout_tvalid                               => dbg_fftout_tvalid,
    o_dbg_fftout_tlast                                => dbg_fftout_tlast,
    o_dbg_ifftproc_in_tdata(0)                        => dbg_ifftproc0_in_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_ifftproc_in_tdata(1)                        => dbg_ifftproc1_in_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_ifftproc_in_tdata(2)                        => dbg_ifftproc2_in_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_ifftproc_in_tdata(3)                        => dbg_ifftproc3_in_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"

    o_dbg_ifftproc_in_tvalid(0)                       => dbg_ifftproc0_in_tvalid,
    o_dbg_ifftproc_in_tvalid(1)                       => dbg_ifftproc1_in_tvalid,
    o_dbg_ifftproc_in_tvalid(2)                       => dbg_ifftproc2_in_tvalid,
    o_dbg_ifftproc_in_tvalid(3)                       => dbg_ifftproc3_in_tvalid,

    o_dbg_ifftproc_in_tlast(0)                        => dbg_ifftproc0_in_tlast,
    o_dbg_ifftproc_in_tlast(1)                        => dbg_ifftproc1_in_tlast,
    o_dbg_ifftproc_in_tlast(2)                        => dbg_ifftproc2_in_tlast,
    o_dbg_ifftproc_in_tlast(3)                        => dbg_ifftproc3_in_tlast,

    o_dbg_ifftin_axis_tdata(0)                        => dbg_ifftin0_axis_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_ifftin_axis_tdata(1)                        => dbg_ifftin1_axis_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_ifftin_axis_tdata(2)                        => dbg_ifftin2_axis_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_ifftin_axis_tdata(3)                        => dbg_ifftin3_axis_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    
    o_dbg_ifftin_axis_tvalid(0)                       => dbg_ifftin0_axis_tvalid,
    o_dbg_ifftin_axis_tvalid(1)                       => dbg_ifftin1_axis_tvalid,
    o_dbg_ifftin_axis_tvalid(2)                       => dbg_ifftin2_axis_tvalid,
    o_dbg_ifftin_axis_tvalid(3)                       => dbg_ifftin3_axis_tvalid,
    
    o_dbg_ifftin_axis_tlast(0)                        => dbg_ifftin0_axis_tlast,
    o_dbg_ifftin_axis_tlast(1)                        => dbg_ifftin1_axis_tlast,
    o_dbg_ifftin_axis_tlast(2)                        => dbg_ifftin2_axis_tlast,
    o_dbg_ifftin_axis_tlast(3)                        => dbg_ifftin3_axis_tlast,
    
    o_dbg_ifft_axis_tdata(0)                          => dbg_ifft0_axis_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_ifft_axis_tdata(1)                          => dbg_ifft1_axis_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_ifft_axis_tdata(2)                          => dbg_ifft2_axis_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_ifft_axis_tdata(3)                          => dbg_ifft3_axis_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    
    o_dbg_ifft_axis_tvalid(0)                         => dbg_ifft0_axis_tvalid,
    o_dbg_ifft_axis_tvalid(1)                         => dbg_ifft1_axis_tvalid,
    o_dbg_ifft_axis_tvalid(2)                         => dbg_ifft2_axis_tvalid,
    o_dbg_ifft_axis_tvalid(3)                         => dbg_ifft3_axis_tvalid,
    
    o_dbg_ifft_axis_tlast(0)                          => dbg_ifft0_axis_tlast,
    o_dbg_ifft_axis_tlast(1)                          => dbg_ifft1_axis_tlast,
    o_dbg_ifft_axis_tlast(2)                          => dbg_ifft2_axis_tlast,
    o_dbg_ifft_axis_tlast(3)                          => dbg_ifft3_axis_tlast,
    
    o_dbg_dec_tdata(0)                                => dbg_dec0_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_dec_tdata(1)                                => dbg_dec1_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_dec_tdata(2)                                => dbg_dec2_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_dec_tdata(3)                                => dbg_dec3_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    
    o_dbg_dec_tvalid(0)                               => dbg_dec0_tvalid,
    o_dbg_dec_tvalid(1)                               => dbg_dec1_tvalid,
    o_dbg_dec_tvalid(2)                               => dbg_dec2_tvalid,
    o_dbg_dec_tvalid(3)                               => dbg_dec3_tvalid,
    
    o_dbg_dec_tlast(0)                                => dbg_dec0_tlast,
    o_dbg_dec_tlast(1)                                => dbg_dec1_tlast,
    o_dbg_dec_tlast(2)                                => dbg_dec2_tlast,
    o_dbg_dec_tlast(3)                                => dbg_dec3_tlast,

    o_dbg_nco_tdata(0)                                => dbg_nco0_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_nco_tdata(1)                                => dbg_nco1_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_nco_tdata(2)                                => dbg_nco2_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_nco_tdata(3)                                => dbg_nco3_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    
    o_dbg_nco_tvalid(0)                               => dbg_nco0_tvalid,
    o_dbg_nco_tvalid(1)                               => dbg_nco1_tvalid,
    o_dbg_nco_tvalid(2)                               => dbg_nco2_tvalid,
    o_dbg_nco_tvalid(3)                               => dbg_nco3_tvalid,
    
    o_dbg_nco_tlast(0)                                => dbg_nco0_tlast,
    o_dbg_nco_tlast(1)                                => dbg_nco1_tlast,
    o_dbg_nco_tlast(2)                                => dbg_nco2_tlast,
    o_dbg_nco_tlast(3)                                => dbg_nco3_tlast,
    

    o_dbg_ifftproc_tdata(0)                           => dbg_ifftproc0_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_ifftproc_tdata(1)                           => dbg_ifftproc1_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_ifftproc_tdata(2)                           => dbg_ifftproc2_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    o_dbg_ifftproc_tdata(3)                           => dbg_ifftproc3_tdata, -- @suppress "Incorrect array size in assignment: expected (<32*g_bits_per_sample>) but was (<576>)"
    
    o_dbg_ifftproc_tvalid(0)                          => dbg_ifftproc0_tvalid,
    o_dbg_ifftproc_tvalid(1)                          => dbg_ifftproc1_tvalid,
    o_dbg_ifftproc_tvalid(2)                          => dbg_ifftproc2_tvalid,
    o_dbg_ifftproc_tvalid(3)                          => dbg_ifftproc3_tvalid,
    
    o_dbg_ifftproc_tlast(0)                           => dbg_ifftproc0_tlast,
    o_dbg_ifftproc_tlast(1)                           => dbg_ifftproc1_tlast,
    o_dbg_ifftproc_tlast(2)                           => dbg_ifftproc2_tlast,
    o_dbg_ifftproc_tlast(3)                           => dbg_ifftproc3_tlast,
    


    i_eth_clk                                         => dsp_clk,
    o_output_axis                                     => outmessage, -- @suppress "Incorrect array size in assignment: expected (tdata((<32*g_bits_per_sample>)), tstrb((<(Unknown Scalar Value)>)), tkeep((<(Unknown Scalar Value)>)), tid((<1>)), tdest((<1>)), tuser((<1>))) but was (tdata((<576>)), tstrb((<72>)), tkeep((<72>)), tid((<1>)), tdest((<1>)), tuser((<1>)))"
    i_output_axis_tready                              => outmessage_ready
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


end architecture dbe_subband_generator_demo_cocotb_1_0_arch;

