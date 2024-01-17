--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   tb_jesd_input_processor_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: Jan 11, 2024
-- Description: Test Bench for the JESD Input Processor
--------------------------------------------------------------------------------
-- Copyright NRAO 1/11/2024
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


entity tb_jesd_input_processor_1_0 is
	generic (
    g_pps_length_sel              : integer := 0;
    g_input_samples_wide          : integer := 40;
    g_sample_width                : integer := 12;
    g_output_samples_wide         : integer := 16;
    g_mult_frame_phase            : integer := 0;
    g_num_mult_frames_to_send     : integer := 40000;
    g_use_tready                  : boolean := false;
    runner_cfg : string);
end entity tb_jesd_input_processor_1_0;


architecture tb_jesd_input_processor_1_0_arch of tb_jesd_input_processor_1_0 is
signal end_sim          : std_logic                             := '0';
signal reset_jclk       : std_logic;
signal jclk             : std_logic;
signal jdata            : std_logic_vector((g_input_samples_wide*g_sample_width)-1 downto 0);
signal jdata_valid      : std_logic;
signal cmd_valid        : std_logic;
signal pps              : std_logic;
signal oclk             : std_logic;
signal reset_oclk       : std_logic;


signal axis_out_tready  : t_axi_s_w_to_c;
constant c_tstrb_length      : integer := integer(ceil(real(g_output_samples_wide*(g_sample_width))/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
signal axis_out         : t_axi_s_c_to_w(tdata((g_output_samples_wide*(g_sample_width))-1 downto 0),tstrb(c_tstrb_length-1 downto 0),tkeep(c_tstrb_length-1 downto 0),tid(7 downto 0),tuser(48 downto 0),tdest(0 downto 0)); -- @suppress "signal axis_out is never read"
signal error_oclk       : std_logic_vector(7 downto 0);
signal error_oclk_d1    : std_logic_vector(7 downto 0) := "00000000";
signal pps_error_flag   : std_logic;
signal pps_error        : signed(31 downto 0);
signal validated_pps    : std_logic;
signal error_jclk       : std_logic_vector(1 downto 0);
signal error_jclk_d1    : std_logic_vector(1 downto 0) := "00";
signal error_dspclk     : std_logic_vector(2 downto 0);
signal error_dspclk_d1  : std_logic_vector(2 downto 0) := "000";


signal matrix           : slv_array(g_output_samples_wide-1 downto 0)(g_sample_width downto 0);
signal matrix_valid     : std_logic;
signal all_data_received : std_logic := '0';
signal tready           : std_logic := '1';
signal pps_arrival_frame: unsigned(5 downto 0);
signal jdata_link_ready : std_logic := '0';
signal force_sync       : std_logic;
signal dsp_clk          : std_logic;
signal reset_dsp        : std_logic;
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

dsp_clkproc : process
-- Generate a 625Mhz clock
begin
  dsp_clk <= '0';
  wait for 0.8 ns;
  dsp_clk <= '1';
  wait for 0.8 ns;
  dsp_clk <= '0';
  if end_sim='1' then
    wait;
  end if;
end process dsp_clkproc;


uutb : entity work.jesd_input_processor_1_0
  generic map(
    g_out_buff_size        => 32768,
    g_max_packet_size      => 512,
    g_channel_num          => 5,
    g_sample_cnt_width     => 48,
    g_input_samples_wide   => g_input_samples_wide,
    g_sample_width         => g_sample_width,
    g_output_samples_wide  => g_output_samples_wide
  )
  port map(
    i_j204_rx_rst           => reset_jclk,
    i_j204_rx_clk           => jclk,
    i_j204c_rx_avst_data    => jdata,
    i_j204c_rx_avst_valid   => jdata_valid,
    o_j204c_rx_avst_ready   => open,
    i_j204c_link_ready      => jdata_link_ready,
    i_j204c_rx_cmd_data     => (others => '0'),
    i_j204c_rx_cmd_valid    => cmd_valid,
    o_j204c_rx_cmd_ready    => open,
    i_length_of_second_reg  => to_unsigned(200000,32),
    i_second_delay_time_reg => to_unsigned(199944,32), 
    o_pps_error_flag        => pps_error_flag,
    
    o_validated_pps         => validated_pps,
    o_pps_error             => pps_error,   
    o_pps_arrival_frame     => pps_arrival_frame,
    o_frame_error           => error_jclk(0),
    o_predata_fifo_ovf      => error_jclk(1),
    i_pps_no_clock          => pps,
    i_output_clk            => oclk,
    i_out_reset             => reset_oclk,

    i_force_sync            => force_sync,
    i_frame_length_init     => to_unsigned(g_input_samples_wide*2,16),
    i_frame_length          => to_unsigned(g_input_samples_wide*4,16),
    o_width_adapt_error     => error_oclk(0),
    o_preout_fifo_ovf       => error_oclk(1),
    o_predata_fifo_uf       => error_oclk(2),
    o_width_out_fifo_ovf    => error_oclk(3),
    o_width_data_fifo_uf    => error_oclk(4),
    o_width_data_fifo_ovf   => error_oclk(5),
    o_outmeta_fifo_ov       => error_oclk(6),
    o_outdata_fifo_ovf      => error_oclk(7),
    i_dsp_clk               => dsp_clk,
    i_dsp_reset             => reset_dsp,
    o_controller_axis       => axis_out,
    i_controller_axis       => axis_out_tready,    
    o_outdata_fifo_uf       => error_dspclk(0),
    o_outdataout_fifo_ovf   => error_dspclk(1),
    o_outmeta_fifo_uf       => error_dspclk(2)
  );



-- for now let's not test Tready
axis_out_tready.tready <= '1' when g_use_tready=false else tready;
assert g_use_tready=false report "Tready support not implemented yet" severity failure;


pps_gen : process
variable pps_toggle : boolean := false;
variable first_pps  : boolean := true;
begin
  --assume 10% duty cycle with settings as is...
  -- Use 1ms instead of 1hz eg this is really a 1000pps, instead of 1pps.
  pps <= '0';
  wait for 100 us;
  pps <= '1';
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

pps_error_disp : process (jclk)
variable pps_init_rx : boolean := false;
variable pps_init2_rx : boolean := false;
variable pps_toggle : boolean := false;
begin
  if rising_edge(jclk) then
    if validated_pps='1' then
      report "PPS Received! PPS Arrival Frame" & integer'image(to_integer(pps_arrival_frame)) & " PPS Error = " & integer'image(to_integer(pps_error)) & " Error Flag = " & std_logic'image(pps_error_flag);
      if pps_init_rx then
        pps_toggle := not pps_toggle;
        case g_pps_length_sel is
          when 0 =>
            check(pps_error_flag='0',"We should not have PPS errors with low error");
            check(pps_error=0, "We expect zero pps error in mode0");
          when 1 =>
            check(pps_error_flag='0',"We should not have PPS errors with low error");
            if pps_toggle then
              check(pps_error=2, "We expect 2 pps error in mode1");
            else
              check(pps_error=-2, "We expect 2 pps error in mode1");
            end if;
          when 2 =>
            check(pps_error_flag='0',"We should not have PPS errors with low error");
            if pps_toggle then
              check(pps_error=-3, "We expect +/-3 pps error in mode2");
            else
              check(pps_error=3, "We expect +/-3 pps error in mode3");
            end if;
          when 3 =>
            check(pps_error_flag='1',"Errors are expected on 1pps! and no error occured");
          when 4 =>
            if pps_init2_rx then
              check(pps_error_flag='1',"Errors are expected on 1pps! and no error occured");
            end if;
          when others =>
            report "Error not implemented 1pps length" severity error;
        end case;
        pps_init2_rx := true;
      end if;
      pps_init_rx := true;
    end if;
    if reset_jclk='0' then
      error_jclk_d1 <= error_jclk;
      if error_jclk /= error_jclk_d1 then
        if unsigned(error_jclk)>0 then
          report "Error JCLK changed and is currently 0x" & to_hstring(error_jclk) severity warning;
        elsif unsigned(error_jclk_d1)>0 then
          report "Error JCLK cleared!" severity warning;
        end if;
      end if;
    end if;
  end if;
end process pps_error_disp;

oclk_error_disp : process(oclk)
begin
  if rising_edge(oclk) then
    if reset_oclk='0' then
      error_oclk_d1 <= error_oclk;
      if error_oclk /= error_oclk_d1 then
        if unsigned(error_oclk)>0 then
          report "Error OCLK changed and is currently 0x" & to_hstring(error_oclk) severity warning;
        elsif unsigned(error_oclk_d1)>0 then
          report "Error OCLK cleared!" severity warning;
        end if;
      end if;
    end if;
  end if;
end process oclk_error_disp;

dspclk_error_disp : process(dsp_clk)
begin
  if rising_edge(dsp_clk) then
    if reset_dsp='0' then
      error_dspclk_d1 <= error_dspclk;
      if error_dspclk /= error_dspclk_d1 then
        if unsigned(error_dspclk)>0 then
          report "Error DSPCLK changed and is currently 0x" & to_hstring(error_dspclk) severity warning;
        elsif unsigned(error_dspclk_d1)>0 then
          report "Error DSPCLK cleared!" severity warning;
        end if;
      end if;
    end if;
  end if;
end process dspclk_error_disp;

main_proc : process
variable fidx       : integer := 0;
variable jdata_temp : std_logic_vector(jdata'length-1 downto 0);
variable sample     : std_logic_vector(g_sample_width-1 downto 0);
variable temp_slv   : std_logic_vector(31 downto 0);
begin
  end_sim  <= '0';
	test_runner_setup(runner, runner_cfg);
	while test_suite loop
    reset_oclk                  <= '1';
    reset_jclk                  <= '1';
    reset_dsp                   <= '1';
    jdata                       <= (others => '0');
    jdata_valid                 <= '0';
    jdata_link_ready            <= '0';
    cmd_valid                   <= '0';
    force_sync                  <= '0';
    wait for 1 us;
    wait until rising_edge(jclk);
    reset_jclk                  <= '0';
    wait for 100 us;
    wait until rising_edge(oclk);
    reset_oclk                  <= '0';
    wait for 1 us;
    reset_dsp                   <= '0';
    wait until rising_edge(dsp_clk);
    wait until rising_edge(jclk);
    jdata_link_ready            <= '1';
    
    if run("Basic_JESD_InputTest") then
      fidx                      := 0;
      wait for 10 us; -- simulate some time for the links to stabilize
      wait until rising_edge(jclk);
      for multiframes in 0 to g_num_mult_frames_to_send-1 loop
        for idx in 0 to 31 loop
          if idx=16 and multiframes=0 then
            force_sync          <= '1';
          end if;
          if idx=g_mult_frame_phase then
            cmd_valid           <= '1';
          else
            cmd_valid           <= '0';
          end if;
          jdata_temp            := (others => '0');
          temp_slv              := std_logic_vector(to_unsigned(fidx,32));
          for sidx in g_input_samples_wide-1 downto 0 loop
            sample(5 downto 0)  := std_logic_vector(to_unsigned(sidx,6));
            sample(g_sample_width-1 downto 6) := temp_slv(g_sample_width-7 downto 0); -- grab the lower 6 bits of the frame count. [or whatever number fills up the sample width).
            jdata_temp          := jdata_temp(jdata_temp'length-g_sample_width-1 downto 0)  & sample;
          end loop;
          jdata                 <= jdata_temp;
          jdata_valid           <= '1';
          wait until rising_edge(jclk);
          jdata_valid           <= '0';
          fidx                  := fidx + 1;
          force_sync            <= '0';
        end loop;
      end loop;
      wait for 10 us;
    end if;
  end loop;
  check(all_data_received='1',"Data not completely received!");
  end_sim <= '1';
  test_runner_cleanup(runner); -- Simulation ends here
  wait;
end process main_proc;



matrix_valid <= axis_out.tvalid and axis_out_tready.tready;
convert_to_matrix_process : process(all)
variable sidx : integer;
--variable s_pps : std_logic;
variable link_valid : std_logic;
begin
  sidx := axis_out.tdata'length-1;
  for sample_out in 0 to g_output_samples_wide-1 loop

    link_valid         := axis_out.tuser(48);
    matrix(sample_out) <= link_valid & axis_out.tdata(sidx downto sidx-(g_sample_width-1));
    sidx := sidx - (g_sample_width);
  end loop;
end process convert_to_matrix_process;

self_check_proc : process
--variable jdata_temp : std_logic_vector(jdata'length-1 downto 0);
variable sample     : std_logic_vector(g_sample_width-1 downto 0);
--variable temp_slvc   : std_logic_vector(31 downto 0);
variable used_samples : integer := (g_output_samples_wide-1);
variable pps_bit      : std_logic;
variable fidx         : unsigned(g_sample_width-7 downto 0);
variable pps_init_rec : boolean := false;
variable tcheck       : time;
variable last_pps     : time;
variable sample_num_var : integer;
begin
  all_data_received <= '0';
  assert ((32*g_num_mult_frames_to_send*g_input_samples_wide) mod g_output_samples_wide)=0 report "Check logic requires generics to be set such that no data is leftover in the pipeline" severity error;
  fidx                      := to_unsigned(0,fidx'length);
  for multiframes in 0 to g_num_mult_frames_to_send-8000 loop -- we miss a fair number of multiframes due to the various steps to enable the input processor
     
    for idx in 0 to 31 loop
      --temp_slvc              := std_logic_vector(to_unsigned(fidx,32));
      --report "temp_slvc = 0x" & to_hstring(temp_slvc) severity note;
      for sidx in 0 to g_input_samples_wide-1 loop
        sample(5 downto 0)  := std_logic_vector(to_unsigned(sidx,6));
        sample(g_sample_width-1 downto 6) := std_logic_vector(fidx); -- grab the lower 6 bits of the frame count. [or whatever number fills up the sample width).

        -- lets find some valid data to check
        if used_samples=(g_output_samples_wide-1) then
          wait until falling_edge(dsp_clk) and matrix_valid='1';
        end if;
        while matrix(used_samples)(g_sample_width)='0' loop
          -- this data has the link-valid set to '0' we expect 0x0
          -- verify it's zero
          check(unsigned(matrix(used_samples)(g_sample_width-1 downto 0))=0,"multframe=" & integer'image(multiframes) & " idx=" & integer'image(idx) & " sidx=" & integer'image(sidx) & " expected 0x0" & to_hstring(pps_bit & sample));
          -- and skip to next sample
          if used_samples=0 then
            used_samples := (g_output_samples_wide-1);
            wait until falling_edge(dsp_clk) and matrix_valid='1';
          else
            used_samples := used_samples - 1;
          end if;
        end loop;          
        --report "fidx=" & integer'image(fidx) & " tempslv 0x" & to_hstring(temp_slvc) & " sample 0x" & to_hstring(sample) & " expected 0x" & to_hstring(sample) severity note;
        check(matrix(used_samples)(g_sample_width-1 downto 0) = sample,"multframe=" & integer'image(multiframes) & " idx=" & integer'image(idx) & " sidx=" & integer'image(sidx) & " expected 0x" & to_hstring(pps_bit & sample) & " Received 0x" & to_hstring(matrix(used_samples)));
        sample_num_var := to_integer(unsigned(axis_out.tuser(47 downto 0))) mod (200000*g_input_samples_wide);
        if pps_init_rec then
          if sample_num_var=(200000*g_input_samples_wide-1280) and used_samples=(g_output_samples_wide-1) and axis_out.tstart='1' then
            report "1pps received! (middle packet)" severity note;
            
            tcheck := now - last_pps;
            report "time between 1pps is tcheck = " & time'image(tcheck) severity note;
            last_pps     := now;
  --          if pps_init_rec then
  --            -- verify the time between samples but only if we don't use tready
  --            if g_use_tready=false then
  --              tcheck := now - last_pps;
  --              if g_pps_length_sel<3 then --only do 1pps output checks for small errors in 1pps, the 1pps is less reliable in other modes as we'd need to model how it aligns with data framing
  --                --report "time between 1pps is tcheck = " & time'image(tcheck) severity note;
  --                check(tcheck = (1 ms),"time between 1pps not 1ms as expected! tcheck = " & time'image(tcheck));
  --              end if;
  --            end if;
  --          end if;
          end if;
        else
          -- after the first packet the 1pps ends up in the moddle of a packet so we use the packet it's in
          if sample_num_var=0 and used_samples=(g_output_samples_wide-1) and axis_out.tstart='1' then
            report "1pps received (start of packet)!" severity note;
            check(sidx=0 and idx=0,"1pps must occurs on sample 0 of frame0, idx=" & integer'image(idx) & ", sidx=" & integer'image(sidx));
            last_pps     := now;
            pps_init_rec := true;
          end if;
        end if;
        if used_samples=0 then
          used_samples := (g_output_samples_wide-1);
        else
          used_samples := used_samples - 1;
        end if;
      end loop;
      fidx                      := fidx + 1;
    end loop;
  end loop;
  all_data_received <= '1';
  wait;
end process self_check_proc;


end architecture tb_jesd_input_processor_1_0_arch;
