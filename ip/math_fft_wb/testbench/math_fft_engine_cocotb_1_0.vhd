--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  math_fft_engine_cocotb_1_0
-- Created by: Matthew Schiller
-- Created on: Jan 2, 2025
-- Description: Wraps the batch processing math_fft_wb
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.math_fft_pkg_1_0.all;
use siriushdl.pkg_testbench_def.all;
use std.textio.all;



entity math_fft_engine_cocotb_1_0 is
  generic(
    g_do_fft                        : boolean := true;  --set to false to execute an IFFT
    --g_do_dif                        : boolean := true;  --WHen True = do Decimation in Frequency, when False = Do Decimation in Time.
    g_get_twiddle_files             : boolean := true;
    -- Directory for the twiddle tables this testbench writes and the Python model reads. run.py sets it to a
    -- directory in the VUnit output path; all tests of a run share the tables.
    g_twiddle_file_dir             : string := ".";
    g_bitrev_input                  : boolean := false;
    g_bitrevoutput                  : boolean := true;  -- set to true to output in "block normal order", set to false to output in bitrev order
                                                        -- Block Normal works in this way:
                                                        --  # W0 - FFTcell 0-511
                                                        --  # W1 - FFTcell 512-1023
                                                        --  # etc, Where W0 is words within the wb output packet word.
                                                        -- said a different way, when true: # So the first "Wide" word of a packet contains fftcells 0,512,1024,1536,2048,etc.
    g_use_fftshift                  : boolean := true; -- when true outputs will be equivalent to matlab fftshift(fft()) or ifft(fftshift()) depending on mode
    --g_use_seperate                  : boolean := false;
    --g_input_msb_order               : boolean := false;  -- When true inputs are S0S1S2S3 packed (eg oldest samples is highest bits), when false inputs are S3S2S1S0 packed (latest sample is in highest bit)
    --g_output_msb_order              : boolean := false;  -- When true outputs are S0S1S2S3 packed (eg oldest samples is highest bits), when false inputs are S3S2S1S0 packed (latest sample is in highest bit)
    g_use_footer                    : boolean := true;
    g_wb_factor                     : integer := 1;    -- how many samples arrive in parallel
    g_fft_size                      : integer := 8192;
    g_input_width                   : integer := 18;
    g_gen_stage_text_files          : boolean := true -- @suppress "Unused generic: g_gen_stage_text_files is not used in siriushdl.math_fft_engine_cocotb_1_0(math_fft_engine_cocotb_1_0_arch)"
    --g_output_width                  : integer := 18
  );
  port(
      -- reset sigs
      aximm_reset                   : in std_logic := '1'; -- @suppress "Unused port: aximm_reset is not used in siriushdl.math_fft_engine_cocotb_1_0(math_fft_engine_cocotb_1_0_arch)"
      dsp_reset                     : in std_logic := '1';
      --dspclk domain
      input_message_tvalid          : in std_logic;
      input_message_tdata           : in std_logic_vector(1151 downto 0);
      input_message_tstrb           : in std_logic_vector(143 downto 0);
      input_message_tkeep           : in std_logic_vector(143 downto 0);
      --input_message_tstart          : in std_logic; generated internally
      input_message_tlast           : in std_logic;
      input_message_tid             : in std_logic_vector(0 downto 0);
      input_message_tdest           : in std_logic_vector(0 downto 0);
      input_message_tuser           : in std_logic_vector(0 downto 0);
      input_message_tready          : out std_logic;


      --dspclk domain
      output_message_tvalid         : out std_logic;
      output_message_tdata          : out std_logic_vector(1151 downto 0);
      output_message_tstrb          : out std_logic_vector(143 downto 0);
      output_message_tkeep          : out std_logic_vector(143 downto 0);
      --output_message_tstart         : out std_logic;
      output_message_tlast          : out std_logic;
      output_message_tid            : out std_logic_vector(0 downto 0);
      output_message_tdest          : out std_logic_vector(0 downto 0);
      output_message_tuser          : out std_logic_vector(0 downto 0);
      output_message_tready         : in std_logic



  );
end entity math_fft_engine_cocotb_1_0;

architecture math_fft_engine_cocotb_1_0_arch of math_fft_engine_cocotb_1_0 is
	signal dsp_clk                    : std_logic;
	signal test_done                  : std_logic := '0'; -- @suppress "Signal test_done is never written"
	--signal aximm_clk                  : std_logic;
	signal input_message_tstart       : std_logic := '1';
  signal input_message_tready_int   : std_logic;

  

  signal fft_errors_dsp_clk         : std_logic_vector(63 downto 0);
  --signal fft_overflow_aximm         : std_logic_vector(31 downto 0);
  signal out_tstart                 : std_logic; -- @suppress "Signal out_tstart is never read"
  signal input_message_tvalid_dly : std_logic;
  signal input_message_tready_dly : std_logic;
  signal input_message_tlast_dly : std_logic;
  --signal dsp_clk_dly                : std_logic;
  --signal live_overflow_flag         : std_logic;
  --signal live_sample_lost           : std_logic;

  --constant c_max_datawidth        : integer := 18;
  --signal stageA_real        : signed_tensor(f_log2_ceil(g_fft_size) downto f_log2_ceil(g_wb_factor))((g_wb_factor/2)-1 downto 0)(c_max_datawidth-1 downto 0);
  --signal stageA_imag        : signed_tensor(f_log2_ceil(g_fft_size) downto f_log2_ceil(g_wb_factor))((g_wb_factor/2)-1 downto 0)(c_max_datawidth-1 downto 0);
  --signal stageB_real        : signed_tensor(f_log2_ceil(g_fft_size) downto f_log2_ceil(g_wb_factor))((g_wb_factor/2)-1 downto 0)(c_max_datawidth-1 downto 0);
  --signal stageB_imag        : signed_tensor(f_log2_ceil(g_fft_size) downto f_log2_ceil(g_wb_factor))((g_wb_factor/2)-1 downto 0)(c_max_datawidth-1 downto 0);
  --signal stage_valid        : std_logic_vector(f_log2_ceil(g_fft_size) downto f_log2_ceil(g_wb_factor));



  --constant c_par_parallel_datawidth_log2 : integer := f_log2_ceil((g_wb_factor/2))+1;

  --signal par_dbg_stageI           : signed_tensor(c_par_parallel_datawidth_log2 downto 0)((2**c_par_parallel_datawidth_log2)-1 downto 0)(c_max_datawidth-1 downto 0);
  --signal par_dbg_stageQ           : signed_tensor(c_par_parallel_datawidth_log2 downto 0)((2**c_par_parallel_datawidth_log2)-1 downto 0)(c_max_datawidth-1 downto 0);
  --signal par_dbe_stage_data_valid : std_logic_vector(c_par_parallel_datawidth_log2 downto 0);


  constant c_do_ifftshift : boolean := not(g_do_fft) and g_use_fftshift;
  constant c_do_fftshift  : boolean := g_do_fft and g_use_fftshift;




	begin
  -- Grab the underlying signals to allow us to save these to files.

--siggen_text_files: if g_gen_stage_text_files generate
--begin
--  stageA_real <= <<signal .math_fft_engine_cocotb_1_0.dbe_fft_inst.math_fft_pipe_1_0_inst.stageA_real : signed_tensor(f_log2_ceil(g_fft_size) downto f_log2_ceil(g_wb_factor))((g_wb_factor/2)-1 downto 0)(c_max_datawidth-1 downto 0)>>;
--      stageA_imag <= <<signal .math_fft_engine_cocotb_1_0.dbe_fft_inst.math_fft_pipe_1_0_inst.stageA_imag : signed_tensor(f_log2_ceil(g_fft_size) downto f_log2_ceil(g_wb_factor))((g_wb_factor/2)-1 downto 0)(c_max_datawidth-1 downto 0)>>;
--      stageB_real <= <<signal .math_fft_engine_cocotb_1_0.dbe_fft_inst.math_fft_pipe_1_0_inst.stageB_real : signed_tensor(f_log2_ceil(g_fft_size) downto f_log2_ceil(g_wb_factor))((g_wb_factor/2)-1 downto 0)(c_max_datawidth-1 downto 0)>>;
--      stageB_imag <= <<signal .math_fft_engine_cocotb_1_0.dbe_fft_inst.math_fft_pipe_1_0_inst.stageB_imag : signed_tensor(f_log2_ceil(g_fft_size) downto f_log2_ceil(g_wb_factor))((g_wb_factor/2)-1 downto 0)(c_max_datawidth-1 downto 0)>>;
--      stage_valid <= <<signal .math_fft_engine_cocotb_1_0.dbe_fft_inst.math_fft_pipe_1_0_inst.stage_valid : std_logic_vector(f_log2_ceil(g_fft_size) downto f_log2_ceil(g_wb_factor))>>;
--      par_dbg_stageI <= <<signal .math_fft_engine_cocotb_1_0.dbe_fft_inst.par_dbg_stageI : signed_tensor(c_par_parallel_datawidth_log2 downto 0)((2**c_par_parallel_datawidth_log2)-1 downto 0)(c_max_datawidth-1 downto 0)>>;
--      par_dbg_stageQ <= <<signal .math_fft_engine_cocotb_1_0.dbe_fft_inst.par_dbg_stageQ : signed_tensor(c_par_parallel_datawidth_log2 downto 0)((2**c_par_parallel_datawidth_log2)-1 downto 0)(c_max_datawidth-1 downto 0)>>;
--      par_dbe_stage_data_valid <= <<signal .math_fft_engine_cocotb_1_0.dbe_fft_inst.par_dbe_stage_data_valid : std_logic_vector(c_par_parallel_datawidth_log2 downto 0)>>;
--
--  save_pipe_stage_gen : for idx in f_log2_ceil(g_fft_size) downto f_log2_ceil(g_wb_factor*2) generate
--    save_data_procA : process
--    begin
--      if g_gen_stage_text_files then
--        save_signed_array("_stageA" & integer'image(idx) & "_debug.txt",g_fft_size/2,dsp_clk,stageA_real(idx),stageA_imag(idx),stage_valid(idx));
--        wait;
--      else
--        wait;
--      end if;
--    end process;
--    save_data_procB : process
--    begin
--      if g_gen_stage_text_files then
--        save_signed_array("stageB" & integer'image(idx) & "_debug.txt",g_fft_size/2,dsp_clk,stageB_real(idx),stageB_imag(idx),stage_valid(idx));
--        wait;
--      else
--        wait;
--      end if;
--    end process;
--  end generate;
--  save_par_pipe_stage_gen : for idx in c_par_parallel_datawidth_log2 downto 0 generate
--    save_data_proc : process
--    begin
--      if g_gen_stage_text_files then
--        save_signed_array("parstage" & integer'image(idx) & "_debug.txt",g_fft_size,dsp_clk,par_dbg_stageI(idx),par_dbg_stageQ(idx),par_dbe_stage_data_valid(idx));
--        wait;
--      else
--        wait;
--      end if;
--    end process;
--  end generate;
--
--end generate siggen_text_files;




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


  error_check_dsp_clk : process (dsp_clk)
  begin
    if rising_edge(dsp_clk) then
      if dsp_reset='0' then
        assert unsigned(fft_errors_dsp_clk)=0 report "FFT_DBE_AXI_COCOTB: fft_errors_axi_clk is 0x" & to_hstring(fft_errors_dsp_clk) & " Expected 0x00000000" severity FAILURE;
      end if;
    end if;
  end process error_check_dsp_clk;

  dsp_clk_gen : process
  begin
    dsp_clk <= '0';
    wait for 5 ns;
    dsp_clk <= '1';
    wait for 5 ns;
    if test_done='1' then
      wait;
    end if;
  end process dsp_clk_gen;

  --delta cycles suck
  input_message_tvalid_dly <= input_message_tvalid;
  input_message_tready_dly <= input_message_tready_int;
  input_message_tlast_dly <= input_message_tlast;
  input_message_tready <= input_message_tready_int;
  inp_message_start_gen : process (dsp_clk)
  begin
    if rising_edge(dsp_clk) then
      if input_message_tvalid_dly='1' and input_message_tready_dly='1' then
        input_message_tstart    <= '0';
        if input_message_tlast_dly='1' then
          input_message_tstart  <= '1';
        end if;
      end if;
      if dsp_reset='1' then
        input_message_tstart    <= '1';
      end if;
    end if;
  end process inp_message_start_gen;

--output_message_tdata(39 downto 36) <= (others => '0');
--assert g_use_fftshift = false report "par engine does not yet support fftshift!" severity failure;
assert g_bitrev_input = false report "par engine does not yet support bitrev input" severity failure;
--assert g_bitrevoutput = false report "par engine does not yet support bitrev output" severity failure;
assert g_wb_factor=2 or g_wb_factor=4 or g_wb_factor=8 or g_wb_factor=16 or g_wb_factor=32 report "g_wb_factor must be 2,4,8,16, or 32" severity failure;

dbe_fft_inst : entity work.math_fft_par_engine_1_0
  generic map(
    g_is_xilinx                       => false,
    g_fftsize                         => f_log2_ceil(g_fft_size),
    g_data_in_width                   => g_input_width,
    g_data_out_width                  => g_input_width,
    g_axibuf_data_buffsize            => 64,
    g_axibuf_meta_buffsize            => 32,
    g_axibuf_data_almost_full_thresh  => 8,
    g_axibuf_meta_almost_full_thresh  => 8,
    g_axibuf_axi_mode_output          => true,
    g_do_bitrevorder_output           => g_bitrevoutput,
    g_do_fftshift_output              => c_do_fftshift,
    g_do_ifftshift_input              => c_do_ifftshift,
    g_stagein_width                   => (others => 18),
    g_stageout_width                  => (others => 18),
    g_twiddle_width                   => (others => 18),
    g_bits_to_round_off               => (others => 0),
    g_use_footer                      => g_use_footer,
    g_do_ifft                         => not(g_do_fft),
    g_do_rounding                     => true,
    g_do_saturation                   => true,
    g_use_async                       => false,
    g_wb_factor                       => g_wb_factor/2
  )
  port map(
    i_clk                             => dsp_clk,
    i_reset                           => dsp_reset,
    o_samp_lost_error                 => fft_errors_dsp_clk(31 downto 0),
    o_math_overflow_error             => fft_errors_dsp_clk(63 downto 32),
    i_in_axi_c_to_w.tvalid            => input_message_tvalid,
    i_in_axi_c_to_w.tdata             => input_message_tdata(2*g_wb_factor*g_input_width-1 downto 0),
    i_in_axi_c_to_w.tdest             => input_message_tdest,
    i_in_axi_c_to_w.tid               => input_message_tid,
    i_in_axi_c_to_w.tkeep             => input_message_tkeep(integer(ceil(real(g_input_width*g_wb_factor*2)/8.0))-1 downto 0),
    i_in_axi_c_to_w.tlast             => input_message_tlast,
    i_in_axi_c_to_w.tstart            => input_message_tstart,
    i_in_axi_c_to_w.tstrb             => input_message_tstrb(integer(ceil(real(g_input_width*g_wb_factor*2)/8.0))-1 downto 0),
    i_in_axi_c_to_w.tuser             => input_message_tuser,
    o_in_axi_w_to_c.tready            => input_message_tready_int,

    i_out_clk                         => dsp_clk,
    i_out_clk_reset                   => dsp_reset,
    o_out_axi_c_to_w.tvalid           => output_message_tvalid,
    o_out_axi_c_to_w.tdata            => output_message_tdata(2*g_wb_factor*g_input_width-1 downto 0),
    o_out_axi_c_to_w.tdest            => output_message_tdest,
    o_out_axi_c_to_w.tid              => output_message_tid,
    o_out_axi_c_to_w.tkeep            => output_message_tkeep(integer(ceil(real(g_input_width*g_wb_factor*2)/8.0))-1 downto 0),
    o_out_axi_c_to_w.tlast            => output_message_tlast,
    o_out_axi_c_to_w.tstart           => out_tstart,
    o_out_axi_c_to_w.tstrb            => output_message_tstrb(integer(ceil(real(g_input_width*g_wb_factor*2)/8.0))-1 downto 0),
    o_out_axi_c_to_w.tuser            => output_message_tuser,
    i_out_axi_w_to_c.tready           => output_message_tready
  );



--dbe_fft_inst : entity work.math_fft_engine_1_0
-- generic map(
--   g_is_xilinx               => false,
--   g_fft_cell_to_capture_ts  => 0,
--   g_max_inp_pckt_size_log2  => f_log2_ceil(g_fft_size),
--   g_data_width              => g_input_width,
--   g_twiddle_width           => 18,
--   g_input_msb_order         => g_input_msb_order,
--   g_output_msb_order        => g_output_msb_order,
--   g_bitrev_input            => g_bitrev_input,
--   g_bitrev_output           => g_bitrevoutput,
--   g_fft_shift               => g_use_fftshift,
--   --g_fft_shift_output       => g_use_fftshift,
--   g_tuser_width             => 128,
--   g_do_ifft                 => not(g_do_fft),
--   g_wb_factor               => g_wb_factor
-- )
-- port map(
--   i_clk                       => dsp_clk,
--   i_reset                     => dsp_reset,
--   i_in_axi_c_to_w.tvalid      => input_message_tvalid,
--   i_in_axi_c_to_w.tdata       => input_message_tdata(2*g_wb_factor*g_input_width-1 downto 0),
--   i_in_axi_c_to_w.tdest       => input_message_tdest,
--   i_in_axi_c_to_w.tid         => input_message_tid,
--   i_in_axi_c_to_w.tkeep       => input_message_tkeep(integer(ceil(real(g_input_width*g_wb_factor*2)/8.0))-1 downto 0),
--   i_in_axi_c_to_w.tlast       => input_message_tlast,
--   i_in_axi_c_to_w.tstart      => input_message_tstart,
--   i_in_axi_c_to_w.tstrb       => input_message_tstrb(integer(ceil(real(g_input_width*g_wb_factor*2)/8.0))-1 downto 0),
--   i_in_axi_c_to_w.tuser       => input_message_tuser,
--   o_in_axi_w_to_c.tready      => input_message_tready_int,
--
--   o_out_axi_c_to_w.tvalid     => output_message_tvalid,
--   o_out_axi_c_to_w.tdata      => output_message_tdata(2*g_wb_factor*g_input_width-1 downto 0),
--   o_out_axi_c_to_w.tdest      => output_message_tdest,
--   o_out_axi_c_to_w.tid        => output_message_tid,
--   o_out_axi_c_to_w.tkeep      => output_message_tkeep(integer(ceil(real(g_input_width*g_wb_factor*2)/8.0))-1 downto 0),
--   o_out_axi_c_to_w.tlast      => output_message_tlast,
--   o_out_axi_c_to_w.tstart     => out_tstart,
--   o_out_axi_c_to_w.tstrb      => output_message_tstrb(integer(ceil(real(g_input_width*g_wb_factor*2)/8.0))-1 downto 0),
--   o_out_axi_c_to_w.tuser      => output_message_tuser,
--   i_out_axi_w_to_c.tready     => output_message_tready,
--
--
--   o_fft_error                 => fft_errors_axi_clk
-- );

output_message_tstrb(output_message_tstrb'length-1 downto integer(ceil(real(g_input_width*g_wb_factor*2)/8.0))) <= (others => '1');
output_message_tkeep(output_message_tstrb'length-1 downto integer(ceil(real(g_input_width*g_wb_factor*2)/8.0))) <= (others => '1');
output_message_tdata(output_message_tdata'length-1 downto 2*g_wb_factor*g_input_width) <= (others => '0');







end architecture math_fft_engine_cocotb_1_0_arch;

