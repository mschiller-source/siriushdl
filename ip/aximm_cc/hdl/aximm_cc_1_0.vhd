--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  aximm_cc_1_0
-- Created by: Matthew Schiller
-- Created on: June 20, 2024
-- Description: Wraps the wb2axip axixclk.v into SiriusHDL style HDL structures
--------------------------------------------------------------------------------
-- Copyright NRAO 6/20/2024
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
library wb2axip;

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
    i_ctrl_reset                    : in  std_logic;
    o_ctrl_aximm_c_to_w             : out t_axi_mm_lite32_c_to_w;
    i_ctrl_aximm_w_to_c             : in t_axi_mm_lite32_w_to_c
  );
end entity axilmm_cc_1_0;

architecture axilmm_cc_1_0_arch of axilmm_cc_1_0 is
signal areset_worker_n          : std_logic;
signal areset_ctrl_n            : std_logic;

constant c_axiid_width          : integer := 1;
constant c_axidata_width        : integer := i_worker_aximm_c_to_w.wdata'length;
constant c_axiaddr_width        : integer := i_worker_aximm_c_to_w.araddr'length;


signal temp_ctrl_aximm_c_to_w   : t_axi_mm_lite32_c_to_w;
signal temp_worker_aximm_w_to_c : t_axi_mm_lite32_w_to_c;

function f_opt_write_only(N : natural) return std_logic is
begin
  if N=1 then
    return '1';
  else
    return '0';
  end if;
end function;
function f_opt_read_only(N : natural) return std_logic is
begin
  if N=2 then
    return '1';
  else
    return '0';
  end if;
end function;

constant c_opt_write_only : std_logic := f_opt_write_only(g_ports_to_use);
constant c_opt_read_only : std_logic := f_opt_read_only(g_ports_to_use);


begin

rst_gen_wproc : process(i_worker_clk)
begin
  if rising_edge(i_worker_clk) then
    areset_worker_n  <= not(i_worker_reset);
  end if;
end process rst_gen_wproc;

rst_gen_cproc : process(i_ctrl_clk)
begin
  if rising_edge(i_ctrl_clk) then
    areset_ctrl_n  <= not(i_ctrl_reset);
  end if;
end process rst_gen_cproc;

o_worker_aximm_w_to_c <= temp_worker_aximm_w_to_c;
o_ctrl_aximm_c_to_w   <= temp_ctrl_aximm_c_to_w;


axixclk_inst : entity wb2axip.axixclk
  generic map(
    C_S_AXI_ID_WIDTH          => c_axiid_width,
    C_S_AXI_DATA_WIDTH        => c_axidata_width,
    C_S_AXI_ADDR_WIDTH        => c_axiaddr_width,
    OPT_WRITE_ONLY            => c_opt_write_only,
    OPT_READ_ONLY             => c_opt_read_only,
    XCLOCK_FFS                => 3,
    LGFIFO                    => 5
  )
  port map(
    S_AXI_ACLK                => i_worker_clk,
    S_AXI_ARESETN             => areset_worker_n,
    S_AXI_AWID                => "0",
    S_AXI_AWADDR              => std_logic_vector(i_worker_aximm_c_to_w.awaddr),
    S_AXI_AWLEN               => x"00",
    S_AXI_AWSIZE              => "000",
    S_AXI_AWBURST             => "00",
    S_AXI_AWLOCK              => '1',
    S_AXI_AWCACHE             => "0000",
    S_AXI_AWPROT              => i_worker_aximm_c_to_w.awprot,
    S_AXI_AWQOS               => "0000",
    S_AXI_AWVALID             => i_worker_aximm_c_to_w.awvalid,
    S_AXI_AWREADY             => temp_worker_aximm_w_to_c.awready,
    S_AXI_WDATA               => i_worker_aximm_c_to_w.wdata,
    S_AXI_WSTRB               => i_worker_aximm_c_to_w.wstrb,
    S_AXI_WLAST               => '1',
    S_AXI_WVALID              => i_worker_aximm_c_to_w.wvalid,
    S_AXI_WREADY              => temp_worker_aximm_w_to_c.wready,
    unsigned(S_AXI_BID)       => open,
    S_AXI_BRESP               => temp_worker_aximm_w_to_c.bresp,
    S_AXI_BVALID              => temp_worker_aximm_w_to_c.bvalid,
    S_AXI_BREADY              => i_worker_aximm_c_to_w.bready,
    S_AXI_ARID                => std_logic_vector(i_worker_aximm_c_to_w.arid),
    S_AXI_ARADDR              => std_logic_vector(i_worker_aximm_c_to_w.araddr),
    S_AXI_ARLEN               => std_logic_vector(i_worker_aximm_c_to_w.arlen),
    S_AXI_ARSIZE              => std_logic_vector(i_worker_aximm_c_to_w.arsize),
    S_AXI_ARBURST             => open,
    S_AXI_ARLOCK              => open,
    S_AXI_ARCACHE             => open,
    S_AXI_ARPROT              => i_worker_aximm_c_to_w.arprot,
    S_AXI_ARQOS               => open,
    S_AXI_ARVALID             => i_worker_aximm_c_to_w.arvalid,
    S_AXI_ARREADY             => temp_worker_aximm_w_to_c.arready,
    unsigned(S_AXI_RID)       => open,
    S_AXI_RDATA               => temp_worker_aximm_w_to_c.rdata,
    S_AXI_RRESP               => temp_worker_aximm_w_to_c.rresp,
    S_AXI_RLAST               => open,
    S_AXI_RVALID              => temp_worker_aximm_w_to_c.rvalid,
    S_AXI_RREADY              => i_worker_aximm_c_to_w.rready,
    M_AXI_ACLK                => i_ctrl_clk,
    M_AXI_ARESETN             => areset_ctrl_n,
    unsigned(M_AXI_AWID)      => open,
    unsigned(M_AXI_AWADDR)    => temp_ctrl_aximm_c_to_w.awaddr,
    unsigned(M_AXI_AWLEN)     => open,
    unsigned(M_AXI_AWSIZE)    => open,
    M_AXI_AWBURST             => open,
    M_AXI_AWLOCK              => open,
    M_AXI_AWCACHE             => open,
    M_AXI_AWPROT              => temp_ctrl_aximm_c_to_w.awprot,
    M_AXI_AWQOS               => open,
    M_AXI_AWVALID             => temp_ctrl_aximm_c_to_w.awvalid,
    M_AXI_AWREADY             => i_ctrl_aximm_w_to_c.awready,
    M_AXI_WDATA               => temp_ctrl_aximm_c_to_w.wdata,
    M_AXI_WSTRB               => temp_ctrl_aximm_c_to_w.wstrb,
    M_AXI_WLAST               => open,
    M_AXI_WVALID              => temp_ctrl_aximm_c_to_w.wvalid,
    M_AXI_WREADY              => i_ctrl_aximm_w_to_c.wready,
    M_AXI_BID                 => std_logic_vector(i_ctrl_aximm_w_to_c.bid),
    M_AXI_BRESP               => i_ctrl_aximm_w_to_c.bresp,
    M_AXI_BVALID              => i_ctrl_aximm_w_to_c.bvalid,
    M_AXI_BREADY              => temp_ctrl_aximm_c_to_w.bready,
    unsigned(M_AXI_ARID)      => open,
    unsigned(M_AXI_ARADDR)    => temp_ctrl_aximm_c_to_w.araddr,
    unsigned(M_AXI_ARLEN)     => open,
    unsigned(M_AXI_ARSIZE)    => open,
    M_AXI_ARBURST             => open,
    M_AXI_ARLOCK              => open,
    M_AXI_ARCACHE             => open,
    M_AXI_ARPROT              => temp_ctrl_aximm_c_to_w.arprot,
    M_AXI_ARQOS               => open,
    M_AXI_ARVALID             => temp_ctrl_aximm_c_to_w.arvalid,
    M_AXI_ARREADY             => i_ctrl_aximm_w_to_c.arready,
    M_AXI_RID                 => std_logic_vector(i_ctrl_aximm_w_to_c.rid),
    M_AXI_RDATA               => i_ctrl_aximm_w_to_c.rdata,
    M_AXI_RRESP               => i_ctrl_aximm_w_to_c.rresp,
    M_AXI_RLAST               => open,
    M_AXI_RVALID              => i_ctrl_aximm_w_to_c.rvalid,
    M_AXI_RREADY              => temp_ctrl_aximm_c_to_w.rready
  );


end architecture axilmm_cc_1_0_arch;