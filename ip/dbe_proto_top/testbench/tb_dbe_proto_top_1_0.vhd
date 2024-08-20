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

library vunit_lib; 
context vunit_lib.vunit_context;
context vunit_lib.vc_context;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use work.dbe_proto_top_cheby_1_0_consts_pkg.all;
use siriushdl.dsp_nci_spec_analyzer_cheby_1_0_consts_pkg.all;
use siriushdl.math_casper_wb_fft_dbe_axi_cheby_1_0_consts_pkg.all;
use siriushdl.dbe_input_processor_cheby_1_0_consts_pkg.all;
use siriushdl.jesd_input_processor_with_aximm_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_reset_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_fifo_fpga_to_sw_cheby_1_0_consts_pkg.all;
use siriushdl.pkg_dsp_nci_def.all;
use siriushdl.pkg_math_casper_wb_fft_def.all;
use siriushdl.pkg_dbe_input_processor_def.all;
use siriushdl.pkg_aximm_fpga_version_def.all;
use siriushdl.pkg_testbench_def.all;

entity tb_dbe_proto_top_1_0 is
	generic (
    g_expected_output_data : integer;
    g_max_simulation_length_us : integer;
    runner_cfg : string;
    output_path : string);
end entity tb_dbe_proto_top_1_0;

architecture tb_dbe_proto_top_1_0_arch of tb_dbe_proto_top_1_0 is
signal jclk                     : std_logic;
signal oclk                     : std_logic;
signal end_sim                  : std_logic;
signal pps                      : std_logic;
signal gen_data                 : std_logic;

constant c_jesd_input_mux_cnt   : integer := 1;
constant c_input_processor_cnt  : integer := 2;
--constant c_input_samples_wide   : integer := 40;
--constant c_sample_Width         : integer := 12;
--constant c_output_samples_wide  : integer := 16;





signal aximm_clk                : std_logic;
signal aximm_reset              : std_logic;
signal aximm_c_to_w             : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c             : t_axi_mm_lite32_w_to_c;
constant axil_bus               : bus_master_t := new_bus(data_length => 32, address_length => 32);

signal data_cnt_aximm           : integer;
signal words_expected_sig       : integer := g_expected_output_data;
signal data_gen_complete_n      : unsigned((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0);
signal validated_pps            : std_logic_vector(c_input_processor_cnt-1 downto 0);

constant c_build_rom_filename   : string := tb_path(runner_cfg) & "../../aximm_fpga_version/testbench/dpram_init.txt";

constant c_ddr_address_width    : integer := 33;

signal aximmf_c_to_w            : t_axi_mm_full_c_to_w(awaddr(31 downto 0), awid(3 downto 0), wdata(127 downto 0), wstrb(15 downto 0), araddr(31 downto 0), arid(3 downto 0));
signal aximmf_w_to_c            : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(127 downto 0), rid(3 downto 0)); -- @suppress "signal aximmf_w_to_c is never read"
signal ddra_clock               : std_logic;
signal ddra_c_to_w              : t_axi_mm_full_c_to_w(awaddr(c_ddr_address_width-1 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(c_ddr_address_width-1 downto 0), arid(3 downto 0)); -- @suppress "signal ddra_c_to_w is never read"
signal ddra_w_to_c              : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));

signal ddrb_clock               : std_logic;
signal ddrb_c_to_w              : t_axi_mm_full_c_to_w(awaddr(c_ddr_address_width-1 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(c_ddr_address_width-1 downto 0), arid(3 downto 0)); -- @suppress "signal ddrb_c_to_w is never read"
signal ddrb_w_to_c              : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));


signal j204_phy_data            : slv_array(1 downto 0)(255 downto 0);
signal j204_phy_data_ready      : slv_array(1 downto 0)(7 downto 0) := (others => (others => '1'));
signal j204_status              : std_logic_vector(31 downto 0);
signal j204_phy_reset           : std_logic;
signal jesd_pllreset            : std_logic;
signal j204_sys_ref             : std_logic;
signal oclk_div2                : std_logic;
signal oclk_div3                : std_logic;


begin
validated_pps <= <<signal .uut_new.validated_pps : std_logic_vector(1 downto 0)>>;
words_expected_sig <= g_expected_output_data;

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
-- Generate a ~550Mhz clock
begin
  oclk <= '0';
  wait for 0.91 ns;
  oclk <= '1';
  wait for 0.91 ns;
  oclk <= '0';
  if end_sim='1' then
    wait;
  end if;
end process oclk_proc;

oclkd2_proc : process
-- Generate a ~550Mhz clock
begin
  oclk_div2 <= '0';
  wait for 1.82 ns;
  oclk_div2 <= '1';
  wait for 1.82 ns;
  oclk_div2 <= '0';
  if end_sim='1' then
    wait;
  end if;
end process oclkd2_proc;
oclkd3_proc : process
-- Generate a ~550Mhz clock
begin
  oclk_div3 <= '0';
  wait for 2.73 ns;
  oclk_div3 <= '1';
  wait for 2.73 ns;
  oclk_div3 <= '0';
  if end_sim='1' then
    wait;
  end if;
end process oclkd3_proc;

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

ddrclkA_gen : process
begin
  ddra_clock <= '0';
  wait for 1.5 nS;
  ddra_clock <= '1';
  wait for 1.5 nS;
  if end_sim='1' then
    wait;
  end if;
end process ddrclkA_gen;

ddrclkB_gen : process
begin
  ddrb_clock <= '1';
  wait for 1.5 nS;
  ddrb_clock <= '0';
  wait for 1.5 nS;
  if end_sim='1' then
    wait;
  end if;
end process ddrclkB_gen;


pps_gen : process
begin
  --assume 10% duty cycle with settings as is...
  -- Use 1ms instead of 1hz eg this is really a 1000pps, instead of 1pps.
  pps <= '0';
  wait for 100 us;
  pps <= '1';
  report "1pps!" severity note;
  wait for 100 us;
  pps <= '0';
  wait for 800 us;
  if end_sim='1' then
    wait;
  end if;
end process pps_gen;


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

uut_new : entity work.dbe_proto_top_1_0
  generic map(
    g_build_year              => 2024,
    g_build_month             => 03,
    g_build_day               => 04,
    g_build_hour              => 06,
    g_build_minute            => 30,
    g_build_second            => 00,
    g_build_flags             => x"7E",
    g_build_major_version     => 0,
    g_build_minor_version     => 1,
    g_build_patch_version     => 2,
    g_build_git_hash          => x"DEADBEEF",
    g_build_rom_filename      => c_build_rom_filename,
    g_is_xilinx               => false,
    g_fft_size                => 8192,
    g_ddr_address_width       => c_ddr_address_width
  )
  port map(
    i_pps_no_clock            => pps,
    i_dsp_pll_lock            => '1',
    i_jesd_fpga_pll_lock      => '1',
    i_sys_pll_lock            => '1',
    i_jesd_locked_to_ref      => '1',
    i_jesd_locked_to_data     => '1',
    i_j204_phy_clk            => jclk,
    i_j204_phy_data           => j204_phy_data,
    i_j204_phy_data_ready     => j204_phy_data_ready,
    i_j204_status             => j204_status,
    o_j204_phy_reset          => j204_phy_reset,
    o_jesd_pllreset           => jesd_pllreset,
    i_sys_ref                 => j204_sys_ref,
    i_j204_frame_clk          => jclk,
    i_aximm_clk               => aximm_clk,
    i_aximm_reset             => aximm_reset,
    i_aximm_c_to_w            => aximm_c_to_w,
    o_aximm_w_to_c            => aximm_w_to_c,
    i_aximmf_c_to_w           => aximmf_c_to_w,
    o_aximmf_w_to_c           => aximmf_w_to_c,
    i_dsp_clk                 => oclk,
    i_dsp_clk_div2            => oclk_div2,
    i_dsp_clk_div3            => oclk_div3,
    i_ddra_clock              => ddra_clock,
    o_ddra_c_to_w             => ddra_c_to_w,
    i_ddra_w_to_c             => ddra_w_to_c,
    i_ddrb_clock              => ddrb_clock,
    o_ddrb_c_to_w             => ddrb_c_to_w,
    i_ddrb_w_to_c             => ddrb_w_to_c
  );



-- Test bench doesn't implement The data collector yet, so just tie off the enables/ready signals, since the data collector isn't enabled this should be fine.
aximmf_c_to_w.arvalid <= '0';
aximmf_c_to_w.awvalid <= '0';
aximmf_c_to_w.bready <= '0';
aximmf_c_to_w.rready <= '0';
aximmf_c_to_w.wvalid <= '0';
ddra_w_to_c.arready <= '0';
ddra_w_to_c.awready <= '0';
ddra_w_to_c.bvalid  <= '0';
ddra_w_to_c.rvalid  <= '0';
ddra_w_to_c.wready  <= '0';
ddrb_w_to_c.arready <= '0';
ddrb_w_to_c.awready <= '0';
ddrb_w_to_c.bvalid  <= '0';
ddrb_w_to_c.rvalid  <= '0';
ddrb_w_to_c.wready  <= '0';



data_generator_gen : for idx in 0 to (c_jesd_input_mux_cnt*c_input_processor_cnt)-1 generate
begin
  dgen_proc : Process
  begin
    data_gen_complete_n(idx)  <= '1';
    wait until aximm_clk'event and gen_data='1';
    report "Data Generator not implemented" severity failure;
    --GenJESDData(output_path & "/" & "DataInput" & integer'image(idx) & ".txt",jclk,pps,jdata(idx),jdata_valid(idx),jdata_tready(idx),jdata_link_ready(idx),cmd_data(idx),cmd_valid(idx),cmd_tready(idx));
    data_gen_complete_n(idx)  <= '0';
    wait;
  end process dgen_proc;
end generate data_generator_gen;



tb_main_proc : process
variable nci_settings     : t_nci_settings;
variable fft_settings     : t_fft_settings;
variable input_settings   : t_input_proc_settings;
variable onesl            : std_logic := '1';
begin
  onesl := '1';
  test_runner_setup(runner, runner_cfg);
  while test_suite loop
    end_sim             <= '0';
    gen_data            <= '0';
    --reset_oclk          <= '1';
    aximm_reset         <= '1';
    --reset_jclk          <= '1';
    wait for 1 us;
    wait until oclk'event and oclk='1';
    --reset_oclk          <= '0';
    wait until jclk'event and jclk='1';
    --reset_jclk          <= '0';
    wait until aximm_clk'event and aximm_clk='1';
    aximm_reset         <= '0';
    wait for 1 us;
    -- use aximm to release reset in all Modules!
    report "Releasing resets" severity note;
    -- Release the resets in the AXIMM FIFO to sw block inside the nci block.
    -- starting from the end of the pipeline and working backwards
    set_nci_reset(false,c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR,net,axil_bus);
    set_nci_fifo_reset(false,c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR,net,axil_bus);
    
    -- Release the resets in the FFT
    set_fft_reset(false,c_DBE_PROTO_TOP_FFT_PROCESSOR_ADDR,net,axil_bus);
   
    -- Release the Input Block Resets
    set_input_proc_reset(false,c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR,net,axil_bus);
    report "Verifying FPGA version" severity note;
    -- Verify we have correct FPGA versions
    verify_fpga_version(2024,03,04,06,30,00,x"7E",0,1,2,x"DEADBEEF",c_DBE_PROTO_TOP_FPGA_VER_ADDR,net,axil_bus);

    report "Configuring FFT" severity note;
    fft_settings := read_fft_settings(output_path & "/" & "fft_input_regs.txt");
    set_fft_settings(fft_settings,c_DBE_PROTO_TOP_FFT_PROCESSOR_ADDR,net,axil_bus);
    
    
    report "Configuring NCI" severity note;
    nci_settings := read_nci_settings(output_path & "/" & "nci_input_regs.txt");
    set_nci_settings(nci_settings,c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR,net,axil_bus);

    if run("Basic_Streaming_Test") then
      report "Exeucting Basic Streaming" severity note;
      input_settings.mux_control          := (others => 0);
      input_settings.resize_message_size  := (others => (fft_settings.fft_size));
      input_settings.resize_input_mapping := (others => 1);
      input_settings.length_of_second     := (others => 200000);
      input_settings.delay_time           := (others => 199960);
      input_settings.stream_number        := (others => x"DEADBEEF");
      input_settings.epoch_sec            := (others => x"12345678");
      input_settings.sample_count         := (others => x"00000000");
      report "Configuring Input Proc" severity note;
      set_input_proc_settings(input_settings,c_input_processor_cnt,c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR,net,axil_bus);
      for input_proc_idx in 0 to c_input_processor_cnt-1 loop
        start_input_proc_channel(input_proc_idx,input_proc_idx,true,false,0,c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR,net,axil_bus);
      end loop;
      gen_data  <= '1';
      wait for 400 us;
      wait until aximm_clk'event and aximm_clk='1';
      for input_proc_idx in 0 to c_input_processor_cnt-1 loop
        report "Starting Input processing Channel" severity note;
        start_input_proc_channel(input_proc_idx,input_proc_idx,false,true,0,c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR,net,axil_bus);
      end loop;
    end if;
    for idx in 1 to g_max_simulation_length_us loop
      report "DataCnt_aximm = " & integer'image(data_cnt_aximm) & " expected >= " & integer'image(words_expected_sig) severity note;
      exit when data_cnt_aximm>=words_expected_sig;
      wait for 1 us;
    end loop;
    check(data_cnt_aximm>=words_expected_sig,"Not enough output data from AXIMM found");

    -- do a final error bit check
    report "Checking Resize Processor" severity note;
    check_resize_processor(c_input_processor_cnt/2,c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR,net,axil_bus);
    report "Checking FFT Processor" severity note;
    check_fft_status(c_DBE_PROTO_TOP_FFT_PROCESSOR_ADDR,net,axil_bus);
    report "Checking NCI Processor" severity note;
    check_nci_status(c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR,net,axil_bus);
    report "Checking Input Processor 0" severity note;
    check_input_processor(onesl,onesl,0,data_gen_complete_n(0),c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR,net,axil_bus);
    report "Checking Input Processor 1" severity note;
    check_input_processor(onesl,onesl,1,data_gen_complete_n(1),c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR,net,axil_bus);
    report "Ending Simulation" severity note;
    end_sim <= '1';

    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end loop;
end process tb_main_proc;

aximm_data_save_proc : process
begin
  nci_aximm_data_save(aximm_clk,aximm_reset,data_cnt_aximm,words_expected_sig,end_sim,10,output_path & "/" & "nci_aximm_output_data.txt",c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR,net,axil_bus);
  wait;
end process aximm_data_save_proc;




-- Check status registers at each 1pps boundary
ip_axi_read_generate : for input_proc_idx in 0 to c_input_processor_cnt-1 generate
  read_axi_status : process

  variable first_pps_rxed   : std_logic_vector(c_input_processor_cnt-1 downto 0) := (others => '0');
  variable second_pps_rxed  : std_logic_vector(c_input_processor_cnt-1 downto 0) := (others => '0');

  begin
      wait until falling_edge(jclk) and validated_pps(input_proc_idx)='1';
      if end_sim='0' then
        check_input_processor(first_pps_rxed(input_proc_idx),second_pps_rxed(input_proc_idx),input_proc_idx,data_gen_complete_n(input_proc_idx),c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR,net,axil_bus);
      else
        wait;
      end if;
  end process read_axi_status;
end generate ip_axi_read_generate;

read_resize_axi_status : process
begin
  wait until falling_edge(jclk) and validated_pps(0)='1';
  if end_sim='0' then
    check_resize_processor(c_input_processor_cnt/2,c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR,net,axil_bus);
  else
    wait;
  end if;
end process;

read_fft_axi_status : process
begin
  wait until falling_edge(jclk) and validated_pps(0)='1';
  if end_sim='0' then
    check_fft_status(c_DBE_PROTO_TOP_FFT_PROCESSOR_ADDR,net,axil_bus);
  else
    wait;
  end if;
end process;

read_nci_axi_status : process
begin
  wait until falling_edge(jclk) and validated_pps(0)='1';
  if end_sim='0' then
    check_nci_status(c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR,net,axil_bus);
  else
    wait;
  end if;
end process;

end architecture tb_dbe_proto_top_1_0_arch;
