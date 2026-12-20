--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  axilmm_cc_1_0
-- Created by: Matthew Schiller
-- Created on: June 20, 2024
-- Description: AXI4-Lite clock crossing with SiriusHDL record ports, around aximm_cc_1_0
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause 
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity axilmm_cc_1_0 is
  generic(
    g_ports_to_use                  : natural := 0 --0=both, 1=write port only, 2=read port only
  );
  port(


    
    -- Worker (from controller)
    i_worker_clk                    : in  std_logic;
    i_worker_reset                  : in  std_logic;
    i_worker_aximm_c_to_w           : in t_axi_mm_lite32_c_to_w;
    o_worker_aximm_w_to_c           : out t_axi_mm_lite32_w_to_c;
    -- Controller (to workers)
    i_ctrl_clk                      : in  std_logic;
    o_ctrl_reset                    : out  std_logic;
    o_ctrl_aximm_c_to_w             : out t_axi_mm_lite32_c_to_w;
    i_ctrl_aximm_w_to_c             : in t_axi_mm_lite32_w_to_c
  );
end entity axilmm_cc_1_0;

architecture axilmm_cc_1_0_arch of axilmm_cc_1_0 is

-- we bring out the full axi block, because leaving opens in the instatiation causes VHDL compile errors
-- We'll then cast it back to the lite32 version.
signal temp_ctrl_aximm_c_to_w       : t_axi_mm_full_c_to_w(awaddr(31 downto 0),awid(3 downto 0),araddr(31 downto 0),arid(3 downto 0),wdata(31 downto 0),wstrb(3 downto 0));
signal full_worker_aximm_c_to_w     : t_axi_mm_full_c_to_w(awaddr(31 downto 0),awid(3 downto 0),araddr(31 downto 0),arid(3 downto 0),wdata(31 downto 0),wstrb(3 downto 0));
signal full_ctrl_aximm_w_to_c       : t_axi_mm_full_w_to_c(rdata(31 downto 0),rid(3 downto 0),bid(3 downto 0));
signal temp_worker_aximm_w_to_c     : t_axi_mm_full_w_to_c(rdata(31 downto 0),rid(3 downto 0),bid(3 downto 0));



begin



o_worker_aximm_w_to_c.awready <= temp_worker_aximm_w_to_c.awready;
o_worker_aximm_w_to_c.wready  <= temp_worker_aximm_w_to_c.wready;
o_worker_aximm_w_to_c.bvalid  <= temp_worker_aximm_w_to_c.bvalid;
o_worker_aximm_w_to_c.bresp   <= temp_worker_aximm_w_to_c.bresp;
o_worker_aximm_w_to_c.arready <= temp_worker_aximm_w_to_c.arready;
o_worker_aximm_w_to_c.rvalid  <= temp_worker_aximm_w_to_c.rvalid;
o_worker_aximm_w_to_c.rdata   <= temp_worker_aximm_w_to_c.rdata;
o_worker_aximm_w_to_c.rresp   <= temp_worker_aximm_w_to_c.rresp;



o_ctrl_aximm_c_to_w.awvalid   <= temp_ctrl_aximm_c_to_w.awvalid;
o_ctrl_aximm_c_to_w.awaddr    <= temp_ctrl_aximm_c_to_w.awaddr;
o_ctrl_aximm_c_to_w.awprot    <= temp_ctrl_aximm_c_to_w.awprot;
o_ctrl_aximm_c_to_w.wvalid    <= temp_ctrl_aximm_c_to_w.wvalid;
o_ctrl_aximm_c_to_w.wdata     <= temp_ctrl_aximm_c_to_w.wdata;
o_ctrl_aximm_c_to_w.wstrb     <= temp_ctrl_aximm_c_to_w.wstrb;
o_ctrl_aximm_c_to_w.bready    <= temp_ctrl_aximm_c_to_w.bready;
o_ctrl_aximm_c_to_w.arvalid   <= temp_ctrl_aximm_c_to_w.arvalid;
o_ctrl_aximm_c_to_w.araddr    <= temp_ctrl_aximm_c_to_w.araddr;
o_ctrl_aximm_c_to_w.arprot    <= temp_ctrl_aximm_c_to_w.arprot;
o_ctrl_aximm_c_to_w.rready    <= temp_ctrl_aximm_c_to_w.rready;


-- The AXI4-Lite ports as full AXI4 records, with the fields AXI4-Lite does not have tied off.
-- They go through signals with fixed widths: a port map that associates the record field by
-- field with literals does not elaborate in NVC.
full_worker_aximm_c_to_w.awvalid <= i_worker_aximm_c_to_w.awvalid;
full_worker_aximm_c_to_w.awaddr  <= i_worker_aximm_c_to_w.awaddr;
full_worker_aximm_c_to_w.awid    <= "0000";
full_worker_aximm_c_to_w.awprot  <= i_worker_aximm_c_to_w.awprot;
full_worker_aximm_c_to_w.awlen   <= "00000000";
full_worker_aximm_c_to_w.awburst <= "00";
full_worker_aximm_c_to_w.awlock  <= '0';
full_worker_aximm_c_to_w.awcache <= "0000";
full_worker_aximm_c_to_w.awqos   <= "0000";
full_worker_aximm_c_to_w.awsize  <= "000";
full_worker_aximm_c_to_w.wvalid  <= i_worker_aximm_c_to_w.wvalid;
full_worker_aximm_c_to_w.wdata   <= i_worker_aximm_c_to_w.wdata;
full_worker_aximm_c_to_w.wstrb   <= i_worker_aximm_c_to_w.wstrb;
full_worker_aximm_c_to_w.wlast   <= '1';
full_worker_aximm_c_to_w.bready  <= i_worker_aximm_c_to_w.bready;
full_worker_aximm_c_to_w.rready  <= i_worker_aximm_c_to_w.rready;
full_worker_aximm_c_to_w.arvalid <= i_worker_aximm_c_to_w.arvalid;
full_worker_aximm_c_to_w.araddr  <= i_worker_aximm_c_to_w.araddr;
full_worker_aximm_c_to_w.arid    <= "0000";
full_worker_aximm_c_to_w.arprot  <= i_worker_aximm_c_to_w.arprot;
full_worker_aximm_c_to_w.arlen   <= "00000000";
full_worker_aximm_c_to_w.arburst <= "00";
full_worker_aximm_c_to_w.arlock  <= '0';
full_worker_aximm_c_to_w.arcache <= "0000";
full_worker_aximm_c_to_w.arqos   <= "0000";
full_worker_aximm_c_to_w.arsize  <= "000";

full_ctrl_aximm_w_to_c.awready <= i_ctrl_aximm_w_to_c.awready;
full_ctrl_aximm_w_to_c.wready  <= i_ctrl_aximm_w_to_c.wready;
full_ctrl_aximm_w_to_c.bvalid  <= i_ctrl_aximm_w_to_c.bvalid;
full_ctrl_aximm_w_to_c.bresp   <= i_ctrl_aximm_w_to_c.bresp;
full_ctrl_aximm_w_to_c.bid     <= "0000";
full_ctrl_aximm_w_to_c.arready <= i_ctrl_aximm_w_to_c.arready;
full_ctrl_aximm_w_to_c.rvalid  <= i_ctrl_aximm_w_to_c.rvalid;
full_ctrl_aximm_w_to_c.rdata   <= i_ctrl_aximm_w_to_c.rdata;
full_ctrl_aximm_w_to_c.rid     <= "0000";
full_ctrl_aximm_w_to_c.rresp   <= i_ctrl_aximm_w_to_c.rresp;
full_ctrl_aximm_w_to_c.rlast   <= '1';

axi_f_cc_inst : entity siriushdl.aximm_cc_1_0
  generic map(
    g_ports_to_use                => g_ports_to_use
  )
  port map(
    i_worker_clk                  => i_worker_clk,
    i_worker_reset                => i_worker_reset,
    i_worker_aximm_c_to_w         => full_worker_aximm_c_to_w,

    o_worker_aximm_w_to_c         => temp_worker_aximm_w_to_c,
    i_ctrl_clk                    => i_ctrl_clk,
    o_ctrl_reset                  => o_ctrl_reset,
    o_ctrl_aximm_c_to_w           => temp_ctrl_aximm_c_to_w,
    i_ctrl_aximm_w_to_c           => full_ctrl_aximm_w_to_c
  );



end architecture axilmm_cc_1_0_arch;