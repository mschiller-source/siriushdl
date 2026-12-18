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
library verilog_axi;

library wb2axip;

entity aximm_adapter_1_0 is
  generic(
    g_data_width_out                : natural := 64  
  );
  port(


    
    -- Worker (from controller)
    i_clk                           : in  std_logic;
    i_reset                         : in  std_logic;
    i_worker_aximm_c_to_w           : in t_axi_mm_full_c_to_w;
    o_worker_aximm_w_to_c           : out t_axi_mm_full_w_to_c;
    -- Controller (to workers)

    o_ctrl_aximm_c_to_w             : out t_axi_mm_full_c_to_w;
    i_ctrl_aximm_w_to_c             : in t_axi_mm_full_w_to_c
  );
end entity aximm_adapter_1_0;

architecture aximm_adapter_1_0_arch of aximm_adapter_1_0 is
constant c_data_width_in    : integer := i_worker_aximm_c_to_w.wdata'length;
constant c_strb_length_in   : integer := integer(ceil(real(c_data_width_in)/8.0));
constant c_strb_length_out  : integer := integer(ceil(real(g_data_width_out)/8.0));
constant c_address_bits_to_zero : integer := f_log2_ceil(c_strb_length_out);
constant c_axiaddr_width    : integer := i_worker_aximm_c_to_w.awaddr'length;
constant c_axiid_width      : integer := i_worker_aximm_c_to_w.arid'length;

signal ctrl_aximm_c_to_w    : t_axi_mm_full_c_to_w(awaddr(c_axiaddr_width-1 downto 0), awid(c_axiid_width-1 downto 0), wdata(g_data_width_out-1 downto 0), wstrb(c_strb_length_out-1 downto 0), araddr(c_axiaddr_width-1 downto 0), arid(c_axiid_width-1 downto 0));
signal ctrl_aximm_w_to_c    : t_axi_mm_full_w_to_c(bid(c_axiid_width-1 downto 0),rdata(g_data_width_out-1 downto 0),rid(c_axiid_width-1 downto 0));


signal temp_s_axi_bid       : std_logic_vector(c_axiid_width-1 downto 0);
signal temp_s_axi_rid       : std_logic_vector(c_axiid_width-1 downto 0);
signal temp_m_axi_awid      : std_logic_vector(c_axiid_width-1 downto 0);
signal temp_m_axi_awaddr    : std_logic_vector(c_axiaddr_width-1 downto 0);
signal temp_m_axi_awlen     : std_logic_vector(7 downto 0);
signal temp_m_axi_awsize    : std_logic_vector(2 downto 0);
signal temp_m_axi_araddr    : std_logic_vector(c_axiaddr_width-1 downto 0);
signal temp_m_axi_arlen     : std_logic_vector(7 downto 0);
signal temp_m_axi_arsize    : std_logic_vector(2 downto 0);

signal nc_s_axi_buser       : std_logic_vector(0 downto 0); -- @suppress "Signal nc_s_axi_buser is never read"
signal nc_s_axi_ruser       : std_logic_vector(0 downto 0); -- @suppress "Signal nc_s_axi_ruser is never read"
signal nc_m_axi_awregion    : std_logic_vector(3 downto 0); -- @suppress "Signal nc_m_axi_awregion is never read"
signal nc_m_axi_awuser      : std_logic_vector(0 downto 0); -- @suppress "Signal nc_m_axi_awuser is never read"
signal nc_m_axi_wuser       : std_logic_vector(0 downto 0); -- @suppress "Signal nc_m_axi_wuser is never read"
signal nc_m_axi_arregion    : std_logic_vector(3 downto 0); -- @suppress "Signal nc_m_axi_arregion is never read"
signal nc_m_axi_aruser      : std_logic_vector(0 downto 0); -- @suppress "Signal nc_m_axi_aruser is never read"

component axi_adapter
	generic(
		ADDR_WIDTH           : integer;
		S_DATA_WIDTH         : integer;
		S_STRB_WIDTH         : integer;
		M_DATA_WIDTH         : integer;
		M_STRB_WIDTH         : integer;
		ID_WIDTH             : integer;
		AWUSER_ENABLE        : integer;
		AWUSER_WIDTH         : integer;
		WUSER_ENABLE         : integer;
		WUSER_WIDTH          : integer;
		BUSER_ENABLE         : integer;
		BUSER_WIDTH          : integer;
		ARUSER_ENABLE        : integer;
		ARUSER_WIDTH         : integer;
		RUSER_ENABLE         : integer;
		RUSER_WIDTH          : integer;
		CONVERT_BURST        : integer;
		CONVERT_NARROW_BURST : integer;
		FORWARD_ID           : integer
	);
	port(
		clk            : in  std_logic;
		rst            : in  std_logic;
		s_axi_awid     : in  std_logic_vector(ID_WIDTH-1 downto 0);
		s_axi_awaddr   : in  std_logic_vector(ADDR_WIDTH-1 downto 0);
		s_axi_awlen    : in  std_logic_vector(7 downto 0);
		s_axi_awsize   : in  std_logic_vector(2 downto 0);
		s_axi_awburst  : in  std_logic_vector(1 downto 0);
		s_axi_awlock   : in  std_logic;
		s_axi_awcache  : in  std_logic_vector;
		s_axi_awprot   : in  std_logic_vector;
		s_axi_awqos    : in  std_logic_vector;
		s_axi_awregion : in  std_logic_vector;
		s_axi_awuser   : in  std_logic_vector;
		s_axi_awvalid  : in  std_logic;
		s_axi_awready  : out std_logic;
		s_axi_wdata    : in  std_logic_vector(S_DATA_WIDTH-1 downto 0);
		s_axi_wstrb    : in  std_logic_vector;
		s_axi_wlast    : in  std_logic;
		s_axi_wuser    : in  std_logic_vector;
		s_axi_wvalid   : in  std_logic;
		s_axi_wready   : out std_logic;
		s_axi_bid      : out std_logic_vector(ID_WIDTH-1 downto 0);
		s_axi_bresp    : out std_logic_vector;
		s_axi_buser    : out std_logic_vector;
		s_axi_bvalid   : out std_logic;
		s_axi_bready   : in  std_logic;
		s_axi_arid     : in  std_logic_vector(ID_WIDTH-1 downto 0);
		s_axi_araddr   : in  std_logic_vector(ADDR_WIDTH-1 downto 0);
		s_axi_arlen    : in  std_logic_vector(7 downto 0);
		s_axi_arsize   : in  std_logic_vector(2 downto 0);
		s_axi_arburst  : in  std_logic_vector;
		s_axi_arlock   : in  std_logic;
		s_axi_arcache  : in  std_logic_vector;
		s_axi_arprot   : in  std_logic_vector;
		s_axi_arqos    : in  std_logic_vector;
		s_axi_arregion : in  std_logic_vector;
		s_axi_aruser   : in  std_logic_vector;
		s_axi_arvalid  : in  std_logic;
		s_axi_arready  : out std_logic;
		s_axi_rid      : out std_logic_vector(ID_WIDTH-1 downto 0);
		s_axi_rdata    : out std_logic_vector(S_DATA_WIDTH-1 downto 0);
		s_axi_rresp    : out std_logic_vector;
		s_axi_rlast    : out std_logic;
		s_axi_ruser    : out std_logic_vector;
		s_axi_rvalid   : out std_logic;
		s_axi_rready   : in  std_logic;
		m_axi_awid     : out std_logic_vector(ID_WIDTH-1 downto 0);
		m_axi_awaddr   : out std_logic_vector(ADDR_WIDTH-1 downto 0);
		m_axi_awlen    : out std_logic_vector(7 downto 0);
		m_axi_awsize   : out std_logic_vector(2 downto 0);
		m_axi_awburst  : out std_logic_vector;
		m_axi_awlock   : out std_logic;
		m_axi_awcache  : out std_logic_vector;
		m_axi_awprot   : out std_logic_vector;
		m_axi_awqos    : out std_logic_vector;
		m_axi_awregion : out std_logic_vector;
		m_axi_awuser   : out std_logic_vector;
		m_axi_awvalid  : out std_logic;
		m_axi_awready  : in  std_logic;
		m_axi_wdata    : out std_logic_vector(M_DATA_WIDTH-1 downto 0);
		m_axi_wstrb    : out std_logic_vector;
		m_axi_wlast    : out std_logic;
		m_axi_wuser    : out std_logic_vector;
		m_axi_wvalid   : out std_logic;
		m_axi_wready   : in  std_logic;
		m_axi_bid      : in  std_logic_vector(ID_WIDTH-1 downto 0);
		m_axi_bresp    : in  std_logic_vector;
		m_axi_buser    : in  std_logic_vector;
		m_axi_bvalid   : in  std_logic;
		m_axi_bready   : out std_logic;
		m_axi_arid     : out std_logic_vector(ID_WIDTH-1 downto 0);
		m_axi_araddr   : out std_logic_vector(ADDR_WIDTH-1 downto 0);
		m_axi_arlen    : out std_logic_vector(7 downto 0);
		m_axi_arsize   : out std_logic_vector(2 downto 0);
		m_axi_arburst  : out std_logic_vector;
		m_axi_arlock   : out std_logic;
		m_axi_arcache  : out std_logic_vector;
		m_axi_arprot   : out std_logic_vector;
		m_axi_arqos    : out std_logic_vector;
		m_axi_arregion : out std_logic_vector;
		m_axi_aruser   : out std_logic_vector;
		m_axi_arvalid  : out std_logic;
		m_axi_arready  : in  std_logic;
		m_axi_rid      : in  std_logic_vector(ID_WIDTH-1 downto 0);
		m_axi_rdata    : in  std_logic_vector(M_DATA_WIDTH-1 downto 0);
		m_axi_rresp    : in  std_logic_vector;
		m_axi_rlast    : in  std_logic;
		m_axi_ruser    : in  std_logic_vector;
		m_axi_rvalid   : in  std_logic;
		m_axi_rready   : out std_logic
	);
end component axi_adapter;
begin
o_ctrl_aximm_c_to_w <= ctrl_aximm_c_to_w;
ctrl_aximm_w_to_c   <= i_ctrl_aximm_w_to_c;


o_worker_aximm_w_to_c.bid <= unsigned(temp_s_axi_bid);
o_worker_aximm_w_to_c.rid <= unsigned(temp_s_axi_rid);
ctrl_aximm_c_to_w.awid    <= unsigned(temp_m_axi_awid);

ctrl_aximm_c_to_w.awaddr(c_axiaddr_width-1 downto c_address_bits_to_zero)  <= unsigned(temp_m_axi_awaddr(c_axiaddr_width-1 downto c_address_bits_to_zero));
-- The low address bits are only cleared for bursts as wide as the output bus. A narrower
-- burst needs them to say which byte lanes it uses.
ctrl_aximm_c_to_w.awaddr(c_address_bits_to_zero-1 downto 0) <= (others => '0') when unsigned(temp_m_axi_awsize) >= c_address_bits_to_zero
                                                               else unsigned(temp_m_axi_awaddr(c_address_bits_to_zero-1 downto 0));
ctrl_aximm_c_to_w.awlen   <= unsigned(temp_m_axi_awlen);
ctrl_aximm_c_to_w.awsize  <= unsigned(temp_m_axi_awsize);
ctrl_aximm_c_to_w.araddr(c_axiaddr_width-1 downto c_address_bits_to_zero)  <= unsigned(temp_m_axi_araddr(c_axiaddr_width-1 downto c_address_bits_to_zero));
ctrl_aximm_c_to_w.araddr (c_address_bits_to_zero-1 downto 0) <= (others => '0') when unsigned(temp_m_axi_arsize) >= c_address_bits_to_zero
                                                               else unsigned(temp_m_axi_araddr(c_address_bits_to_zero-1 downto 0));
ctrl_aximm_c_to_w.arlen   <= unsigned(temp_m_axi_arlen);
ctrl_aximm_c_to_w.arsize  <= unsigned(temp_m_axi_arsize);

width_adapter_inst : component axi_adapter
  generic map(
    ADDR_WIDTH           => c_axiaddr_width,
    S_DATA_WIDTH         => c_data_width_in,
    S_STRB_WIDTH         => c_strb_length_in,
    M_DATA_WIDTH         => g_data_width_out,
    M_STRB_WIDTH         => c_strb_length_out,
    ID_WIDTH             => c_axiid_width,
    AWUSER_ENABLE        => 0,
    AWUSER_WIDTH         => 1,
    WUSER_ENABLE         => 0,
    WUSER_WIDTH          => 1,
    BUSER_ENABLE         => 0,
    BUSER_WIDTH          => 1,
    ARUSER_ENABLE        => 0,
    ARUSER_WIDTH         => 1,
    RUSER_ENABLE         => 0,
    RUSER_WIDTH          => 1,
    CONVERT_BURST        => 1,
    CONVERT_NARROW_BURST => 0,
    FORWARD_ID           => 1
  )
  port map(
    clk                       => i_clk,
    rst                       => i_reset,
    s_axi_awid                => std_logic_vector(i_worker_aximm_c_to_w.awid),
    s_axi_awaddr              => std_logic_vector(i_worker_aximm_c_to_w.awaddr),
    s_axi_awlen               => std_logic_vector(i_worker_aximm_c_to_w.awlen),
    s_axi_awsize              => std_logic_vector(i_worker_aximm_c_to_w.awsize),
    s_axi_awburst             => i_worker_aximm_c_to_w.awburst,
    s_axi_awlock              => i_worker_aximm_c_to_w.awlock,
    s_axi_awcache             => i_worker_aximm_c_to_w.awcache,
    s_axi_awprot              => i_worker_aximm_c_to_w.awprot,
    s_axi_awqos               => i_worker_aximm_c_to_w.awqos,
    s_axi_awregion            => "0000",
    s_axi_awuser              => "0",
    s_axi_awvalid             => i_worker_aximm_c_to_w.awvalid,
    s_axi_awready             => o_worker_aximm_w_to_c.awready,
    s_axi_wdata               => i_worker_aximm_c_to_w.wdata,
    s_axi_wstrb               => i_worker_aximm_c_to_w.wstrb,
    s_axi_wlast               => i_worker_aximm_c_to_w.wlast,
    s_axi_wuser               => "0",
    s_axi_wvalid              => i_worker_aximm_c_to_w.wvalid,
    s_axi_wready              => o_worker_aximm_w_to_c.wready,
    s_axi_bid                 => temp_s_axi_bid,
    s_axi_bresp               => o_worker_aximm_w_to_c.bresp,
    s_axi_buser               => nc_s_axi_buser,
    s_axi_bvalid              => o_worker_aximm_w_to_c.bvalid,
    s_axi_bready              => i_worker_aximm_c_to_w.bready,
    s_axi_arid                => std_logic_vector(i_worker_aximm_c_to_w.arid),
    s_axi_araddr              => std_logic_vector(i_worker_aximm_c_to_w.araddr),
    s_axi_arlen               => std_logic_vector(i_worker_aximm_c_to_w.arlen),
    s_axi_arsize              => std_logic_vector(i_worker_aximm_c_to_w.arsize),
    s_axi_arburst             => i_worker_aximm_c_to_w.arburst,
    s_axi_arlock              => i_worker_aximm_c_to_w.arlock,
    s_axi_arcache             => i_worker_aximm_c_to_w.arcache,
    s_axi_arprot              => i_worker_aximm_c_to_w.arprot,
    s_axi_arqos               => i_worker_aximm_c_to_w.arqos,
    s_axi_arregion            => "0000",
    s_axi_aruser              => "0",
    s_axi_arvalid             => i_worker_aximm_c_to_w.arvalid,
    s_axi_arready             => o_worker_aximm_w_to_c.arready,
    s_axi_rid                 => temp_s_axi_rid,
    s_axi_rdata               => o_worker_aximm_w_to_c.rdata,
    s_axi_rresp               => o_worker_aximm_w_to_c.rresp,
    s_axi_rlast               => o_worker_aximm_w_to_c.rlast,
    s_axi_ruser               => nc_s_axi_ruser,
    s_axi_rvalid              => o_worker_aximm_w_to_c.rvalid,
    s_axi_rready              => i_worker_aximm_c_to_w.rready,
    m_axi_awid                => temp_m_axi_awid,
    m_axi_awaddr              => temp_m_axi_awaddr,
    m_axi_awlen               => temp_m_axi_awlen,
    m_axi_awsize              => temp_m_axi_awsize,
    m_axi_awburst             => ctrl_aximm_c_to_w.awburst,
    m_axi_awlock              => ctrl_aximm_c_to_w.awlock,
    m_axi_awcache             => ctrl_aximm_c_to_w.awcache,
    m_axi_awprot              => ctrl_aximm_c_to_w.awprot,
    m_axi_awqos               => ctrl_aximm_c_to_w.awqos,
    m_axi_awregion            => nc_m_axi_awregion,
    m_axi_awuser              => nc_m_axi_awuser,
    m_axi_awvalid             => ctrl_aximm_c_to_w.awvalid,
    m_axi_awready             => ctrl_aximm_w_to_c.awready,
    m_axi_wdata               => ctrl_aximm_c_to_w.wdata,
    m_axi_wstrb               => ctrl_aximm_c_to_w.wstrb,
    m_axi_wlast               => ctrl_aximm_c_to_w.wlast,
    m_axi_wuser               => nc_m_axi_wuser,
    m_axi_wvalid              => ctrl_aximm_c_to_w.wvalid,
    m_axi_wready              => ctrl_aximm_w_to_c.wready,
    m_axi_bid                 => std_logic_vector(ctrl_aximm_w_to_c.bid),
    m_axi_bresp               => ctrl_aximm_w_to_c.bresp,
    m_axi_buser               => "0",
    m_axi_bvalid              => ctrl_aximm_w_to_c.bvalid,
    m_axi_bready              => ctrl_aximm_c_to_w.bready,
    unsigned(m_axi_arid)      => ctrl_aximm_c_to_w.arid,
    m_axi_araddr              => temp_m_axi_araddr,
    m_axi_arlen               => temp_m_axi_arlen,
    m_axi_arsize              => temp_m_axi_arsize,
    m_axi_arburst             => ctrl_aximm_c_to_w.arburst,
    m_axi_arlock              => ctrl_aximm_c_to_w.arlock,
    m_axi_arcache             => ctrl_aximm_c_to_w.arcache,
    m_axi_arprot              => ctrl_aximm_c_to_w.arprot,
    m_axi_arqos               => ctrl_aximm_c_to_w.arqos,
    m_axi_arregion            => nc_m_axi_arregion,
    m_axi_aruser              => nc_m_axi_aruser,
    m_axi_arvalid             => ctrl_aximm_c_to_w.arvalid,
    m_axi_arready             => ctrl_aximm_w_to_c.arready,
    m_axi_rid                 => std_logic_vector(ctrl_aximm_w_to_c.rid),
    m_axi_rdata               => ctrl_aximm_w_to_c.rdata,
    m_axi_rresp               => ctrl_aximm_w_to_c.rresp,
    m_axi_rlast               => ctrl_aximm_w_to_c.rlast,
    m_axi_ruser               => "0",
    m_axi_rvalid              => ctrl_aximm_w_to_c.rvalid,
    m_axi_rready              => ctrl_aximm_c_to_w.rready
  );


end architecture aximm_adapter_1_0_arch;