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

entity tb_dbe_input_processor_1_0 is
	generic (
    g_num_mult_frames_to_send : integer := 50000;
    g_pps_length_sel : integer := 0;
    runner_cfg : string);
end entity tb_dbe_input_processor_1_0;

architecture tb_dbe_input_processor_1_0_arch of tb_dbe_input_processor_1_0 is
signal end_sim                : std_logic                             := '0';
signal reset_jclk             : std_logic;
signal jclk                   : std_logic;
constant c_input_samples_wide : integer := 40;
constant c_sample_Width       : integer := 12;
constant c_output_samples_wide: integer := 16;
constant c_jesd_input_mux_cnt : integer := 2;
constant c_input_processor_cnt: integer := 2;
constant c_mult_frame_phase    : integer_array((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0) := (others => 16);

signal jdata                  : slv_array((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0)((c_input_samples_wide*c_sample_Width)-1 downto 0);
signal jdata_valid            : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0);
signal jdata_link_ready       : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0) := (others => '0');
signal cmd_valid              : std_logic_vector((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0) := (others => '0');
signal pps                    : std_logic;
signal oclk                   : std_logic;
signal reset_oclk             : std_logic;
signal validated_pps          : std_logic_vector(c_input_processor_cnt-1 downto 0);
signal aximm_clk              : std_logic;
signal aximm_reset            : std_logic;
signal aximm_c_to_w           : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c           : t_axi_mm_lite32_w_to_c;
constant axil_bus             : bus_master_t := new_bus(data_length => 32, address_length => 32);

constant c_jesd_out_dlen      : integer := c_output_samples_wide*(c_sample_width);
constant c_jesd_out_tstrb_len : integer := integer(ceil(real(c_jesd_out_dlen)/8.0));
signal jesd_axis              : t_array_axi_s_c_to_w(c_input_processor_cnt-1 downto 0)(tdata((c_jesd_out_dlen)-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal jesd_axis_tready       : t_array_axi_s_w_to_c(c_input_processor_cnt-1 downto 0);
signal gen_data               : std_logic := '0';
signal data_gen_complete_n    : unsigned((c_jesd_input_mux_cnt*c_input_processor_cnt)-1 downto 0);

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

uut : entity work.dsp_input_processor_1_0
  generic map(
    g_jesd_input_mux_cnt   => c_jesd_input_mux_cnt,
    g_input_processor_cnt  => c_input_processor_cnt,
    g_out_buff_size        => 1024,
    g_output_packet_size   => 7,
    g_1pps_error_threshold => 4,
    g_sample_cnt_width     => 48,
    g_input_samples_wide   => c_input_samples_wide,
    g_sample_width         => c_sample_Width,
    g_output_samples_wide  => c_output_samples_wide
  )
  port map(
    i_pps_no_clock        => pps,
    i_j204_rx_rst         => reset_jclk,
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
    i_dsp_reset           => reset_oclk,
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
      if running_test_case = "Basic_Streaming_Test" then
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
begin
  test_runner_setup(runner, runner_cfg);
  while test_suite loop
    end_sim             <= '0';
    gen_data            <= '0';
    reset_oclk          <= '1';
    aximm_reset         <= '1';
    reset_jclk          <= '1';
    wait for 1 us;
    wait until oclk'event and oclk='1';
    reset_oclk          <= '0';
    wait until jclk'event and jclk='1';
    reset_jclk          <= '0';
    wait until aximm_clk'event and aximm_clk='1';
    aximm_reset         <= '0';
    wait for 1 us;
    if run("Basic_Streaming_Test") then
      wait until aximm_clk'event and aximm_clk='1';
      
      -- In the basic test the first step is to program all the AXI Registers to default values
      d_to_write_aximm := x"00000000";
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_MUXCONTROL_ADDR,d_to_write_aximm,"1111");
      d_to_write_aximm := x"00000001";
      write_bus(net,axil_bus,c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_MUXCONTROL_ADDR,d_to_write_aximm,"1111");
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
        d_to_write_aximm := x"000001" & std_logic_vector(to_unsigned(input_proc_idx,8));
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_ADDR,d_to_write_aximm,"1111");
      end loop;
      gen_data <= '1';
      wait for 400 us;
      wait until aximm_clk'event and aximm_clk='1';
      -- set the pps sync flag
      for input_proc_idx in 0 to c_input_processor_cnt-1 loop
        a_to_write_aximm := c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_JESD_INPUT_PROCESSOR_ADDR+(c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_1_ADDR-c_DBE_INPUT_PROCESSOR_JESD_INPUT_CHANNELS_0_ADDR)*input_proc_idx;
        d_to_write_aximm := x"000002" & std_logic_vector(to_unsigned(input_proc_idx,8));
        write_bus(net,axil_bus,a_to_write_aximm+c_JESD_INPUT_PROCESSOR_WITH_AXIMM_STARTCHANNEL_REG_ADDR,d_to_write_aximm,"1111");
      end loop;
      
      wait until jclk'event and jclk='1' and data_gen_complete_n=0;
      wait for 200 us;
    end if;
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
    if running_test_case = "Basic_Streaming_Test" then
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
out_check_gen : for out_channel in 0 to (c_input_processor_cnt-1) generate
begin
jesd_axis_tready(out_channel).tready <= '1';


end generate out_check_gen;

time_check_proc : process
begin
  while end_sim='0' loop
    wait for 100 us;
    report "Time Check!" severity note;
  end loop;
end process time_check_proc;








end architecture tb_dbe_input_processor_1_0_arch;

