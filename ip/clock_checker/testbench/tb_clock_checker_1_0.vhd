--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--
--------------------------------------------------------------------------------
--
-- Unit name:  tb_clock_checker_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: Testbench for clock_checker_1_0
-- What the design does (and what is checked here):
--   * A free running 32 bit counter on the AXI clock and on each of 9 other
--     clocks. The counters of the other clocks are brought to the AXI clock with
--     cc_bus_ack_sync, so a ClockCount register is a snapshot that is a few
--     clocks old. Software measures a clock by reading its counter and the AXI
--     counter twice: f = f_axi * (count delta) / (AXI count delta). A clock that
--     is not running shows as a counter that does not move.
--   * PLLStatus shows the 13 lock inputs, synchronized to the AXI clock.
--   * ClkCntReset is an aximm_reset_1_0 with one bit per counter clock. Its
--     ResetControl is negative asserted and resets to 0, which holds the clock
--     crossings in reset: a ClockCount register only updates after software has
--     written '1' to its bit.
-- The counters in the design have neither a reset nor an initial value, so in
-- simulation they are 'U' forever. The testbench therefore forces a start value
-- into each counter for the first clock edge (VHDL-2008 external names) and then
-- releases it. The start values are random, except two that are placed just
-- below 2**32 so that the roll over of a counter is covered as well.
--------------------------------------------------------------------------------
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib;
context vunit_lib.vunit_context;
context vunit_lib.vc_context;

library osvvm;
use osvvm.RandomPkg.all;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.clock_checker_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_reset_cheby_1_0_consts_pkg.all;

entity tb_clock_checker_1_0 is
  generic (
    runner_cfg : string);
end entity tb_clock_checker_1_0;

architecture tb_clock_checker_1_0_arch of tb_clock_checker_1_0 is
-- Index of each clock in the arrays below. Clock n (n>0) is reset by bit n-1 of
-- ClkCntReset.ResetControl.
constant c_axi              : integer := 0;
constant c_dsp              : integer := 1;
constant c_frame            : integer := 2;
constant c_xcvra            : integer := 3;
constant c_xcvrb            : integer := 4;
constant c_ddra             : integer := 5;
constant c_ddrb             : integer := 6;
constant c_eth0             : integer := 7;
constant c_eth1             : integer := 8;
constant c_dsp625           : integer := 9;
constant c_num_clks         : integer := 10;

-- Faster and slower than the AXI clock, and not all multiples of each other
constant c_period           : time_vector(0 to c_num_clks-1) := (
  c_axi    => 10 ns,      -- 100 MHz
  c_dsp    => 2 ns,       -- 500 MHz
  c_frame  => 12.5 ns,    -- 80 MHz
  c_xcvra  => 3.2 ns,     -- 312.5 MHz
  c_xcvrb  => 6.4 ns,     -- 156.25 MHz
  c_ddra   => 3.75 ns,    -- 266.67 MHz
  c_ddrb   => 30 ns,      -- 33.33 MHz
  c_eth0   => 6.206 ns,   -- 161.13 MHz
  c_eth1   => 2.56 ns,    -- 390.625 MHz
  c_dsp625 => 1.6 ns);    -- 625 MHz

constant c_count_addr       : integer_array(0 to c_num_clks-1) := (
  c_axi    => c_CLOCK_CHECKER_CLOCKCOUNT_AXI_ADDR,
  c_dsp    => c_CLOCK_CHECKER_CLOCKCOUNT_DSP_ADDR,
  c_frame  => c_CLOCK_CHECKER_CLOCKCOUNT_JESD_FRAME_ADDR,
  c_xcvra  => c_CLOCK_CHECKER_CLOCKCOUNT_JESDA_XCVR_ADDR,
  c_xcvrb  => c_CLOCK_CHECKER_CLOCKCOUNT_JESDB_XCVR_ADDR,
  c_ddra   => c_CLOCK_CHECKER_CLOCKCOUNT_DDRA_ADDR,
  c_ddrb   => c_CLOCK_CHECKER_CLOCKCOUNT_DDRB_ADDR,
  c_eth0   => c_CLOCK_CHECKER_CLOCKCOUNT_ETH_MAC_0_TX_CLK_ADDR,
  c_eth1   => c_CLOCK_CHECKER_CLOCKCOUNT_ETH_MAC_1_TX_CLK_ADDR,
  c_dsp625 => c_CLOCK_CHECKER_CLOCKCOUNT_DSP_CLK625_ADDR);

constant c_reset_control_addr : integer := c_CLOCK_CHECKER_CLKCNTRESET_ADDR + c_AXIMM_RESET_RESETCONTROL_ADDR;
constant c_reset_status_addr  : integer := c_CLOCK_CHECKER_CLKCNTRESET_ADDR + c_AXIMM_RESET_RESETSTATUS_ADDR;
constant c_all_released       : std_logic_vector(31 downto 0) := x"000001FF";

-- How old a ClockCount register can be when the testbench gets the read data,
-- worst case from the registers in cc_bus_ack_sync (A = counted clock, B = AXI clock):
--   snapshot taken -> visible on the AXI side      : up to 6 B
--   acknowledge back, flag cleared                 : up to 4 A
--   flag seen cleared on the AXI side, ack removed : up to 6 B
--   ack seen removed, ready, next snapshot taken   : up to 5 A
-- A snapshot is replaced when the next one becomes visible, 6 B after that, and
-- the AXI read adds 4 B: 22 B + 9 A in total. 24 B + 12 A is allowed.
constant c_lag_axi_clks     : integer := 24;
constant c_lag_cnt_clks     : integer := 12;
-- Time for a ClkCntReset write to stop or restart a ClockCount register
constant c_reset_settle     : time := 1 us;

signal test_done            : std_logic := '0';
signal clk                  : std_logic_vector(c_num_clks-1 downto 0) := (others => '0');
signal clk_en               : std_logic_vector(c_num_clks-1 downto 0) := (others => '1');
signal aximm_reset          : std_logic := '1';
signal aximm_c_to_w         : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c         : t_axi_mm_lite32_w_to_c;

signal dsp_pll_lock          : std_logic := '0';
signal dsp625_pll_lock       : std_logic := '0';
signal jesd_fpga_pll_lock    : std_logic := '0';
signal sys_pll_lock          : std_logic_vector(3 downto 0) := (others => '0');
signal jesd_locked_to_ref    : std_logic_vector(1 downto 0) := (others => '0');
signal jesd_locked_to_data   : std_logic_vector(1 downto 0) := (others => '0');
signal eth_mac_0_tx_pll_lock : std_logic := '0';
signal eth_mac_1_tx_pll_lock : std_logic := '0';
-- the lock inputs in the order of the PLLStatus bits
signal lock_inputs           : std_logic_vector(12 downto 0) := (others => '0');

-- Reference model: what each counter of the design holds
signal ref_init             : unsigned_array(0 to c_num_clks-1)(31 downto 0) := (others => (others => '0'));
signal ref_count            : unsigned_array(0 to c_num_clks-1)(31 downto 0) := (others => (others => '0'));
signal ref_run              : std_logic := '0';

constant axil_bus           : bus_master_t := new_bus(data_length => 32, address_length => 32);
begin

  clk_gen : for idx in 0 to c_num_clks-1 generate
    -- Stays low while clk_en='0', to model a clock that is not running
    clk_proc : process
    begin
      clk(idx) <= '0';
      wait for c_period(idx)/2;
      clk(idx) <= clk_en(idx);
      wait for c_period(idx) - c_period(idx)/2;
      if test_done='1' then
        wait;
      end if;
    end process clk_proc;

    -- While the start value is forced into the design the counter of the design
    -- computes start value + 1 on every edge; from the release on it counts.
    ref_proc : process (clk(idx))
    begin
      if rising_edge(clk(idx)) then
        if ref_run='1' then
          ref_count(idx) <= ref_count(idx) + 1;
        else
          ref_count(idx) <= ref_init(idx) + 1;
        end if;
      end if;
    end process ref_proc;
  end generate clk_gen;

  dsp_pll_lock          <= lock_inputs(c_CLOCK_CHECKER_PLLSTATUS_DSPPLL_OFFSET);
  jesd_fpga_pll_lock    <= lock_inputs(c_CLOCK_CHECKER_PLLSTATUS_JESDFPGAPLL_OFFSET);
  jesd_locked_to_ref    <= lock_inputs(c_CLOCK_CHECKER_PLLSTATUS_JESDXCVRPLLLOCKREFB_OFFSET downto c_CLOCK_CHECKER_PLLSTATUS_JESDXCVRPLLLOCKREFA_OFFSET);
  jesd_locked_to_data   <= lock_inputs(c_CLOCK_CHECKER_PLLSTATUS_JESDXCVRPLLLOCKDATAB_OFFSET downto c_CLOCK_CHECKER_PLLSTATUS_JESDXCVRPLLLOCKDATAA_OFFSET);
  sys_pll_lock          <= lock_inputs(c_CLOCK_CHECKER_PLLSTATUS_SYSLOCKD_OFFSET downto c_CLOCK_CHECKER_PLLSTATUS_SYSLOCKA_OFFSET);
  eth_mac_0_tx_pll_lock <= lock_inputs(c_CLOCK_CHECKER_PLLSTATUS_ETH_MAC_0_TX_PLL_LOCK_OFFSET);
  eth_mac_1_tx_pll_lock <= lock_inputs(c_CLOCK_CHECKER_PLLSTATUS_ETH_MAC_1_TX_PLL_LOCK_OFFSET);
  dsp625_pll_lock       <= lock_inputs(c_CLOCK_CHECKER_PLLSTATUS_DSP_CLK625_PLL_LOCK_OFFSET);

  uut : entity siriushdl.clock_checker_1_0
    port map(
      i_aximm_clk             => clk(c_axi),
      i_aximm_reset           => aximm_reset,
      i_aximm_c_to_w          => aximm_c_to_w,
      o_aximm_w_to_c          => aximm_w_to_c,
      i_dsp_pll_lock          => dsp_pll_lock,
      i_dsp625_pll_lock       => dsp625_pll_lock,
      i_jesd_fpga_pll_lock    => jesd_fpga_pll_lock,
      i_sys_pll_lock          => sys_pll_lock,
      i_jesd_locked_to_ref    => jesd_locked_to_ref,
      i_jesd_locked_to_data   => jesd_locked_to_data,
      i_dsp_clk               => clk(c_dsp),
      i_jesd_xcvr_clk(0)      => clk(c_xcvra),
      i_jesd_xcvr_clk(1)      => clk(c_xcvrb),
      i_jesd_frame_clk        => clk(c_frame),
      i_ddra_clk              => clk(c_ddra),
      i_ddrb_clk              => clk(c_ddrb),
      i_dsp625_clk            => clk(c_dsp625),
      i_eth_mac_0_tx_pll_lock => eth_mac_0_tx_pll_lock,
      i_eth_mac_0_tx_clk      => clk(c_eth0),
      i_eth_mac_1_tx_pll_lock => eth_mac_1_tx_pll_lock,
      i_eth_mac_1_tx_clk      => clk(c_eth1)
    );

  axi_lite_master_inst: entity vunit_lib.axi_lite_master
    generic map ( -- @suppress "Generic map uses default values. Missing optional actuals: drive_invalid, drive_invalid_val"
      bus_handle => axil_bus)
    port map (
      aclk    => clk(c_axi),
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

  main : process
    variable rnd        : RandomPType;
    variable rdata      : std_logic_vector(31 downto 0);
    variable expected   : std_logic_vector(31 downto 0);
    variable init       : unsigned_array(0 to c_num_clks-1)(31 downto 0);
    variable count0     : unsigned_array(0 to c_num_clks-1)(31 downto 0);
    variable count1     : unsigned_array(0 to c_num_clks-1)(31 downto 0);
    variable axi0       : unsigned_array(0 to c_num_clks-1)(31 downto 0);
    variable axi1       : unsigned_array(0 to c_num_clks-1)(31 downto 0);
    variable control    : std_logic_vector(31 downto 0);
    variable ratio      : real;
    variable ratio_exp  : real;
    variable max_lag    : integer_array(0 to c_num_clks-1) := (others => 0);

    -- How many counts a ClockCount register may be behind its counter
    function lag_limit(idx : integer) return integer is
    begin
      if idx=c_axi then
        return 6; -- no clock crossing, only the AXI read itself
      end if;
      return (c_lag_axi_clks*c_period(c_axi))/c_period(idx) + c_lag_cnt_clks;
    end function lag_limit;

    procedure read_count(constant idx : integer; variable value : out unsigned(31 downto 0)) is
      variable data : std_logic_vector(31 downto 0);
    begin
      read_bus(net,axil_bus,c_count_addr(idx),data);
      value := unsigned(data);
    end procedure read_count;

    -- Reads a ClockCount register and checks it against the reference counter:
    -- it must not be ahead of the counter and not more than lag_limit behind.
    -- The subtraction is modulo 2**32, as software would do it.
    procedure check_count(constant idx : integer) is
      variable value  : unsigned(31 downto 0);
      variable lag    : unsigned(31 downto 0);
    begin
      read_count(idx,value);
      lag := ref_count(idx) - value;
      check(lag<=lag_limit(idx),"ClockCount register " & integer'image(idx) & " = 0x" & to_hstring(value) &
        " but the counter is at 0x" & to_hstring(ref_count(idx)) & ", allowed lag is " & integer'image(lag_limit(idx)));
      if lag<=lag_limit(idx) and to_integer(lag)>max_lag(idx) then
        max_lag(idx) := to_integer(lag);
      end if;
    end procedure check_count;
  begin
    test_runner_setup(runner, runner_cfg);
    -- Reproducible per test seed from VUnit (python run.py --seed ... to repeat a run)
    rnd.InitSeed(integer'(get_seed(runner_cfg)));
    info("Random seed = " & integer'image(integer'(get_seed(runner_cfg))));

    -- Give the counters of the design a start value, see the file header.
    -- The AXI and the 625 MHz counter start just below 2**32 so they roll over
    -- early in every test.
    for idx in 0 to c_num_clks-1 loop
      init(idx) := unsigned(rnd.RandSlv(32));
    end loop;
    init(c_axi)    := x"FFFFFF" & unsigned(rnd.RandSlv(8));
    init(c_dsp625) := x"FFFFF" & unsigned(rnd.RandSlv(12));
    ref_init <= init;
    <<signal uut.axi_counter          : unsigned(31 downto 0)>> <= force init(c_axi);
    <<signal uut.dsp_counter          : unsigned(31 downto 0)>> <= force init(c_dsp);
    <<signal uut.frame_counter        : unsigned(31 downto 0)>> <= force init(c_frame);
    <<signal uut.xcvrA_counter        : unsigned(31 downto 0)>> <= force init(c_xcvra);
    <<signal uut.xcvrB_counter        : unsigned(31 downto 0)>> <= force init(c_xcvrb);
    <<signal uut.ddra_counter         : unsigned(31 downto 0)>> <= force init(c_ddra);
    <<signal uut.ddrb_counter         : unsigned(31 downto 0)>> <= force init(c_ddrb);
    <<signal uut.eth_mac_0_tx_counter : unsigned(31 downto 0)>> <= force init(c_eth0);
    <<signal uut.eth_mac_1_tx_counter : unsigned(31 downto 0)>> <= force init(c_eth1);
    <<signal uut.dsp_counter625       : unsigned(31 downto 0)>> <= force init(c_dsp625);
    -- Every clock has had at least one rising edge by now and none has an edge
    -- at this time, so the design and the reference leave the start value together
    wait for 40.3 ns;
    <<signal uut.axi_counter          : unsigned(31 downto 0)>> <= release;
    <<signal uut.dsp_counter          : unsigned(31 downto 0)>> <= release;
    <<signal uut.frame_counter        : unsigned(31 downto 0)>> <= release;
    <<signal uut.xcvrA_counter        : unsigned(31 downto 0)>> <= release;
    <<signal uut.xcvrB_counter        : unsigned(31 downto 0)>> <= release;
    <<signal uut.ddra_counter         : unsigned(31 downto 0)>> <= release;
    <<signal uut.ddrb_counter         : unsigned(31 downto 0)>> <= release;
    <<signal uut.eth_mac_0_tx_counter : unsigned(31 downto 0)>> <= release;
    <<signal uut.eth_mac_1_tx_counter : unsigned(31 downto 0)>> <= release;
    <<signal uut.dsp_counter625       : unsigned(31 downto 0)>> <= release;
    ref_run <= '1';
    wait for 100 ns;
    -- The reference model is only useful if it really matches the design
    check_equal(<<signal uut.axi_counter : unsigned(31 downto 0)>>,ref_count(c_axi),result("testbench reference of the AXI counter"));
    check_equal(<<signal uut.ddrb_counter : unsigned(31 downto 0)>>,ref_count(c_ddrb),result("testbench reference of the DDRB counter"));
    check_equal(<<signal uut.dsp_counter625 : unsigned(31 downto 0)>>,ref_count(c_dsp625),result("testbench reference of the DSP625 counter"));

    while test_suite loop
      test_done   <= '0';
      clk_en      <= (others => '1');
      lock_inputs <= (others => '0');
      aximm_reset <= '1';
      wait for 100 ns;
      wait until clk(c_axi)'event and clk(c_axi)='0';
      aximm_reset <= '0';
      wait for 100 ns;

      if run("pll_status") then
        -- Each lock input must show in its own PLLStatus bit and in no other;
        -- bits 31:13 read 0. Then random combinations.
        check_bus(net,axil_bus,c_CLOCK_CHECKER_PLLSTATUS_ADDR,x"00000000","PLLStatus with no lock input set");
        for bit_idx in 0 to 12 loop
          expected          := (others => '0');
          expected(bit_idx) := '1';
          lock_inputs       <= expected(12 downto 0);
          wait for 6*c_period(c_axi); -- 3 synchronizer registers, with margin
          check_bus(net,axil_bus,c_CLOCK_CHECKER_PLLSTATUS_ADDR,expected,"PLLStatus with only lock input " & integer'image(bit_idx) & " set");
          expected          := x"00001FFF";
          expected(bit_idx) := '0';
          lock_inputs       <= expected(12 downto 0);
          wait for 6*c_period(c_axi);
          check_bus(net,axil_bus,c_CLOCK_CHECKER_PLLSTATUS_ADDR,expected,"PLLStatus with only lock input " & integer'image(bit_idx) & " clear");
        end loop;
        for idx in 1 to 20 loop
          expected    := "0000000000000000000" & rnd.RandSlv(13);
          lock_inputs <= expected(12 downto 0);
          wait for 6*c_period(c_axi);
          check_bus(net,axil_bus,c_CLOCK_CHECKER_PLLSTATUS_ADDR,expected,"PLLStatus with random lock inputs");
        end loop;
        -- PLLStatus is read only
        write_bus(net,axil_bus,c_CLOCK_CHECKER_PLLSTATUS_ADDR,not expected);
        check_bus(net,axil_bus,c_CLOCK_CHECKER_PLLSTATUS_ADDR,expected,"PLLStatus after a write to it");

      elsif run("clock_counts_track_clocks") then
        -- With the clock crossings released every ClockCount register must follow
        -- its counter, a bounded number of counts behind. Read at random times so
        -- the reads land anywhere in the hand shake of the clock crossing. The
        -- AXI and DSP625 counters roll over during this test.
        check_bus(net,axil_bus,c_reset_control_addr,x"00000000","ClkCntReset.ResetControl after reset");
        write_bus(net,axil_bus,c_reset_control_addr,c_all_released);
        wait for c_reset_settle;
        check_bus(net,axil_bus,c_reset_status_addr,x"00000000","ClkCntReset.ResetStatus after release");
        for round in 1 to 25 loop
          for idx in 0 to c_num_clks-1 loop
            check_count(idx);
          end loop;
          wait for rnd.RandInt(0,2000) * 1 ns;
          if round=12 then
            -- the count registers are read only: a write must not disturb them
            for idx in 0 to c_num_clks-1 loop
              write_bus(net,axil_bus,c_count_addr(idx),x"00000000");
            end loop;
          end if;
        end loop;
        check(ref_count(c_axi)<ref_init(c_axi),"the AXI counter was expected to roll over in this test");
        check(ref_count(c_dsp625)<ref_init(c_dsp625),"the DSP625 counter was expected to roll over in this test");
        for idx in 0 to c_num_clks-1 loop
          info("clock " & integer'image(idx) & ": largest lag seen " & integer'image(max_lag(idx)) & ", limit " & integer'image(lag_limit(idx)));
        end loop;

      elsif run("frequency_measurement") then
        -- The use case of the block: read a counter and the AXI counter, wait,
        -- read both again. (count delta)/(AXI count delta) must be the ratio of
        -- the two clock frequencies. 1 % is allowed: the snapshots are up to
        -- lag_limit counts old, which is at most 0.4 % of the count delta in the
        -- 200 us window used here, and the frequencies under test differ by far more.
        write_bus(net,axil_bus,c_reset_control_addr,c_all_released);
        wait for c_reset_settle;
        for idx in 1 to c_num_clks-1 loop
          read_count(c_axi,axi0(idx));
          read_count(idx,count0(idx));
        end loop;
        wait for 200 us;
        for idx in 1 to c_num_clks-1 loop
          read_count(c_axi,axi1(idx));
          read_count(idx,count1(idx));
        end loop;
        for idx in 1 to c_num_clks-1 loop
          ratio     := real(to_integer(count1(idx)-count0(idx))) / real(to_integer(axi1(idx)-axi0(idx)));
          ratio_exp := real(c_period(c_axi) / 1 ps) / real(c_period(idx) / 1 ps);
          info("clock " & integer'image(idx) & ": measured " & real'image(ratio*100.0) & " MHz, actual " & real'image(ratio_exp*100.0) & " MHz");
          check(abs(ratio/ratio_exp - 1.0) < 0.01,"clock " & integer'image(idx) & ": measured frequency ratio to the AXI clock is " &
            real'image(ratio) & ", expected " & real'image(ratio_exp));
        end loop;

      elsif run("stopped_clock") then
        -- A clock that stops must show as a ClockCount register that no longer
        -- moves, while the other registers keep counting. Once the clock is back
        -- the register must follow its counter again.
        write_bus(net,axil_bus,c_reset_control_addr,c_all_released);
        wait for c_reset_settle;
        clk_en(c_ddrb) <= '0';
        clk_en(c_eth1) <= '0';
        wait for 1 us;
        for idx in 0 to c_num_clks-1 loop
          read_count(idx,count0(idx));
        end loop;
        wait for 20 us;
        for idx in 0 to c_num_clks-1 loop
          read_count(idx,count1(idx));
          if idx=c_ddrb or idx=c_eth1 then
            check_equal(count1(idx),count0(idx),result("ClockCount register " & integer'image(idx) & " moved while its clock was stopped"));
            -- and it holds a value the counter really had just before the stop
            check(ref_count(idx)-count1(idx)<=lag_limit(idx),"ClockCount register " & integer'image(idx) & " of a stopped clock is not near its counter");
          else
            check(count1(idx)/=count0(idx),"ClockCount register " & integer'image(idx) & " did not move although its clock is running");
          end if;
        end loop;
        clk_en <= (others => '1');
        wait for c_reset_settle;
        for round in 1 to 5 loop
          for idx in 0 to c_num_clks-1 loop
            check_count(idx);
          end loop;
          wait for rnd.RandInt(0,2000) * 1 ns;
        end loop;
        check(ref_count(c_ddrb)/=count1(c_ddrb),"the DDRB clock did not restart in the testbench");

      elsif run("count_reset_control") then
        -- One ClkCntReset bit per counted clock (clock n is bit n-1): while a
        -- bit is '0' the ClockCount register of that clock, and no other, stops
        -- updating and ResetStatus shows the bit as in reset. After reset all
        -- bits are '0'.
        check_bus(net,axil_bus,c_reset_control_addr,x"00000000","ClkCntReset.ResetControl after reset");
        wait for c_reset_settle;
        check_bus(net,axil_bus,c_reset_status_addr,c_all_released,"ClkCntReset.ResetStatus after reset");
        write_bus(net,axil_bus,c_reset_control_addr,c_all_released);
        wait for c_reset_settle;
        for rst_clk in 1 to c_num_clks-1 loop
          control            := c_all_released;
          control(rst_clk-1) := '0';
          write_bus(net,axil_bus,c_reset_control_addr,control);
          wait for c_reset_settle;
          check_bus(net,axil_bus,c_reset_status_addr,not control and c_all_released,"ClkCntReset.ResetStatus with clock " & integer'image(rst_clk) & " in reset");
          for idx in 0 to c_num_clks-1 loop
            read_count(idx,count0(idx));
          end loop;
          wait for 2 us;
          for idx in 0 to c_num_clks-1 loop
            read_count(idx,count1(idx));
            if idx=rst_clk then
              check_equal(count1(idx),count0(idx),result("ClockCount register " & integer'image(idx) & " moved while its ClkCntReset bit was 0"));
            else
              check(count1(idx)/=count0(idx),"ClockCount register " & integer'image(idx) & " stopped by the ClkCntReset bit of clock " & integer'image(rst_clk));
            end if;
          end loop;
          write_bus(net,axil_bus,c_reset_control_addr,c_all_released);
          wait for c_reset_settle;
          -- released again: all registers are back on their counters
          for idx in 0 to c_num_clks-1 loop
            check_count(idx);
          end loop;
        end loop;
      end if;
    end loop;

    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

end architecture tb_clock_checker_1_0_arch;
