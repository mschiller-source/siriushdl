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
library wb2axip;

entity aximm_cc_1_0 is
  generic(
    g_ports_to_use                  : natural := 0 --0=both, 1=write port only, 2=read port only
  );
  port(


    
    -- Worker (from controller)
    i_worker_clk                    : in  std_logic;
    i_worker_reset                  : in  std_logic;
    i_worker_aximm_c_to_w           : in t_axi_mm_full_c_to_w;
    o_worker_aximm_w_to_c           : out t_axi_mm_full_w_to_c;
    -- Controller (to workers)
    i_ctrl_clk                      : in  std_logic;
    o_ctrl_reset                    : out  std_logic;
    o_ctrl_aximm_c_to_w             : out t_axi_mm_full_c_to_w;
    i_ctrl_aximm_w_to_c             : in t_axi_mm_full_w_to_c
  );
end entity aximm_cc_1_0;

architecture aximm_cc_1_0_arch of aximm_cc_1_0 is
signal areset_worker_n          : std_logic;
signal areset_ctrl_n            : std_logic;

constant c_axiid_width          : integer := i_worker_aximm_c_to_w.arid'length;
constant c_axidata_width        : integer := i_worker_aximm_c_to_w.wdata'length;
constant c_axiaddr_width        : integer := i_worker_aximm_c_to_w.araddr'length;
constant c_axistrb_width        : integer := integer(ceil(real(c_axidata_width)/8.0));

signal temp_ctrl_aximm_c_to_w   : t_axi_mm_full_c_to_w(awaddr(c_axiaddr_width-1 downto 0),awid(c_axiid_width-1 downto 0),wdata(c_axidata_width-1 downto 0),wstrb(c_axistrb_width-1 downto 0),araddr(c_axiaddr_width-1 downto 0),arid(c_axiid_width-1 downto 0));
signal temp_worker_aximm_w_to_c : t_axi_mm_full_w_to_c(bid(c_axiid_width-1 downto 0),rdata(c_axidata_width-1 downto 0),rid(c_axiid_width-1 downto 0));

function f_opt_write_only(N : natural) return integer is
begin
  if N=1 then
    return 1;
  else
    return 0;
  end if;
end function;
function f_opt_read_only(N : natural) return integer is
begin
  if N=2 then
    return 1;
  else
    return 0;
  end if;
end function;

constant c_opt_write_only : integer := f_opt_write_only(g_ports_to_use);
constant c_opt_read_only  : integer := f_opt_read_only(g_ports_to_use);
signal temp_s_axi_bid     : std_logic_vector(c_axiid_width-1 downto 0);
signal temp_m_axi_awid    : std_logic_vector(c_axiid_width-1 downto 0);
signal temp_s_axi_rid     : std_logic_vector(c_axiid_width-1 downto 0);
signal temp_m_axi_awaddr  : std_logic_vector(c_axiaddr_width-1 downto 0);
signal temp_m_axi_awlen   : std_logic_vector(7 downto 0);
signal temp_m_axi_awsize  : std_logic_vector(2 downto 0);
signal temp_m_axi_arid    : std_logic_vector(c_axiid_width-1 downto 0);
signal temp_m_axi_araddr  : std_logic_vector(c_axiaddr_width-1 downto 0);
signal temp_m_axi_arlen   : std_logic_vector(7 downto 0);
signal temp_m_axi_arsize  : std_logic_vector(2 downto 0);

component axixclk
	generic(
		C_S_AXI_ID_WIDTH   : integer;
		C_S_AXI_DATA_WIDTH : integer;
		C_S_AXI_ADDR_WIDTH : integer;
		OPT_WRITE_ONLY     : integer;
		OPT_READ_ONLY      : integer;
		XCLOCK_FFS         : integer;
		LGFIFO             : integer
	);
	port(
		S_AXI_ACLK    : in  std_logic;
		S_AXI_ARESETN : in  std_logic;
		S_AXI_AWID    : in  std_logic_vector(C_S_AXI_ID_WIDTH-1 downto 0);
		S_AXI_AWADDR  : in  std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
		S_AXI_AWLEN   : in  std_logic_vector(7 downto 0);
		S_AXI_AWSIZE  : in  std_logic_vector(2 downto 0);
		S_AXI_AWBURST : in  std_logic_vector(1 downto 0);
		S_AXI_AWLOCK  : in  std_logic;
		S_AXI_AWCACHE : in  std_logic_vector(3 downto 0);
		S_AXI_AWPROT  : in  std_logic_vector(2 downto 0);
		S_AXI_AWQOS   : in  std_logic_vector(3 downto 0);
		S_AXI_AWVALID : in  std_logic;
		S_AXI_AWREADY : out std_logic;
		S_AXI_WDATA   : in  std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
		S_AXI_WSTRB   : in  std_logic_vector((C_S_AXI_DATA_WIDTH/8)-1 downto 0);
		S_AXI_WLAST   : in  std_logic;
		S_AXI_WVALID  : in  std_logic;
		S_AXI_WREADY  : out std_logic;
		S_AXI_BID     : out std_logic_vector(C_S_AXI_ID_WIDTH-1 downto 0);
		S_AXI_BRESP   : out std_logic_vector(1 downto 0);
		S_AXI_BVALID  : out std_logic;
		S_AXI_BREADY  : in  std_logic;
		S_AXI_ARID    : in  std_logic_vector(C_S_AXI_ID_WIDTH-1 downto 0);
		S_AXI_ARADDR  : in  std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
		S_AXI_ARLEN   : in  std_logic_vector(7 downto 0);
		S_AXI_ARSIZE  : in  std_logic_vector(2 downto 0);
		S_AXI_ARBURST : in  std_logic_vector(1 downto 0);
		S_AXI_ARLOCK  : in  std_logic;
		S_AXI_ARCACHE : in  std_logic_vector(3 downto 0);
		S_AXI_ARPROT  : in  std_logic_vector(2 downto 0);
		S_AXI_ARQOS   : in  std_logic_vector(3 downto 0);
		S_AXI_ARVALID : in  std_logic;
		S_AXI_ARREADY : out std_logic;
		S_AXI_RID     : out std_logic_vector(C_S_AXI_ID_WIDTH-1 downto 0);
		S_AXI_RDATA   : out std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
		S_AXI_RRESP   : out std_logic_vector(1 downto 0);
		S_AXI_RLAST   : out std_logic;
		S_AXI_RVALID  : out std_logic;
		S_AXI_RREADY  : in  std_logic;
		M_AXI_ACLK    : in  std_logic;
		M_AXI_ARESETN : out std_logic;
		M_AXI_AWID    : out std_logic_vector(C_S_AXI_ID_WIDTH-1 downto 0);
		M_AXI_AWADDR  : out std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
		M_AXI_AWLEN   : out std_logic_vector(7 downto 0);
		M_AXI_AWSIZE  : out std_logic_vector(2 downto 0);
		M_AXI_AWBURST : out std_logic_vector(1 downto 0);
		M_AXI_AWLOCK  : out std_logic;
		M_AXI_AWCACHE : out std_logic_vector(3 downto 0);
		M_AXI_AWPROT  : out std_logic_vector(2 downto 0);
		M_AXI_AWQOS   : out std_logic_vector(3 downto 0);
		M_AXI_AWVALID : out std_logic;
		M_AXI_AWREADY : in  std_logic;
		M_AXI_WDATA   : out std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
		M_AXI_WSTRB   : out std_logic_vector((C_S_AXI_DATA_WIDTH/8)-1 downto 0);
		M_AXI_WLAST   : out std_logic;
		M_AXI_WVALID  : out std_logic;
		M_AXI_WREADY  : in  std_logic;
		M_AXI_BID     : in  std_logic_vector(C_S_AXI_ID_WIDTH-1 downto 0);
		M_AXI_BRESP   : in  std_logic_vector(1 downto 0);
		M_AXI_BVALID  : in  std_logic;
		M_AXI_BREADY  : out std_logic;
		M_AXI_ARID    : out std_logic_vector(C_S_AXI_ID_WIDTH-1 downto 0);
		M_AXI_ARADDR  : out std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
		M_AXI_ARLEN   : out std_logic_vector(7 downto 0);
		M_AXI_ARSIZE  : out std_logic_vector(2 downto 0);
		M_AXI_ARBURST : out std_logic_vector(1 downto 0);
		M_AXI_ARLOCK  : out std_logic;
		M_AXI_ARCACHE : out std_logic_vector(3 downto 0);
		M_AXI_ARPROT  : out std_logic_vector(2 downto 0);
		M_AXI_ARQOS   : out std_logic_vector(3 downto 0);
		M_AXI_ARVALID : out std_logic;
		M_AXI_ARREADY : in  std_logic;
		M_AXI_RID     : in  std_logic_vector(C_S_AXI_ID_WIDTH-1 downto 0);
		M_AXI_RDATA   : in  std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
		M_AXI_RRESP   : in  std_logic_vector(1 downto 0);
		M_AXI_RLAST   : in  std_logic;
		M_AXI_RVALID  : in  std_logic;
		M_AXI_RREADY  : out std_logic
	);
end component axixclk;

begin

rst_gen_wproc : process(i_worker_clk)
begin
  if rising_edge(i_worker_clk) then
    areset_worker_n  <= not(i_worker_reset);
  end if;
end process rst_gen_wproc;

rst_gen_cproc : process (i_ctrl_clk)
begin
  if rising_edge(i_ctrl_clk) then
    o_ctrl_reset <= not(areset_ctrl_n);
  end if;
end process rst_gen_cproc;


o_worker_aximm_w_to_c <= temp_worker_aximm_w_to_c;
o_ctrl_aximm_c_to_w   <= temp_ctrl_aximm_c_to_w;


temp_worker_aximm_w_to_c.bid    <= unsigned(temp_s_axi_bid);
temp_ctrl_aximm_c_to_w.awid     <= unsigned(temp_m_axi_awid);
temp_worker_aximm_w_to_c.rid    <= unsigned(temp_s_axi_rid);
temp_ctrl_aximm_c_to_w.awaddr   <= unsigned(temp_m_axi_awaddr);
temp_ctrl_aximm_c_to_w.awlen    <= unsigned(temp_m_axi_awlen);
temp_ctrl_aximm_c_to_w.awsize   <= unsigned(temp_m_axi_awsize);
temp_ctrl_aximm_c_to_w.arid     <= unsigned(temp_m_axi_arid);
temp_ctrl_aximm_c_to_w.araddr   <= unsigned(temp_m_axi_araddr);
temp_ctrl_aximm_c_to_w.arlen    <= unsigned(temp_m_axi_arlen);
temp_ctrl_aximm_c_to_w.arsize   <= unsigned(temp_m_axi_arsize);

axixclk_inst : component axixclk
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
    S_AXI_AWID                => std_logic_vector(i_worker_aximm_c_to_w.awid),
    S_AXI_AWADDR              => std_logic_vector(i_worker_aximm_c_to_w.awaddr),
    S_AXI_AWLEN               => std_logic_vector(i_worker_aximm_c_to_w.awlen),
    S_AXI_AWSIZE              => std_logic_vector(i_worker_aximm_c_to_w.awsize),
    S_AXI_AWBURST             => i_worker_aximm_c_to_w.awburst,
    S_AXI_AWLOCK              => i_worker_aximm_c_to_w.awlock,
    S_AXI_AWCACHE             => i_worker_aximm_c_to_w.awcache,
    S_AXI_AWPROT              => i_worker_aximm_c_to_w.awprot,
    S_AXI_AWQOS               => i_worker_aximm_c_to_w.awqos,
    S_AXI_AWVALID             => i_worker_aximm_c_to_w.awvalid,
    S_AXI_AWREADY             => temp_worker_aximm_w_to_c.awready,
    S_AXI_WDATA               => i_worker_aximm_c_to_w.wdata,
    S_AXI_WSTRB               => i_worker_aximm_c_to_w.wstrb,
    S_AXI_WLAST               => i_worker_aximm_c_to_w.wlast,
    S_AXI_WVALID              => i_worker_aximm_c_to_w.wvalid,
    S_AXI_WREADY              => temp_worker_aximm_w_to_c.wready,
    S_AXI_BID                 => temp_s_axi_bid,
    S_AXI_BRESP               => temp_worker_aximm_w_to_c.bresp,
    S_AXI_BVALID              => temp_worker_aximm_w_to_c.bvalid,
    S_AXI_BREADY              => i_worker_aximm_c_to_w.bready,
    S_AXI_ARID                => std_logic_vector(i_worker_aximm_c_to_w.arid),
    S_AXI_ARADDR              => std_logic_vector(i_worker_aximm_c_to_w.araddr),
    S_AXI_ARLEN               => std_logic_vector(i_worker_aximm_c_to_w.arlen),
    S_AXI_ARSIZE              => std_logic_vector(i_worker_aximm_c_to_w.arsize),
    S_AXI_ARBURST             => i_worker_aximm_c_to_w.arburst,
    S_AXI_ARLOCK              => i_worker_aximm_c_to_w.arlock,
    S_AXI_ARCACHE             => i_worker_aximm_c_to_w.arcache,
    S_AXI_ARPROT              => i_worker_aximm_c_to_w.arprot,
    S_AXI_ARQOS               => i_worker_aximm_c_to_w.arqos,
    S_AXI_ARVALID             => i_worker_aximm_c_to_w.arvalid,
    S_AXI_ARREADY             => temp_worker_aximm_w_to_c.arready,
    S_AXI_RID                 => temp_s_axi_rid,
    S_AXI_RDATA               => temp_worker_aximm_w_to_c.rdata,
    S_AXI_RRESP               => temp_worker_aximm_w_to_c.rresp,
    S_AXI_RLAST               => temp_worker_aximm_w_to_c.rlast,
    S_AXI_RVALID              => temp_worker_aximm_w_to_c.rvalid,
    S_AXI_RREADY              => i_worker_aximm_c_to_w.rready,
    M_AXI_ACLK                => i_ctrl_clk,
    M_AXI_ARESETN             => areset_ctrl_n,
    M_AXI_AWID                => temp_m_axi_awid,
    M_AXI_AWADDR              => temp_m_axi_awaddr,
    M_AXI_AWLEN               => temp_m_axi_awlen,
    M_AXI_AWSIZE              => temp_m_axi_awsize,
    M_AXI_AWBURST             => temp_ctrl_aximm_c_to_w.awburst,
    M_AXI_AWLOCK              => temp_ctrl_aximm_c_to_w.awlock,
    M_AXI_AWCACHE             => temp_ctrl_aximm_c_to_w.awcache,
    M_AXI_AWPROT              => temp_ctrl_aximm_c_to_w.awprot,
    M_AXI_AWQOS               => temp_ctrl_aximm_c_to_w.awqos,
    M_AXI_AWVALID             => temp_ctrl_aximm_c_to_w.awvalid,
    M_AXI_AWREADY             => i_ctrl_aximm_w_to_c.awready,
    M_AXI_WDATA               => temp_ctrl_aximm_c_to_w.wdata,
    M_AXI_WSTRB               => temp_ctrl_aximm_c_to_w.wstrb,
    M_AXI_WLAST               => temp_ctrl_aximm_c_to_w.wlast,
    M_AXI_WVALID              => temp_ctrl_aximm_c_to_w.wvalid,
    M_AXI_WREADY              => i_ctrl_aximm_w_to_c.wready,
    M_AXI_BID                 => std_logic_vector(i_ctrl_aximm_w_to_c.bid),
    M_AXI_BRESP               => i_ctrl_aximm_w_to_c.bresp,
    M_AXI_BVALID              => i_ctrl_aximm_w_to_c.bvalid,
    M_AXI_BREADY              => temp_ctrl_aximm_c_to_w.bready,
    M_AXI_ARID                => temp_m_axi_arid,
    M_AXI_ARADDR              => temp_m_axi_araddr,
    M_AXI_ARLEN               => temp_m_axi_arlen,
    M_AXI_ARSIZE              => temp_m_axi_arsize,
    M_AXI_ARBURST             => temp_ctrl_aximm_c_to_w.arburst,
    M_AXI_ARLOCK              => temp_ctrl_aximm_c_to_w.arlock,
    M_AXI_ARCACHE             => temp_ctrl_aximm_c_to_w.arcache,
    M_AXI_ARPROT              => temp_ctrl_aximm_c_to_w.arprot,
    M_AXI_ARQOS               => temp_ctrl_aximm_c_to_w.arqos,
    M_AXI_ARVALID             => temp_ctrl_aximm_c_to_w.arvalid,
    M_AXI_ARREADY             => i_ctrl_aximm_w_to_c.arready,
    M_AXI_RID                 => std_logic_vector(i_ctrl_aximm_w_to_c.rid),
    M_AXI_RDATA               => i_ctrl_aximm_w_to_c.rdata,
    M_AXI_RRESP               => i_ctrl_aximm_w_to_c.rresp,
    M_AXI_RLAST               => i_ctrl_aximm_w_to_c.rlast,
    M_AXI_RVALID              => i_ctrl_aximm_w_to_c.rvalid,
    M_AXI_RREADY              => temp_ctrl_aximm_c_to_w.rready
  );


end architecture aximm_cc_1_0_arch;