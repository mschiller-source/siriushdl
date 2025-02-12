--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_aximm_fifo_fpga_to_sw_1_0
-- Created by: Matthew Schiller
-- Created on: Oct 10, 2023
-- Description: Testbench for aximm_fifo_fpga_to_sw
-- 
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
use siriushdl.aximm_fifo_fpga_to_sw_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_reset_cheby_1_0_consts_pkg.all;
library osvvm;
use osvvm.RandomPkg.all;

entity tb_aximm_fifo_fpga_to_sw_1_0 is
  generic (
    g_data_length    : integer := 32;
    g_use_async_fifo : boolean := true;
    g_prevent_fifo_writes_until_tlast : boolean := true;
    runner_cfg : string);
end entity tb_aximm_fifo_fpga_to_sw_1_0;

architecture tb_aximm_fifo_fpga_to_sw_1_0_arch of tb_aximm_fifo_fpga_to_sw_1_0 is
signal test_done            : std_logic;
signal aximm_clk            : std_logic;
signal fpga_clk             : std_logic;
signal aximm_reset          : std_logic;
signal aximm_c_to_w         : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c         : t_axi_mm_lite32_w_to_c;
constant c_fifo_depth       : integer := 8192;
constant c_data_length              : integer := g_data_length;
constant c_depth_multiplier         : integer := c_data_length/32;
constant c_tstrb_tkeep_length       : integer := c_data_length/8; -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
constant c_tuser_length             : integer := 8;
constant c_tid_length               : integer := 8;
constant c_tdest_length             : integer := 8;

signal worker_axis_c2w      : t_axi_s_c_to_w(tdata(c_data_length-1 downto 0),tstrb(c_tstrb_tkeep_length-1 downto 0),tkeep(c_tstrb_tkeep_length-1 downto 0),tid(c_tid_length-1 downto 0),tuser(c_tuser_length-1 downto 0),tdest(c_tdest_length-1 downto 0));
signal worker_axis_w2c      : t_axi_s_w_to_c;
--alias reset_axi is <<signal .tb_aximm_fifo_fpga_to_sw_1_0.uut.aximm_reset : std_logic>>;
--alias reset_fpga is <<signal .tb_aximm_fifo_fpga_to_sw_1_0.uut.fpga_clk_reset : std_logic>>;

signal reset_axi            : std_logic;
signal reset_fpga           : std_logic;
constant axil_bus           : bus_master_t := new_bus(data_length => 32, address_length => 32);

constant controller_axi_stream : axi_stream_master_t := new_axi_stream_master(
  data_length  => c_data_length,
  id_length    => c_tid_length,
  dest_length  => c_tdest_length,
  user_length  => c_tuser_length,
  stall_config => new_stall_config(0.05, 1, 10)
);

begin
  clkA_gen : process
  begin
    aximm_clk <= '0';
    if g_use_async_fifo then
      wait for 5 nS; --this looks weird but is intended to ensure we have same delta clocks as the clkB_gen which actually changes this
    else
      wait for 5 ns;
    end if;
    aximm_clk <= '1';
    if g_use_async_fifo then
      wait for 5 nS; --this looks weird but is intended to ensure we have same delta clocks as the clkB_gen which actually changes this
    else
      wait for 5 ns;
    end if;
    if test_done='1' then
      wait;
    end if;
  end process clkA_gen;
  clkB_gen : process
  begin
    fpga_clk <= '0';
    if g_use_async_fifo then
      wait for 2 nS; --this looks weird but is intended to ensure we have same delta clocks as the clkB_gen which actually changes this
    else
      wait for 5 ns;
    end if;
    fpga_clk <= '1';
    if g_use_async_fifo then
      wait for 2 nS; --this looks weird but is intended to ensure we have same delta clocks as the clkB_gen which actually changes this
    else
      wait for 5 ns;
    end if;
    if test_done='1' then
      wait;
    end if;
  end process clkB_gen;  

  main : process
    --variable test_delay : unsigned(7 downto 0);
    --variable num_tests : integer;
    variable check_var : std_logic_vector(31 downto 0);
    variable d_to_write_aximm : std_logic_vector(31 downto 0);
    variable d_read : std_logic_vector(31 downto 0);
    variable tdata_ext : std_logic_vector((c_depth_multiplier*32)-1 downto 0);
    variable tdata  : std_logic_vector(c_data_length-1 downto 0);
    variable tkeep  : std_logic_vector(c_tstrb_tkeep_length-1 downto 0);
    variable tstrb  : std_logic_vector(c_tstrb_tkeep_length-1 downto 0);
    variable tuser  : std_logic_vector(c_tuser_length-1 downto 0);
    variable tid    : std_logic_vector(c_tid_length-1 downto 0);
    variable tdest  : std_logic_vector(c_tdest_length-1 downto 0);
    variable tlast  : std_logic;
    variable rnd       : RandomPType;
    variable v_TIME : time := 0 ns;
    variable packet_to_start : integer;
  begin
    test_runner_setup(runner, runner_cfg);
    test_done   <= '0';
    aximm_reset <= '1';
    rnd.InitSeed("AXIMM FIFO Test!");
    wait for 100 ns;
    assert aximm_reset='1' report "Axi Reset not '1' as expected" severity failure;
    assert reset_fpga='1' report "FPGA Reset not '1' as expected" severity failure;
    wait until aximm_clk'event and aximm_clk='0';
    
    aximm_reset <= '0';
    wait for 100 ns;
    d_to_write_aximm := x"0000FFFF";
    write_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_INPUTRESET_ADDR+c_AXIMM_RESET_RESETCONTROL_ADDR,d_to_write_aximm,"1111");
    wait for 1 us;
    read_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_INPUTRESET_ADDR+c_AXIMM_RESET_RESETSTATUS_ADDR,d_read);
    report "Fifo Reset Release Status = 0x" & to_hstring(d_read) severity note;

    v_TIME := now;
    wait until aximm_clk'event and reset_axi='0'; -- axi clock counter is done;

    v_TIME := now;
  
    wait until fpga_clk'event and reset_fpga='0'; -- axi clock counter is done;

    v_TIME := now;
    wait until aximm_clk'event and aximm_clk='1' and worker_axis_w2c.tready='1'; -- this should go high when the fifo is fully ready
    wait until aximm_clk'event and aximm_clk='1';
    -- First verify the initial condition of the FIFO

    check_var := x"00000000";
    check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_FULL_OFFSET)      := '0';
    check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_EMPTY_OFFSET)     := '1';
    check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_OVERFLOW_OFFSET)  := '0';
    check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_UNDERFLOW_OFFSET) := '0';
    check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_RESET_OFFSET)     := '0';
    check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_ADDR,check_var,"Fifo Flag Register not as expected on Startup");

    -- Verify the FIFO depth is as expected
    check_var := std_logic_vector(to_unsigned(c_depth_multiplier,8)) & std_logic_vector(to_unsigned(c_fifo_depth,24));
    check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_SIZE_ADDR,check_var,"Fifo Depth not Correct");
    -- Verify the FIFO is currently empty
    check_var := x"00000000";
    check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_COUNT_ADDR,check_var,"Fifo Count not zero on startup"); 

    if run("Full Test") then
      if g_prevent_fifo_writes_until_tlast then
        -- we need to send a packet to "prime" the pump;
        -- we use a counting pattern so we don't use entrophy from the random veriable
        for idx in 1 to 16 loop
            wait until fpga_clk'event and fpga_clk='0';
            tuser               := std_logic_vector(to_unsigned(idx,tuser'length));
            --push(dqueue,tuser);
            tdata               := std_logic_vector(to_unsigned(idx,tdata'length));
            --push(dqueue,tdata);
            tid                 := std_logic_vector(to_unsigned(idx,tid'length));
            --push(dqueue,tid);
            tdest               := std_logic_vector(to_unsigned(idx,tdest'length));
            tkeep               := (others => '1');
            tstrb               := (others => '1');
            if idx=16 then
              tlast             := '1';
            else
              tlast             := '0';
            end if;
            push_axi_stream(net => net, axi_stream => controller_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
        end loop;
        wait until fpga_clk'event and fpga_clk='0' and worker_axis_c2w.tvalid='1' and worker_axis_c2w.tlast='1' and worker_axis_w2c.tready='1';
      end if;      
      for packet_word in 1 to c_fifo_depth loop
        wait until fpga_clk'event and fpga_clk='0';
        tuser               := (others => '0');
        --push(dqueue,tuser);
        tdata               := std_logic_vector(to_unsigned(packet_word*256,tdata'length));
        --push(dqueue,tdata);
        tid                 := (others => '0');
        --push(dqueue,tid);
        tdest               := (others => '0');
        --push(dqueue,tdest);
        tkeep               := (others => '1');
        tstrb               := (others => '1');
        if packet_word=c_fifo_depth then
          tlast             := '1';
        else
          tlast             := '0';
        end if;
        push_axi_stream(net => net, axi_stream => controller_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
      end loop;
      wait until fpga_clk'event and fpga_clk='0' and worker_axis_c2w.tvalid='1' and worker_axis_c2w.tlast='1' and worker_axis_w2c.tready='1';
      wait for 200 ns; -- let the fifo flags update
      wait until aximm_clk'event and aximm_clk='1';
      check_var := x"00000000";
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_FULL_OFFSET)      := '1';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_EMPTY_OFFSET)     := '0';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_OVERFLOW_OFFSET)  := '0';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_UNDERFLOW_OFFSET) := '0';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_RESET_OFFSET)     := '0';
      check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_ADDR,check_var,"Fifo Flag Register not showing fifo full!");      
      -- Verify the FIFO is currently Full and showing 8192 available.
      check_var := std_logic_vector(to_unsigned(c_fifo_depth,32));
      check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_COUNT_ADDR,check_var,"Fifo Count not as expected");
      for packet_word in 1 to c_fifo_depth loop
        tdata_ext   := std_logic_vector(to_unsigned(packet_word*256,tdata_ext'length));
        for data_read_idx in 1 to c_depth_multiplier loop
          check_var := tdata_ext(tdata_ext'length-1 downto tdata_ext'length-32);
          tdata_ext := std_logic_vector(shift_left(unsigned(tdata_ext),32));
          -- read the fifo back to verify all data
          check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_DATA_ADDR,check_var,"Fifo Data incorrect");
        end loop;
        -- fifo should no longer be full 
        check_var := x"00000000";
        check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_FULL_OFFSET)      := '0';
        if packet_word=c_fifo_depth then
          check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_EMPTY_OFFSET)   := '1';
        else
          check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_EMPTY_OFFSET)   := '0';
        end if;
        check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_OVERFLOW_OFFSET)  := '0';
        check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_UNDERFLOW_OFFSET) := '0';
        check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_RESET_OFFSET)     := '0';
        check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_ADDR,check_var,"Fifo Flag Register not showing fifo full!");      
        -- only check the fifo count at a few key places it should be fine....
        if packet_word = (c_fifo_depth/2) then
          -- verify the fifo count has dropped to c_fifo_depth/2
          check_var := std_logic_vector(to_unsigned((c_fifo_depth/2),32));
          check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_COUNT_ADDR,check_var,"Fifo Count not one half");
        elsif packet_word=c_fifo_depth then
          check_var := std_logic_vector(to_unsigned(0,32));
          check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_COUNT_ADDR,check_var,"Fifo Count not 0");
        end if;
      end loop;
    elsif run("Underflow Test") then
      check_var := std_logic_vector(to_unsigned(0,32));
      check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_COUNT_ADDR,check_var,"Fifo Count not 0");
      check_var := x"00000000";
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_FULL_OFFSET)      := '0';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_EMPTY_OFFSET)     := '1';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_OVERFLOW_OFFSET)  := '0';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_UNDERFLOW_OFFSET) := '0';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_RESET_OFFSET)     := '0';
      check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_ADDR,check_var,"Fifo Flag Register not Empty as expected");

      -- The fifo is empty but let's go ahead and read from it anyway..
      read_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_DATA_ADDR,check_var);
      check_var := x"00000000";
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_FULL_OFFSET)      := '0';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_EMPTY_OFFSET)     := '1';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_OVERFLOW_OFFSET)  := '0';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_UNDERFLOW_OFFSET) := '1';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_RESET_OFFSET)     := '0';
      check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_ADDR,check_var,"Fifo Flag Register not showing underflow and empty as expected");
    elsif run("Overflow Test") then
      if g_prevent_fifo_writes_until_tlast then
        -- we need to send a packet to "prime" the pump;
        -- we use a counting pattern so we don't use entrophy from the random veriable
        for idx in 1 to 16 loop
          wait until fpga_clk'event and fpga_clk='0';
          tuser               := std_logic_vector(to_unsigned(idx,tuser'length));
          --push(dqueue,tuser);
          tdata               := std_logic_vector(to_unsigned(idx,tdata'length));
          --push(dqueue,tdata);
          tid                 := std_logic_vector(to_unsigned(idx,tid'length));
          --push(dqueue,tid);
          tdest               := std_logic_vector(to_unsigned(idx,tdest'length));
          tkeep               := (others => '1');
          tstrb               := (others => '1');
          if idx=16 then
            tlast             := '1';
          else
            tlast             := '0';
          end if;
          push_axi_stream(net => net, axi_stream => controller_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
        end loop;
        wait until fpga_clk'event and fpga_clk='0' and worker_axis_c2w.tvalid='1' and worker_axis_c2w.tlast='1' and worker_axis_w2c.tready='1';
      end if;
      
      -- send one more than a full fifo
      for packet_word in 1 to c_fifo_depth+1 loop
        wait until fpga_clk'event and fpga_clk='0';
        tuser               := (others => '0');
        --push(dqueue,tuser);
        tdata               := std_logic_vector(to_unsigned(packet_word*256,tdata'length));
        --push(dqueue,tdata);
        tid                 := (others => '0');
        --push(dqueue,tid);
        tdest               := (others => '0');
        --push(dqueue,tdest);
        tkeep               := (others => '1');
        tstrb               := (others => '1');
        if packet_word=c_fifo_depth then
          tlast             := '1';
        else
          tlast             := '0';
        end if;
        push_axi_stream(net => net, axi_stream => controller_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
      end loop;
      wait until fpga_clk'event and fpga_clk='0' and worker_axis_c2w.tvalid='1' and worker_axis_c2w.tlast='1' and worker_axis_w2c.tready='1';
      wait for 200 ns;
      wait until aximm_clk'event and aximm_clk='1';
      check_var := x"00000000";
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_FULL_OFFSET)      := '1';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_EMPTY_OFFSET)     := '0';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_OVERFLOW_OFFSET)  := '1';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_UNDERFLOW_OFFSET) := '0';
      check_var(c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_FIFO_RESET_OFFSET)     := '0';
      check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_ADDR,check_var,"Fifo Flag Register not showing Overflow and Full as expected");
    elsif run("Reset Test") then
      --we going to stream 4 packets of 16 cells in to the fifo.
      for packetidx in 1 to 4 loop
        for idx in 1 to 16 loop
            wait until fpga_clk'event and fpga_clk='0';
            tuser               := std_logic_vector(to_unsigned(idx,tuser'length));
            --push(dqueue,tuser);
            tdata               := std_logic_vector(to_unsigned(idx+256*packetidx,tdata'length));
            --push(dqueue,tdata);
            tid                 := std_logic_vector(to_unsigned(idx,tid'length));
            --push(dqueue,tid);
            tdest               := std_logic_vector(to_unsigned(idx,tdest'length));
            tkeep               := (others => '1');
            tstrb               := (others => '1');
            if idx=16 then
              tlast             := '1';
            else
              tlast             := '0';
            end if;
            push_axi_stream(net => net, axi_stream => controller_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
        end loop;
        wait until fpga_clk'event and fpga_clk='0' and worker_axis_c2w.tvalid='1' and worker_axis_c2w.tlast='1' and worker_axis_w2c.tready='1';
      end loop;
      wait for 200 ns;
      wait until fpga_clk'event and fpga_clk='0';
      -- Next We're going to verify those packets are in the fifo via counts
      if g_prevent_fifo_writes_until_tlast then
        check_var := std_logic_vector(to_unsigned(48,32)); -- only 48 because the first packet is dropped in this mode.
      else
        check_var := std_logic_vector(to_unsigned(64,32));
      end if;
      check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_COUNT_ADDR,check_var,"Fifo Count not as expected pre reset");

      -- now let's reset the fifo via software
      check_var := x"80000000";
      v_TIME := now;
      write_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_ADDR,check_var,"1111");
      wait for 100 ns;
      assert reset_axi='1' report "AXI Reset not asserted as expected" severity failure;
      wait for 30 ns;
      assert reset_fpga='1' report "FPGA Reset not asserted as expected" severity failure;
      wait until aximm_clk'event and reset_axi='0'; -- axi clock counter is done;
      
      assert (now-v_TIME) > 100 ns report "Timestamp not as expected on reset_axi release" severity failure;
      v_TIME := now;
      wait until fpga_clk'event and reset_fpga='0'; -- axi clock counter is done;
      if g_use_async_fifo then
        assert (now-v_TIME) > 40 ns report "Time stamp not as expected on reset_fpga release" severity failure;
      end if;
      v_TIME := now;
      wait until aximm_clk'event and aximm_clk='1' and worker_axis_w2c.tready='1'; -- this should go high when the fifo is fully ready
      
      assert (now-v_TIME) > 40 ns report "Time stamp not as expected on flag ready" severity failure;
      wait until aximm_clk'event and aximm_clk='1';

      -- The Block should be ready again send in packets 5-8
      for packetidx in 5 to 8 loop
        for idx in 1 to 16 loop
            wait until fpga_clk'event and fpga_clk='0';
            tuser               := std_logic_vector(to_unsigned(idx,tuser'length));
            --push(dqueue,tuser);
            tdata               := std_logic_vector(to_unsigned(idx+256*packetidx,tdata'length));
            --push(dqueue,tdata);
            tid                 := std_logic_vector(to_unsigned(idx,tid'length));
            --push(dqueue,tid);
            tdest               := std_logic_vector(to_unsigned(idx,tdest'length));
            tkeep               := (others => '1');
            tstrb               := (others => '1');
            if idx=16 then
              tlast             := '1';
            else
              tlast             := '0';
            end if;
            push_axi_stream(net => net, axi_stream => controller_axi_stream, tdata => tdata, tlast => tlast, tkeep => tkeep, tstrb => tstrb, tid => tid, tdest => tdest, tuser => tuser);
        end loop;
        wait until fpga_clk'event and fpga_clk='0' and worker_axis_c2w.tvalid='1' and worker_axis_c2w.tlast='1' and worker_axis_w2c.tready='1';
      end loop;
      wait for 200 ns;
      wait until fpga_clk'event and fpga_clk='0';

      if g_prevent_fifo_writes_until_tlast then
        check_var := std_logic_vector(to_unsigned(48,32)); -- only 48 because the first packet is dropped in this mode.
        packet_to_start := 6;
      else
        check_var := std_logic_vector(to_unsigned(64,32));
        packet_to_start := 5;
      end if;
      check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_COUNT_ADDR,check_var,"Fifo Count not as expected after packet write after reset");

      for packetidx in packet_to_start to 8 loop
        for idx in 1 to 16 loop
          tdata_ext   := std_logic_vector(to_unsigned(idx+256*packetidx,tdata_ext'length));
          for data_read_idx in 1 to c_depth_multiplier loop
            check_var := tdata_ext(tdata_ext'length-1 downto tdata_ext'length-32);
            tdata_ext     := std_logic_vector(shift_left(unsigned(tdata_ext),32));
            -- read the fifo back to verify all data
            check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_DATA_ADDR,check_var,"Fifo Data incorrect");
          end loop;
        end loop;
      end loop;
      check_var := (others => '0');
      check_bus(net,axil_bus,c_AXIMM_FIFO_FPGA_TO_SW_FIFO_COUNT_ADDR,check_var,"Fifo Count not as expected at end");

    end if;

    test_runner_cleanup(runner); -- Simulation ends here
    test_done  <= '1';
    wait;
  end process main;

  uut : entity siriushdl.aximm_fifo_fpga_to_sw_1_0
    generic map(
      g_fifo_depth                         => c_fifo_depth,
      g_extend_unsigned                    => true, 
      g_prevent_fifo_writes_until_tlast    => g_prevent_fifo_writes_until_tlast,
      g_use_async_fifo                     => g_use_async_fifo
    )
    port map(
      i_fpga_clk     => fpga_clk,
      i_worker_axis  => worker_axis_c2w,
      o_worker_axis  => worker_axis_w2c,
      i_aximm_clk    => aximm_clk,
      i_aximm_reset  => aximm_reset,
      i_aximm_c_to_w => aximm_c_to_w,
      o_aximm_w_to_c => aximm_w_to_c,
      o_worker_reset => reset_fpga,
      o_aximm_reset  => reset_axi

    );
  

  axi_lite_master_inst: entity vunit_lib.axi_lite_master
    generic map ( -- @suppress "Generic map uses default values. Missing optional actuals: drive_invalid, drive_invalid_val"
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

  vunit_axisc: entity vunit_lib.axi_stream_master
    generic map(
      master                  => controller_axi_stream,
      drive_invalid           => true,
      drive_invalid_val       => 'X',
      drive_invalid_val_user  => '0'
    )
    port map(
      aclk                    => fpga_clk,
      areset_n                => not(aximm_reset), --- this is a bad clock crossing, but we don't care because of how we are using the axi bus.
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

end architecture tb_aximm_fifo_fpga_to_sw_1_0_arch;


