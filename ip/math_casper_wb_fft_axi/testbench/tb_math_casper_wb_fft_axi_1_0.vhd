--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   tb_math_casper_wb_fft_axi_1_0
-- Created by: Matthew Schiller
-- Created on: December 12, 2023
-- Description: AXIS version of the wb_fft_testbench (tb_vu_vb_fft_vfmodel.vhd)
-- Largely the same as the tb_vu_wb_fft_vfmodel testbench
--------------------------------------------------------------------------------
-- Copyright NRAO 12/12/2023
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all; 
use ieee.numeric_std.all; 
use ieee.math_real.all;
use ieee.fixed_pkg.all;
use ieee.fixed_float_types.all;
library vunit_lib; 
context vunit_lib.vunit_context;
context vunit_lib.vc_context;
use std.textio.all;
library r2sdf_fft_lib;
use r2sdf_fft_lib.twiddlesPkg.all;

--library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

library osvvm;
use osvvm.RandomPkg.all;

entity tb_math_casper_wb_fft_axi_1_0 is
    GENERIC(
        g_use_reorder       : boolean                   := true;  -- TRUE = "FFTorder", False = "BitRevorder"
        g_in_dat_w          : integer range 1 to 32     := 14;
        g_out_dat_w         : integer range 1 to 32     := 18;
        g_stage_dat_w       : integer range 1 to 32     := 18;
        g_guard_w           : integer range 0 to 32     := 2;
        g_twiddle_width     : integer range 1 to 32     := 18;
        g_fftsize_log2      : integer range 1 to 32     := 13;     -- 1 = always active, others = random control
        g_ovflw_behav       : string                    := "SATURATE"; --! = "WRAP" or "SATURATE" will default to WRAP if invalid option used
        g_use_round         : string                    := "ROUND"; --! = "ROUND" or "TRUNCATE" will default to TRUNCATE if invalid option used
        g_use_mult_round    : string                    := "ROUND";		--! Rounding behaviour "ROUND" or "TRUNCATE"
        g_enable_pattern    : integer                   := 0; --0=Full speed, 1=Random, 2=10 Clocks between enables, 3=100 Clock between enables
        g_ready_pattern     : integer                   := 0; -- 0=always ready, 1=8 cycles ready 2 cycles not ready
        g_wb_factor         : integer                   := 16;

        g_do_fft            : boolean                   := true;
        g_do_dif            : boolean                   := true;
        g_use_fftshift      : boolean                   := false;
        g_use_seperate      : boolean                   := false;
        g_input_msb_order   : boolean                   := true;
        g_output_msb_order  : boolean                   := true;
        -- generics for rTwoSDF
        runner_cfg : string;
        output_path : string
        --tb_path : string

    );
end tb_math_casper_wb_fft_axi_1_0;

architecture tb_math_casper_wb_fft_axi_1_0_arch of tb_math_casper_wb_fft_axi_1_0 is
constant c_fftsize          : integer := 2**g_fftsize_log2;

signal clk                  : std_logic;
signal rst                  : std_logic;

--signal in_val               : std_logic;
--signal shiftreg             : std_logic_vector(g_fftsize_log2-1 downto 0);
signal out_re               : signed_array(g_wb_factor - 1 downto 0)(g_out_dat_w-1 downto 0); 
signal out_im               : signed_array(g_wb_factor - 1 downto 0)(g_out_dat_w-1 downto 0); 
signal ovflw                : std_logic_vector(31 downto 0) := (others => '0');
signal out_val              : std_logic;
signal out_sync             : std_logic;
signal endsim               : std_logic := '0';
shared variable rv          : RandomPType;
signal data_cnt             : integer := 0;
signal words_expected_sig   : integer := 1000;
signal error                : std_logic_vector(7 downto 0);
constant c_in_data_width                : integer := g_in_dat_w*2*g_wb_factor;
constant c_in_tstrb_tkeep_length        : integer := integer(ceil(real(c_in_data_width)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
signal in_data_axis         : t_axi_s_c_to_w(tdata(c_in_data_width-1 downto 0),tstrb(c_in_tstrb_tkeep_length-1 downto 0),tkeep(c_in_tstrb_tkeep_length-1 downto 0),tid(0 downto 0),tuser(95 downto 0),tdest(0 downto 0));
signal in_data_axis_tr      : t_axi_s_w_to_c;

constant c_out_data_width               : integer := g_out_dat_w*2*g_wb_factor;
constant c_out_tstrb_tkeep_length       : integer := integer(ceil(real(c_out_data_width)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
constant c_dcnt_init        : integer := 125647;

signal out_data_axis        : t_axi_s_c_to_w(tdata(c_out_data_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(0 downto 0),tuser(95 downto 0),tdest(0 downto 0));
signal out_data_axis_tr     : t_axi_s_w_to_c;
signal dcnt_sig             : unsigned(63 downto 0); -- @suppress "signal dcnt_sig is never read"

BEGIN

uut : entity work.math_casper_wb_fft_axi_1_0
  generic map(
    g_do_fft                  => g_do_fft,
    g_do_dif                  => g_do_dif,
    g_input_has_tstart        => false,
    g_bitrevoutput            => g_use_reorder,
    g_use_fftshift            => g_use_fftshift,
    g_use_seperate            => g_use_seperate,
    g_input_msb_order         => g_input_msb_order,
    g_output_msb_order        => g_output_msb_order,
    g_wb_factor               => g_wb_factor,
    g_fft_size                => c_fftsize,
    g_input_width             => g_in_dat_w,
    g_output_width            => g_out_dat_w,
    g_guard_w                 => g_guard_w,
    g_twiddle_width           => g_twiddle_width,
    g_stage_dat_w             => g_stage_dat_w,
    g_ovflw_behav             => g_ovflw_behav,
    g_use_round               => g_use_round,
    g_use_mult_round          => g_use_mult_round,
    g_meta_fifo_depth         => 32,
    g_data_buffsize           => 512,
    g_data_almost_full_thresh => 128,
    g_async_fifo              => false,
    g_use_tid                 => false,
    g_use_tdest               => false,
    g_use_tuser               => true,
    g_fft_cell_to_capture_ts  => 0
  )
  port map(
    i_in_clk                    => clk,
    i_in_reset                  => rst,
    i_fft_axis_in               => in_data_axis,
    o_fft_axis_in               => in_data_axis_tr,
    o_meta_fifo_overflow        => error(0),
    o_meta_fifo_underflow       => error(1),
    o_fft_input_size_unexpected => error(2),
    o_ovflw                     => ovflw,
    o_meta_fifo_ovf             => error(3),
    o_data_fifo_ovf             => error(4),
    i_out_clk                   => clk,
    i_out_reset                 => rst,
    o_fft_axis_out              => out_data_axis,
    i_fft_axis_out              => out_data_axis_tr,
    o_out_fifo_ovf              => error(5),
    o_data_fifo_uf              => error(6),
    o_meta_fifo_uf              => error(7)
  );

  out_ready_gen : process
  begin
    out_data_axis_tr.tready <= '0'; -- start not ready
    wait until clk'event and rst='0';
    case g_ready_pattern is
      when 0=>
        out_data_axis_tr.tready <= '1';
        wait;
      when 1=>
        --8 cycles ready 2 cycles not ready... i_read_packet
        while endsim='0' loop
          out_data_axis_tr.tready <= '1';
          wait until clk'event and clk='1';
          wait until clk'event and clk='1';
          wait until clk'event and clk='1';
          wait until clk'event and clk='1';
          wait until clk'event and clk='1';
          wait until clk'event and clk='1';
          wait until clk'event and clk='1';
          wait until clk'event and clk='1';
          out_data_axis_tr.tready <= '0';
          wait until clk'event and clk='1';
          wait until clk'event and clk='1';
        end loop;
        wait;
      when others =>
        report "tb_math_casper_wb_fft_axi_1_0: Unsupported ready mode" severity failure;
    end case;
  end process out_ready_gen;


  unaxi_output : process(clk)
  variable temp_dword : std_logic_vector((g_out_dat_w*2)-1 downto 0);
  begin
    if rising_edge(clk) then
      out_val   <= out_data_axis_tr.tready and out_data_axis.tvalid;
      out_sync  <= '0'; -- never syncing any more
      if g_output_msb_order then
        -- S0 is in highest bits of axi data
        for idx in 0 to (g_wb_factor-1) loop
          temp_dword                := out_data_axis.tdata(((temp_dword'length)*(idx+1))-1 downto (temp_dword'length)*(idx));
          out_re(g_wb_factor-idx-1) <= signed(temp_dword(g_out_dat_w*2-1 downto g_out_dat_w));
          out_im(g_wb_factor-idx-1) <= signed(temp_dword(g_out_dat_w-1 downto 0));
        end loop;
      else
        for idx in 0 to (g_wb_factor-1) loop
          temp_dword                := out_data_axis.tdata(((temp_dword'length)*(idx+1))-1 downto (temp_dword'length)*(idx));
          out_re(idx)               <= signed(temp_dword(g_out_dat_w*2-1 downto g_out_dat_w));
          out_im(idx)               <= signed(temp_dword(g_out_dat_w-1 downto 0));
        end loop;      
      end if;
    end if;
  end process unaxi_output;

  o_pack_proc : process
  variable line_var           : line;
  file output_file            : text;
  variable temp_number        : integer;
  --variable data_cntV          : integer;
  begin
    --data_cnt          <= 1; -- Reset our Data counter
    --data_cntV         := 1;
    wait until rising_edge(clk) and rst='0';
    file_open(output_file,output_path & "/" & "output_data_tuser.txt",WRITE_MODE);
    loop
      exit when endsim='1';
      wait until falling_edge(clk) and out_data_axis.tvalid='1' and out_data_axis.tstart='1'; -- read data on falling clocks to avoid delta issues.
      for widx in 0 to (g_wb_factor-1) loop
        temp_number     := to_integer(signed(out_data_axis.tuser(31 downto 0)));
        write(line_var,temp_number);
        writeline(output_file,line_var);
        temp_number     := to_integer(signed(out_data_axis.tuser(63 downto 32)));
        write(line_var,temp_number);
        writeline(output_file,line_var);
        temp_number     := to_integer(signed(out_data_axis.tuser(95 downto 64)));
        write(line_var,temp_number);
        writeline(output_file,line_var);
        --data_cntV        := data_cntV + 1;
      end loop;
      --data_cnt           <= data_cntV;
      --exit when data_cntV>=words_expected_sig;
    end loop;
    file_close(output_file);
    wait;
  end process o_pack_proc;

  clk_gen : process
  begin
    clk <= '0';
    wait for 5 ns;
    clk <= '1';
    wait for 5 ns;
    if endsim='1' then
      wait;
    end if;
  end process clk_gen;
  
    

	p_vunit : PROCESS
    variable twidI              : signed (g_twiddle_width-1 downto 0);
    variable twidQ              : signed (g_twiddle_width-1 downto 0);
    --variable twidIR             : REAL;
    --variable twidQR             : REAL;
    variable line_var           : line;
    file text_file              : text;
    --file textR_file             : text;
    variable temp_number        : integer;
    variable fftsize            : integer;
    variable num_words_to_read  : integer;
    variable words_expected     : integer;
    variable dataI              : signed (g_in_dat_w-1 downto 0);
    variable dataQ              : signed (g_in_dat_w-1 downto 0);
    variable temp_dword         : signed ((2*g_in_dat_w)-1 downto 0);
    variable in_re              : signed_array(g_wb_factor - 1 downto 0)(g_in_dat_w-1 downto 0); 
    variable in_im              : signed_array(g_wb_factor - 1 downto 0)(g_in_dat_w-1 downto 0); 
    variable dcnt               : unsigned(63 downto 0);
    procedure enable_pattern is
    begin
      case g_enable_pattern is
        when 1 => -- random Enable
          if rv.RandSlv(1)(1)='0' then
            wait until rising_edge(clk);
          end if;
        when 2 => -- 1 clocks between enables
          for n in 1 to 1 loop
            wait until rising_edge(clk);
          end loop;
        when 3 => -- 10 clocks between enables
          for n in 1 to 9 loop
            wait until rising_edge(clk);
          end loop;
        when 4 => -- 100 clocks between enables
          for n in 1 to 99 loop
            wait until rising_edge(clk);
          end loop;
        when others =>
          null; -- no clocks between enables!
      end case;
    end procedure enable_pattern;      
  BEGIN
    test_runner_setup(runner, runner_cfg);
    rst     <= '1';
    endsim  <= '0';
    in_re   := (others => (others => '0'));
    in_im   := (others => (others => '0'));
    --in_val  <= '1';
    in_data_axis.tkeep <= (others => '1');
    in_data_axis.tstrb <= (others => '1');
    in_data_axis.tvalid <= '0';
    in_data_axis.tid    <= "0";
    in_data_axis.tdest  <= "0";
    dcnt    := to_unsigned(c_dcnt_init,64);
    --shiftreg <= (others => '0');
    -- before we start the simulation create the Twiddle refernce binaries for all the stages of this fft
    -- We'll need these files for 100% bit accurate simulation
    for stageidx in 0 to g_fftsize_log2 loop
      fftsize := 2**stageidx;
      file_open(text_file,output_path & "/" & "twiddlepkg_twidth" & integer'image(g_twiddle_width) & "_fftsize" & integer'image(fftsize) & ".txt",WRITE_MODE);
      --file_open(textR_file,output_path & "/" & "twiddlepkgR_twidth" & integer'image(g_twiddle_width) & "_fftsize" & integer'image(fftsize) & ".txt",WRITE_MODE);

      report "FFTsize = " & integer'image(fftsize) & " Twiddle Width = " & integer'image(g_twiddle_width) severity note;
      for k in 0 to fftsize-1 loop
          twidI           := gen_twiddle_factor(k,0,stageidx,1,g_twiddle_width,false,true);
          --twidIR          := gen_twiddle_factor_real(k,0,stageidx,1,g_twiddle_width,false,true);
          temp_number     := to_integer(twidI);
          write(line_var,temp_number);
          writeline(text_file,line_var);
          --write(line_var,twidIR);
          --writeline(textR_file,line_var);
          twidQ           := gen_twiddle_factor(k,0,stageidx,1,g_twiddle_width,false,false);
          --twidQR          := gen_twiddle_factor_real(k,0,stageidx,1,g_twiddle_width,false,false);
          temp_number     := to_integer(twidQ);
          write(line_var,temp_number);
          writeline(text_file,line_var);
          --write(line_var,twidQR);
          --writeline(textR_file,line_var);
      end loop;  
      file_close(text_file);
      --file_close(textR_file);
    end loop;
    wait for 100 ns;
    --in_val  <= '0';
    wait for 900 nS;
    rst <= '0';
    wait until rising_edge(clk);
    wait until rising_edge(clk);
    wait until rising_edge(clk);
    wait until rising_edge(clk);
    wait until rising_edge(clk);
    file_open(text_file,output_path & "/" & "input_data.txt",READ_MODE);
    -- The input data, input_data.txt, has the following format
    -- header (first 8 integers):
    -- <fftsize>
    -- <g_in_dat_w>
    -- <num_words_to_read>
    -- <scale_schedule>
    -- 0 (spare)
    -- 0 (spare)
    -- 0 (spare)
    -- 2122219905 (Magic Header End field 0x7E7E8181)
    -- folllowed 2*num_words_to_read integers.
    -- Data is in I first, then Q
    
    -- Read the Header into VHDL
    -- Word 0= FFTsize
    readline(text_file,line_var);
    read(line_var,temp_number);
    check(temp_number=c_fftsize,"tb_vu_rtwosdf_vfmodel: Unexpected FFTsize in input data");
    -- Word 1= g_in_dat_w (bits of data for each I and Q)
    readline(text_file,line_var);
    read(line_var,temp_number);
    check(temp_number=g_in_dat_w,"tb_vu_rtwosdf_vfmodel: Unexpected Input Data width");
    check(temp_number<=32,"tb_vu_rtwosdf_vfmodel: Testbench only supports 32 bit or less inputs!");
    -- Word 2= num_words_to_read (number of I/Q pairs
    readline(text_file,line_var);
    read(line_var,words_expected);
    check(words_expected>0,"tb_vu_rtwosdf_vfmodel: Data Length must be greater than 0");
    check((words_expected mod c_fftsize)=0,"tb_vu_rtwosdf_vfmodel: Length of data must be a multiple of FFTsize");
    words_expected_sig <= words_expected;
    -- word 3 = Scale Schedule
    readline(text_file,line_var);
    read(line_var,temp_number);
    --shiftreg  <= std_logic_vector(to_unsigned(temp_number,g_fftsize_log2));
    in_data_axis.tuser(95 downto 64) <= std_logic_vector(to_unsigned(temp_number,32)); -- shiftreg (scale schedule)
    for n in 4 to 6 loop
        -- Read in the spare fields and verify = 0
        readline(text_file,line_var);
        read(line_var,temp_number);
        check(temp_number=0,"tb_vu_rtwosdf_vfmodel: Spare header fields must be 0");
    end loop;
    -- Word=7 Read in the magic word
    readline(text_file,line_var);
    read(line_var,temp_number);
    check(temp_number=2122219905,"tb_vu_rtwosdf_vfmodel: Magic word must be 0x7E7E8181");

    -- Read The Data
    num_words_to_read := words_expected;
    loop
      exit when endfile(text_file);
      for widx in 0 to (g_wb_factor-1) loop
        readline(text_file,line_var);
        read(line_var,temp_number);
        dataI             := to_signed(temp_number,g_in_dat_w);
        readline(text_file,line_var);
        read(line_var,temp_number);
        dataQ             := to_signed(temp_number,g_in_dat_w);
        --in_val            <= '1';
        in_re(widx)       := dataI;
        in_im(widx)       := dataQ;
      end loop;
      -- transpose that data into the axi data
      
      if g_input_msb_order then
        for idx in 0 to (g_wb_factor-1) loop
          temp_dword                          := in_re(g_wb_factor-idx-1) & in_im(g_wb_factor-idx-1); 
          in_data_axis.tdata(((temp_dword'length)*(idx+1))-1 downto (temp_dword'length)*(idx)) <=  std_logic_vector(temp_dword);
        end loop;
      else
        for idx in 0 to (g_wb_factor-1) loop
          temp_dword                          := in_re(idx)& in_im(idx); 
          in_data_axis.tdata(((temp_dword'length)*(idx+1))-1 downto (temp_dword'length)*(idx)) <= std_logic_vector(temp_dword);
        end loop;
      end if;
      in_data_axis.tuser(63 downto 0) <= std_logic_Vector(dcnt);
      dcnt := dcnt + g_wb_factor;
      if (dcnt mod c_fftsize)=(c_dcnt_init mod c_fftsize) then -- we use the same counter for sample count (timestamp) and detecting when to put a tlast.  Therefore we compare modulo values
        in_data_axis.tlast <= '1';
      else
        in_data_axis.tlast <= '0';
      end if;
      dcnt_sig <= dcnt;
      in_data_axis.tvalid <= '1';
      wait until rising_edge(clk) and in_data_axis_tr.tready='1';
      in_data_axis.tvalid <= '0';
      enable_pattern;
      num_words_to_read := num_words_to_read - g_wb_factor;
      exit when num_words_to_read<=0;
    end loop;
    check(num_words_to_read=0,"tb_vu_rtwosdf_vfmodel: Unexpected amount of data in input data");
    
    --Synthetically generate 3 Additional frames to dump the pipeline
    for n in 1 to (3*(c_fftsize/g_wb_factor)) loop
      in_data_axis.tvalid       <= '1';
      in_data_axis.tdata        <= (others => '0');
      if (n mod (c_fftsize/g_wb_factor))=0 then
        in_data_axis.tlast      <= '1';
      else
        in_data_axis.tlast      <= '0';
      end if;
      wait until rising_edge(clk) and in_data_axis_tr.tready='1';
      in_data_axis.tvalid       <= '0';
      enable_pattern;
    end loop;

    -- All the data has been sent to the FFT module
    -- Wait 16 * g_fftsize_log2 clocks and then verify we received all data
    -- 16 is assumed based on generics for delay.
    for n in 1 to (16*g_fftsize_log2) loop
      wait until rising_edge(clk);
    end loop;
    report "Words Expected=" & integer'image(words_expected) & " Data Cnt=" & integer'image(data_cnt) severity note;
    wait until rising_edge(clk);
    check(data_cnt>=words_expected,"tb_vu_rtwosdf_vfmodel: Data output count less than input data");
    endsim  <= '1';
		test_runner_cleanup(runner);
		wait;
	END PROCESS p_vunit;

  assert g_out_dat_w<=32 report "Output width not supported by test bench" severity failure;
  o_data_proc : process
  variable line_var           : line;
  file output_file            : text;
  variable temp_number        : integer;
  variable data_cntV          : integer;
  begin
    data_cnt          <= 1; -- Reset our Data counter
    data_cntV         := 1;
    wait until rising_edge(clk) and rst='0';
    file_open(output_file,output_path & "/" & "output_data.txt",WRITE_MODE);
    loop
      exit when endsim='1';
      wait until falling_edge(clk) and out_val='1' and out_sync='0'; -- read data on falling clocks to avoid delta issues.
      for widx in 0 to (g_wb_factor-1) loop
        temp_number     := to_integer(out_re(widx));
        write(line_var,temp_number);
        writeline(output_file,line_var);
        temp_number     := to_integer(out_im(widx));
        write(line_var,temp_number);
        writeline(output_file,line_var);
        data_cntV        := data_cntV + 1;
      end loop;
      data_cnt           <= data_cntV;
      exit when data_cntV>=words_expected_sig;
    end loop;
    file_close(output_file);
    wait;
  end process o_data_proc;



  ovflw_proc : process
  begin
    wait until falling_edge(clk) and rst='0' and unsigned(ovflw)>0;
    check(unsigned(ovflw)=0,"tb_math_casper_wb_fft_axi_1_0: Overflow detected: 0x" & to_hstring(ovflw));
  end process ovflw_proc;
  error_proc : process
  begin
    wait until falling_edge(clk) and rst='0' and unsigned(error)>0;
    assert error(0)='0' report "Meta Fifo Overflow Detected" severity warning;
    assert error(1)='0' report "Meta Fifo Underflow Detected" severity warning;
    assert error(2)='0' report "FFT Input Size unexpected" severity warning;
    assert error(3)='0' report "Meta Fifo OVF (axibuffer)" severity warning;
    assert error(4)='0' report "Data Fifo OVF (axibuffer)" severity warning;
    assert error(5)='0' report "Out Fifo OVF (axibuffer)" severity warning;
    assert error(6)='0' report "Data Fifo UF (axibuffer)" severity warning;
    assert error(7)='0' report "Meta Fifo UF (axibuffer)" severity warning;
    check(unsigned(error)=0,"tb_math_casper_wb_fft_axi_1_0: Error detected: 0x" & to_hstring(error));
  end process error_proc;

END tb_math_casper_wb_fft_axi_1_0_arch;
