--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_axis_arb_mux_1_0
-- Created by: Matthew Schiller
-- Created on: September 27, 2023
-- Description: Vunit Bus Model based testbench for axis_buffer

--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib; 
context vunit_lib.vunit_context;
context vunit_lib.vc_context;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;


library osvvm;
use osvvm.RandomPkg.all;

entity tb_axis_arb_mux_1_0 is
  generic (
    runner_cfg  : string := runner_cfg_default);
end entity;

architecture tb_axis_arb_mux_1_0_arch of tb_axis_arb_mux_1_0 is
signal test_done                : std_logic := '0';
signal axi_worker_clk           : std_logic;
signal mux_clk                  : std_logic;
signal mux_clk_rst              : std_logic;
signal axi_worker_rst           : std_logic;
constant c_data_length          : integer := 32;
constant c_tid_length           : integer := 1;
constant c_tdest_length         : integer := 1;
constant c_tuser_length         : integer := 1;
constant c_tusertkeep_length    : integer := 4;
signal input_axis               : t_array_axi_s_c_to_w(3 downto 0)(tdata(c_data_length-1 downto 0),tuser(c_tuser_length-1 downto 0),tid(c_tid_length-1 downto 0),tdest(c_tdest_length-1 downto 0),tstrb(c_tusertkeep_length-1 downto 0),tkeep(c_tusertkeep_length-1 downto 0));
signal input_axis_tready        : t_array_axi_s_w_to_c(3 downto 0);
signal buffer_error             : std_logic_vector(24 downto 0);
signal out_clk                  : std_logic;
signal out_clk_rst              : std_logic;
signal output_axis              : t_axi_s_c_to_w(tdata(c_data_length-1 downto 0),tuser(c_tuser_length-1 downto 0),tid(c_tid_length-1 downto 0),tdest(c_tdest_length-1 downto 0),tstrb(c_tusertkeep_length-1 downto 0),tkeep(c_tusertkeep_length-1 downto 0));
signal output_axis_tready       : t_axi_s_w_to_c;

constant controller_axi_stream0 : axi_stream_master_t := new_axi_stream_master(
  data_length  => c_data_length,
  id_length    => c_tid_length,
  dest_length  => c_tdest_length,
  user_length  => c_tuser_length,
  stall_config => new_stall_config(0.0, 1, 10)
);

constant controller_axi_stream1 : axi_stream_master_t := new_axi_stream_master(
  data_length  => c_data_length,
  id_length    => c_tid_length,
  dest_length  => c_tdest_length,
  user_length  => c_tuser_length,
  stall_config => new_stall_config(0.0, 1, 10)
);

constant controller_axi_stream2 : axi_stream_master_t := new_axi_stream_master(
  data_length  => c_data_length,
  id_length    => c_tid_length,
  dest_length  => c_tdest_length,
  user_length  => c_tuser_length,
  stall_config => new_stall_config(0.0, 1, 10)
);

constant controller_axi_stream3 : axi_stream_master_t := new_axi_stream_master(
  data_length  => c_data_length,
  id_length    => c_tid_length,
  dest_length  => c_tdest_length,
  user_length  => c_tuser_length,
  stall_config => new_stall_config(0.0, 1, 10)
);

constant worker_axi_stream  : axi_stream_slave_t  := new_axi_stream_slave(
  data_length  => c_data_length,
  id_length    => c_tid_length,
  dest_length  => c_tdest_length,
  user_length  => c_tuser_length,
  stall_config => new_stall_config(0.0, 1, 10)
);

type t_array_axi_stream_master is array (3 downto 0) of axi_stream_master_t;

constant controller_axi_stream : t_array_axi_stream_master := (0=>controller_axi_stream0,1=>controller_axi_stream1,2=>controller_axi_stream2,3=>controller_axi_stream3);
signal data_received : std_logic := '0';
constant c_packets_to_test : integer := 32;
constant c_packet_length_to_test : integer := 64;
signal message_comp : std_logic_vector(3 downto 0) := "0000";
begin

  assert c_packet_length_to_test>1 report "Packet length must be greater than 1" severity failure;

error_proc : process
begin
  wait until mux_clk'event and mux_clk='0' and mux_clk_rst= '0';
  assert unsigned(buffer_error)=0 report "Buffer error occured: 0x" & to_hstring(buffer_error) severity failure;
end process error_proc;

  clkA_gen : process
  begin
    axi_worker_clk <= '0';
    wait for 10 ns;
    axi_worker_clk <= '1';
    wait for 10 ns;
    if test_done='1' then
      wait;
    end if;
  end process clkA_gen;

  clkB_gen : process
  begin
    mux_clk <= '0';
    wait for 7.5 ns;
    mux_clk <= '1';
    wait for 7.5 ns;
    if test_done='1' then
      wait;
    end if;
  end process clkB_gen;

  clkC_gen : process
  begin
    out_clk <= '0';
    wait for 5 ns;
    out_clk <= '1';
    wait for 5 ns;
    if test_done='1' then
      wait;
    end if;
  end process clkC_gen;

  wait_for_msg_st : process
  begin
    wait until axi_worker_clk'event and axi_worker_clk='0';
    for queidx in 0 to 3 loop
      if input_axis(queidx).tvalid='1' and input_axis(queidx).tlast='1' and input_axis_tready(queidx).tready='1' then
        message_comp(queidx)  <= '1';
      end if;
    end loop;
    wait until axi_worker_clk'event and axi_worker_clk='1';
    if message_comp="1111" then
      wait until axi_worker_clk'event and axi_worker_clk='1';
      message_comp <= "0000";
    end if;
  end process wait_for_msg_st;

        

  main_proc : process
  variable tdata  : std_logic_vector(c_data_length-1 downto 0);
  variable tkeep  : std_logic_vector(c_tusertkeep_length-1 downto 0);
  variable tstrb  : std_logic_vector(c_tusertkeep_length-1 downto 0);
  variable tuser  : std_logic_vector(c_tuser_length-1 downto 0);
  variable tid    : std_logic_vector(c_tid_length-1 downto 0);
  variable tdest  : std_logic_vector(c_tdest_length-1 downto 0);
  variable tlast  : std_logic;
  variable rnd : RandomPType;
  variable packet_len : integer;
  begin
    test_done                 <= '0';
    while test_suite loop
      test_runner_setup(runner, runner_cfg);
      --inst_string <= rnd'instance_name;
      rnd.InitSeed("RandSeedA");
      axi_worker_rst            <= '1';
      mux_clk_rst               <= '1';
      out_clk_rst               <= '1';
      tdata                     := (others => '0');
      tdest                     := (others => '0');
      tkeep                     := (others => '1');
      tstrb                     := (others => '1');
      tid                       := (others => '0');
      tdest                     := (others => '0');
      tuser                     := (others => '0');
      wait for 100 ns;
      wait until out_clk'event and out_clk='1';
      wait until mux_clk'event and mux_clk='1';
      wait until axi_worker_clk'event and axi_worker_clk='1';
      out_clk_rst  <= '0';
      wait until out_clk'event and out_clk='1';
      mux_clk_rst  <= '0';
      wait until mux_clk'event and mux_clk='1';
      axi_worker_rst <= '0';
      wait until axi_worker_clk'event and axi_worker_clk='1';

      if run("basictest") then
        for pkt_idx in 1 to c_packets_to_test loop
          
          packet_len := c_packet_length_to_test;
          --push(dqueue,packet_len);
          for axi_input in 0 to 3 loop
            for packet_word in 1 to packet_len loop
              tdata               := std_logic_vector(to_unsigned(axi_input,8)) & std_logic_vector(unsigned(tdata(23 downto 0))+1);--rnd.RandSlv(tdata'length);
              if packet_word=1 then
                report "Send packet " & integer'image(pkt_idx) & " of " & integer'image(c_packets_to_test) & " with data 0x" & to_hstring(tdata) severity note;
              end if;
              if packet_word=packet_len then
                tlast             := '1';
              else
                tlast             := '0';
              end if;
              push_axi_stream(net => net, axi_stream => controller_axi_stream(axi_input), tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
            end loop;
          end loop;
          if pkt_idx<c_packets_to_test then
              -- we only wait until one of the inputs starts.
              wait until axi_worker_clk'event and axi_worker_clk='1' and message_comp="1111";
          end if;
        end loop;
        for waitloopidx in 1 to 100000 loop
          if data_received='0' then
            wait for 1 us;
            report "Time Check! " & integer'image(waitloopidx) & "us elapsed" severity note;
          else
            wait until out_clk'event and out_clk='1';
          end if;
        end loop;
        check(data_received='1', "All data was not verified after 100mS something went wrong");  
      end if;
    end loop;
    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main_proc;

  verify_proc : process
    variable ctdata  : std_logic_vector(c_data_length-1 downto 0);
    variable ctkeep  : std_logic_vector(c_tusertkeep_length-1 downto 0);
    variable ctstrb  : std_logic_vector(c_tusertkeep_length-1 downto 0);
    variable ctuser  : std_logic_vector(c_tuser_length-1 downto 0);
    variable ctid    : std_logic_vector(c_tid_length-1 downto 0);
    variable ctdest  : std_logic_vector(c_tdest_length-1 downto 0);
    variable ctlast  : std_logic;
    variable ctuserg : std_logic_vector(c_tuser_length-1 downto 0);
    variable ctidg   : std_logic_vector(c_tid_length-1 downto 0);
    variable ctdestg : std_logic_vector(c_tdest_length-1 downto 0);
  
    variable tdata  : std_logic_vector(c_data_length-1 downto 0);
    variable tkeep  : std_logic_vector(c_tusertkeep_length-1 downto 0);
    variable tstrb  : std_logic_vector(c_tusertkeep_length-1 downto 0);
    variable tuser  : std_logic_vector(c_tuser_length-1 downto 0);
    variable tid    : std_logic_vector(c_tid_length-1 downto 0);
    variable tdest  : std_logic_vector(c_tdest_length-1 downto 0);
    variable tlast  : std_logic;
    variable packets_to_verify : integer;
    variable packet_length : integer;
    variable rnd    : RandomPType; 
  
    begin
      data_received                 <= '0';
     
      wait for 200 ns;
      --while test_suite loop
      --instance_name := pop(dqueue);
      rnd.InitSeed("RandSeedA");
      ctdata                    := (others => '0');
      ctdest                    := (others => '0');
      ctuser                    := (others => '0');
      ctid                      := (others => '0');
      ctkeep                    := (others => '1');
      ctstrb                    := (others => '1');
      if running_test_case="basictest" then
  
        packets_to_verify := c_packets_to_test;
        for pkt_idx in 1 to packets_to_verify*4 loop
          packet_length := c_packet_length_to_test;
          pop_axi_stream(net => net, axi_stream => worker_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
          ctdata := tdata; -- trust the first word is correct
          report "Processing Rx Packet " & integer'image(pkt_idx) & " of " & integer'image(packets_to_verify*4) & " from Ch 0x" & to_hstring(tdata(31 downto 24)) & " with starting data 0x" & to_hstring(tdata(23 downto 0)) severity note; 
          check(tlast='0', "Tlast must be 0 on first word");

          for packet_word in 2 to packet_length loop
            pop_axi_stream(net => net, axi_stream => worker_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
            ctdata              := std_logic_vector(unsigned(ctdata)+1); --rnd.RandSlv(tdata'length);
            if packet_word=packet_length then
              ctlast             := '1';
  
            else
              ctlast             := '0';
            end if;
            check(tdata=ctdata,"Tdata not as expected");
            check(tlast=ctlast,"tlast not as expected");
            check(tkeep=ctkeep,"tkeep not as expected");
            check(tstrb=ctstrb,"tstrb not as expected");
            check(tid=ctid,"tid not as expected");
            check(tdest=ctdest,"Tdest not as expected");
            check(tuser=ctuser,"Tdest not as expected");
          end loop;
        end loop;
        wait for 500 ns;
        report "All Data Received" severity note;
        data_received <= '1';         
      end if;
      wait;
    end process verify_proc;


  uut : entity work.axis_arb_mux_1_0
    generic map(
      g_num_input_ports             => 4,
      g_tdata_width                 => c_data_length,
      g_tuser_width                 => c_tuser_length,
      g_tid_width                   => c_tid_length,
      g_tdest_width                 => c_tdest_length,
      g_use_tid                     => false,
      g_use_tuser                   => false,
      g_use_tdest                   => false,
      g_inp_async_fifo              => (others => true),
      g_inp_data_buffsize           => (others => 1024),
      g_inp_meta_buffsize           => (others => 32),
      g_inp_data_almost_full_thresh => (others => 8),
      g_inp_meta_almost_full_thresh => (others => 8),
      g_inp_axi_mode_input          => (others => true),
      g_inp_tstart_exists           => (others => false),
      g_inp_max_packet_size         => (others => 8192),
      g_out_async_fifo              => true,
      g_out_data_buffsize           => 1024,
      g_out_meta_buffsize           => 32,
      g_out_data_almost_full_thresh => 8,
      g_out_meta_almost_full_thresh => 8
    )
    port map(
      i_input_clk                   => (others => axi_worker_clk),
      i_input_clk_rst               => (others => axi_worker_rst),
      i_input_axis                  => input_axis,
      o_input_axis_tready           => input_axis_tready,
      i_mux_clk                     => mux_clk,
      i_mux_clk_rst                 => mux_clk_rst,
      o_buffer_error                => buffer_error,
      i_output_clk                  => out_clk,
      i_output_clk_rst              => out_clk_rst,
      o_output_axis                 => output_axis,
      i_output_axis_tready          => output_axis_tready
    );
  
    vunit_axisc0: entity vunit_lib.axi_stream_master
    generic map(
      master                  => controller_axi_stream0,
      drive_invalid           => true,
      drive_invalid_val       => 'X',
      drive_invalid_val_user  => '0'
    )
    port map(
      aclk                    => axi_worker_clk,
      areset_n                => not(axi_worker_rst),
      tvalid                  => input_axis(0).tvalid,
      tready                  => input_axis_tready(0).tready,
      tdata                   => input_axis(0).tdata,
      tlast                   => input_axis(0).tlast,
      tkeep                   => input_axis(0).tkeep,
      tstrb                   => input_axis(0).tstrb,
      tid                     => input_axis(0).tid,
      tdest                   => input_axis(0).tdest,
      tuser                   => input_axis(0).tuser
    );
    vunit_axisc1: entity vunit_lib.axi_stream_master
    generic map(
      master                  => controller_axi_stream1,
      drive_invalid           => true,
      drive_invalid_val       => 'X',
      drive_invalid_val_user  => '0'
    )
    port map(
      aclk                    => axi_worker_clk,
      areset_n                => not(axi_worker_rst),
      tvalid                  => input_axis(1).tvalid,
      tready                  => input_axis_tready(1).tready,
      tdata                   => input_axis(1).tdata,
      tlast                   => input_axis(1).tlast,
      tkeep                   => input_axis(1).tkeep,
      tstrb                   => input_axis(1).tstrb,
      tid                     => input_axis(1).tid,
      tdest                   => input_axis(1).tdest,
      tuser                   => input_axis(1).tuser
    );
    vunit_axisc2: entity vunit_lib.axi_stream_master
    generic map(
      master                  => controller_axi_stream2,
      drive_invalid           => true,
      drive_invalid_val       => 'X',
      drive_invalid_val_user  => '0'
    )
    port map(
      aclk                    => axi_worker_clk,
      areset_n                => not(axi_worker_rst),
      tvalid                  => input_axis(2).tvalid,
      tready                  => input_axis_tready(2).tready,
      tdata                   => input_axis(2).tdata,
      tlast                   => input_axis(2).tlast,
      tkeep                   => input_axis(2).tkeep,
      tstrb                   => input_axis(2).tstrb,
      tid                     => input_axis(2).tid,
      tdest                   => input_axis(2).tdest,
      tuser                   => input_axis(2).tuser
    );
    vunit_axisc3: entity vunit_lib.axi_stream_master
    generic map(
      master                  => controller_axi_stream3,
      drive_invalid           => true,
      drive_invalid_val       => 'X',
      drive_invalid_val_user  => '0'
    )
    port map(
      aclk                    => axi_worker_clk,
      areset_n                => not(axi_worker_rst),
      tvalid                  => input_axis(3).tvalid,
      tready                  => input_axis_tready(3).tready,
      tdata                   => input_axis(3).tdata,
      tlast                   => input_axis(3).tlast,
      tkeep                   => input_axis(3).tkeep,
      tstrb                   => input_axis(3).tstrb,
      tid                     => input_axis(3).tid,
      tdest                   => input_axis(3).tdest,
      tuser                   => input_axis(3).tuser
    );

  vunit_axisw : entity vunit_lib.axi_stream_slave
    generic map(
      slave                   => worker_axi_stream
    )
    port map(
      aclk                    => out_clk,
      areset_n                => not(out_clk_rst),
      tvalid                  => output_axis.tvalid,
      tready                  => output_axis_tready.tready,
      tdata                   => output_axis.tdata,
      tlast                   => output_axis.tlast,
      tkeep                   => output_axis.tkeep,
      tstrb                   => output_axis.tstrb,
      tid                     => output_axis.tid,
      tdest                   => output_axis.tdest,
      tuser                   => output_axis.tuser
    );
  

end architecture tb_axis_arb_mux_1_0_arch;


