--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--
--------------------------------------------------------------------------------
--
-- Unit name:  tb_aximm_reset_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: Testbench for aximm_reset_1_0
-- Two instances are tested so that the generics are covered from VHDL:
--   uut_a : 4 reset domains on different clocks (two share a clock, one is much
--           slower than the AXI clock, one can be stopped), mixed g_pipereset
--   uut_b : all 16 reset domains on one clock with g_pipereset(n) = n, so every
--           tap of the reset pipeline is used
-- What the design does (and what is checked here):
--   * ResetControl (0x0, rw, 16 bits) is NEGATIVE asserted: '0' holds a domain in
--     reset and '1' releases it. It resets to 0, so every domain starts in reset.
--   * o_reset is POSITIVE asserted, on the clock of its domain, and is a level:
--     it follows ResetControl until software writes again (it does not self clear).
--   * g_pipereset(n) delays o_reset(n) by that many extra clocks of its domain.
--   * ResetStatus (0x4, ro) is o_reset brought back to the AXI clock, '1' = in reset.
--     Bits of domains that do not exist read 0.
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
use siriushdl.aximm_reset_cheby_1_0_consts_pkg.all;

entity tb_aximm_reset_1_0 is
  generic (
    runner_cfg : string);
end entity tb_aximm_reset_1_0;

architecture tb_aximm_reset_1_0_arch of tb_aximm_reset_1_0 is
constant c_num_a            : integer := 4;
constant c_num_b            : integer := 16;
-- uut_a: domain 0 and 1 share a clock and differ only in the pipeline length
constant c_pipereset_a      : integer_array(15 downto 0) := (0 => 0, 1 => 3, 2 => 0, 3 => 7, others => 0);
constant c_pipereset_b      : integer_array(15 downto 0) := (15,14,13,12,11,10,9,8,7,6,5,4,3,2,1,0);

constant c_aximm_period     : time := 10 ns;
constant c_fast_period      : time := 4 ns;   -- uut_a domain 0 and 1
constant c_slow_period      : time := 37 ns;  -- uut_a domain 2, slower than the AXI clock
constant c_gated_period     : time := 6 ns;   -- uut_a domain 3, can be stopped
constant c_b_period         : time := 5 ns;   -- uut_b, all domains
-- Worst case time for a ResetControl change to reach o_reset: 3 synchronizer
-- registers plus up to 15 pipeline registers on the slowest clock, with margin
constant c_settle_time      : time := 25*c_slow_period;
-- 3 synchronizer registers back to the AXI clock, with margin
constant c_status_time      : time := 6*c_aximm_period;

signal test_done            : std_logic := '0';
signal aximm_clk            : std_logic := '0';
signal aximm_reset          : std_logic := '1';
signal fast_clk             : std_logic := '0';
signal slow_clk             : std_logic := '0';
signal gated_clk            : std_logic := '0';
signal gated_clk_en         : std_logic := '1';
signal b_clk                : std_logic := '0';

signal aximm_c_to_w_a       : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c_a       : t_axi_mm_lite32_w_to_c;
signal aximm_c_to_w_b       : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c_b       : t_axi_mm_lite32_w_to_c;
signal reset_clk_a          : std_logic_vector(c_num_a-1 downto 0);
signal reset_clk_b          : std_logic_vector(c_num_b-1 downto 0);
signal reset_a              : std_logic_vector(c_num_a-1 downto 0);
signal reset_b              : std_logic_vector(c_num_b-1 downto 0);

signal pipe_check_en        : std_logic := '0';
signal pipe_edges_seen      : integer := 0;

constant axil_bus_a         : bus_master_t := new_bus(data_length => 32, address_length => 32);
constant axil_bus_b         : bus_master_t := new_bus(data_length => 32, address_length => 32);
begin

  aximm_clk_gen : process
  begin
    aximm_clk <= '0';
    wait for c_aximm_period/2;
    aximm_clk <= '1';
    wait for c_aximm_period/2;
    if test_done='1' then
      wait;
    end if;
  end process aximm_clk_gen;

  fast_clk_gen : process
  begin
    fast_clk <= '0';
    wait for c_fast_period/2;
    fast_clk <= '1';
    wait for c_fast_period/2;
    if test_done='1' then
      wait;
    end if;
  end process fast_clk_gen;

  slow_clk_gen : process
  begin
    slow_clk <= '0';
    wait for c_slow_period/2;
    slow_clk <= '1';
    wait for c_slow_period - c_slow_period/2;
    if test_done='1' then
      wait;
    end if;
  end process slow_clk_gen;

  -- Stays low while gated_clk_en='0', to model a clock that is not running
  gated_clk_gen : process
  begin
    gated_clk <= '0';
    wait for c_gated_period/2;
    gated_clk <= gated_clk_en;
    wait for c_gated_period/2;
    if test_done='1' then
      wait;
    end if;
  end process gated_clk_gen;

  b_clk_gen : process
  begin
    b_clk <= '0';
    wait for c_b_period/2;
    b_clk <= '1';
    wait for c_b_period/2;
    if test_done='1' then
      wait;
    end if;
  end process b_clk_gen;

  reset_clk_a <= (0 => fast_clk, 1 => fast_clk, 2 => slow_clk, 3 => gated_clk);
  reset_clk_b <= (others => b_clk);

  main : process
    variable rnd        : RandomPType;
    variable control    : std_logic_vector(15 downto 0);
    variable wdata      : std_logic_vector(31 downto 0);
    variable expected   : std_logic_vector(31 downto 0);
    variable edges      : integer;

    -- Writes ResetControl of both instances, then checks, once the change has had
    -- time to cross, that every reset output is the inverse of its control bit and
    -- that ResetStatus reports the reset outputs.
    procedure write_and_check(constant ctrl : std_logic_vector(15 downto 0)) is
      variable exp_a : std_logic_vector(31 downto 0) := (others => '0');
      variable exp_b : std_logic_vector(31 downto 0) := (others => '0');
    begin
      write_bus(net,axil_bus_a,c_AXIMM_RESET_RESETCONTROL_ADDR,x"0000" & ctrl);
      write_bus(net,axil_bus_b,c_AXIMM_RESET_RESETCONTROL_ADDR,x"0000" & ctrl);
      wait for c_settle_time;
      exp_a(c_num_a-1 downto 0) := not ctrl(c_num_a-1 downto 0);
      exp_b(c_num_b-1 downto 0) := not ctrl(c_num_b-1 downto 0);
      check_equal(reset_a,exp_a(c_num_a-1 downto 0),result("uut_a o_reset for ResetControl 0x" & to_hstring(ctrl)));
      check_equal(reset_b,exp_b(c_num_b-1 downto 0),result("uut_b o_reset for ResetControl 0x" & to_hstring(ctrl)));
      wait for c_status_time;
      check_bus(net,axil_bus_a,c_AXIMM_RESET_RESETSTATUS_ADDR,exp_a,"uut_a ResetStatus for ResetControl 0x" & to_hstring(ctrl));
      check_bus(net,axil_bus_b,c_AXIMM_RESET_RESETSTATUS_ADDR,exp_b,"uut_b ResetStatus for ResetControl 0x" & to_hstring(ctrl));
    end procedure write_and_check;
  begin
    test_runner_setup(runner, runner_cfg);
    -- Reproducible per test seed from VUnit (python run.py --seed ... to repeat a run)
    rnd.InitSeed(integer'(get_seed(runner_cfg)));
    info("Random seed = " & integer'image(integer'(get_seed(runner_cfg))));

    while test_suite loop
      test_done     <= '0';
      gated_clk_en  <= '1';
      pipe_check_en <= '0';
      aximm_reset   <= '1';
      wait for 100 ns;
      wait until aximm_clk'event and aximm_clk='0';
      aximm_reset   <= '0';
      -- let the reset state reach every domain (also flushes the pipeline
      -- registers, which have no initial value)
      wait for c_settle_time + c_status_time;

      if run("reset_values") then
        -- After an AXI reset ResetControl is 0, which holds every domain in reset.
        check_bus(net,axil_bus_a,c_AXIMM_RESET_RESETCONTROL_ADDR,x"00000000","uut_a ResetControl after reset");
        check_bus(net,axil_bus_b,c_AXIMM_RESET_RESETCONTROL_ADDR,x"00000000","uut_b ResetControl after reset");
        check_equal(reset_a,std_logic_vector'(c_num_a-1 downto 0 => '1'),result("uut_a o_reset asserted after reset"));
        check_equal(reset_b,std_logic_vector'(c_num_b-1 downto 0 => '1'),result("uut_b o_reset asserted after reset"));
        -- Status shows the domains that exist as in reset; with 4 outputs the
        -- 12 unused status bits must read 0 (not in reset).
        check_bus(net,axil_bus_a,c_AXIMM_RESET_RESETSTATUS_ADDR,x"0000000F","uut_a ResetStatus after reset");
        check_bus(net,axil_bus_b,c_AXIMM_RESET_RESETSTATUS_ADDR,x"0000FFFF","uut_b ResetStatus after reset");

      elsif run("control_register_access") then
        -- ResetControl is a 16 bit read/write register: every bit can be set and
        -- cleared on its own, bits 31:16 always read 0. All 16 bits are stored
        -- even when fewer reset outputs are generated (uut_a).
        for bit_idx in 0 to 15 loop
          wdata          := (others => '1');
          expected       := (others => '0');
          wdata(bit_idx)    := '0';
          expected(15 downto 0) := wdata(15 downto 0);
          write_bus(net,axil_bus_a,c_AXIMM_RESET_RESETCONTROL_ADDR,wdata);
          check_bus(net,axil_bus_a,c_AXIMM_RESET_RESETCONTROL_ADDR,expected,"uut_a walking zero");
          wdata          := (others => '0');
          wdata(bit_idx) := '1';
          write_bus(net,axil_bus_b,c_AXIMM_RESET_RESETCONTROL_ADDR,wdata);
          check_bus(net,axil_bus_b,c_AXIMM_RESET_RESETCONTROL_ADDR,wdata,"uut_b walking one");
        end loop;
        for idx in 1 to 20 loop
          wdata    := rnd.RandSlv(32);
          expected := x"0000" & wdata(15 downto 0);
          write_bus(net,axil_bus_a,c_AXIMM_RESET_RESETCONTROL_ADDR,wdata);
          check_bus(net,axil_bus_a,c_AXIMM_RESET_RESETCONTROL_ADDR,expected,"uut_a random data");
        end loop;
        -- ResetStatus is read only: a write to it must be acknowledged (write_bus
        -- returns) but change neither the status nor the control register.
        write_bus(net,axil_bus_a,c_AXIMM_RESET_RESETCONTROL_ADDR,x"00000005");
        wait for c_settle_time + c_status_time;
        write_bus(net,axil_bus_a,c_AXIMM_RESET_RESETSTATUS_ADDR,x"FFFFFFFF");
        write_bus(net,axil_bus_a,c_AXIMM_RESET_RESETSTATUS_ADDR,x"00000000");
        wait for c_settle_time + c_status_time;
        check_bus(net,axil_bus_a,c_AXIMM_RESET_RESETCONTROL_ADDR,x"00000005","ResetControl changed by a write to ResetStatus");
        check_bus(net,axil_bus_a,c_AXIMM_RESET_RESETSTATUS_ADDR,x"0000000A","ResetStatus changed by a write to it");

      elsif run("reset_follows_control") then
        -- Polarity and independence of the domains: release one domain at a time,
        -- then random combinations. o_reset must be the inverse of ResetControl
        -- and ResetStatus must show o_reset.
        for bit_idx in 0 to 15 loop
          control          := (others => '0');
          control(bit_idx) := '1';
          write_and_check(control);
        end loop;
        for idx in 1 to 10 loop
          control := rnd.RandSlv(16);
          write_and_check(control);
        end loop;
        -- The resets are levels, not pulses: with no further write they must
        -- hold their value (here: a mix of asserted and released domains).
        write_and_check(x"A5A6");
        wait for 20*c_settle_time;
        check(reset_a'stable(20*c_settle_time),"uut_a o_reset changed without a register write");
        check(reset_b'stable(20*c_settle_time),"uut_b o_reset changed without a register write");
        check_equal(reset_a,std_logic_vector'("1001"),result("uut_a o_reset held"));
        check_equal(reset_b,std_logic_vector'(x"5A59"),result("uut_b o_reset held"));

      elsif run("pipeline_delay") then
        -- g_pipereset(n) = n in uut_b and all domains share a clock, so o_reset(n)
        -- must be o_reset(0) delayed by exactly n clocks, for assertion and for
        -- release. pipe_checker compares them on every clock.
        pipe_check_en <= '1';
        wait for 20*c_b_period; -- let the checker collect 16 clocks of history
        edges         := pipe_edges_seen;
        for idx in 1 to 4 loop
          write_bus(net,axil_bus_b,c_AXIMM_RESET_RESETCONTROL_ADDR,x"0000FFFF");
          wait for 40*c_b_period;
          check_equal(reset_b,std_logic_vector'(x"0000"),result("uut_b all released"));
          write_bus(net,axil_bus_b,c_AXIMM_RESET_RESETCONTROL_ADDR,x"00000000");
          wait for 40*c_b_period;
          check_equal(reset_b,std_logic_vector'(x"FFFF"),result("uut_b all asserted"));
        end loop;
        pipe_check_en <= '0';
        wait until rising_edge(b_clk);
        -- make sure the checker really saw the 8 edges on o_reset(0)
        check_equal(pipe_edges_seen-edges,8,result("number of o_reset(0) edges the pipeline checker saw"));

        -- Same in uut_a: domain 1 has g_pipereset = 3 and shares its clock with
        -- domain 0 (g_pipereset = 0), so it must release exactly 3 clocks later.
        write_bus(net,axil_bus_a,c_AXIMM_RESET_RESETCONTROL_ADDR,x"00000003");
        wait until falling_edge(reset_a(0)) for c_settle_time;
        check_equal(reset_a(0),'0',result("uut_a o_reset(0) released"));
        check_equal(reset_a(1),'1',result("uut_a o_reset(1) must still be asserted"));
        for idx in 1 to 3 loop
          check_equal(reset_a(1),'1',result("uut_a o_reset(1) released early"));
          wait until rising_edge(fast_clk);
          wait for c_fast_period/4;
        end loop;
        check_equal(reset_a(1),'0',result("uut_a o_reset(1) released 3 clocks after o_reset(0)"));

      elsif run("stopped_clock") then
        -- A domain whose clock is not running cannot leave reset: its output and
        -- status bit stay asserted while the other domains are released, and it
        -- is released once the clock is back.
        gated_clk_en <= '0';
        wait for 4*c_gated_period;
        write_bus(net,axil_bus_a,c_AXIMM_RESET_RESETCONTROL_ADDR,x"0000000F");
        wait for c_settle_time;
        check_equal(reset_a,std_logic_vector'("1000"),result("o_reset while the clock of domain 3 is stopped"));
        wait for c_status_time;
        check_bus(net,axil_bus_a,c_AXIMM_RESET_RESETSTATUS_ADDR,x"00000008","ResetStatus while the clock of domain 3 is stopped");
        gated_clk_en <= '1';
        wait for c_settle_time;
        check_equal(reset_a,std_logic_vector'("0000"),result("o_reset after the clock of domain 3 is back"));
        wait for c_status_time;
        check_bus(net,axil_bus_a,c_AXIMM_RESET_RESETSTATUS_ADDR,x"00000000","ResetStatus after the clock of domain 3 is back");

      elsif run("aximm_reset_reasserts") then
        -- An AXI reset clears ResetControl, which puts every domain back in reset.
        write_and_check(x"FFFF");
        wait until aximm_clk'event and aximm_clk='0';
        aximm_reset <= '1';
        wait for 4*c_aximm_period;
        aximm_reset <= '0';
        wait for c_settle_time;
        check_equal(reset_a,std_logic_vector'(c_num_a-1 downto 0 => '1'),result("uut_a o_reset after AXI reset"));
        check_equal(reset_b,std_logic_vector'(c_num_b-1 downto 0 => '1'),result("uut_b o_reset after AXI reset"));
        check_bus(net,axil_bus_a,c_AXIMM_RESET_RESETCONTROL_ADDR,x"00000000","uut_a ResetControl after AXI reset");
        check_bus(net,axil_bus_b,c_AXIMM_RESET_RESETCONTROL_ADDR,x"00000000","uut_b ResetControl after AXI reset");
        check_bus(net,axil_bus_a,c_AXIMM_RESET_RESETSTATUS_ADDR,x"0000000F","uut_a ResetStatus after AXI reset");
        check_bus(net,axil_bus_b,c_AXIMM_RESET_RESETSTATUS_ADDR,x"0000FFFF","uut_b ResetStatus after AXI reset");
      end if;
    end loop;

    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  -- Checks on every clock of uut_b that o_reset(n) equals o_reset(0) n clocks ago
  pipe_checker : process (b_clk)
    variable history  : std_logic_vector(15 downto 0) := (others => '1');
    variable valid    : integer := 0;
  begin
    if rising_edge(b_clk) then
      if pipe_check_en='1' then
        -- the history is only meaningful once it holds 16 samples
        if valid>=15 then
          for idx in 1 to 15 loop
            check_equal(reset_b(idx),history(idx-1),result("uut_b o_reset(" & integer'image(idx) & ") is not o_reset(0) delayed by its g_pipereset"));
          end loop;
          if reset_b(0)/=history(0) then
            pipe_edges_seen <= pipe_edges_seen + 1;
          end if;
        else
          valid := valid + 1;
        end if;
        history := history(14 downto 0) & reset_b(0);
      else
        valid := 0;
      end if;
    end if;
  end process pipe_checker;

  uut_a : entity siriushdl.aximm_reset_1_0
    generic map(
      g_pipereset         => c_pipereset_a,
      g_num_reset_outputs => c_num_a
    )
    port map(
      i_aximm_clk    => aximm_clk,
      i_aximm_reset  => aximm_reset,
      i_aximm_c_to_w => aximm_c_to_w_a,
      o_aximm_w_to_c => aximm_w_to_c_a,
      i_reset_clk    => reset_clk_a,
      o_reset        => reset_a
    );

  uut_b : entity siriushdl.aximm_reset_1_0
    generic map(
      g_pipereset         => c_pipereset_b,
      g_num_reset_outputs => c_num_b
    )
    port map(
      i_aximm_clk    => aximm_clk,
      i_aximm_reset  => aximm_reset,
      i_aximm_c_to_w => aximm_c_to_w_b,
      o_aximm_w_to_c => aximm_w_to_c_b,
      i_reset_clk    => reset_clk_b,
      o_reset        => reset_b
    );

  axi_lite_master_a_inst: entity vunit_lib.axi_lite_master
    generic map ( -- @suppress "Generic map uses default values. Missing optional actuals: drive_invalid, drive_invalid_val"
      bus_handle => axil_bus_a)
    port map (
      aclk    => aximm_clk,
      arready => aximm_w_to_c_a.arready,
      arvalid => aximm_c_to_w_a.arvalid,
      unsigned(araddr)  => aximm_c_to_w_a.araddr,
      rready  => aximm_c_to_w_a.rready,
      rvalid  => aximm_w_to_c_a.rvalid,
      rdata   => aximm_w_to_c_a.rdata,
      rresp   => aximm_w_to_c_a.rresp,
      awready => aximm_w_to_c_a.awready,
      awvalid => aximm_c_to_w_a.awvalid,
      unsigned(awaddr)  => aximm_c_to_w_a.awaddr,
      wready  => aximm_w_to_c_a.wready,
      wvalid  => aximm_c_to_w_a.wvalid,
      wdata   => aximm_c_to_w_a.wdata,
      wstrb   => aximm_c_to_w_a.wstrb,
      bvalid  => aximm_w_to_c_a.bvalid,
      bready  => aximm_c_to_w_a.bready,
      bresp   => aximm_w_to_c_a.bresp);

  axi_lite_master_b_inst: entity vunit_lib.axi_lite_master
    generic map ( -- @suppress "Generic map uses default values. Missing optional actuals: drive_invalid, drive_invalid_val"
      bus_handle => axil_bus_b)
    port map (
      aclk    => aximm_clk,
      arready => aximm_w_to_c_b.arready,
      arvalid => aximm_c_to_w_b.arvalid,
      unsigned(araddr)  => aximm_c_to_w_b.araddr,
      rready  => aximm_c_to_w_b.rready,
      rvalid  => aximm_w_to_c_b.rvalid,
      rdata   => aximm_w_to_c_b.rdata,
      rresp   => aximm_w_to_c_b.rresp,
      awready => aximm_w_to_c_b.awready,
      awvalid => aximm_c_to_w_b.awvalid,
      unsigned(awaddr)  => aximm_c_to_w_b.awaddr,
      wready  => aximm_w_to_c_b.wready,
      wvalid  => aximm_c_to_w_b.wvalid,
      wdata   => aximm_c_to_w_b.wdata,
      wstrb   => aximm_c_to_w_b.wstrb,
      bvalid  => aximm_w_to_c_b.bvalid,
      bready  => aximm_c_to_w_b.bready,
      bresp   => aximm_w_to_c_b.bresp);

end architecture tb_aximm_reset_1_0_arch;
