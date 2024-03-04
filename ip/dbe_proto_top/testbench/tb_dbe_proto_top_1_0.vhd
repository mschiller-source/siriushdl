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

entity tb_dbe_proto_top_1_0 is
	generic (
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
constant c_input_samples_wide   : integer := 40;
constant c_sample_Width         : integer := 12;
constant c_output_samples_wide  : integer := 16;

signal jdata                    : slv_array((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0)((c_input_samples_wide*c_sample_Width)-1 downto 0);
signal jdata_valid              : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0);
signal jdata_tready             : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0); 
signal jdata_link_ready         : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0) := (others => '0');
signal cmd_valid                : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0) := (others => '0');
signal cmd_data                 : slv_array((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0)(23 downto 0);
signal cmd_tready               : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0); 



signal aximm_clk                : std_logic;
signal aximm_reset              : std_logic;
signal aximm_c_to_w             : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c             : t_axi_mm_lite32_w_to_c;
constant axil_bus               : bus_master_t := new_bus(data_length => 32, address_length => 32);


begin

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
-- Generate a 625Mhz clock
begin
  oclk <= '0';
  wait for 0.8 ns;
  oclk <= '1';
  wait for 0.8 ns;
  oclk <= '0';
  if end_sim='1' then
    wait;
  end if;
end process oclk_proc;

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


uut : entity work.dbe_proto_top_1_0
  generic map(
    g_build_year              => 2024,
    g_build_month             => 03,
    g_build_day               => 04,
    g_build_hour              => 06,
    g_build_minute            => 30,
    g_build_second            => 00,
    g_build_flags             => "7E",
    g_build_major_version     => 0,
    g_build_minor_version     => 1,
    g_build_patch_version     => 2,
    g_build_git_hash          => "DEADBEEF",
    g_build_rom_filename      => tb_path(runner_cfg) & "../../aximmm_fpga_version/testbench/dpram_init.txt",
    g_jesd_input_mux_cnt      => c_jesd_input_mux_cnt,
    g_input_processor_cnt     => c_input_processor_cnt,
    g_is_xilinx               => false,
    g_fft_size                => 8192,
    g_input_samples_wide      => c_input_samples_wide,
    g_sample_width            => c_sample_Width,
    g_output_samples_wide     => c_output_samples_wide
  )
  port map(
    i_pps_no_clock            => pps,
    i_j204_rx_clk             => jclk,
    --i_j204_rx_rst             => i_j204_rx_rst,
    i_j204c_rx_avst_data      => jdata,
    i_j204c_rx_avst_valid     => jdata_valid,
    o_j204c_rx_avst_ready     => jdata_tready,
    i_j204c_link_ready        => jdata_link_ready,
    i_j204c_rx_cmd_data       => cmd_data,
    i_j204c_rx_cmd_valid      => cmd_valid,
    o_j204c_rx_cmd_ready      => cmd_tready,
    i_aximm_clk               => aximm_clk,
    i_aximm_reset             => aximm_reset,
    i_aximm_c_to_w            => aximm_c_to_w,
    o_aximm_w_to_c            => aximm_w_to_c,
    i_dsp_clk                 => oclk
  );

tb_main_proc : process
variable d_to_write_aximm : std_logic_vector(31 downto 0);
variable a_to_write_aximm : natural;
variable d_read           : std_logic_vector(31 downto 0);
variable nci_settings     : t_nci_settings;
variable fft_settings     : t_fft_settings;
begin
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

    -- Release the resets in the AXIMM FIFO to sw block inside the nci block.
    -- starting from the end of the pipeline and working backwards
    set_nci_reset(false,c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR,net,axil_bus);
    set_nci_fifo_reset(false,c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR,net,axil_bus);
    
    -- Release the resets in the FFT
    set_fft_reset(false,c_DBE_PROTO_TOP_FFT_PROCESSOR_ADDR,net,axil_bus);
   
    -- Release the Input Block Resets
    d_to_write_aximm := x"0000FFFF";
    write_bus(net,axil_bus,c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR+c_DBE_INPUT_PROCESSOR_DBEINPUTRESETGEN_ADDR+c_AXIMM_RESET_RESETCONTROL_ADDR,d_to_write_aximm,"1111");
    wait for 1 us;
    read_bus(net,axil_bus,c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR+c_DBE_INPUT_PROCESSOR_DBEINPUTRESETGEN_ADDR+c_AXIMM_RESET_RESETSTATUS_ADDR,d_read);
    report "Input Reset Release Status = 0x" & to_hstring(d_read) severity note;
    
 

    if run("Basic_Streaming_Test") then
      -- Configure the NCI settings based on the python generated input regs file
      nci_settings := read_nci_settings(output_path & "/nci_input_regs.txt");
      set_nci_settings(nci_settings,c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR,net,axil_bus);
      -- next We need to configure the Scale Schedule for the FFT block
      fft_settings := read_fft_settings(output_path & "/fft_input_regs.txt");
      set_fft_settings(fft_settings,c_DBE_PROTO_TOP_FFT_PROCESSOR_ADDR,net,axil_bus);

      
      -- In the basic test the first step is to program all the AXI Registers to default values
      d_to_write_aximm := x"00000000";
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_MUXCONTROL_ADDR,d_to_write_aximm,"1111");
      d_to_write_aximm := x"00000001";
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_MUXCONTROL_ADDR,d_to_write_aximm,"1111");

      -- set up to run in c_datasamples_in_packet mode
      d_to_write_aximm := std_logic_vector(to_unsigned(c_datasamples_in_packet,32));
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_MESSAGESIZE_ADDR,d_to_write_aximm,"1111");
      -- set up the mux according to the generic
      d_to_write_aximm := std_logic_vector(to_unsigned(g_input_mapping,32));
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_INPUTMAPPING_ADDR,d_to_write_aximm,"1111");

      for input_proc_idx in 0 to c_input_processor_cnt-1 loop
        a_to_write_aximm := c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*input_proc_idx;
        d_to_write_aximm := std_logic_vector(to_unsigned(200000,32));
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_LENGTH_OF_SECOND_ADDR,d_to_write_aximm,"1111");
        d_to_write_aximm := std_logic_vector(to_unsigned(199960,32));
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_SECOND_DELAY_TIME_ADDR,d_to_write_aximm,"1111");
        d_to_write_aximm := x"DEADBEEF";
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STREAM_NUMBER_ADDR,d_to_write_aximm,"1111");      
        d_to_write_aximm := x"12345678";
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_EPOCH_SEC_ADDR,d_to_write_aximm,"1111"); 
        d_to_write_aximm := x"00000000";
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_SYNC_SAMPLE_COUNT_ADDR,d_to_write_aximm,"1111");
        case input_proc_idx is
          when 0 =>
            d_to_write_aximm := x"000001" & std_logic_vector(to_unsigned(0,8));
          when others =>
            d_to_write_aximm := x"000001" & std_logic_vector(to_unsigned(3,8));
        end case;
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_ADDR,d_to_write_aximm,"1111");
      end loop;
      gen_data <= '1';
      wait for 400 us;
      wait until aximm_clk'event and aximm_clk='1';
      -- set the pps sync flag
      for input_proc_idx in 0 to c_input_processor_cnt-1 loop
        a_to_write_aximm := c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*input_proc_idx;
        case input_proc_idx is
          when 0 =>
            d_to_write_aximm := x"000002" & std_logic_vector(to_unsigned(0,8));
          when others =>
            d_to_write_aximm := x"000002" & std_logic_vector(to_unsigned(3,8));
        end case;
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_ADDR,d_to_write_aximm,"1111");
      end loop;
      
      wait until jclk'event and jclk='1' and data_gen_complete_n=0;
      wait for 200 us;
    elsif run("packet8192") then
      wait until aximm_clk'event and aximm_clk='1';
      
      -- In the basic test the first step is to program all the AXI Registers to default values
      d_to_write_aximm := x"00000000";
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_MUXCONTROL_ADDR,d_to_write_aximm,"1111");
      d_to_write_aximm := x"00000001";
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_MUXCONTROL_ADDR,d_to_write_aximm,"1111");
      -- set up to run in c_datasamples_in_packet mode
      d_to_write_aximm := std_logic_vector(to_unsigned(8192,32));
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_MESSAGESIZE_ADDR,d_to_write_aximm,"1111");
      -- set up the mux according to the generic
      d_to_write_aximm := std_logic_vector(to_unsigned(g_input_mapping,32));
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_INPUTMAPPING_ADDR,d_to_write_aximm,"1111");

      for input_proc_idx in 0 to c_input_processor_cnt-1 loop
        a_to_write_aximm := c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*input_proc_idx;
        d_to_write_aximm := std_logic_vector(to_unsigned(200000,32));
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_LENGTH_OF_SECOND_ADDR,d_to_write_aximm,"1111");
        d_to_write_aximm := std_logic_vector(to_unsigned(199960,32));
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_SECOND_DELAY_TIME_ADDR,d_to_write_aximm,"1111");
        d_to_write_aximm := x"DEADBEEF";
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STREAM_NUMBER_ADDR,d_to_write_aximm,"1111");      
        d_to_write_aximm := x"12345678";
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_EPOCH_SEC_ADDR,d_to_write_aximm,"1111"); 
        d_to_write_aximm := x"00000000";
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_SYNC_SAMPLE_COUNT_ADDR,d_to_write_aximm,"1111");
        case input_proc_idx is
          when 0 =>
            d_to_write_aximm := std_logic_vector(to_unsigned(g_d_sample_delay,8)) & x"0001" & std_logic_vector(to_unsigned(0,8));
          when others =>
            d_to_write_aximm := std_logic_vector(to_unsigned(g_d_sample_delay,8)) & x"0001" & std_logic_vector(to_unsigned(3,8));
        end case;
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_ADDR,d_to_write_aximm,"1111");
      end loop;
      gen_data <= '1';
      wait for 400 us;
      wait until aximm_clk'event and aximm_clk='1';
      -- set the pps sync flag
      for input_proc_idx in 0 to c_input_processor_cnt-1 loop
        a_to_write_aximm := c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*input_proc_idx;
        case input_proc_idx is
          when 0 =>
            d_to_write_aximm := std_logic_vector(to_unsigned(g_d_sample_delay,8)) & x"0002" & std_logic_vector(to_unsigned(0,8));
          when others =>
            d_to_write_aximm := std_logic_vector(to_unsigned(g_d_sample_delay,8)) & x"0002" & std_logic_vector(to_unsigned(3,8));
        end case;
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_ADDR,d_to_write_aximm,"1111");
      end loop;
      
      wait until jclk'event and jclk='1' and data_gen_complete_n=0;
      wait for 200 us;
    elsif run("Channel_Change_Test") then
      wait until aximm_clk'event and aximm_clk='1';
      
      -- In the basic test the first step is to program all the AXI Registers to default values
      d_to_write_aximm := x"00000000";
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_MUXCONTROL_ADDR,d_to_write_aximm,"1111");
      d_to_write_aximm := x"00000001";
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_MUXCONTROL_ADDR,d_to_write_aximm,"1111");
      -- set up to run in c_datasamples_in_packet mode
      d_to_write_aximm := std_logic_vector(to_unsigned(c_datasamples_in_packet,32));
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_MESSAGESIZE_ADDR,d_to_write_aximm,"1111");
      -- set up the mux according to the generic
      d_to_write_aximm := std_logic_vector(to_unsigned(g_input_mapping,32));
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_IQ_MESSAGE_RESIZER_0_INPUTMAPPING_ADDR,d_to_write_aximm,"1111");      
      for input_proc_idx in 0 to c_input_processor_cnt-1 loop
        a_to_write_aximm := c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*input_proc_idx;
        d_to_write_aximm := std_logic_vector(to_unsigned(200000,32));
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_LENGTH_OF_SECOND_ADDR,d_to_write_aximm,"1111");
        d_to_write_aximm := std_logic_vector(to_unsigned(199960,32));
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_SECOND_DELAY_TIME_ADDR,d_to_write_aximm,"1111");
        d_to_write_aximm := x"DEADBEEF";
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STREAM_NUMBER_ADDR,d_to_write_aximm,"1111");      
        d_to_write_aximm := x"12345678";
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_EPOCH_SEC_ADDR,d_to_write_aximm,"1111"); 
        d_to_write_aximm := x"00000000";
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_SYNC_SAMPLE_COUNT_ADDR,d_to_write_aximm,"1111");
        case input_proc_idx is
          when 0 =>
            d_to_write_aximm := std_logic_vector(to_unsigned(g_d_sample_delay,8)) & x"0001" & std_logic_vector(to_unsigned(0,8));
          when others =>
            d_to_write_aximm := std_logic_vector(to_unsigned(g_d_sample_delay,8)) & x"0001" & std_logic_vector(to_unsigned(3,8));
        end case;
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_ADDR,d_to_write_aximm,"1111");
      end loop;
      gen_data <= '1';
      wait for 400 us;
      wait until aximm_clk'event and aximm_clk='1';
        -- Here we run data normally for 2mS before switching to another channel
      -- set the pps sync flag
      for input_proc_idx in 0 to c_input_processor_cnt-1 loop
        a_to_write_aximm := c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*input_proc_idx;
        case input_proc_idx is
          when 0 =>
            d_to_write_aximm := std_logic_vector(to_unsigned(g_d_sample_delay,8)) & x"0002" & std_logic_vector(to_unsigned(0,8));
          when others =>
            d_to_write_aximm := std_logic_vector(to_unsigned(g_d_sample_delay,8)) & x"0002" & std_logic_vector(to_unsigned(3,8));
        end case;
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_ADDR,d_to_write_aximm,"1111");
      end loop;
      wait for 2 ms; -- run data for awhile
      wait until aximm_clk'event and aximm_clk='1';
      report "Changing input channels!" severity note;
      for input_proc_idx in 0 to c_input_processor_cnt-1 loop
        a_to_write_aximm := c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*input_proc_idx;
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_SYNC_SAMPLE_COUNT_ADDR,d_to_write_aximm,"1111");
        case input_proc_idx is
          when 0 =>
            d_to_write_aximm := std_logic_vector(to_unsigned(g_d_sample_delay,8)) & x"0001" & std_logic_vector(to_unsigned(1,8));
          when others =>
            d_to_write_aximm := std_logic_vector(to_unsigned(g_d_sample_delay,8)) & x"0001" & std_logic_vector(to_unsigned(2,8));
        end case;
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_ADDR,d_to_write_aximm,"1111");
      end loop;
      d_to_write_aximm := x"00000001";
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_MUXCONTROL_ADDR,d_to_write_aximm,"1111");
      d_to_write_aximm := x"00000000";
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_MUXCONTROL_ADDR,d_to_write_aximm,"1111");      
      wait for 100 us;
      wait until aximm_clk'event and aximm_clk='1';
      -- clear the channel changing flag.
      for input_proc_idx in 0 to c_input_processor_cnt-1 loop
        a_to_write_aximm := c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*input_proc_idx;
        case input_proc_idx is
          when 0 =>
            d_to_write_aximm := std_logic_vector(to_unsigned(g_d_sample_delay,8)) & x"0000" & std_logic_vector(to_unsigned(1,8));
          when others =>
            d_to_write_aximm := std_logic_vector(to_unsigned(g_d_sample_delay,8)) & x"0000" & std_logic_vector(to_unsigned(2,8));
        end case;
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_ADDR,d_to_write_aximm,"1111");
      end loop;
      report "Channel Change Complete!" severity note;
      wait until jclk'event and jclk='1' and data_gen_complete_n=0;
      wait for 200 us;
      for input_proc_idx in 0 to c_output_count-1 loop
        check(second_phasesig(input_proc_idx)='1',"Channel change not detected on channel " & integer'image(input_proc_idx));
      end loop;
    end if;
    for input_proc_idx in 0 to c_output_count-1 loop
      report "Packets processed on ch" & integer'image(input_proc_idx) & "=" & integer'image(packet_processed(input_proc_idx)) & " with valid_packets=" & integer'image(packets_valid(input_proc_idx));

      check(packet_processed(input_proc_idx)>=(packets_to_checksig-1),"Less than expected packets processed");
      check(packets_valid(input_proc_idx)>0,"Must process more than 0 packets");
    end loop;
    end_sim <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end loop;
end process tb_main_proc;



end architecture tb_dbe_proto_top_1_0_arch;
