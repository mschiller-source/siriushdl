--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   tb_dsp_nci_spec_analyzer_1_0
-- Created by: Matthew Schiller
-- Created on: October 31, 2023
-- Description: Testbench to iteract with Python inputs to test dsp_nci_spec_analyzer
-- 
--------------------------------------------------------------------------------
-- Copyright NRAO 10/24/2023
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

--library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.dsp_nci_spec_analyzer_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_fifo_fpga_to_sw_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_reset_cheby_1_0_consts_pkg.all;


use std.textio.all;
library osvvm;
use osvvm.RandomPkg.all;

entity tb_dsp_nci_spec_analyzer_1_0 is
    GENERIC(
        --g_fft_size                : integer := 8192;
        g_enable_pattern          : integer ; -- default to no clocks between enables.
        g_axis_wait_pattern       : integer ; -- default don't wait.
        g_aximm_poll_rate         : integer ; -- clocks to wait between polling of fifo count
        g_wb_factor               : integer ;
        g_in_dat_w                : integer ;
        g_is_xilinx               : boolean := false;
        -- generics for rTwoSDF
        runner_cfg : string;
        output_path : string
        --tb_path : string

    );
end tb_dsp_nci_spec_analyzer_1_0;

architecture tb_dsp_nci_spec_analyzer_1_0_arch of tb_dsp_nci_spec_analyzer_1_0 is
signal clk                  : std_logic;
signal rst                  : std_logic;
signal endsim               : std_logic := '0';
signal aximm_clk            : std_logic;    
shared variable rv          : RandomPType;
constant axil_bus           : bus_master_t := new_bus(data_length => 32, address_length => 32);
signal aximm_c_to_w         : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c         : t_axi_mm_lite32_w_to_c;
signal words_expected_sig   : integer;

constant c_data_length              : integer := (g_in_dat_w*2)*g_wb_factor;
constant c_tstrb_tkeep_length       : integer := integer(ceil(real(c_data_length)/8.0));
constant c_tuser_length             : integer := 1;
constant c_tid_length               : integer := 1;
constant c_tdest_length             : integer := 1;


signal data_to_nci          : t_axi_s_c_to_w(tdata(c_data_length-1 downto 0),tstrb(c_tstrb_tkeep_length-1 downto 0),tkeep(c_tstrb_tkeep_length-1 downto 0),tid(c_tid_length-1 downto 0),tuser(c_tuser_length-1 downto 0),tdest(c_tdest_length-1 downto 0));
signal ready_from_nci       : t_axi_s_w_to_c;
signal data_cnt             : integer;
signal data_cnt_aximm       : integer;

signal speca_tready         : t_axi_s_w_to_c;
signal speca_out            : t_axi_s_c_to_w(tdata(31 downto 0),tstrb(3 downto 0),tkeep(3 downto 0),tid(c_tid_length-1 downto 0),tuser(c_tuser_length-1 downto 0),tdest(c_tdest_length-1 downto 0));
signal num_words_to_read_sig  : integer; -- @suppress "signal num_words_to_read_sig is never read"
signal word_in_packet : integer;
begin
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
  aximmclk_gen : process
  begin
    aximm_clk <= '0';
    wait for 10 ns;
    aximm_clk <= '1';
    wait for 10 ns;
    if endsim='1' then
      wait;
    end if;
  end process aximmclk_gen;


	p_vunit : PROCESS
    variable line_var           : line;
    file text_file              : text;
    --file textR_file             : text;
    variable temp_number        : integer;
    variable temp_slv           : std_logic_Vector(31 downto 0);
    variable fftsize            : integer;
    variable nci_func           : integer;
    variable offset             : integer;
    variable num_words_to_read  : integer;
    variable frames_per_output  : integer;
    variable words_expected     : integer;
    variable dataI              : signed (g_in_dat_w-1 downto 0);
    variable dataQ              : signed (g_in_dat_w-1 downto 0);
    variable expected_words_aximm : integer;
    variable expected_words_axis  : integer;
    variable use_aximm            : boolean;
    variable use_axis             : boolean;
    variable packet_idx           : integer := 0;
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
    wait for 1000 nS;
    rst <= '0';
    wait until rising_edge(clk);
    wait for 2000 nS;

    temp_slv := x"0000FFFF";
    write_bus(net,axil_bus,c_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO_ADDR+c_AXIMM_FIFO_FPGA_TO_SW_INPUTRESET_ADDR+c_AXIMM_RESET_RESETCONTROL_ADDR,temp_slv,"1111");
    wait for 1 us;
    read_bus(net,axil_bus,c_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO_ADDR+c_AXIMM_FIFO_FPGA_TO_SW_INPUTRESET_ADDR+c_AXIMM_RESET_RESETSTATUS_ADDR,temp_slv);
    report "Fifo Reset Release Status = 0x" & to_hstring(temp_slv) severity note;

    wait until rising_edge(clk);
    wait until rising_edge(clk);
    wait until rising_edge(clk);
    wait until rising_edge(clk);

    -- First we need to read the register file in from python
    file_open(text_file,output_path & "/" & "input_regs.txt",READ_MODE);
    -- The Reg file has the following fields
    -- W0 Function To Test
    -- W1 Frames per output
    -- W2 Offset
    -- W3 use_Aximm 0=false,1=true
    -- W4 use_axis 0=false,1=true
    -- w5-W6 unused spare
    -- W7 0xFEEDBEEF (2129510127) magic word
    readline(text_file,line_var);
    read(line_var,temp_number);
    nci_func := temp_number;
    
    readline(text_file,line_var);
    read(line_var,temp_number);
    frames_per_output := temp_number;

    readline(text_file,line_var);
    read(line_var,temp_number);
    offset := temp_number;

    readline(text_file,line_var);
    read(line_var,temp_number);
    if temp_number=0 then
      use_aximm := false;
    else
      use_aximm := true;
    end if;

    readline(text_file,line_var);
    read(line_var,temp_number);
    if temp_number=0 then
      use_axis := false;
    else
      use_axis := true;
    end if;
    for n in 5 to 6 loop
        -- Read in the spare fields and verify = 0
        readline(text_file,line_var);
        read(line_var,temp_number);
        check(temp_number=0,"tb_dsp_nci_spec_analyzer_1_0: Spare header fields must be 0");
    end loop;
    -- Word=7 Read in the magic word
    readline(text_file,line_var);
    read(line_var,temp_number);
    check(temp_number=2129510127,"tb_dsp_nci_spec_analyzer_1_0: Magic word must be 0x7EEDBEEF");
    -- write the offset into the hardware
    temp_slv := std_logic_vector(to_signed(offset,32));
    write_bus(net,axil_bus,c_DSP_NCI_SPEC_ANALYZER_OFFSET_ADDR,temp_slv,"1111");
    -- write the mode/frames_per_output into the hardware
    temp_slv(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_FUNCTION_SELECT_OFFSET+3 downto c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_FUNCTION_SELECT_OFFSET) := std_logic_vector(to_unsigned(nci_func,4));
    if use_axis then
      temp_slv(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_AXIS_ENABLE_OFFSET) := '1';
    else
      temp_slv(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_AXIS_ENABLE_OFFSET) := '1';
    end if;
    if use_aximm then
      temp_slv(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_AXIMM_ENABLE_OFFSET) := '1';
    else
      temp_slv(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_AXIMM_ENABLE_OFFSET) := '1';
    end if;    
    temp_slv(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_FFT_FRAMES_PER_OUTPUT_OFFSET+15 downto c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_FFT_FRAMES_PER_OUTPUT_OFFSET) := std_logic_vector(to_unsigned(frames_per_output,16));
    write_bus(net,axil_bus,c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_ADDR,temp_slv,"1111");
    wait for 1000 ns;
    wait until clk'event and clk='1';
    -- the act of doing that should "prime the pump" of the NCI block
    -- so we should be ready to send some data.
    file_close(text_file);
    file_open(text_file,output_path & "/" & "input_data.txt",READ_MODE);
    -- The input data, input_data.txt, has the following format
    -- header (first 8 integers):
    -- <fftsize>
    -- <g_in_dat_w>
    -- <num_words_to_read>
    -- 0 (spare)
    -- 0 (spare)
    -- 0 (spare)
    -- 0 (spare)
    -- 2122219905 (Magic Header End field 0x7E7E8181)
    -- folllowed 2*num_words_to_read integers.
    -- Data is in I first, then Q as 32-bit signed values (we'll actually use less than 32-bits)
    
    -- Read the Header into VHDL
    -- Word 0= FFTsize
    readline(text_file,line_var);
    read(line_var,temp_number);
    --check(temp_number=fftsize,"tb_dsp_nci_spec_analyzer_1_0: Unexpected FFTsize in input data");
    fftsize := temp_number;
    -- Word 1= g_in_dat_w (bits of data for each I and Q)
    readline(text_file,line_var);
    read(line_var,temp_number);
    check(temp_number=g_in_dat_w,"tb_dsp_nci_spec_analyzer_1_0: Unexpected Input Data width");
    check(temp_number<=32,"tb_dsp_nci_spec_analyzer_1_0: Testbench only supports 32 bit or less inputs!");
    -- Word 2= num_words_to_read (number of I/Q pairs
    readline(text_file,line_var);
    read(line_var,words_expected);
    check(words_expected>0,"tb_dsp_nci_spec_analyzer_1_0: Data Length must be greater than 0");
    check((words_expected mod fftsize)=0,"tb_dsp_nci_spec_analyzer_1_0: Length of data must be a multiple of FFTsize");
    check(((words_expected/fftsize) mod frames_per_output)=0,"tb_dsp_nci_spec_analyzer_1_0: Length of data must be a multiple of FFTsize AND frames_per_output");
    words_expected_sig <= (words_expected/frames_per_output); --Tell the read size how many words are expected on the output.
    
    for n in 3 to 6 loop
        -- Read in the spare fields and verify = 0
        readline(text_file,line_var);
        read(line_var,temp_number);
        check(temp_number=0,"tb_dsp_nci_spec_analyzer_1_0: Spare header fields must be 0");
    end loop;
    -- Word=7 Read in the magic word
    readline(text_file,line_var);
    read(line_var,temp_number);
    check(temp_number=2122219905,"tb_dsp_nci_spec_analyzer_1_0: Magic word must be 0x7E7E8181");

    -- Read The Data
    num_words_to_read := words_expected;
    word_in_packet <= 0;
    check((fftsize mod g_wb_factor)=0, "tb_dsp_nci_spec_analyzer_1_0:Test Bench does not support packing, so fftsize must be a multiple of wbfactor");
    loop
      exit when endfile(text_file);

      for idx in 1 to g_wb_factor loop
        -- we need to form the large word when operating in wb modes.
        readline(text_file,line_var);
        read(line_var,temp_number);
        dataI       := to_signed(temp_number,g_in_dat_w);
        readline(text_file,line_var);
        read(line_var,temp_number);
        dataQ       := to_signed(temp_number,g_in_dat_w);
        data_to_nci.tdata((idx*(2*g_in_dat_w)-1) downto ((idx-1)*(2*g_in_dat_w))) <= std_logic_vector(dataI) & std_logic_vector(dataQ);
        num_words_to_read_sig <= num_words_to_read;
        num_words_to_read := num_words_to_read - 1;
        
      end loop;
      -- since num_words is pre-decremented... the last word should end up at a multiple of the fftsize again.    
      if (num_words_to_read mod fftsize)=0 then
        data_to_nci.tlast <= '1';
      else
        data_to_nci.tlast <= '0';
      end if;
      data_to_nci.tkeep  <= (others => '1');
      data_to_nci.tstrb  <= (others => '1');
      data_to_nci.tvalid <= '1';

      wait until rising_edge(clk) and ready_from_nci.tready='1';
      if data_to_nci.tlast='1' then
        word_in_packet <= 0;
        report "Input Packet #" & integer'image(packet_idx) & " sent!" severity note;
        packet_idx := packet_idx + 1;
      else
        word_in_packet <= word_in_packet +1;
      end if;
      data_to_nci.tvalid      <= '0';
      enable_pattern;
      
      exit when num_words_to_read=0;
    end loop;
    file_close(text_file);
    if use_aximm then
      expected_words_aximm := words_expected/frames_per_output;
    else
      expected_words_aximm := 0;
    end if;
    if use_axis then
      expected_words_axis := words_expected/frames_per_output;
    else
      expected_words_axis := 0;
    end if; 
    -- All the data has been sent to the NCI module
    -- Wait 16 * g_fftsize_log2 clocks and then verify we received all data
    -- 16 is assumed based on generics for delay.
    for reportidx in 1 to 256 loop
      for n in 1 to (fftsize) loop
        wait until rising_edge(clk);
      end loop;
      report "Data_cnt=" & integer'image(data_cnt) & " words_expected=" & integer'image(expected_words_axis) severity note;
      report "data_cnt_aximm=" & integer'image(data_cnt_aximm) & " words_expected=" & integer'image(expected_words_aximm) severity note;
      exit when (data_cnt>=expected_words_axis) and (data_cnt_aximm>=expected_words_aximm);
    end loop;
    report "Data_cnt=" & integer'image(data_cnt) & " words_expected=" & integer'image(expected_words_axis) severity note;
    check(data_cnt>=expected_words_axis,"tb_dsp_nci_spec_analyzer_1_0: Data output count less than input data/frames_per_output");
    report "data_cnt_aximm=" & integer'image(data_cnt_aximm) & " words_expected=" & integer'image(expected_words_aximm) severity note;
    check(data_cnt_aximm>=expected_words_aximm,"tb_dsp_nci_spec_analyzer_1_0: Data aximm output count less than input data/frames_per_output");
    endsim  <= '1';
		test_runner_cleanup(runner);
		wait;
	END PROCESS p_vunit;

  uut : entity work.dsp_nci_spec_analyzer_1_0
    generic map(
      g_is_xilinx              => g_is_xilinx,
      g_wb_factor              => g_wb_factor,
      g_accum_width            => 52,
      g_max_cells              => 8192,
      g_engine_buffer_depth    => 1024,
      g_use_tid                => false,
      g_use_tuser              => false,
      g_use_tdest              => false
    )
    port map(
      i_clk           => clk,
      i_datain_axis   => data_to_nci,
      o_datain_tready => ready_from_nci,
      o_speca_out     => speca_out,
      i_speca_tready  => speca_tready,
      i_aximm_clk     => aximm_clk,
      i_aximm_reset   => rst,
      i_aximm_c_to_w  => aximm_c_to_w,
      o_aximm_w_to_c  => aximm_w_to_c
    );
   

  axis_data_save_tready : process (clk)
  variable tready_count : integer := 0;

  begin
    if rising_edge(clk) then
      
      case g_axis_wait_pattern is
        when 0 =>
          speca_tready.tready <= '1';
        when 1 =>
          speca_tready.tready <= rv.RandSlv(1)(1);
        when 2 =>
          if tready_count>=1 then
            speca_tready.tready <= '1';
            tready_count := 0;
          else
            speca_tready.tready <= '0';
            tready_count := tready_count +1;
          end if;
        when 3 =>
          if tready_count>=10  then
            speca_tready.tready <= '1';
            tready_count := 0;
          else
            speca_tready.tready <= '0';
            tready_count := tready_count +1;
          end if;          
        when others =>
          if tready_count>=100 then
            speca_tready.tready <= '1';
            tready_count := 0;
          else
            speca_tready.tready <= '0';
            tready_count := tready_count +1;
          end if;
      end case;
      if rst='1' then
        tready_count := 0;
        speca_tready.tready <= '0';
      end if;
    end if;
  end process axis_data_save_tready;

  axis_data_save_proc : process
  variable line_var           : line;
  file output_file            : text;
  variable temp_number        : integer;
  variable pcknum             : integer := 0;
  begin
    data_cnt          <= 0; -- Reset our Data counter
    wait until rising_edge(clk) and rst='0';
    file_open(output_file,output_path & "/" & "output_data_axis.txt",WRITE_MODE);
    loop
      exit when endsim='1';
      wait until falling_edge(clk) and speca_out.tvalid='1' and speca_tready.tready='1'; -- read data on falling clocks to avoid delta issues.
      temp_number := 0;
      -- write the flags as it's own 32-bit word bit0=start bit1=tlast
      if speca_out.tstart='1' then
        temp_number   := temp_number + 1;
        report "AXIS Packet started! Packet Number #" & integer'image(pcknum) severity note;
      end if;
      if speca_out.tlast='1' then
        temp_number   := temp_number + 2;
        report "AXIS Packet ended! Packet Number #" & integer'image(pcknum) severity note;
        pcknum := pcknum + 1;
      end if;
      write(line_var,temp_number);
      writeline(output_file,line_var);
      temp_number     := to_integer(signed(speca_out.tdata));
      write(line_var,temp_number);
      writeline(output_file,line_var);
      data_cnt        <= data_cnt + 1;
      exit when data_cnt>=words_expected_sig;
    end loop;
    file_close(output_file);
    wait;
  end process axis_data_save_proc;

  aximm_data_save_proc : process
  variable line_var           : line;
  file output_file            : text;
  variable temp_number        : integer;
  variable temp_slv           : std_logic_vector(31 downto 0);
  variable fifo_count_temp    : integer;
  variable datacnt_var        : integer := 0;
  begin
    --data_cnt_aximm          <= 0; -- Reset our Data counter
    datacnt_var               := 0;
    wait until rising_edge(clk) and rst='0';
    wait for 5000 ns;
    file_open(output_file,output_path & "/" & "output_data_aximm.txt",WRITE_MODE);
    loop
      exit when endsim='1';
      --first poll the fifo count register
      read_bus(net,axil_bus,c_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO_ADDR+c_AXIMM_FIFO_FPGA_TO_SW_FIFO_COUNT_ADDR,temp_slv);
      fifo_count_temp := to_integer(unsigned(temp_slv));
      if fifo_count_temp>0 then
        report "Reading " & integer'image(fifo_count_temp) & " from AXIMM Fifo" severity note;
      end if;
      while fifo_count_temp>0 loop
        -- there's data to read let's get that
        read_bus(net,axil_bus,c_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO_ADDR+c_AXIMM_FIFO_FPGA_TO_SW_FIFO_DATA_ADDR,temp_slv);
        temp_number := to_integer(signed(temp_slv));
        write(line_var,temp_number);
        writeline(output_file,line_var);
        fifo_count_temp := fifo_count_temp -1;
        datacnt_var        := datacnt_var + 1;
        data_cnt_aximm     <= datacnt_var;
      end loop;
      -- now loop for some number of clocks to rate limit
      for clkidx in 1 to g_aximm_poll_rate loop
        data_cnt_aximm     <= datacnt_var;
        wait until rising_edge(aximm_clk);
      end loop;     
      exit when datacnt_var>=words_expected_sig;
    end loop;
    data_cnt_aximm     <= datacnt_var;
    file_close(output_file);
    wait;
  end process aximm_data_save_proc;
            
  axi_lite_master_inst: entity vunit_lib.axi_lite_master
    generic map (
      bus_handle => axil_bus)
    port map (
      aclk    => aximm_clk,
      arready => aximm_w_to_c.arready,
      arvalid => aximm_c_to_w.arvalid,
      unsigned(araddr)  => aximm_c_to_w.araddr,
      rready  => aximm_c_to_w.rready,
      rvalid  => aximm_w_to_c.rvalid,
      rdata   => aximm_w_to_c.rdata,
      rresp   => aximm_w_to_c.rresp,
      awready => aximm_w_to_c.awready,
      awvalid => aximm_c_to_w.awvalid,
      unsigned(awaddr)  => aximm_c_to_w.awaddr,
      wready  => aximm_w_to_c.wready,
      wvalid  => aximm_c_to_w.wvalid,
      wdata   => aximm_c_to_w.wdata,
      wstrb   => aximm_c_to_w.wstrb,
      bvalid  => aximm_w_to_c.bvalid,
      bready  => aximm_c_to_w.bready,
      bresp   => aximm_w_to_c.bresp);

end;