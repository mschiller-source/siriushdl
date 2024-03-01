--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_dbe_input_processor_1_0
-- Created by: Matthew Schiller
-- Created on: Feb 1, 2024
-- Description: Testbench for dbe input processor
--------------------------------------------------------------------------------
-- Copyright NRAO 2/1/2024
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
use work.dbe_input_processor_cheby_1_0_consts_pkg.all;
use work.jesd_input_processor_with_aximm_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_reset_cheby_1_0_consts_pkg.all;


entity tb_dbe_input_processor_1_0 is
	generic (
    g_d_sample_delay          : integer := 0;
    g_num_mult_frames_to_send : integer := 50000;
    g_outpacket_to_check5120 : integer := 10783; -- don't check all the packets as we eventually have a partial packet
    g_outpacket_to_check8192 : integer := 6739;
    g_input_mapping : integer := 0;
    g_pps_length_sel : integer := 0;
    runner_cfg : string);
end entity tb_dbe_input_processor_1_0;

architecture tb_dbe_input_processor_1_0_arch of tb_dbe_input_processor_1_0 is
signal end_sim                : std_logic                             := '0';
--signal reset_jclk             : std_logic;
signal jclk                   : std_logic;
constant c_input_samples_wide : integer := 40;
constant c_out_packet_size    : integer := 7;  --actual packet size is (2**c_out_packet_size)*c_input_samples_wide
constant c_sample_Width       : integer := 12;
constant c_output_samples_wide: integer := 16;
constant c_jesd_input_mux_cnt : integer := 2;
constant c_input_processor_cnt: integer := 2;
constant c_mult_frame_phase    : integer_array((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0) := (others => 16);
constant c_datasamples_in_packet  : integer := (2**c_out_packet_size)*c_input_samples_wide;
constant c_packet_words           : integer := (c_datasamples_in_packet/c_output_samples_wide);

signal jdata                  : slv_array((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0)((c_input_samples_wide*c_sample_Width)-1 downto 0);
signal jdata_valid            : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0);
signal jdata_link_ready       : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0) := (others => '0');
signal cmd_valid              : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0) := (others => '0');
signal pps                    : std_logic;
signal oclk                   : std_logic;
--signal reset_oclk             : std_logic;
signal validated_pps          : std_logic_vector(c_input_processor_cnt-1 downto 0);
signal aximm_clk              : std_logic;
signal aximm_reset            : std_logic;
signal aximm_c_to_w           : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c           : t_axi_mm_lite32_w_to_c;
constant axil_bus             : bus_master_t := new_bus(data_length => 32, address_length => 32);

constant c_jesd_out_dlen      : integer := c_output_samples_wide*(2*c_sample_width);
constant c_jesd_out_tstrb_len : integer := integer(ceil(real(c_jesd_out_dlen)/8.0));
constant c_output_count       : integer := c_input_processor_cnt/2;

signal jesd_axis              : t_array_axi_s_c_to_w(c_output_count-1 downto 0)(tdata((c_jesd_out_dlen)-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal jesd_axis_tready       : t_array_axi_s_w_to_c(c_output_count-1 downto 0);
signal gen_data               : std_logic := '0';
signal data_gen_complete_n    : unsigned((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0);
signal packet_processed       : integer_array(c_output_count-1 downto 0) := (others => 0);
signal packets_valid          : integer_array(c_output_count-1 downto 0) := (others => 0);
signal second_phasesig        : std_logic_vector(c_output_count-1 downto 0);
signal packets_to_checksig    : integer;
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
variable pps_toggle : boolean := false;
variable first_pps  : boolean := true;
begin
  --assume 10% duty cycle with settings as is...
  -- Use 1ms instead of 1hz eg this is really a 1000pps, instead of 1pps.
  pps <= '0';
  wait for 100 us;
  pps <= '1';
  report "1pps!" severity note;
  wait for 100 us;
  pps <= '0';
  pps_toggle := not pps_toggle;
  case g_pps_length_sel is
    when 0 =>
      wait for 800 us;
    when 1 =>
      --cause some postive error, that doesn't cause an error to occur
      if pps_toggle then
        wait for 800010 ns; -- the pps is too long, by 10ns, this won't cause an error here, but will cause pps_error to become positive by ~2 cycles
      else
        wait for 799990 ns;
      end if;
    when 2 =>
      if pps_toggle then
        wait for 799985 ns; -- the pps is too long, by 10ns, this won't cause an error here, but will cause pps_error to become positive by ~2 cycles
      else
        wait for 800015 ns;
      end if;
    when 3 =>
      -- cause significant positive error by waiting 900us (100uS too long)
      wait for 900 us;
    when 4 =>
      -- cause significant negative error by waiting 750uS (50uS too short)
      -- But don't do it initially, because we need at least 1 good pps to start processing data
      if first_pps then
        wait for 800 us;
      else
        wait for 750 us;
      end if;
    when others =>
      report "Unknown pps length sel" severity failure;
  end case;
  first_pps := false;
  if end_sim='1' then
    wait;
  end if;
end process pps_gen;

uut : entity work.dbe_input_processor_1_0
  generic map(
    g_jesd_input_mux_cnt   => c_jesd_input_mux_cnt,
    g_input_processor_cnt  => c_input_processor_cnt,
    g_out_buff_size        => 1024,
    g_output_packet_size   => c_out_packet_size, -- programs an output packet size of 128*c_input_samples_wide
    g_1pps_error_threshold => 4,
    g_sample_cnt_width     => 48,
    g_input_samples_wide   => c_input_samples_wide,
    g_sample_width         => c_sample_Width,
    g_output_samples_wide  => c_output_samples_wide
  )
  port map(
    i_pps_no_clock        => pps,
    --i_j204_rx_rst         => reset_jclk,
    i_j204_rx_clk         => jclk,
    i_j204c_rx_avst_data  => jdata,
    i_j204c_rx_avst_valid => jdata_valid,
    o_j204c_rx_avst_ready => open,
    i_j204c_link_ready    => jdata_link_ready,
    i_j204c_rx_cmd_data   => (others => (others => '0')),
    i_j204c_rx_cmd_valid  => cmd_valid,
    o_j204c_rx_cmd_ready  => open,
    o_validated_pps       => validated_pps,
    i_aximm_clk           => aximm_clk,
    i_aximm_reset         => aximm_reset,
    i_aximm_c_to_w        => aximm_c_to_w,
    o_aximm_w_to_c        => aximm_w_to_c,
    i_dsp_clk             => oclk,
    --i_dsp_reset           => reset_oclk,
    o_dsp_axis            => jesd_axis,
    i_dsp_axis_tready     => jesd_axis_tready
  );

axi_read_generate : for input_proc_idx in 0 to c_input_processor_cnt-1 generate
  read_axi_status : process
  variable d_read           : std_logic_vector(31 downto 0);
  variable check_var        : std_logic_vector(31 downto 0);
  variable a_to_write_aximm : natural;
  variable first_pps_rxed   : std_logic_vector(c_input_processor_cnt-1 downto 0) := (others => '0');
  variable second_pps_rxed  : std_logic_vector(c_input_processor_cnt-1 downto 0) := (others => '0');

  begin
      wait until falling_edge(jclk) and validated_pps(input_proc_idx)='1';
      --for input_proc_idx in 0 to c_input_processor_cnt-1 loop
      if running_test_case = "Basic_Streaming_Test" or running_test_case = "Channel_Change_Test"  then
        a_to_write_aximm := c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*input_proc_idx;
        read_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_PPS_ERROR_ADDR,d_read);
        report "Input Processor #" & integer'image(input_proc_idx) & " PPS Error =" & integer'image(to_integer(signed(d_read))) severity note;
        read_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_MULTI_FRAMES_COUNTER_ADDR,d_read);
        report "Input Processor #" & integer'image(input_proc_idx) & " Multi Frames Received =" & integer'image(to_integer(unsigned(d_read))) severity note;
        read_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_ADDR,d_read);
        -- ack errors
        report "Input Processor #" & integer'image(input_proc_idx) & " Arrival Frame =" & integer'image(to_integer(unsigned(d_read(7 downto 0)))) severity note;
        report "Input Processor #" & integer'image(input_proc_idx) & " J204 Error Reg = 0x" & to_hstring(d_read) severity note;
        d_read := d_read and x"FFFF0000"; -- only reset error flags in this register.
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_ADDR,d_read);
        check_var := (others => '0');
        if first_pps_rxed(input_proc_idx)='0' then
          -- we expect error on the first 1pps
          first_pps_rxed(input_proc_idx) := '1';
          -- errors can occur on the first pps
          --check(unsigned(d_read(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_META_FIFO_OVF_OFFSET downto c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ERROR_FLAG_OFFSET))=1,"Input Processor #" & integer'image(input_proc_idx) & " no 1pps error initially!");
        elsif second_pps_rxed(input_proc_idx)='0' then
          second_pps_rxed(input_proc_idx) := '1';
        else
          if data_gen_complete_n(input_proc_idx)='1' then -- data is running
            check(unsigned(d_read(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_META_FIFO_OVF_OFFSET downto c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ERROR_FLAG_OFFSET))=0,"Input Processor #" & integer'image(input_proc_idx) & " J204 Error Occurred");
          else
            -- if data is stopped we expect long frame errors!!
            check(unsigned(d_read(c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_META_FIFO_OVF_OFFSET downto c_JESD_INPUT_PROCESSOR_WITH_AXIMM_J204_ERRORS_PPS_ERROR_FLAG_OFFSET))=2,"Input Processor #" & integer'image(input_proc_idx) & " J204 Error Occurred");
          end if;
        end if;
        -- no errors are expected, so verify error registers are zero
        check_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_FRAME_ERROR_CNT_ADDR,check_var,"Input Processor #" & integer'image(input_proc_idx) & " Frame error occurred!");
        check_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_AXI_BUFFER_ERRORS_ADDR,check_var,"Input Processor #" & integer'image(input_proc_idx) & " AXI Buffer Error Occurred");
      end if;
      --end loop;
  end process read_axi_status;
end generate axi_read_generate;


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

tb_main_proc : process
variable d_to_write_aximm : std_logic_vector(31 downto 0);
variable a_to_write_aximm : natural;
variable d_read : std_logic_vector(31 downto 0);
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
    -- use aximm to release reset in all testcases
    d_to_write_aximm := x"0000FFFF";
    write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_DBEINPUTRESETGEN_ADDR+c_AXIMM_RESET_RESETCONTROL_ADDR,d_to_write_aximm,"1111");
    wait for 1 us;
    read_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_DBEINPUTRESETGEN_ADDR+c_AXIMM_RESET_RESETSTATUS_ADDR,d_read);
    report "Reset Release Status = 0x" & to_hstring(d_read) severity note;
    if run("Basic_Streaming_Test") then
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

gen_channel_data_gen : for jesd_channel in 0 to (c_jesd_input_mux_cnt*c_input_processor_cnt)-1 generate
  data_gen : process
  variable fidx       : integer := 0;
  variable jdata_temp : std_logic_vector((c_input_samples_wide*c_sample_Width)-1 downto 0);
  variable sample     : unsigned(c_sample_width-1 downto 0) := (others => '0');
  variable temp_slv   : std_logic_vector(31 downto 0);
  begin
    jdata_link_ready(jesd_channel)            <= '0';
    data_gen_complete_n(jesd_channel)         <= '1';
    wait until jclk'event and jclk='1' and gen_data='1';
    if running_test_case = "Basic_Streaming_Test" or running_test_case = "Channel_Change_Test" or running_test_case = "packet8192" then
      wait for jesd_channel*25 ns; -- throw in some channel delays between channels
      sample := (others => '0');
      wait until rising_edge(jclk);
      for multiframes in 0 to g_num_mult_frames_to_send-1 loop
        if (multiframes mod 10000)=0 then
          report "Ch#" & integer'image(jesd_channel) & " multiframes = " & integer'image(multiframes) & " processed of " & integer'image(g_num_mult_frames_to_send) severity note;
        end if;
        if multiframes>1 then
          jdata_link_ready(jesd_channel)      <= '1';
        end if;
        for idx in 0 to 31 loop
          if idx=c_mult_frame_phase(jesd_channel) then
            cmd_valid(jesd_channel)           <= '1';
          else
            cmd_valid(jesd_channel)           <= '0';
          end if;
          jdata_temp                          := (others => '0');
          temp_slv                            := std_logic_vector(to_unsigned(fidx,32));
          for sidx in 0 to c_input_samples_wide-1 loop
            -- only check the channel number and such if the output packet size is 5120
            if running_test_case = "Basic_Streaming_Test" or running_test_case = "Channel_Change_Test" then
              --sample(5 downto 0)                := std_logic_vector(to_unsigned(sidx,6));
              --sample(c_sample_width-1 downto 6) := temp_slv(c_sample_width-7 downto 0); -- grab the lower 6 bits of the frame count. [or whatever number fills up the sample width).
              if ((sidx mod c_output_samples_wide)=4 and (fidx mod 2)=0) or ((sidx mod c_output_samples_wide)=12 and (fidx mod 2)=1) then
                -- the 4th sample is replaced with the channel number
                temp_slv                        := std_logic_vector(to_unsigned(jesd_channel,32));
                jdata_temp                      := temp_slv(c_sample_width-1 downto 0) & jdata_temp(jdata_temp'length-1 downto c_sample_width);
              elsif  ((sidx mod c_output_samples_wide)=5 and (fidx mod 2)=0) or ((sidx mod c_output_samples_wide)=13 and (fidx mod 2)=1) then
                -- the 5th sample is replaced with the framenumber as 12-bit number.
                -- using a 12-bit frame number should exceed the depth of any
                -- fifo in the block, so we should be able to tell if data is correct.
                temp_slv                        := std_logic_vector(to_unsigned(fidx,32));
                jdata_temp                      := temp_slv(c_sample_width-1 downto 0) & jdata_temp(jdata_temp'length-1 downto c_sample_width);
              else
                -- all other samples are just flat the sample number, as a 12-bit number, which should be unique enough
                -- to allow verification on the output.
                jdata_temp                      := std_logic_vector(sample) & jdata_temp(jdata_temp'length-1 downto c_sample_width);
              end if;
            else
              -- skip the channel change flags in packet8192
              jdata_temp                      := std_logic_vector(sample) & jdata_temp(jdata_temp'length-1 downto c_sample_width);
            end if;
            sample                            := sample + 1;
          end loop;
          jdata(jesd_channel)                 <= jdata_temp;
          jdata_valid(jesd_channel)           <= '1';
          wait until rising_edge(jclk);
          jdata_valid(jesd_channel)           <= '0';
          fidx                                := fidx + 1;
        end loop;
      end loop;
      data_gen_complete_n(jesd_channel)       <= '0';
    end if;
    wait;
  end process data_gen;
end generate gen_channel_data_gen;
out_check_gen : for out_channel in 0 to ((c_input_processor_cnt/2)-1) generate
begin
jesd_axis_tready(out_channel).tready <= '1';

packet_checker : process
--variable packet_idx               : integer := 0; 
variable d_check                  : std_logic_vector(c_jesd_out_dlen-1 downto 0) := (others => '0');

variable sample_counter           : unsigned(63 downto 0);
variable sample_cnt_in_packet     : unsigned(63 downto 0);
variable frame_idx                : unsigned(63 downto 0);
variable channel_changing_flag    : std_logic;
variable second_phase             : std_logic := '0';
variable link_valid_flag          : std_logic;
variable valid_packet_cnt         : integer;
variable words_to_skip            : integer := g_d_sample_delay;
variable packet_length            : integer;
variable packets_to_check         : integer;
begin
  wait until falling_edge(oclk) and gen_data='1';
  packets_to_check := g_outpacket_to_check5120;
  if running_test_case="packet8192" then
    packets_to_check := g_outpacket_to_check8192;
  end if;
  packets_to_checksig <= packets_to_check;
  
  for packet_idx in 0 to packets_to_check-1 loop
    wait until falling_edge(oclk) and jesd_axis(out_channel).tvalid='1' and jesd_axis(out_channel).tstart='1' and jesd_axis_tready(out_channel).tready='1';
    -- verify the header
    packet_length := c_packet_words;
    if running_test_case = "packet8192" then
      --check(false,"8192 test case not implemented yet");
      packet_length := 8192/c_output_samples_wide;
    end if;

    if running_test_case = "Basic_Streaming_Test" or running_test_case="packet8192" then
      if packet_idx mod 100 = 0 then
        report "Processing Packet " & integer'image(packet_idx) & " on channel " & integer'image(out_channel) severity note;
      end if;
      if packet_idx=0 then
        sample_cnt_in_packet          := to_unsigned(896,64); -- it's expected that sample 0 (packet header) will map to a specific sample in packetized data.
        frame_idx                     := to_unsigned(2480,64);
        sample_counter                := to_unsigned(0,64);
        second_phase                  := '0';
        valid_packet_cnt              := 0;
      end if;
      -- verify the header
      d_check                         := (others => '0');
      d_check(189 downto 160)         := std_logic_vector(to_unsigned(packet_length*c_output_samples_wide,30));
      if (packet_idx<1 and running_test_case = "Basic_Streaming_Test") or (packet_idx<5 and running_test_case = "packet8192") then
        d_check(191)                  := '0'; --channel changeing should be '1' by the time data starts
        d_check(190)                  := '0'; --jesd link should be valid when streaming starts
      else
        d_check(191)                  := '1'; --channel changeing should be '1' by the time data starts
        d_check(190)                  := '1'; --jesd link should be valid when streaming starts
      end if;
      case g_input_mapping is
        when 0 =>
          d_check(159 downto 144)     := (others => '1'); -- unused Q channel.
          d_check(143 downto 136)     := std_logic_vector(to_unsigned(2*out_channel,8));
          d_check(135 downto 128)     := std_logic_vector(to_unsigned(0,8));
        when 1 =>
          -- ichbannel is "jesd0"
          d_check(143 downto 136)     := std_logic_vector(to_unsigned(2*out_channel,8));
          d_check(135 downto 128)     := std_logic_vector(to_unsigned(0,8));          
          -- qchbannel is "jesd1"
          d_check(159 downto 152)     := std_logic_vector(to_unsigned(2*out_channel+1,8));
          d_check(151 downto 144)     := std_logic_vector(to_unsigned(3,8));
        when 2 =>
          d_check(159 downto 144)     := (others => '1'); -- unused Q channel.
          d_check(143 downto 136)     := std_logic_vector(to_unsigned(2*out_channel+1,8));
          d_check(135 downto 128)     := std_logic_vector(to_unsigned(3,8));
        when others=>
          -- ichbannel is "jesd1"
          d_check(143 downto 136)     := std_logic_vector(to_unsigned(2*out_channel+1,8));
          d_check(135 downto 128)     := std_logic_vector(to_unsigned(3,8));          
          -- qchbannel is "jesd0"
          d_check(159 downto 152)     := std_logic_vector(to_unsigned(2*out_channel,8));
          d_check(151 downto 144)     := std_logic_vector(to_unsigned(0,8));                  
      end case;
      d_check(127 downto 64)        := std_logic_vector(sample_counter);
      d_check(63 downto 32)         := x"12345678";
      d_check(31 downto 00)         := x"DEADBEEF";
      --report "Cur Packet header 0x" & to_hstring(jesd_axis(out_channel).tdata) severity note;
      check(jesd_axis(out_channel).tdata=d_check, "Channel #" & integer'image(out_channel) & " packet number #" & integer'image(packet_idx) & " : Header expected 0x" & to_hstring(d_check) & " Received 0x" & to_hstring(jesd_axis(out_channel).tdata));
      for word_in_packet in 0 to packet_length-1 loop
        wait until falling_edge(oclk) and jesd_axis(out_channel).tvalid='1' and jesd_axis_tready(out_channel).tready='1';
        for sample_in_packet in 0 to c_output_samples_wide-1 loop
         
          case g_input_mapping is
            when 0 =>
               -- Process the Q channel
               d_check                  := std_logic_vector(to_unsigned(0,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
               -- process the I channel
              if sample_in_packet=4 then
                --if g_input_mapping<2 then
                d_check                 := std_logic_vector(to_unsigned(0,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                --else
                --  d_check                 := std_logic_vector(to_unsigned(3,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                --end if;
              elsif sample_in_packet=5 then
                d_check                 := std_logic_vector(frame_idx(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              else
                d_check                 := std_logic_vector(sample_cnt_in_packet(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              end if;
              sample_cnt_in_packet      := sample_cnt_in_packet + 1;
              sample_counter            := sample_counter + 1;
              if (sample_cnt_in_packet mod c_input_samples_wide)=16 then
                frame_idx               := frame_idx + 1;
              end if;
            when 1 =>
              -- process the Q channel
              if sample_in_packet=4 then
                --if g_input_mapping<2 then
                d_check                 := std_logic_vector(to_unsigned(3,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                --else
                --  d_check                 := std_logic_vector(to_unsigned(3,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                --end if;
              elsif sample_in_packet=5 then
                d_check                 := std_logic_vector(frame_idx(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              else
                d_check                 := std_logic_vector(sample_cnt_in_packet(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              end if;
              sample_cnt_in_packet      := sample_cnt_in_packet + 1;
              sample_counter            := sample_counter + 1;
              if (sample_cnt_in_packet mod c_input_samples_wide)=16 then
                frame_idx               := frame_idx + 1;
              end if;
              -- process the I channel
              if sample_in_packet=4 then
                --if g_input_mapping<2 then
                d_check                 := std_logic_vector(to_unsigned(0,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                --else
                --  d_check                 := std_logic_vector(to_unsigned(3,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                --end if;
              elsif sample_in_packet=5 then
                d_check                 := std_logic_vector(frame_idx(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              else
                d_check                 := std_logic_vector(sample_cnt_in_packet(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              end if;
              sample_cnt_in_packet      := sample_cnt_in_packet + 1;
              sample_counter            := sample_counter + 1;
              if (sample_cnt_in_packet mod c_input_samples_wide)=16 then
                frame_idx               := frame_idx + 1;
              end if;
            when 2 => 
               -- Process the Q channel
               d_check                  := std_logic_vector(to_unsigned(0,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
               -- process the I channel
              if sample_in_packet=4 then
                --if g_input_mapping<2 then
                d_check                 := std_logic_vector(to_unsigned(3,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                --else
                --  d_check                 := std_logic_vector(to_unsigned(3,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                --end if;
              elsif sample_in_packet=5 then
                d_check                 := std_logic_vector(frame_idx(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              else
                d_check                 := std_logic_vector(sample_cnt_in_packet(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              end if;
              sample_cnt_in_packet      := sample_cnt_in_packet + 1;
              sample_counter            := sample_counter + 1;
              if (sample_cnt_in_packet mod c_input_samples_wide)=16 then
                frame_idx               := frame_idx + 1;
              end if; 
            when others =>
              -- process the Q channel
              if sample_in_packet=4 then
                --if g_input_mapping<2 then
                d_check                 := std_logic_vector(to_unsigned(0,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                --else
                --  d_check                 := std_logic_vector(to_unsigned(3,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                --end if;
              elsif sample_in_packet=5 then
                d_check                 := std_logic_vector(frame_idx(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              else
                d_check                 := std_logic_vector(sample_cnt_in_packet(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              end if;
              sample_cnt_in_packet      := sample_cnt_in_packet + 1;
              sample_counter            := sample_counter + 1;
              if (sample_cnt_in_packet mod c_input_samples_wide)=16 then
                frame_idx               := frame_idx + 1;
              end if;
              -- process the I channel
              if sample_in_packet=4 then
                --if g_input_mapping<2 then
                d_check                 := std_logic_vector(to_unsigned(3,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                --else
                --  d_check                 := std_logic_vector(to_unsigned(3,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                --end if;
              elsif sample_in_packet=5 then
                d_check                 := std_logic_vector(frame_idx(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              else
                d_check                 := std_logic_vector(sample_cnt_in_packet(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              end if;
              sample_cnt_in_packet      := sample_cnt_in_packet + 1;
              sample_counter            := sample_counter + 1;
              if (sample_cnt_in_packet mod c_input_samples_wide)=16 then
                frame_idx               := frame_idx + 1;   
              end if;  
          end case;                                  
        end loop;
        --if words_to_skip<=0 then
        --  check(jesd_axis(out_channel).tdata=d_check(d_check'length-(g_d_sample_delay*c_sample_Width)-1 downto d_check'length-(g_d_sample_delay*c_sample_Width)-(c_output_samples_wide*c_sample_Width)), "Channel #" & integer'image(out_channel) & " packet number #" & integer'image(packet_idx) & " : Word in packet#" & integer'image(word_in_packet) &" expected 0x" & to_hstring(d_check(d_check'length-(g_d_sample_delay*c_sample_Width)-1 downto d_check'length-(g_d_sample_delay*c_sample_Width)-(c_output_samples_wide*c_sample_Width))) & " Received 0x" & to_hstring(jesd_axis(out_channel).tdata));
        --end if;
        if words_to_skip>0 then
          words_to_skip := words_to_skip - c_output_samples_wide;
        end if;
        if word_in_packet=(packet_length-1) then
          check(jesd_axis(out_channel).tlast='1', "Channel #" & integer'image(out_channel) & " word number# " & integer'image(word_in_packet) & " packet number #" & integer'image(packet_idx) & " : Tlast expected, but not found");
          valid_packet_cnt := valid_packet_cnt +1;
          --packet_idx := packet_idx + 1;
        else
          check(jesd_axis(out_channel).tlast='0', "Channel #" & integer'image(out_channel) & " word number# " & integer'image(word_in_packet) & " packet number #" & integer'image(packet_idx) & " : Tlast not expected, but found");
        end if;
      end loop;
    elsif running_test_case = "Channel_Change_Test" then
      if packet_idx mod 100 = 0 then
        report "Processing Packet " & integer'image(packet_idx) & " on channel " & integer'image(out_channel) severity note;
      end if;
      if packet_idx=0 then
        sample_cnt_in_packet                := to_unsigned(896,64); -- it's expected that sample 0 (packet header) will map to a specific sample in packetized data.
        frame_idx                           := to_unsigned(2480,64);
        sample_counter                      := to_unsigned(0,64);
        second_phase                        := '0';
        valid_packet_cnt                    := 0;
      end if;
      -- verify the header
      d_check                             := (others => '0');
      d_check                             := (others => '0');
      d_check(189 downto 160)         := std_logic_vector(to_unsigned(c_datasamples_in_packet,30));
      if packet_idx<1 then
        d_check(191)                  := '0'; --channel changeing should be '1' by the time data starts
        d_check(190)                  := '0'; --jesd link should be valid when streaming starts
      else
        d_check(191)                  := '1'; --channel changeing should be '1' by the time data starts
        d_check(190)                  := '1'; --jesd link should be valid when streaming starts
      end if;
      if channel_changing_flag='0' and jesd_axis(out_channel).tdata(191)='1' then
        report "Packet idx" & integer'image(packet_idx) & " Channel Change complete on outputchannel #" & integer'image(out_channel);
      end if;

      channel_changing_flag           := jesd_axis(out_channel).tdata(191);
      link_valid_flag                 := jesd_axis(out_channel).tdata(190);
      --report "Flags = 0x" & to_hstring(jesd_axis(out_channel).tdata(191 downto 190)); 
      if packet_idx>10 and channel_changing_flag='0' then
        -- we are getting ready to change to the 2nd test case
        if second_phase='0' then
          second_phase                      := '1';
          report "Packet idx" & integer'image(packet_idx) & " Channel Change in progress on outputchannel #" & integer'image(out_channel);
        end if;
      end if;    
      d_check(143 downto 136)            := std_logic_vector(to_unsigned(out_channel,8));
      if second_phase ='0' then
        case g_input_mapping is
          when 0 =>
            d_check(159 downto 144)     := (others => '1'); -- unused Q channel.
            d_check(143 downto 136)     := std_logic_vector(to_unsigned(2*out_channel,8));
            d_check(135 downto 128)     := std_logic_vector(to_unsigned(0,8));
          when 1 =>
            -- ichbannel is "jesd0"
            d_check(143 downto 136)     := std_logic_vector(to_unsigned(2*out_channel,8));
            d_check(135 downto 128)     := std_logic_vector(to_unsigned(0,8));          
            -- qchbannel is "jesd1"
            d_check(159 downto 152)     := std_logic_vector(to_unsigned(2*out_channel+1,8));
            d_check(151 downto 144)     := std_logic_vector(to_unsigned(3,8));
          when 2 =>
            d_check(159 downto 144)     := (others => '1'); -- unused Q channel.
            d_check(143 downto 136)     := std_logic_vector(to_unsigned(2*out_channel+1,8));
            d_check(135 downto 128)     := std_logic_vector(to_unsigned(3,8));
          when others=>
            -- ichbannel is "jesd1"
            d_check(143 downto 136)     := std_logic_vector(to_unsigned(2*out_channel+1,8));
            d_check(135 downto 128)     := std_logic_vector(to_unsigned(3,8));          
            -- qchbannel is "jesd0"
            d_check(159 downto 152)     := std_logic_vector(to_unsigned(2*out_channel,8));
            d_check(151 downto 144)     := std_logic_vector(to_unsigned(0,8));                  
        end case;
      else
        case g_input_mapping is
          when 0 =>
            d_check(159 downto 144)     := (others => '1'); -- unused Q channel.
            d_check(143 downto 136)     := std_logic_vector(to_unsigned(2*out_channel,8));
            d_check(135 downto 128)     := std_logic_vector(to_unsigned(1,8));
          when 1 =>
            -- ichbannel is "jesd0"
            d_check(143 downto 136)     := std_logic_vector(to_unsigned(2*out_channel,8));
            d_check(135 downto 128)     := std_logic_vector(to_unsigned(1,8));          
            -- qchbannel is "jesd1"
            d_check(159 downto 152)     := std_logic_vector(to_unsigned(2*out_channel+1,8));
            d_check(151 downto 144)     := std_logic_vector(to_unsigned(3,8));
          when 2 =>
            d_check(159 downto 144)     := (others => '1'); -- unused Q channel.
            d_check(143 downto 136)     := std_logic_vector(to_unsigned(2*out_channel+1,8));
            d_check(135 downto 128)     := std_logic_vector(to_unsigned(2,8));
          when others=>
            -- ichbannel is "jesd1"
            d_check(143 downto 136)     := std_logic_vector(to_unsigned(2*out_channel+1,8));
            d_check(135 downto 128)     := std_logic_vector(to_unsigned(2,8));          
            -- qchbannel is "jesd0"
            d_check(159 downto 152)     := std_logic_vector(to_unsigned(2*out_channel,8));
            d_check(151 downto 144)     := std_logic_vector(to_unsigned(1,8));                  
        end case;
      end if;
      d_check(127 downto 64)             := std_logic_vector(sample_counter);
      d_check(63 downto 32)              := x"12345678";
      d_check(31 downto 00)              := x"DEADBEEF";

      if channel_changing_flag='1' and link_valid_flag='1' then
        check(jesd_axis(out_channel).tdata=d_check, "Channel #" & integer'image(out_channel) & " packet number #" & integer'image(packet_idx) & " : Header expected 0x" & to_hstring(d_check) & " Received 0x" & to_hstring(jesd_axis(out_channel).tdata));
      end if;

      for word_in_packet in 0 to packet_length-1 loop
        wait until falling_edge(oclk) and jesd_axis(out_channel).tvalid='1' and jesd_axis_tready(out_channel).tready='1';
        --d_check                     := (others => '0');
        for sample_in_packet in 0 to c_output_samples_wide-1 loop
          case g_input_mapping is
            when 0 =>
               -- Process the Q channel
               d_check                  := std_logic_vector(to_unsigned(0,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
               -- process the I channel
              if sample_in_packet=4 then
                if second_phase='0' then
                  d_check                 := std_logic_vector(to_unsigned(0,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                else
                  d_check                 := std_logic_vector(to_unsigned(1,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                end if;
              elsif sample_in_packet=5 then
                d_check                 := std_logic_vector(frame_idx(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              else
                d_check                 := std_logic_vector(sample_cnt_in_packet(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              end if;
              sample_cnt_in_packet      := sample_cnt_in_packet + 1;
              sample_counter            := sample_counter + 1;
              if (sample_cnt_in_packet mod c_input_samples_wide)=16 then
                frame_idx               := frame_idx + 1;
              end if;
            when 1 =>
              -- process the Q channel
              if sample_in_packet=4 then
                if second_phase='0' then
                  d_check                 := std_logic_vector(to_unsigned(3,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                else
                  d_check                 := std_logic_vector(to_unsigned(2,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                end if;
              elsif sample_in_packet=5 then
                d_check                 := std_logic_vector(frame_idx(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              else
                d_check                 := std_logic_vector(sample_cnt_in_packet(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              end if;
              sample_cnt_in_packet      := sample_cnt_in_packet + 1;
              sample_counter            := sample_counter + 1;
              if (sample_cnt_in_packet mod c_input_samples_wide)=16 then
                frame_idx               := frame_idx + 1;
              end if;
              -- process the I channel
              if sample_in_packet=4 then
                if second_phase='0' then
                  d_check                 := std_logic_vector(to_unsigned(0,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                else
                  d_check                 := std_logic_vector(to_unsigned(1,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                end if;
              elsif sample_in_packet=5 then
                d_check                 := std_logic_vector(frame_idx(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              else
                d_check                 := std_logic_vector(sample_cnt_in_packet(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              end if;
              sample_cnt_in_packet      := sample_cnt_in_packet + 1;
              sample_counter            := sample_counter + 1;
              if (sample_cnt_in_packet mod c_input_samples_wide)=16 then
                frame_idx               := frame_idx + 1;
              end if;
            when 2 => 
               -- Process the Q channel
               d_check                  := std_logic_vector(to_unsigned(0,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
               -- process the I channel
              if sample_in_packet=4 then
                if second_phase='0' then
                  d_check                 := std_logic_vector(to_unsigned(3,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                else
                  d_check                 := std_logic_vector(to_unsigned(2,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                end if;
              elsif sample_in_packet=5 then
                d_check                 := std_logic_vector(frame_idx(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              else
                d_check                 := std_logic_vector(sample_cnt_in_packet(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              end if;
              sample_cnt_in_packet      := sample_cnt_in_packet + 1;
              sample_counter            := sample_counter + 1;
              if (sample_cnt_in_packet mod c_input_samples_wide)=16 then
                frame_idx               := frame_idx + 1;
              end if; 
            when others =>
              -- process the Q channel
              if sample_in_packet=4 then
                if second_phase='0' then
                  d_check                 := std_logic_vector(to_unsigned(0,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                else
                  d_check                 := std_logic_vector(to_unsigned(1,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                end if;
              elsif sample_in_packet=5 then
                d_check                 := std_logic_vector(frame_idx(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              else
                d_check                 := std_logic_vector(sample_cnt_in_packet(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              end if;
              sample_cnt_in_packet      := sample_cnt_in_packet + 1;
              sample_counter            := sample_counter + 1;
              if (sample_cnt_in_packet mod c_input_samples_wide)=16 then
                frame_idx               := frame_idx + 1;
              end if;
              -- process the I channel
              if sample_in_packet=4 then
                if second_phase='0' then
                  d_check                 := std_logic_vector(to_unsigned(3,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                else
                  d_check                 := std_logic_vector(to_unsigned(2,c_sample_Width)) & d_check(d_check'length-1 downto c_sample_Width);
                end if;
              elsif sample_in_packet=5 then
                d_check                 := std_logic_vector(frame_idx(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              else
                d_check                 := std_logic_vector(sample_cnt_in_packet(c_sample_Width-1 downto 0)) & d_check(d_check'length-1 downto c_sample_Width);
              end if;
              sample_cnt_in_packet      := sample_cnt_in_packet + 1;
              sample_counter            := sample_counter + 1;
              if (sample_cnt_in_packet mod c_input_samples_wide)=16 then
                frame_idx               := frame_idx + 1;   
              end if;  
          end case;                  
        end loop;
        if channel_changing_flag='1' and link_valid_flag='1' then
          --if words_to_skip<=0 then
          --  check(jesd_axis(out_channel).tdata=d_check(d_check'length-(g_d_sample_delay*c_sample_Width)-1 downto d_check'length-(g_d_sample_delay*c_sample_Width)-(c_output_samples_wide*c_sample_Width)), "Channel #" & integer'image(out_channel) & " packet number #" & integer'image(packet_idx) & " : Word in packet#" & integer'image(word_in_packet) &" expected 0x" & to_hstring(d_check(d_check'length-(g_d_sample_delay*c_sample_Width)-1 downto d_check'length-(g_d_sample_delay*c_sample_Width)-(c_output_samples_wide*c_sample_Width))) & " Received 0x" & to_hstring(jesd_axis(out_channel).tdata));
          --end if;
          --if words_to_skip>0 then
          --  words_to_skip := words_to_skip-c_output_samples_wide;
          --end if;
          if word_in_packet=(packet_length-1) then
            check(jesd_axis(out_channel).tlast='1', "Channel #" & integer'image(out_channel) & " word number# " & integer'image(word_in_packet) & " packet number #" & integer'image(packet_idx) & " : Tlast expected, but not found");
            valid_packet_cnt := valid_packet_cnt +1;
            --packet_idx := packet_idx + 1;
          else
            check(jesd_axis(out_channel).tlast='0', "Channel #" & integer'image(out_channel) & " word number# " & integer'image(word_in_packet) & " packet number #" & integer'image(packet_idx) & " : Tlast not expected, but found");
          end if;
        else
          words_to_skip := g_d_sample_delay; -- reset the flag for the next packet
        end if;
      end loop;
    end if;
    packet_processed(out_channel) <= packet_idx;
    packets_valid(out_channel)    <= valid_packet_cnt;
    second_phasesig(out_channel)  <= second_phase and channel_changing_flag;
  end loop;
  wait;
end process packet_checker;

    


    
  -- check the header
  -- W0 =>
  -- 191:160 - Samples in Packet
  -- 191     - channel change_flag '0' when channel is changing '1' when channel is stable inpacket.
  -- 190     - jesd_link_valid  ('1' when jesd link is valid for all cells in packet)
  -- 143:136 - Transciver ID
  -- 135:128 - FPGA channel number of starting cell in packet
  -- 127:64  - Sample Count of starting cell
  -- 63:32   - SW Provided Epoch Second
  -- 31:00   - StreamNumber of the first data sample in packet (could be changing mid packet bit channel_change_n is '0')
  





end generate out_check_gen;

time_check_proc : process
begin
  while end_sim='0' loop
    wait for 100 us;
    report "Time Check!" severity note;
  end loop;
end process time_check_proc;








end architecture tb_dbe_input_processor_1_0_arch;

