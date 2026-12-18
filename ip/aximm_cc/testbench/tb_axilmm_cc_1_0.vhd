--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--
--------------------------------------------------------------------------------
--
-- Unit name:  tb_axilmm_cc_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: VUnit testbench for axilmm_cc_1_0, the AXI4-Lite clock crossing
--   (aximm_cc_1_0 with AXI4-Lite records; needs the Verilog wb2axip axixclk:
--   mixed language simulators only).
--   Worker side (i_worker_*): the VUnit axi_lite_master. Between it and the design
--   every channel is held off at random, so that requests arrive with gaps and the
--   responses meet back-pressure.
--   Controller side (o_ctrl_*): the VUnit axi_write_slave and axi_read_slave on a
--   memory model, with stalls on every channel and a random response latency. A
--   monitor compares address, protection bits, data and strobes with what was sent.
--   Two more instances, write only and read only (g_ports_to_use = 1 and 2), see
--   the same requests: their unused channels must stay dead.
--------------------------------------------------------------------------------
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA.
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

entity tb_axilmm_cc_1_0 is
  generic (runner_cfg : string);
end entity tb_axilmm_cc_1_0;

architecture tb_axilmm_cc_1_0_arch of tb_axilmm_cc_1_0 is
constant c_memory_bytes : integer := 65536;
constant axil_bus       : bus_master_t := new_bus(data_length => 32, address_length => 32);
constant memory         : memory_t := new_memory;
-- The slaves stall the address, data and write response channels, and answer after 0 to 60 ns
constant write_slave    : axi_slave_t := new_axi_slave(memory => memory, address_stall_probability => 0.3, data_stall_probability => 0.3,
                                                       write_response_stall_probability => 0.3, min_response_latency => 0 ns, max_response_latency => 60 ns);
constant read_slave     : axi_slave_t := new_axi_slave(memory => memory, address_stall_probability => 0.3, data_stall_probability => 0.3,
                                                       min_response_latency => 0 ns, max_response_latency => 60 ns);

signal test_done        : std_logic := '0';
signal worker_clk       : std_logic := '0';
signal worker_reset     : std_logic := '1';
signal ctrl_clk         : std_logic := '0';
signal ctrl_half_period : time := 3.7 ns;
signal ctrl_reset       : std_logic_vector(0 to 2);

-- The VUnit master, and the same bus after the random hold off of each channel
signal master_c_to_w    : t_axi_mm_lite32_c_to_w;
signal master_w_to_c    : t_axi_mm_lite32_w_to_c;
signal worker_c_to_w    : t_axi_mm_lite32_c_to_w;
signal worker_w_to_c    : t_axi_mm_lite32_w_to_c;
signal hold_aw          : std_logic := '1';
signal hold_w           : std_logic := '1';
signal hold_b           : std_logic := '1';
signal hold_ar          : std_logic := '1';
signal hold_r           : std_logic := '1';
signal hold_percent     : natural := 40;
signal write_prot       : std_logic_vector(2 downto 0) := "000";
signal read_prot        : std_logic_vector(2 downto 0) := "000";

signal ctrl_c_to_w      : t_axi_mm_lite32_c_to_w;
signal ctrl_w_to_c      : t_axi_mm_lite32_w_to_c;
signal slave_bresp      : std_logic_vector(1 downto 0);
signal slave_rresp      : std_logic_vector(1 downto 0);
signal resp_override    : std_logic_vector(1 downto 0) := "00"; -- OR'ed into the responses of the slaves
signal slave_bid        : std_logic_vector(0 downto 0); -- @suppress "Signal slave_bid is never read"
signal slave_rid        : std_logic_vector(0 downto 0); -- @suppress "Signal slave_rid is never read"
signal slave_awaddr     : std_logic_vector(31 downto 0);
signal slave_araddr     : std_logic_vector(31 downto 0);

-- What the controller side must show for the transaction in progress, and what it has shown
signal expected_address : unsigned(31 downto 0) := (others => '0');
signal expected_wdata   : std_logic_vector(31 downto 0) := (others => '0');
signal expected_wstrb   : std_logic_vector(3 downto 0) := (others => '0');
signal ctrl_aw_count    : natural := 0;
signal ctrl_w_count     : natural := 0;
signal ctrl_ar_count    : natural := 0;

-- Write only and read only instances
signal wo_worker_w_to_c : t_axi_mm_lite32_w_to_c;
signal wo_ctrl_c_to_w   : t_axi_mm_lite32_c_to_w;
signal ro_worker_w_to_c : t_axi_mm_lite32_w_to_c;
signal ro_ctrl_c_to_w   : t_axi_mm_lite32_c_to_w;
signal wo_read_activity : std_logic := '0'; -- ARREADY or RVALID on the worker side of the write only instance
signal wo_read_forward  : std_logic := '0'; -- ARVALID on its controller side
signal wo_writes_seen   : std_logic := '0';
signal ro_write_activity : std_logic := '0'; -- AWREADY, WREADY or BVALID on the worker side of the read only instance
signal ro_write_forward : std_logic := '0'; -- AWVALID or WVALID on its controller side
signal ro_reads_seen    : std_logic := '0';
-- A worker that takes everything and never answers
constant c_always_ready : t_axi_mm_lite32_w_to_c := (awready => '1', wready => '1', bvalid => '0', bresp => "00", arready => '1', rvalid => '0', rdata => (others => '0'), rresp => "00");

begin

  test_runner_watchdog(runner, 20 ms);

  worker_clk_gen : process
  begin
    worker_clk <= '0';
    wait for 5 ns;
    worker_clk <= '1';
    wait for 5 ns;
    if test_done='1' then
      wait;
    end if;
  end process worker_clk_gen;

  -- The controller clock has no relation to the worker clock; a test picks its period
  ctrl_clk_gen : process
  begin
    ctrl_clk <= '0';
    wait for ctrl_half_period;
    ctrl_clk <= '1';
    wait for ctrl_half_period;
    if test_done='1' then
      wait;
    end if;
  end process ctrl_clk_gen;

  main : process
    variable rnd      : RandomPType;
    variable buf      : buffer_t;
    variable address  : std_logic_vector(31 downto 0);
    variable offset   : natural;
    variable data     : std_logic_vector(31 downto 0);
    variable old_data : std_logic_vector(31 downto 0);
    variable strobe   : std_logic_vector(3 downto 0);
    variable expected : std_logic_vector(31 downto 0);
    variable writes   : natural := 0;
    variable reads    : natural := 0;

    procedure apply_reset is
    begin
      worker_reset <= '1';
      for cycle in 1 to 10 loop
        wait until rising_edge(worker_clk);
      end loop;
      worker_reset <= '0';
      -- the controller side leaves reset a few of its own clock cycles later
      wait until rising_edge(ctrl_clk) and ctrl_reset="000";
      for cycle in 1 to 10 loop
        wait until rising_edge(worker_clk);
      end loop;
    end procedure apply_reset;

    -- A word address with random upper bits: the memory model sees the lower 16 bits, the
    -- monitor on the controller side all 32
    procedure random_address is
    begin
      offset  := 4*rnd.RandInt(0, c_memory_bytes/4 - 1);
      address := rnd.RandSlv(16) & std_logic_vector(to_unsigned(offset, 16));
    end procedure random_address;

    -- One write with random data, strobes and protection bits; the bytes without a strobe must
    -- keep their value in the memory behind the controller side
    procedure write_and_check(resp : std_logic_vector(1 downto 0) := "00") is
    begin
      random_address;
      data     := rnd.RandSlv(32);
      old_data := rnd.RandSlv(32);
      strobe   := rnd.RandSlv(4);
      write_word(memory, offset, old_data);
      write_prot       <= rnd.RandSlv(3);
      expected_address <= unsigned(address);
      expected_wdata   <= data;
      expected_wstrb   <= strobe;
      write_axi_lite(net, axil_bus, address, data, resp, strobe);
      wait_until_idle(net, axil_bus);
      writes   := writes + 1;
      expected := old_data;
      for byte in 0 to 3 loop
        if strobe(byte)='1' then
          expected(8*byte+7 downto 8*byte) := data(8*byte+7 downto 8*byte);
        end if;
      end loop;
      check_equal(read_word(memory, offset, 4), expected, "memory word after the write to 0x" & to_hstring(address));
      check_equal(ctrl_aw_count, writes, "write address beats on the controller side");
      check_equal(ctrl_w_count, writes, "write data beats on the controller side");
    end procedure write_and_check;

    -- One read of a word that is put in the memory here
    procedure read_and_check(resp : std_logic_vector(1 downto 0) := "00") is
    begin
      random_address;
      data := rnd.RandSlv(32);
      write_word(memory, offset, data);
      read_prot        <= rnd.RandSlv(3);
      expected_address <= unsigned(address);
      check_axi_lite(net, axil_bus, address, resp, data, "read data from 0x" & to_hstring(address));
      reads := reads + 1;
      check_equal(ctrl_ar_count, reads, "read address beats on the controller side");
    end procedure read_and_check;

    procedure random_traffic(transactions : positive) is
    begin
      for transaction in 1 to transactions loop
        if rnd.RandInt(0, 1)=0 then
          write_and_check;
        else
          read_and_check;
        end if;
      end loop;
    end procedure random_traffic;
  begin
    test_runner_setup(runner, runner_cfg);
    -- Random addresses, data, strobes and protection bits follow the seed of the test
    rnd.InitSeed(get_string_seed(runner_cfg));
    buf := allocate(memory, c_memory_bytes);

    while test_suite loop
      if run("write_read_to_faster_clock") then
        -- 100 MHz to 135 MHz
        ctrl_half_period <= 3.7 ns;
        apply_reset;
        random_traffic(150);

      elsif run("write_read_to_slower_clock") then
        -- 100 MHz to 17 MHz
        ctrl_half_period <= 29.3 ns;
        apply_reset;
        random_traffic(60);

      elsif run("write_read_without_hold_off") then
        -- The worker side requests and takes responses as fast as the VUnit master can
        ctrl_half_period <= 4.3 ns;
        hold_percent     <= 0;
        apply_reset;
        random_traffic(100);

      elsif run("error_responses") then
        -- BRESP and RRESP of the controller side come back to the worker side: SLVERR, then
        -- DECERR, then OKAY again
        ctrl_half_period <= 6.1 ns;
        apply_reset;
        resp_override <= "10";
        for transaction in 1 to 5 loop
          write_and_check("10");
          read_and_check("10");
        end loop;
        resp_override <= "11";
        for transaction in 1 to 5 loop
          write_and_check("11");
          read_and_check("11");
        end loop;
        resp_override <= "00";
        write_and_check("00");
        read_and_check("00");

      elsif run("write_only_and_read_only_modes") then
        -- The write only instance (g_ports_to_use = 1) passes the writes on and never accepts or
        -- forwards a read; the read only instance (2) the other way around.
        ctrl_half_period <= 3.7 ns;
        apply_reset;
        random_traffic(40);
        check_equal(wo_writes_seen, '1', "writes on the controller side of the write only instance");
        check_equal(wo_read_activity, '0', "ARREADY or RVALID on the worker side of the write only instance");
        check_equal(wo_read_forward, '0', "ARVALID on the controller side of the write only instance");
        check_equal(ro_reads_seen, '1', "reads on the controller side of the read only instance");
        check_equal(ro_write_activity, '0', "AWREADY, WREADY or BVALID on the worker side of the read only instance");
        check_equal(ro_write_forward, '0', "AWVALID or WVALID on the controller side of the read only instance");

      elsif run("controller_reset_output") then
        -- o_ctrl_reset is the worker reset brought over to the controller clock, and the
        -- crossing works again after a reset in the middle of operation
        ctrl_half_period <= 8.9 ns;
        worker_reset <= '1';
        for cycle in 1 to 20 loop
          wait until rising_edge(ctrl_clk);
        end loop;
        check_equal(ctrl_reset, std_logic_vector'("111"), "o_ctrl_reset while the worker side is in reset");
        apply_reset;
        check_equal(ctrl_reset, std_logic_vector'("000"), "o_ctrl_reset after the worker reset is released");
        random_traffic(10);
        worker_reset <= '1';
        for cycle in 1 to 20 loop
          wait until rising_edge(ctrl_clk);
        end loop;
        check_equal(ctrl_reset, std_logic_vector'("111"), "o_ctrl_reset during the second reset");
        apply_reset;
        check_equal(ctrl_reset, std_logic_vector'("000"), "o_ctrl_reset after the second reset");
        random_traffic(10);
      end if;
    end loop;

    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  ------------------------------------------------------------------------------
  -- Worker side: VUnit AXI4-Lite master, each channel held off at random
  ------------------------------------------------------------------------------
  axi_lite_master_inst : entity vunit_lib.axi_lite_master
    generic map ( -- @suppress "Generic map uses default values. Missing optional actuals: drive_invalid, drive_invalid_val"
      bus_handle => axil_bus)
    port map (
      aclk    => worker_clk,
      arready => master_w_to_c.arready,
      arvalid => master_c_to_w.arvalid,
      unsigned(araddr)  => master_c_to_w.araddr,
      rready  => master_c_to_w.rready,
      rvalid  => master_w_to_c.rvalid,
      rdata   => master_w_to_c.rdata,
      rresp   => master_w_to_c.rresp,
      awready => master_w_to_c.awready,
      awvalid => master_c_to_w.awvalid,
      unsigned(awaddr)  => master_c_to_w.awaddr,
      wready  => master_w_to_c.wready,
      wvalid  => master_c_to_w.wvalid,
      wdata   => master_c_to_w.wdata,
      wstrb   => master_c_to_w.wstrb,
      bvalid  => master_w_to_c.bvalid,
      bready  => master_c_to_w.bready,
      bresp   => master_w_to_c.bresp);

  -- A channel that is held off shows neither VALID nor READY to the other side
  worker_c_to_w.awvalid <= master_c_to_w.awvalid and not hold_aw;
  worker_c_to_w.awaddr  <= master_c_to_w.awaddr;
  worker_c_to_w.awprot  <= write_prot;
  worker_c_to_w.wvalid  <= master_c_to_w.wvalid and not hold_w;
  worker_c_to_w.wdata   <= master_c_to_w.wdata;
  worker_c_to_w.wstrb   <= master_c_to_w.wstrb;
  worker_c_to_w.bready  <= master_c_to_w.bready and not hold_b;
  worker_c_to_w.arvalid <= master_c_to_w.arvalid and not hold_ar;
  worker_c_to_w.araddr  <= master_c_to_w.araddr;
  worker_c_to_w.arprot  <= read_prot;
  worker_c_to_w.rready  <= master_c_to_w.rready and not hold_r;
  master_w_to_c.awready <= worker_w_to_c.awready and not hold_aw;
  master_w_to_c.wready  <= worker_w_to_c.wready and not hold_w;
  master_w_to_c.bvalid  <= worker_w_to_c.bvalid and not hold_b;
  master_w_to_c.bresp   <= worker_w_to_c.bresp;
  master_w_to_c.arready <= worker_w_to_c.arready and not hold_ar;
  master_w_to_c.rvalid  <= worker_w_to_c.rvalid and not hold_r;
  master_w_to_c.rdata   <= worker_w_to_c.rdata;
  master_w_to_c.rresp   <= worker_w_to_c.rresp;

  hold_off : process
    variable rnd : RandomPType;

    -- A new random choice for a channel, except while its source waits with VALID shown: AXI
    -- does not allow VALID to be taken back
    procedure update(signal hold : inout std_logic; valid : std_logic; ready : std_logic) is
    begin
      if not (hold='0' and valid='1' and ready='0') then
        hold <= '1' when rnd.RandInt(0, 99) < hold_percent else '0';
      end if;
    end procedure update;
  begin
    rnd.InitSeed(get_string_seed(runner_cfg, "hold_off"));
    loop
      wait until rising_edge(worker_clk);
      update(hold_aw, master_c_to_w.awvalid, worker_w_to_c.awready);
      update(hold_w,  master_c_to_w.wvalid,  worker_w_to_c.wready);
      update(hold_ar, master_c_to_w.arvalid, worker_w_to_c.arready);
      update(hold_b,  worker_w_to_c.bvalid,  master_c_to_w.bready);
      update(hold_r,  worker_w_to_c.rvalid,  master_c_to_w.rready);
    end loop;
  end process hold_off;

  ------------------------------------------------------------------------------
  -- The clock crossing, write and read channels
  ------------------------------------------------------------------------------
  uut : entity siriushdl.axilmm_cc_1_0
    generic map (
      g_ports_to_use        => 0)
    port map (
      i_worker_clk          => worker_clk,
      i_worker_reset        => worker_reset,
      i_worker_aximm_c_to_w => worker_c_to_w,
      o_worker_aximm_w_to_c => worker_w_to_c,
      i_ctrl_clk            => ctrl_clk,
      o_ctrl_reset          => ctrl_reset(0),
      o_ctrl_aximm_c_to_w   => ctrl_c_to_w,
      i_ctrl_aximm_w_to_c   => ctrl_w_to_c);

  ------------------------------------------------------------------------------
  -- Controller side: VUnit AXI slaves on a memory model, as single beat bursts
  ------------------------------------------------------------------------------
  slave_awaddr <= x"0000" & std_logic_vector(ctrl_c_to_w.awaddr(15 downto 0));
  slave_araddr <= x"0000" & std_logic_vector(ctrl_c_to_w.araddr(15 downto 0));

  write_slave_inst : entity vunit_lib.axi_write_slave
    generic map (axi_slave => write_slave)
    port map (
      aclk    => ctrl_clk,
      awvalid => ctrl_c_to_w.awvalid,
      awready => ctrl_w_to_c.awready,
      awid    => "0",
      awaddr  => slave_awaddr,
      awlen   => x"00",
      awsize  => "010",
      awburst => axi_burst_type_incr,
      wvalid  => ctrl_c_to_w.wvalid,
      wready  => ctrl_w_to_c.wready,
      wdata   => ctrl_c_to_w.wdata,
      wstrb   => ctrl_c_to_w.wstrb,
      wlast   => '1',
      bvalid  => ctrl_w_to_c.bvalid,
      bready  => ctrl_c_to_w.bready,
      bid     => slave_bid,
      bresp   => slave_bresp);

  read_slave_inst : entity vunit_lib.axi_read_slave
    generic map (axi_slave => read_slave)
    port map (
      aclk    => ctrl_clk,
      arvalid => ctrl_c_to_w.arvalid,
      arready => ctrl_w_to_c.arready,
      arid    => "0",
      araddr  => slave_araddr,
      arlen   => x"00",
      arsize  => "010",
      arburst => axi_burst_type_incr,
      rvalid  => ctrl_w_to_c.rvalid,
      rready  => ctrl_c_to_w.rready,
      rid     => slave_rid,
      rdata   => ctrl_w_to_c.rdata,
      rresp   => slave_rresp,
      rlast   => open);

  -- The VUnit slaves always answer OKAY: a test turns that into an error response here
  ctrl_w_to_c.bresp <= slave_bresp or resp_override;
  ctrl_w_to_c.rresp <= slave_rresp or resp_override;

  -- Every beat on the controller side against the transaction in progress on the worker side
  ctrl_monitor : process (ctrl_clk)
  begin
    if rising_edge(ctrl_clk) then
      if ctrl_c_to_w.awvalid='1' and ctrl_w_to_c.awready='1' then
        ctrl_aw_count <= ctrl_aw_count + 1;
        check_equal(ctrl_c_to_w.awaddr, expected_address, "AWADDR on the controller side");
        check_equal(ctrl_c_to_w.awprot, write_prot, "AWPROT on the controller side");
      end if;
      if ctrl_c_to_w.wvalid='1' and ctrl_w_to_c.wready='1' then
        ctrl_w_count <= ctrl_w_count + 1;
        check_equal(ctrl_c_to_w.wdata, expected_wdata, "WDATA on the controller side");
        check_equal(ctrl_c_to_w.wstrb, expected_wstrb, "WSTRB on the controller side");
      end if;
      if ctrl_c_to_w.arvalid='1' and ctrl_w_to_c.arready='1' then
        ctrl_ar_count <= ctrl_ar_count + 1;
        check_equal(ctrl_c_to_w.araddr, expected_address, "ARADDR on the controller side");
        check_equal(ctrl_c_to_w.arprot, read_prot, "ARPROT on the controller side");
      end if;
    end if;
  end process ctrl_monitor;

  ------------------------------------------------------------------------------
  -- Write only and read only instances on the same requests
  ------------------------------------------------------------------------------
  uut_write_only : entity siriushdl.axilmm_cc_1_0
    generic map (
      g_ports_to_use        => 1)
    port map (
      i_worker_clk          => worker_clk,
      i_worker_reset        => worker_reset,
      i_worker_aximm_c_to_w => worker_c_to_w,
      o_worker_aximm_w_to_c => wo_worker_w_to_c,
      i_ctrl_clk            => ctrl_clk,
      o_ctrl_reset          => ctrl_reset(1),
      o_ctrl_aximm_c_to_w   => wo_ctrl_c_to_w,
      i_ctrl_aximm_w_to_c   => c_always_ready);

  uut_read_only : entity siriushdl.axilmm_cc_1_0
    generic map (
      g_ports_to_use        => 2)
    port map (
      i_worker_clk          => worker_clk,
      i_worker_reset        => worker_reset,
      i_worker_aximm_c_to_w => worker_c_to_w,
      o_worker_aximm_w_to_c => ro_worker_w_to_c,
      i_ctrl_clk            => ctrl_clk,
      o_ctrl_reset          => ctrl_reset(2),
      o_ctrl_aximm_c_to_w   => ro_ctrl_c_to_w,
      i_ctrl_aximm_w_to_c   => c_always_ready);

  mode_monitor_worker : process (worker_clk)
  begin
    if rising_edge(worker_clk) then
      if worker_reset='0' then
        if wo_worker_w_to_c.arready='1' or wo_worker_w_to_c.rvalid='1' then
          wo_read_activity <= '1';
        end if;
        if ro_worker_w_to_c.awready='1' or ro_worker_w_to_c.wready='1' or ro_worker_w_to_c.bvalid='1' then
          ro_write_activity <= '1';
        end if;
      end if;
    end if;
  end process mode_monitor_worker;

  mode_monitor_ctrl : process (ctrl_clk)
  begin
    if rising_edge(ctrl_clk) then
      if wo_ctrl_c_to_w.arvalid='1' then
        wo_read_forward <= '1';
      end if;
      if wo_ctrl_c_to_w.awvalid='1' and wo_ctrl_c_to_w.wvalid='1' then
        wo_writes_seen <= '1';
      end if;
      if ro_ctrl_c_to_w.awvalid='1' or ro_ctrl_c_to_w.wvalid='1' then
        ro_write_forward <= '1';
      end if;
      if ro_ctrl_c_to_w.arvalid='1' then
        ro_reads_seen <= '1';
      end if;
    end if;
  end process mode_monitor_ctrl;

end architecture tb_axilmm_cc_1_0_arch;
