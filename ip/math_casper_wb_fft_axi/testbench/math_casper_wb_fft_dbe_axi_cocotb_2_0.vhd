--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  math_casper_wb_fft_dbe_axi_cocotb_2_0
-- Created by: Matthew Schiller
-- Created on: Jan 2, 2025
-- Description: Wraps the 2.0 version of the FFT block (headers and footers) for processing with cocotb
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.math_fft_pkg_1_0.all;
use siriushdl.pkg_testbench_def.all;
use std.textio.all;

entity math_casper_wb_fft_dbe_axi_cocotb_2_0 is
  generic(
    g_do_fft                        : boolean := true;  --set to false to execute an IFFT
    g_do_dif                        : boolean := true;  --WHen True = do Decimation in Frequency, when False = Do Decimation in Time.
    g_get_twiddle_files             : boolean := true;
    -- Directory for the twiddle tables this testbench writes and the Python model reads. run.py sets it to a
    -- directory in the VUnit output path; all tests of a run share the tables.
    g_twiddle_file_dir             : string := ".";
    g_bitrevoutput                  : boolean := true;  -- set to true to output in "block normal order", set to false to output in bitrev order
                                                        -- Block Normal works in this way:
                                                        --  # W0 - FFTcell 0-511
                                                        --  # W1 - FFTcell 512-1023
                                                        --  # etc, Where W0 is words within the wb output packet word.
                                                        -- said a different way, when true: # So the first "Wide" word of a packet contains fftcells 0,512,1024,1536,2048,etc.
    g_use_fftshift                  : boolean := true; -- when true outputs will be equivalent to matlab fftshift(fft()) or ifft(fftshift()) depending on mode
    g_wb_factor                     : integer := 16;    -- how many samples arrive in parallel
    g_fft_size                      : integer := 8192;
    g_input_width                   : integer := 12;
    g_output_width                  : integer := 18
  );
  port(
      -- reset sigs
      aximm_reset                   : in std_logic;
      dsp_reset                     : in std_logic;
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
      output_message_tready         : in std_logic



  );
end entity math_casper_wb_fft_dbe_axi_cocotb_2_0;

architecture math_casper_wb_fft_dbe_axi_cocotb_2_0_arch of math_casper_wb_fft_dbe_axi_cocotb_2_0 is
	signal dsp_clk                    : std_logic;
	signal test_done                  : std_logic := '0'; -- @suppress "Signal test_done is never written"
	signal aximm_clk                  : std_logic;
	signal input_message_tstart       : std_logic := '1';
  signal input_message_tready_int   : std_logic;

  

  signal fft_errors_axi_clk         : std_logic_vector(31 downto 0);
  signal fft_overflow_aximm         : std_logic_vector(31 downto 0);
  signal out_tstart                 : std_logic; -- @suppress "Signal out_tstart is never read"
  signal live_overflow_flag         : std_logic;
  signal live_sample_lost           : std_logic;
	begin
  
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

  time_check_proc : process
  begin
    report "TimeCheck" severity note;
    wait for 500 ns;
  end process time_check_proc;


  error_check_dsp : process (dsp_clk)
  begin
    if rising_edge(dsp_clk) then
      if dsp_reset='0' then
        assert live_overflow_flag/='1' report "FFT_DBE_AXI_COCOTB: LiveOverflow Flag is set! The testbench has not been configured yet to test flags so flags = bad" severity FAILURE;
        assert live_sample_lost/='1' report "FFT_DBE_AXI_COCOTB: live_sample_lost Flag is set! The testbench has not been configured yet to test flags so flags = bad" severity FAILURE;
      end if;
    end if;
  end process error_check_dsp;
  error_check_aximm_clk : process (aximm_clk)
  begin
    if rising_edge(aximm_clk) then
      if aximm_reset='0' then
        assert unsigned(fft_errors_axi_clk)=0 report "FFT_DBE_AXI_COCOTB: fft_errors_axi_clk is 0x" & to_hstring(fft_errors_axi_clk) & " Expected 0x00000000" severity FAILURE;
        assert unsigned(fft_overflow_aximm)=0 report "FFT_DBE_AXI_COCOTB: fft_overflow_aximm is 0x" & to_hstring(fft_overflow_aximm) & " Expected 0x00000000" severity FAILURE;
      end if;
    end if;
  end process error_check_aximm_clk;

  dsp_clk_gen : process
  begin
    dsp_clk <= '0';
    wait for 714.29 ps;  --700MHz clock 
    dsp_clk <= '1';
    wait for 714.29 ps;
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
        input_message_tstart    <= '0';
        if input_message_tlast='1' then
          input_message_tstart  <= '1';
        end if;
      end if;
      if dsp_reset='1' then
        input_message_tstart    <= '1';
      end if;
    end if;
  end process inp_message_start_gen;

dbe_fft_inst : entity siriushdl.math_casper_wb_fft_dbe_axi_2_0
  generic map(
    g_do_fft                  => g_do_fft,
    g_do_dif                  => g_do_dif,
    g_input_has_tstart        => true,
    g_bitrevoutput            => g_bitrevoutput,
    g_use_fftshift            => g_use_fftshift,
    g_wb_factor               => g_wb_factor,
    g_fft_size                => g_fft_size,
    g_input_width             => g_input_width,
    g_output_width            => g_output_width,
    g_twiddle_width           => 18,
    g_stage_dat_w             => 18,
    g_do_rounding             => true,
    g_do_saturation           => true,
    g_meta_fifo_depth         => 16,
    g_data_buffsize           => 2048,
    g_data_almost_full_thresh => 1024
  )
  port map(
    i_aximm_clk               => aximm_clk,
    i_aximm_reset             => aximm_reset,
    o_fft_errors_axi_clk      => fft_errors_axi_clk,
    o_fft_overflow_aximm      => fft_overflow_aximm,
    i_in_clk                  => dsp_clk,
    i_in_reset                => dsp_reset,
    i_fft_axis_in.tvalid      => input_message_tvalid,
    i_fft_axis_in.tdata       => input_message_tdata,
    i_fft_axis_in.tdest       => input_message_tdest,
    i_fft_axis_in.tid         => input_message_tid,
    i_fft_axis_in.tkeep       => input_message_tkeep,
    i_fft_axis_in.tlast       => input_message_tlast,
    i_fft_axis_in.tstart      => input_message_tstart,
    i_fft_axis_in.tstrb       => input_message_tstrb,
    i_fft_axis_in.tuser       => input_message_tuser,
    o_fft_axis_in.tready      => input_message_tready_int,

    o_fft_axis_out.tvalid     => output_message_tvalid,
    o_fft_axis_out.tdata      => output_message_tdata,
    o_fft_axis_out.tdest      => output_message_tdest,
    o_fft_axis_out.tid        => output_message_tid,
    o_fft_axis_out.tkeep      => output_message_tkeep,
    o_fft_axis_out.tlast      => output_message_tlast,
    o_fft_axis_out.tstart     => out_tstart,
    o_fft_axis_out.tstrb      => output_message_tstrb,
    o_fft_axis_out.tuser      => output_message_tuser,
    i_fft_axis_out.tready     => output_message_tready,


    o_live_overflow_flag      => live_overflow_flag,
    o_live_sample_lost        => live_sample_lost
  );






end architecture math_casper_wb_fft_dbe_axi_cocotb_2_0_arch;

