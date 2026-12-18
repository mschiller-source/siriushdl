--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_axis_buffer_1_0
-- Created by: Matthew Schiller
-- Created on: September 27, 2023
-- Description: Vunit Bus Model based testbench for axis_buffer

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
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

entity tb_axis_buffer_1_0 is
  generic (
    g_sim_max_packet              : natural := 8192; -- that the simulation will generate
    g_sim_use_full_speed_input    : boolean;
    g_sim_use_full_speed_output   : boolean;
    g_sim_num_random_packets      : natural := 100;
    g_data_buffsize           : natural := 1024;
    g_meta_buffsize           : natural := 32;
    g_data_almost_full_thresh : natural := 8;    
    g_meta_almost_full_thresh : natural := 8;   
    g_axi_mode_input          : boolean := true; --when false, Tready acts like a "wait" signal .  Tready='0' means the fifo is almost full, so please stop sending data.  However even when '0' the buffer will still accept incoming data if Tvalid='1'
                                                 -- when true Tready is used as specified by the AXIS specification
    g_tstart_exists           : boolean := false;  -- typically AXI streaming does not have tstart, we'll create it if this is false.
    g_packet_mode             : boolean := false;  -- when true the read-side of the buffer waits for an entire packet to be in the buffer (eg a tlast has been received) before the buffer is read.
                                                   -- when false the buffer is read as quickly as data becomes available
    g_max_packet_size         : integer := 512;    -- Max packet size in packet mode.  In non packet mode, there is no max packet size in the UUT  This refers to the UUT!

    g_use_meta_fifo           : boolean := true;
    -- TID/TUser/Tdest are considered meta data, and assumed to only change on the first sample of a packet when g_use_meta_fifo=true; when g_use_meta_fifo=false, these fields are treated as data;
    g_use_tid                 : boolean := true;  -- buffer the TID signal through the buffer when true; when false TID will be set to 0 on the output o_c00_axis
    g_use_tuser               : boolean := true;  -- when true: buffer the TUSER signal through the buffer, when false TUSER will be dropped and be set to 0 on the output o_c00_axis
    g_use_tdest               : boolean := true;  -- when true: buffer the TDEST signal through the buffer, when false TDEST will be dropped and be set to 0 on the output o_c00_axis
    
    g_fast_worker_clk         : boolean := true;
    g_fast_controller_clk     : boolean := true;
    --g_async_fifo              : boolean := true;   -- if true, use an Async FIFO to cross clock domains, the user should supply two different clocks on the read/write side.  if false be sure to set both clocks to the same clock domain.
    runner_cfg                : string := runner_cfg_default);
end entity tb_axis_buffer_1_0;

architecture tb_axis_buffer_1_0_arch of tb_axis_buffer_1_0 is
function f_calc_async_fifo(fast_worker_clk:boolean;fast_controller_clk:boolean) return boolean is
begin
  if fast_worker_clk = fast_controller_clk then
    return false;
  else
    return true;
  end if;
end function f_calc_async_fifo;
constant c_async_fifo               : boolean := f_calc_async_fifo(g_fast_worker_clk,g_fast_controller_clk);
constant c_data_length              : integer := 32;
constant c_tstrb_tkeep_length       : integer := c_data_length/8; -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
constant c_tuser_length             : integer := 16;
constant c_tid_length               : integer := 4;
constant c_tdest_length             : integer := 16;
constant c_num_random_packets       : integer := g_sim_num_random_packets;

signal axi_worker_clk               : std_logic;
signal axi_controller_clk           : std_logic;
signal test_done                    : std_logic := '0';
signal axi_worker_clk_reset         : std_logic;
signal axi_controller_clk_reset     : std_logic;

signal worker_axis_c2w              : t_axi_s_c_to_w(tdata(c_data_length-1 downto 0),tstrb(c_tstrb_tkeep_length-1 downto 0),tkeep(c_tstrb_tkeep_length-1 downto 0),tid(c_tid_length-1 downto 0),tuser(c_tuser_length-1 downto 0),tdest(c_tdest_length-1 downto 0));
signal worker_axis_w2c              : t_axi_s_w_to_c;


signal controller_axis_c2w          : t_axi_s_c_to_w(tdata(c_data_length-1 downto 0),tstrb(c_tstrb_tkeep_length-1 downto 0),tkeep(c_tstrb_tkeep_length-1 downto 0),tid(c_tid_length-1 downto 0),tuser(c_tuser_length-1 downto 0),tdest(c_tdest_length-1 downto 0));
signal controller_axis_w2c          : t_axi_s_w_to_c;

signal data_received                : std_logic := '0';
constant c_full_input : real := sel_a_b(g_sim_use_full_speed_input,0.0,0.05);
constant c_full_output : real := sel_a_b(g_sim_use_full_speed_output,0.0,0.05);

constant controller_axi_stream : axi_stream_master_t := new_axi_stream_master(
  data_length  => c_data_length,
  id_length    => c_tid_length,
  dest_length  => c_tdest_length,
  user_length  => c_tuser_length,
  stall_config => new_stall_config(c_full_input, 1, 10)
);
constant worker_axi_stream  : axi_stream_slave_t  := new_axi_stream_slave(
  data_length  => c_data_length,
  id_length    => c_tid_length,
  dest_length  => c_tdest_length,
  user_length  => c_tuser_length,
  stall_config => new_stall_config(c_full_output, 1, 10)
);

signal controller_clk_error : std_logic_vector(2 downto 0);
signal worker_clk_error     : std_logic_vector(1 downto 0);
--signal dqueue               : queue_t := new_queue; -- @suppress "signal dqueue is never written"
--signal inst_string          : string;
begin
  
  clkA_gen : process
  begin
    axi_worker_clk <= '0';
    if g_fast_worker_clk then
      wait for 5 nS;
    else
      wait for 10 ns;
    end if;
    axi_worker_clk <= '1';
    if g_fast_worker_clk then
      wait for 5 nS;
    else
      wait for 10 ns;
    end if;
    if test_done='1' then
      wait;
    end if;
  end process clkA_gen;
  clkB_gen : process
  begin
    axi_controller_clk <= '0';
    if g_fast_controller_clk then
      wait for 5 nS;
    else
      wait for 10 ns;
    end if;
    axi_controller_clk <= '1';
    if g_fast_controller_clk then
      wait for 5 nS;
    else
      wait for 10 ns;
    end if;
    if test_done='1' then
      wait;
    end if;
  end process clkB_gen;

  main_proc : process
  variable tdata  : std_logic_vector(c_data_length-1 downto 0);
  variable tkeep  : std_logic_vector(c_tstrb_tkeep_length-1 downto 0);
  variable tstrb  : std_logic_vector(c_tstrb_tkeep_length-1 downto 0);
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
      -- VUnit's seed for this test: new data in every run, and --seed repeats a run. The process
      -- that checks the output seeds its generator the same way, to expect the same data.
      rnd.InitSeed(string'(get_seed(runner_cfg)));
      axi_worker_clk_reset      <= '1';
      axi_controller_clk_reset  <= '1';
      tdata                     := (others => '0');
      tdest                     := (others => '0');
      tkeep                     := (others => '1');
      tstrb                     := (others => '1');

      wait for 100 ns;
      wait until axi_controller_clk'event and axi_controller_clk='1';
      axi_controller_clk_reset  <= '0';
      wait until axi_worker_clk'event and axi_worker_clk='1';
      axi_worker_clk_reset      <= '0';
      if run("length1_packet_2000") then
        for pkt_idx in 1 to 2000 loop
          packet_len := 1;
          --push(dqueue,packet_len);
          for packet_word in 1 to packet_len loop
            tuser               := rnd.RandSlv(tuser'length);
            --push(dqueue,tuser);
            tdata               := std_logic_vector(unsigned(tdata)+1);--rnd.RandSlv(tdata'length);
            --push(dqueue,tdata);
            tid                 := rnd.RandSlv(tid'length);
            --push(dqueue,tid);
            tdest               := rnd.RandSlv(tdest'length);
            --push(dqueue,tdest);
            if (pkt_idx mod 2)=0 then
              tkeep(3 downto 0) := (others => '1');
              if (packet_word mod 4)=0 then
                tstrb(3 downto 0) := (others => '0');
              else
                tstrb(3 downto 0) := (others => '1');
              end if;
            else
              tkeep(3 downto 0) := (others => '0');
            end if;
            if packet_word=packet_len then
              tlast             := '1';
            else
              tlast             := '0';
            end if;
            push_axi_stream(net => net, axi_stream => controller_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
          end loop;
          if pkt_idx<2000 then
             wait until axi_worker_clk'event and axi_worker_clk='0' and worker_axis_c2w.tvalid='1' and worker_axis_c2w.tlast='1';
          end if;
        end loop;
        for waitloopidx in 1 to 100000 loop
          if data_received='0' then
            wait for 1 us;
            report "Time Check! " & integer'image(waitloopidx) & "us elapsed" severity note;
          end if;
        end loop;
        check(data_received='1', "All data was not verified after 100mS something went wrong");      
      elsif run("4packet_test") then
        -- This is a simple 4 packet test
        -- the test bench will send 4 8 word long packets and verify that 4 packets are received
        --push(dqueue,4);
        for pkt_idx in 1 to 4 loop
          --push(dqueue,8);
          for packet_word in 1 to 8 loop
            tuser               := rnd.RandSlv(tuser'length);
            tdata(15 downto 0)  := std_logic_vector(to_signed(pkt_idx*256+packet_word,16));
            tdata(31 downto 16) := std_logic_vector(to_signed(0-(pkt_idx*256+packet_word),16));
            tid                 := std_logic_vector(to_unsigned(pkt_idx*16+packet_word+1,tid'length));
            tdest(7 downto 0)   := std_logic_vector(to_signed(pkt_idx*16+packet_word,8));
            tdest(15 downto 8)  := std_logic_vector(to_signed(0-(pkt_idx*16+packet_word),8));
            --push(dqueue,tuser);
            --push(dqueue,tdata);
            --push(dqueue,tid);
            --push(dqueue,tdest);
            if (pkt_idx mod 2)=0 then
              tkeep(3 downto 0) := (others => '1');
              if (packet_word mod 4)=0 then
                tstrb(3 downto 0) := (others => '0');
              else
                tstrb(3 downto 0) := (others => '1');
              end if;
            else
              tkeep(3 downto 0) := (others => '0');
            end if;
            if packet_word=8 then
              tlast             := '1';
            else
              tlast             := '0';
            end if;
            push_axi_stream(net => net, axi_stream => controller_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
          end loop;
          if pkt_idx<4 then
             wait until axi_worker_clk'event and axi_worker_clk='0' and worker_axis_c2w.tvalid='1' and worker_axis_c2w.tlast='1';
          end if;
        end loop;
        wait for 50000 ns;
        check(data_received='1', "All data was not verified after 50000nS something went wrong");
      elsif run("Random_Packet_Test") then
        -- in random mode we don't use the queues, because GHDL and nvc seem to struggle with them
        -- instead we use a random variable with the same initial value
        --push(dqueue,rnd'instance_name);
        --push(dqueue,c_num_random_packets);
        for pkt_idx in 1 to c_num_random_packets loop
          if g_packet_mode then
            -- only generate packets upto 1024 words
            packet_len := rnd.RandInt(1,minimum(g_max_packet_size,g_sim_max_packet));
          else
            -- in non packet mode generate large packets if on ghdl or modelsim
            -- but use low packet size for nvc due to heap problems
            packet_len := rnd.RandInt(1,g_sim_max_packet);
          end if;
          --push(dqueue,packet_len);
          for packet_word in 1 to packet_len loop
            tuser               := rnd.RandSlv(tuser'length);
            --push(dqueue,tuser);
            tdata               := rnd.RandSlv(tdata'length);
            --push(dqueue,tdata);
            tid                 := rnd.RandSlv(tid'length);
            --push(dqueue,tid);
            tdest               := rnd.RandSlv(tdest'length);
            --push(dqueue,tdest);
            if (pkt_idx mod 2)=0 then
              tkeep(3 downto 0) := (others => '1');
              if (packet_word mod 4)=0 then
                tstrb(3 downto 0) := (others => '0');
              else
                tstrb(3 downto 0) := (others => '1');
              end if;
            else
              tkeep(3 downto 0) := (others => '0');
            end if;
            if packet_word=packet_len then
              tlast             := '1';
            else
              tlast             := '0';
            end if;
            push_axi_stream(net => net, axi_stream => controller_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
          end loop;
          if pkt_idx<c_num_random_packets then
             wait until axi_worker_clk'event and axi_worker_clk='0' and worker_axis_c2w.tvalid='1' and worker_axis_c2w.tlast='1';
          end if;
        end loop;
        for waitloopidx in 1 to 100000 loop
          if data_received='0' then
            wait for 1 us;
            report "Time Check! " & integer'image(waitloopidx) & "us elapsed" severity note;
          else
            wait until axi_controller_clk'event and axi_controller_clk='1';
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
  variable ctkeep  : std_logic_vector(c_tstrb_tkeep_length-1 downto 0);
  variable ctstrb  : std_logic_vector(c_tstrb_tkeep_length-1 downto 0);
  variable ctuser  : std_logic_vector(c_tuser_length-1 downto 0);
  variable ctid    : std_logic_vector(c_tid_length-1 downto 0);
  variable ctdest  : std_logic_vector(c_tdest_length-1 downto 0);
  variable ctlast  : std_logic;
  variable ctuserg : std_logic_vector(c_tuser_length-1 downto 0);
  variable ctidg   : std_logic_vector(c_tid_length-1 downto 0);
  variable ctdestg : std_logic_vector(c_tdest_length-1 downto 0);

  variable tdata  : std_logic_vector(c_data_length-1 downto 0);
  variable tkeep  : std_logic_vector(c_tstrb_tkeep_length-1 downto 0);
  variable tstrb  : std_logic_vector(c_tstrb_tkeep_length-1 downto 0);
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
    -- Same seed as the process that sends the data
    rnd.InitSeed(string'(get_seed(runner_cfg)));
    ctdata                    := (others => '0');
    ctdest                    := (others => '0');
    ctuser                    := (others => '0');
    ctid                      := (others => '0');
    ctkeep                    := (others => '1');
    ctstrb                    := (others => '1');
    if running_test_case="length1_packet_2000" then

      packets_to_verify := 2000;
      for pkt_idx in 1 to packets_to_verify loop
        packet_length := 1;
        for packet_word in 1 to packet_length loop
          ctuserg             := rnd.RandSlv(tuser'length);
          ctdata              := std_logic_vector(unsigned(ctdata)+1); --rnd.RandSlv(tdata'length);
          ctidg               := rnd.RandSlv(tid'length);
          ctdestg             := rnd.RandSlv(tdest'length);
          if g_use_meta_fifo then
            if packet_word=1 then
              -- when in meta mode, we only forward these at the start of a packet!
              if g_use_tuser then
                ctuser             := ctuserg;
              end if;
              if g_use_tid then
                ctid               := ctidg;
              end if;
              if g_use_tdest then
                ctdest             := ctdestg;
              end if;
            end if;
          else
            -- if we aren't in meta mode, we forward these regardless and therefore they change every clock
              if g_use_tuser then
                ctuser             := ctuserg;
              end if;
              if g_use_tid then
                ctid               := ctidg;
              end if;
              if g_use_tdest then
                ctdest             := ctdestg;
              end if;
          end if;
          if (pkt_idx mod 2)=0 then
            ctkeep(3 downto 0) := (others => '1');
            if (packet_word mod 4)=0 then
              ctstrb(3 downto 0) := (others => '0');
            else
              ctstrb(3 downto 0) := (others => '1');
            end if;
          else
            ctkeep(3 downto 0) := (others => '0');
          end if;
          if packet_word=packet_length then
            ctlast             := '1';

          else
            ctlast             := '0';
          end if;
          pop_axi_stream(net => net, axi_stream => worker_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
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
      data_received <= '1';         
    elsif running_test_case="4packet_test" then
      -- This is a simple 4 packet test
      -- the test bench will send 4 8 word long packets and verify that 4 packets are received
      packets_to_verify := 4;
      for pkt_idx in 1 to packets_to_verify loop
        packet_length := 8;
        for packet_word in 1 to packet_length loop
          ctuserg               := rnd.RandSlv(tuser'length);
          ctdata(15 downto 0)   := std_logic_vector(to_signed(pkt_idx*256+packet_word,16));
          ctdata(31 downto 16)  := std_logic_vector(to_signed(0-(pkt_idx*256+packet_word),16));
          ctidg                 := std_logic_vector(to_unsigned(pkt_idx*16+packet_word+1,tid'length));
          ctdestg(7 downto 0)   := std_logic_vector(to_signed(pkt_idx*16+packet_word,8));
          ctdestg(15 downto 8)  := std_logic_vector(to_signed(0-(pkt_idx*16+packet_word),8));

          if g_use_meta_fifo then
            if packet_word=1 then
              -- when in meta mode, we only forward these at the start of a packet!
              if g_use_tuser then
                ctuser             := ctuserg;
              end if;
              if g_use_tid then
                ctid               := ctidg;
              end if;
              if g_use_tdest then
                ctdest             := ctdestg;
              end if;
            end if;
          else
            -- if we aren't in meta mode, we forward these regardless and therefore they change every clock
              if g_use_tuser then
                ctuser             := ctuserg;
              end if;
              if g_use_tid then
                ctid               := ctidg;
              end if;
              if g_use_tdest then
                ctdest             := ctdestg;
              end if;
          end if;
          if (pkt_idx mod 2)=0 then
            ctkeep(3 downto 0) := (others => '1');
            if (packet_word mod 4)=0 then
              ctstrb(3 downto 0) := (others => '0');
            else
              ctstrb(3 downto 0) := (others => '1');
            end if;
          else
            ctkeep(3 downto 0) := (others => '0');
          end if;
          if packet_word=packet_length then
            ctlast             := '1';

          else
            ctlast             := '0';
          end if;
          pop_axi_stream(net => net, axi_stream => worker_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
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
      data_received <= '1';
    elsif running_test_case="Random_Packet_Test" then

      packets_to_verify := c_num_random_packets;
      for pkt_idx in 1 to packets_to_verify loop
        if g_packet_mode then
          -- only generate packets upto 1024 words
          packet_length := rnd.RandInt(1,minimum(g_max_packet_size,g_sim_max_packet));
        else
          -- in non packet mode generate large packets
          packet_length := rnd.RandInt(1,g_sim_max_packet);
        end if;
        for packet_word in 1 to packet_length loop
          ctuserg             := rnd.RandSlv(tuser'length);
          ctdata              := rnd.RandSlv(tdata'length);
          ctidg               := rnd.RandSlv(tid'length);
          ctdestg             := rnd.RandSlv(tdest'length);
          if g_use_meta_fifo then
            if packet_word=1 then
              -- when in meta mode, we only forward these at the start of a packet!
              if g_use_tuser then
                ctuser             := ctuserg;
              end if;
              if g_use_tid then
                ctid               := ctidg;
              end if;
              if g_use_tdest then
                ctdest             := ctdestg;
              end if;
            end if;
          else
            -- if we aren't in meta mode, we forward these regardless and therefore they change every clock
              if g_use_tuser then
                ctuser             := ctuserg;
              end if;
              if g_use_tid then
                ctid               := ctidg;
              end if;
              if g_use_tdest then
                ctdest             := ctdestg;
              end if;
          end if;
          if (pkt_idx mod 2)=0 then
            ctkeep(3 downto 0) := (others => '1');
            if (packet_word mod 4)=0 then
              ctstrb(3 downto 0) := (others => '0');
            else
              ctstrb(3 downto 0) := (others => '1');
            end if;
          else
            ctkeep(3 downto 0) := (others => '0');
          end if;
          if packet_word=packet_length then
            ctlast             := '1';

          else
            ctlast             := '0';
          end if;
          pop_axi_stream(net => net, axi_stream => worker_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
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
      data_received <= '1';    
    end if;
    wait;
  end process verify_proc;




  vunit_axisc: entity vunit_lib.axi_stream_master
    generic map(
      master                  => controller_axi_stream,
      drive_invalid           => true,
      drive_invalid_val       => 'X',
      drive_invalid_val_user  => '0'
    )
    port map(
      aclk                    => axi_worker_clk,
      areset_n                => not(axi_worker_clk_reset),
      tvalid                  => worker_axis_c2w.tvalid,
      tready                  => worker_axis_w2c.tready,
      tdata                   => worker_axis_c2w.tdata,
      tlast                   => worker_axis_c2w.tlast,
      tkeep                   => worker_axis_c2w.tkeep,
      tstrb                   => worker_axis_c2w.tstrb,
      tid                     => worker_axis_c2w.tid,
      tdest                   => worker_axis_c2w.tdest,
      tuser                   => worker_axis_c2w.tuser
    );
  

  vunit_axisw : entity vunit_lib.axi_stream_slave
    generic map(
      slave                   => worker_axi_stream
    )
    port map(
      aclk                    => axi_controller_clk,
      areset_n                => not(axi_controller_clk_reset),
      tvalid                  => controller_axis_c2w.tvalid,
      tready                  => controller_axis_w2c.tready,
      tdata                   => controller_axis_c2w.tdata,
      tlast                   => controller_axis_c2w.tlast,
      tkeep                   => controller_axis_c2w.tkeep,
      tstrb                   => controller_axis_c2w.tstrb,
      tid                     => controller_axis_c2w.tid,
      tdest                   => controller_axis_c2w.tdest,
      tuser                   => controller_axis_c2w.tuser
    );
  


  uut : entity siriushdl.axis_buffer_1_0
    generic map(
      g_data_buffsize           => g_data_buffsize,
      g_meta_buffsize           => g_meta_buffsize,
      g_data_almost_full_thresh => g_data_almost_full_thresh,
      g_meta_almost_full_thresh => g_meta_almost_full_thresh,
      g_axi_mode_input          => g_axi_mode_input,
      g_axi_mode_output         => True,
      g_tstart_exists           => g_tstart_exists,
      g_packet_mode             => g_packet_mode,
      g_max_packet_size         => g_max_packet_size,
      g_use_meta_fifo           => g_use_meta_fifo,
      g_use_tid                 => g_use_tid,
      g_use_tuser               => g_use_tuser,
      g_use_tdest               => g_use_tdest,
      g_async_fifo              => c_async_fifo
    )
    port map(
      i_axis_wclk               => axi_worker_clk,
      i_axis_wreset             => axi_worker_clk_reset,
      i_w00_axis                => worker_axis_c2w,
      o_w00_axis                => worker_axis_w2c,
      o_meta_fifo_ovf           => worker_clk_error(0),
      o_data_fifo_ovf           => worker_clk_error(1),

      i_axis_cclk               => axi_controller_clk,
      i_axis_creset             => axi_controller_clk_reset,
      o_c00_axis                => controller_axis_c2w,
      i_c00_axis                => controller_axis_w2c,

      o_out_fifo_ovf            => controller_clk_error(0),
      o_data_fifo_uf            => controller_clk_error(1),
      o_meta_fifo_uf            => controller_clk_error(2),

      i_read_packet             => '1' -- read packet mode is not tested yet
    );

  chk_errors_worker : process (axi_worker_clk)
  begin
    if rising_edge(axi_worker_clk) then
      if axi_worker_clk_reset='0' then
        check(worker_clk_error="00","Worker Error Occurred, not expected");
      end if;
    end if;
  end process chk_errors_worker;
  chk_errors_controller : process (axi_controller_clk)
  begin
    if rising_edge(axi_controller_clk) then
      if axi_controller_clk_reset='0' then
        check(controller_clk_error="000","Controlled Error Occured, not expected");
      end if;
    end if;
  end process chk_errors_controller; 

end architecture tb_axis_buffer_1_0_arch;