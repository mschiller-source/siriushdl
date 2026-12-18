--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_aximm_bypass_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: AXI-MM Bypass Testbench
-- The block answers every AXI4-Lite write with an OKAY response, and every read with OKAY and
-- the data on i_axi_mm_fake_rd_data. A controller in the main process does writes and reads with
-- every order and spacing of the channels, and a monitor checks all the time that the block
-- keeps to the AXI rules: one response for every request, and never before the request.
--------------------------------------------------------------------------------
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib; 
context vunit_lib.vunit_context;

library osvvm;
use osvvm.RandomPkg.all;

library siriushdl;
use siriushdl.pkg_sirius_axi_def.all;

entity tb_aximm_bypass_1_0 is
  generic (runner_cfg : string);
end entity tb_aximm_bypass_1_0;

architecture tb_aximm_bypass_1_0_arch of tb_aximm_bypass_1_0 is
constant c_clk_period       : time := 10 ns;
-- A response has to come within this many clock cycles of the controller being ready for it
constant c_timeout_cycles   : integer := 20;
constant c_axi_resp_okay    : std_logic_vector(1 downto 0) := "00";

signal test_done            : std_logic := '0';
signal clk                  : std_logic := '0';
signal reset                : std_logic := '1';
signal axi_mm_c_to_w        : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal axi_mm_w_to_c        : t_axi_mm_lite32_w_to_c;
signal fake_rd_data         : std_logic_vector(31 downto 0) := (others => '0');

-- Number of transfers on each of the five channels since the last reset, counted by the monitor
signal aw_count             : integer := 0;
signal w_count              : integer := 0;
signal b_count              : integer := 0;
signal ar_count             : integer := 0;
signal r_count              : integer := 0;

begin

  clk_gen : process
  begin
    clk <= '0';
    wait for c_clk_period/2;
    clk <= '1';
    wait for c_clk_period/2;
    if test_done='1' then
      wait;
    end if;
  end process clk_gen;

  main : process
    variable rnd : RandomPType;

    procedure wait_clk(cycles : integer) is
    begin
      for cycle in 1 to cycles loop
        wait until rising_edge(clk);
      end loop;
    end procedure wait_clk;

    procedure apply_reset is
    begin
      axi_mm_c_to_w <= c_t_axi_mm_lite32_c_to_w_init;
      reset         <= '1';
      wait_clk(5);
      reset         <= '0';
    end procedure apply_reset;

    -- A write and/or a read, with the two at the same time when both are asked for.
    -- Every valid, and the ready for each response, goes high the given number of clock cycles
    -- after the start, and stays high until its transfer is done.
    procedure transact(
      do_write      : boolean;
      do_read       : boolean;
      awvalid_delay : integer := 0;
      wvalid_delay  : integer := 0;
      bready_delay  : integer := 0;
      arvalid_delay : integer := 0;
      rready_delay  : integer := 0) is
      variable aw_done, w_done, b_done, ar_done, r_done : boolean;
      variable cycle        : integer := 0;
      variable ready_cycle  : integer := 0;
    begin
      aw_done := not do_write;
      w_done  := not do_write;
      b_done  := not do_write;
      ar_done := not do_read;
      r_done  := not do_read;
      while not (aw_done and w_done and b_done and ar_done and r_done) loop
        if not aw_done and cycle>=awvalid_delay then
          axi_mm_c_to_w.awvalid <= '1';
          axi_mm_c_to_w.awaddr  <= unsigned(rnd.RandSlv(32));
        end if;
        if not w_done and cycle>=wvalid_delay then
          axi_mm_c_to_w.wvalid  <= '1';
          axi_mm_c_to_w.wdata   <= rnd.RandSlv(32);
          axi_mm_c_to_w.wstrb   <= "1111";
        end if;
        if not b_done and cycle>=bready_delay then
          axi_mm_c_to_w.bready  <= '1';
        end if;
        if not ar_done and cycle>=arvalid_delay then
          axi_mm_c_to_w.arvalid <= '1';
          axi_mm_c_to_w.araddr  <= unsigned(rnd.RandSlv(32));
        end if;
        if not r_done and cycle>=rready_delay then
          axi_mm_c_to_w.rready  <= '1';
        end if;
        wait until rising_edge(clk);
        if axi_mm_c_to_w.awvalid='1' and axi_mm_w_to_c.awready='1' then
          axi_mm_c_to_w.awvalid <= '0';
          aw_done := true;
        end if;
        if axi_mm_c_to_w.wvalid='1' and axi_mm_w_to_c.wready='1' then
          axi_mm_c_to_w.wvalid  <= '0';
          w_done := true;
        end if;
        if axi_mm_c_to_w.bready='1' and axi_mm_w_to_c.bvalid='1' then
          axi_mm_c_to_w.bready  <= '0';
          b_done := true;
        end if;
        if axi_mm_c_to_w.arvalid='1' and axi_mm_w_to_c.arready='1' then
          axi_mm_c_to_w.arvalid <= '0';
          ar_done := true;
        end if;
        if axi_mm_c_to_w.rready='1' and axi_mm_w_to_c.rvalid='1' then
          axi_mm_c_to_w.rready  <= '0';
          r_done := true;
        end if;
        cycle := cycle + 1;
        -- From here on the controller has asked for everything and is ready for every response
        if cycle>maximum(maximum(maximum(awvalid_delay,wvalid_delay),maximum(bready_delay,arvalid_delay)),rready_delay) then
          ready_cycle := ready_cycle + 1;
        end if;
        check(ready_cycle<c_timeout_cycles,"No response from the block");
      end loop;
    end procedure transact;

    -- No transfer is left unanswered, and the number of each is as given
    procedure check_counts(writes : integer; reads : integer) is
    begin
      wait_clk(c_timeout_cycles);
      check_equal(aw_count,writes,result("write address transfers"));
      check_equal(w_count,writes,result("write data transfers"));
      check_equal(b_count,writes,result("write responses"));
      check_equal(ar_count,reads,result("read address transfers"));
      check_equal(r_count,reads,result("read responses"));
    end procedure check_counts;

    variable writes   : integer;
    variable reads    : integer;
    variable do_write : boolean;
    variable do_read  : boolean;
  begin
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(get_string_seed(runner_cfg));
    while test_suite loop
      apply_reset;
      wait_clk(5);
      writes := 0;
      reads  := 0;

      if run("reset_and_idle") then
        -- In reset nothing is ready or valid. Out of reset, with nothing asked for, the block is
        -- ready on all three request channels and gives no responses.
        reset <= '1';
        wait_clk(3);
        check_equal(axi_mm_w_to_c.awready,'0',result("awready in reset"));
        check_equal(axi_mm_w_to_c.wready,'0',result("wready in reset"));
        check_equal(axi_mm_w_to_c.arready,'0',result("arready in reset"));
        check_equal(axi_mm_w_to_c.bvalid,'0',result("bvalid in reset"));
        check_equal(axi_mm_w_to_c.rvalid,'0',result("rvalid in reset"));
        reset <= '0';
        wait_clk(3);
        for cycle in 1 to 50 loop
          check_equal(axi_mm_w_to_c.awready,'1',result("awready when idle"));
          check_equal(axi_mm_w_to_c.wready,'1',result("wready when idle"));
          check_equal(axi_mm_w_to_c.arready,'1',result("arready when idle"));
          check_equal(axi_mm_w_to_c.bvalid,'0',result("bvalid when idle"));
          check_equal(axi_mm_w_to_c.rvalid,'0',result("rvalid when idle"));
          wait_clk(1);
        end loop;
        check_counts(0,0);

      elsif run("write") then
        -- Every order of write address, write data and ready for the response, next to each
        -- other and apart. The monitor checks each response, the number of them is checked at the end.
        for awvalid_delay in 0 to 3 loop
          for wvalid_delay in 0 to 3 loop
            for bready_delay in 0 to 3 loop
              -- 2 clock cycles between the steps on a first pass, back to back on a second one
              transact(true,false,awvalid_delay => 2*awvalid_delay,wvalid_delay => 2*wvalid_delay,bready_delay => 2*bready_delay);
              transact(true,false,awvalid_delay => awvalid_delay,wvalid_delay => wvalid_delay,bready_delay => bready_delay);
              writes := writes + 2;
            end loop;
          end loop;
        end loop;
        check_counts(writes,0);

      elsif run("write_response_waits_for_bready") then
        -- The block keeps the response back until the controller is ready for it
        axi_mm_c_to_w.awvalid <= '1';
        axi_mm_c_to_w.wvalid  <= '1';
        wait_clk(1);
        axi_mm_c_to_w.awvalid <= '0';
        axi_mm_c_to_w.wvalid  <= '0';
        for cycle in 1 to 50 loop
          wait_clk(1);
          check_equal(axi_mm_w_to_c.bvalid,'0',result("bvalid without bready"));
          -- and does not take a second write in the meantime
          check_equal(axi_mm_w_to_c.awready,'0',result("awready with a write waiting"));
          check_equal(axi_mm_w_to_c.wready,'0',result("wready with a write waiting"));
        end loop;
        axi_mm_c_to_w.bready  <= '1';
        wait until rising_edge(clk) and axi_mm_w_to_c.bvalid='1' for c_timeout_cycles*c_clk_period;
        check_equal(axi_mm_w_to_c.bvalid,'1',result("bvalid with bready"));
        axi_mm_c_to_w.bready  <= '0';
        check_counts(1,0);

      elsif run("read") then
        -- Every spacing of read address and ready for the data, each read with other fake data.
        -- The monitor checks that the read data is the fake data.
        for arvalid_delay in 0 to 5 loop
          for rready_delay in 0 to 5 loop
            fake_rd_data <= rnd.RandSlv(32);
            transact(false,true,arvalid_delay => arvalid_delay,rready_delay => rready_delay);
            reads := reads + 1;
          end loop;
        end loop;
        check_counts(0,reads);

      elsif run("read_response_waits_for_rready") then
        -- The block keeps the read data back until the controller is ready for it
        fake_rd_data <= x"DEADBEEF";
        axi_mm_c_to_w.arvalid <= '1';
        wait_clk(1);
        axi_mm_c_to_w.arvalid <= '0';
        for cycle in 1 to 50 loop
          wait_clk(1);
          check_equal(axi_mm_w_to_c.rvalid,'0',result("rvalid without rready"));
          check_equal(axi_mm_w_to_c.arready,'0',result("arready with a read waiting"));
        end loop;
        axi_mm_c_to_w.rready  <= '1';
        wait until rising_edge(clk) and axi_mm_w_to_c.rvalid='1' for c_timeout_cycles*c_clk_period;
        check_equal(axi_mm_w_to_c.rvalid,'1',result("rvalid with rready"));
        check_equal(axi_mm_w_to_c.rdata,std_logic_vector'(x"DEADBEEF"),result("read data"));
        axi_mm_c_to_w.rready  <= '0';
        check_counts(0,1);

      elsif run("random_writes_and_reads") then
        -- Writes and reads, alone and at the same time, with random spacing of all the channels
        -- and mostly without any gap from one to the next
        for repeat in 1 to 2000 loop
          do_write := rnd.RandInt(0,2)/=0;
          do_read  := rnd.RandInt(0,2)/=0 or not do_write;
          fake_rd_data <= rnd.RandSlv(32);
          transact(do_write,do_read,rnd.RandInt(0,4),rnd.RandInt(0,4),rnd.RandInt(0,4),rnd.RandInt(0,4),rnd.RandInt(0,4));
          if do_write then
            writes := writes + 1;
          end if;
          if do_read then
            reads := reads + 1;
          end if;
          if rnd.RandInt(0,9)=0 then
            wait_clk(rnd.RandInt(1,10));
          end if;
        end loop;
        check_counts(writes,reads);

      elsif run("requests_straight_after_reset") then
        -- A controller may ask for a write or a read on the first clock edge after reset.
        -- That request also gets exactly one response, and not before the block has taken it.
        for repeat in 1 to 4 loop
          reset <= '1';
          wait_clk(3);
          axi_mm_c_to_w.awvalid <= '1';
          axi_mm_c_to_w.wvalid  <= '1';
          axi_mm_c_to_w.bready  <= '1';
          axi_mm_c_to_w.arvalid <= '1';
          axi_mm_c_to_w.rready  <= '1';
          wait_clk(repeat);
          reset <= '0';
          transact(true,true);
          axi_mm_c_to_w.bready  <= '1';
          axi_mm_c_to_w.rready  <= '1';
          check_counts(1,1);
          axi_mm_c_to_w.bready  <= '0';
          axi_mm_c_to_w.rready  <= '0';
        end loop;
      end if;
    end loop;
    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  test_runner_watchdog(runner, 10 ms);

  uut : entity work.aximm_bypass_1_0
    port map(
      i_axi_mm_clk          => clk,
      i_axi_mm_reset        => reset,
      i_axi_mm_c_to_w       => axi_mm_c_to_w,
      o_axi_mm_w_to_c       => axi_mm_w_to_c,
      i_axi_mm_fake_rd_data => fake_rd_data
    );

  -- Looks at the bus on every clock edge, counts the transfers and checks the AXI rules for the
  -- responses of the block
  monitor : process
    variable bvalid_waiting : boolean := false;
    variable rvalid_waiting : boolean := false;
  begin
    wait until rising_edge(clk);
    if reset='1' then
      aw_count        <= 0;
      w_count         <= 0;
      b_count         <= 0;
      ar_count        <= 0;
      r_count         <= 0;
      bvalid_waiting  := false;
      rvalid_waiting  := false;
    else
      check(not is_x(axi_mm_w_to_c.awready) and not is_x(axi_mm_w_to_c.wready) and not is_x(axi_mm_w_to_c.arready) and
            not is_x(axi_mm_w_to_c.bvalid) and not is_x(axi_mm_w_to_c.rvalid),"An output of the block is unknown");

      -- A response that the controller did not take has to stay
      if bvalid_waiting then
        check_equal(axi_mm_w_to_c.bvalid,'1',result("bvalid stays until bready"));
      end if;
      if rvalid_waiting then
        check_equal(axi_mm_w_to_c.rvalid,'1',result("rvalid stays until rready"));
      end if;
      bvalid_waiting := axi_mm_w_to_c.bvalid='1' and axi_mm_c_to_w.bready='0';
      rvalid_waiting := axi_mm_w_to_c.rvalid='1' and axi_mm_c_to_w.rready='0';

      if axi_mm_w_to_c.bvalid='1' then
        -- A write response only after the address and the data of that write were taken
        check(aw_count>b_count,"Write response before the write address was taken");
        check(w_count>b_count,"Write response before the write data was taken");
        check_equal(axi_mm_w_to_c.bresp,c_axi_resp_okay,result("bresp"));
      end if;
      if axi_mm_w_to_c.rvalid='1' then
        -- Read data only after the address of that read was taken
        check(ar_count>r_count,"Read data before the read address was taken");
        check_equal(axi_mm_w_to_c.rresp,c_axi_resp_okay,result("rresp"));
        check_equal(axi_mm_w_to_c.rdata,fake_rd_data,result("rdata"));
      end if;

      if axi_mm_c_to_w.awvalid='1' and axi_mm_w_to_c.awready='1' then
        aw_count <= aw_count + 1;
      end if;
      if axi_mm_c_to_w.wvalid='1' and axi_mm_w_to_c.wready='1' then
        w_count <= w_count + 1;
      end if;
      if axi_mm_c_to_w.bready='1' and axi_mm_w_to_c.bvalid='1' then
        b_count <= b_count + 1;
      end if;
      if axi_mm_c_to_w.arvalid='1' and axi_mm_w_to_c.arready='1' then
        ar_count <= ar_count + 1;
      end if;
      if axi_mm_c_to_w.rready='1' and axi_mm_w_to_c.rvalid='1' then
        r_count <= r_count + 1;
      end if;
    end if;
  end process monitor;

end architecture tb_aximm_bypass_1_0_arch;
