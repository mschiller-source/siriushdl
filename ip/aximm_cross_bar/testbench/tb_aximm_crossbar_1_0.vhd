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
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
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

entity tb_aximm_crossbar_1_0 is
  generic (
    runner_cfg : string);
end entity tb_aximm_crossbar_1_0;

architecture tb_aximm_crossbar_1_0_arch of tb_aximm_crossbar_1_0 is
signal i_aximml_clk             : std_logic;
signal axi_host_reset           : std_logic;
signal host_xbar_in_c_to_w      : t_array_axi_mm_full_c_to_w(0 downto 0)(awaddr(31 downto 0), awid(3 downto 0), wdata(127 downto 0), wstrb(15 downto 0), araddr(31 downto 0), arid(3 downto 0));
signal host_xbar_in_w_to_c      : t_array_axi_mm_full_w_to_c(0 downto 0)(bid(3 downto 0), rdata(127 downto 0), rid(3 downto 0));
signal host_axi_busI_c_to_w     : t_axi_mm_full_c_to_w(awaddr(31 downto 0), awid(3 downto 0), wdata(127 downto 0), wstrb(15 downto 0), araddr(31 downto 0), arid(3 downto 0)); -- @suppress "Signal host_axi_busI_c_to_w is never read"
signal host_axi_busI_w_to_c     : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(127 downto 0), rid(3 downto 0)); -- @suppress "Signal host_axi_busI_w_to_c is never written"

signal host_axi_busQ_c_to_w     : t_axi_mm_full_c_to_w(awaddr(31 downto 0), awid(3 downto 0), wdata(127 downto 0), wstrb(15 downto 0), araddr(31 downto 0), arid(3 downto 0)); -- @suppress "Signal host_axi_busQ_c_to_w is never read"
signal host_axi_busQ_w_to_c     : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(127 downto 0), rid(3 downto 0)); -- @suppress "Signal host_axi_busQ_w_to_c is never written"

signal i_aximmf_c_to_w          : t_axi_mm_full_c_to_w(awaddr(31 downto 0), awid(3 downto 0), wdata(127 downto 0), wstrb(15 downto 0), araddr(31 downto 0), arid(3 downto 0)); -- @suppress "Signal i_aximmf_c_to_w is never written"
signal o_aximmf_w_to_c          : t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(127 downto 0), rid(3 downto 0)); -- @suppress "Signal o_aximmf_w_to_c is never read"
    
begin

clkA_gen : process
begin
    i_aximml_clk <= '0';
    wait for 5 nS; --this looks weird but is intended to ensure we have same delta clocks as the clkB_gen which actually changes this
    i_aximml_clk <= '1';
    wait for 5 ns;
end process clkA_gen;

host_xbar_in_c_to_w(0) <= i_aximmf_c_to_w;
o_aximmf_w_to_c        <= host_xbar_in_w_to_c(0);
axi_host_xbar : entity siriushdl.aximm_cross_bar_1_0
  generic map(
    g_upstream_controllers             => 1,
    g_upstream_controller_ports_to_use => (0=>0),
    g_downstream_workers               => 2,
    g_downstream_worker_ports_to_use   => (0=>0,1=>0),
    g_axi_addr_width                   => i_aximmf_c_to_w.araddr'length,
    g_axi_data_width                   => i_aximmf_c_to_w.wdata'length,
    g_axi_id_width                     => i_aximmf_c_to_w.awid'length,
    g_linger_cycles                    => 16,
    g_max_burst_log2                   => 3,
    g_worker_address                   => (0=> x"00000000",1=>x"01000000"), -- map 24-bit address to each downstream port, use the top 8-bits as chipselect,  currently only using 2 / 256 chipselects
    g_worker_mask                      => (0=> x"FF000000",1=>x"FF000000"),    
    g_worker_clk_is_async              => "0",
    g_controller_clk_is_async          => "00"
  )
  port map(
    i_worker_clk(0)                   => i_aximml_clk,
    i_worker_reset(0)                 => axi_host_reset,
    i_aximm_c_to_w                    => host_xbar_in_c_to_w,
    o_aximm_w_to_c                    => host_xbar_in_w_to_c,
    i_axixb_clk                       => i_aximml_clk,
    i_axixb_reset                     => axi_host_reset,
    i_controller_clk(0)               => i_aximml_clk,
    i_controller_clk(1)               => i_aximml_clk,
    i_controller_reset(0)             => axi_host_reset,
    i_controller_reset(1)             => axi_host_reset,
    o_aximm_c_to_w(0)                 => host_axi_busI_c_to_w,
    o_aximm_c_to_w(1)                 => host_axi_busQ_c_to_w,

    i_aximm_w_to_c(0)                 => host_axi_busI_w_to_c,
    i_aximm_w_to_c(1)                 => host_axi_busQ_w_to_c
  );

  main_proc : process
  begin
    test_runner_setup(runner, runner_cfg);
    axi_host_reset  <= '1';
    wait for 1 us;
    wait until rising_edge(i_aximml_clk);
    axi_host_reset  <= '0';
    wait until rising_edge(i_aximml_clk);
    if run("Basic_crossbar") then
        report "Need to implement test!" severity failure;
    end if;
    
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main_proc;




end architecture tb_aximm_crossbar_1_0_arch;

