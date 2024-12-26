--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  axis_to_aximm_1_0
-- Created by: Matthew Schiller
-- Created on: June 20, 2024
-- Description: Wraps the wb2axip axis2mm.v file for easier VHDL use with structures etc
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

entity axis_to_aximm_1_0 is
  generic(
    g_axi_addr_width        : integer := 64;
    g_ddr_addr_width        : integer := 33;
    g_axi_id_width          : integer := 8;
    g_axi_id                : std_logic_vector := x"00";
    g_max_write_bytes_log2  : integer := 33
  );
  port(


    i_axil_clk              : in std_logic;
    i_axil_reset            : in std_logic;
    i_axil_c_to_w           : in t_axi_mm_lite32_c_to_w; -- assumes 4:0 address range.
    o_axil_w_to_c           : out t_axi_mm_lite32_w_to_c;



    i_axi_clk               : in  std_logic;
    i_axi_reset             : in  std_logic;

    i_axis_c_to_w           : in  t_axi_s_c_to_w;
    o_axis_w_to_c           : out t_axi_s_w_to_c;



    o_aximm_c_to_w          : out t_axi_mm_full_c_to_w;
    i_aximm_w_to_c          : in t_axi_mm_full_w_to_c;

    o_aximm_write_finished  : out std_logic
  );
end entity axis_to_aximm_1_0;

architecture axis_to_aximm_1_0_arch of axis_to_aximm_1_0 is
signal areset_n             : std_logic;
constant c_data_width       : integer := i_axis_c_to_w.tdata'length;
constant c_strb_length      : integer := integer(ceil(real(c_data_width)/8.0));
signal temp_axim_c_to_w     : t_axi_mm_full_c_to_w(awaddr(g_axi_addr_width-1 downto 0),awid(g_axi_id_width-1 downto 0),wdata(c_data_width-1 downto 0),wstrb(c_strb_length-1 downto 0),araddr(g_axi_addr_width-1 downto 0),arid(g_axi_id_width-1 downto 0));
signal axil_c_to_w          : t_axi_mm_lite32_c_to_w;
signal axil_w_to_c          : t_axi_mm_lite32_w_to_c;
signal temp_m_axi_awid      : std_logic_vector(g_axi_id_width-1 downto 0);
signal temp_m_axi_awaddr    : std_logic_vector(g_axi_addr_width-1 downto 0) := (others => '0');
signal temp_m_axi_awlen     : std_logic_vector(7 downto 0);
signal temp_m_axi_awsize    : std_logic_vector(2 downto 0);
signal nc_m_axi_wuser       : std_logic_vector(i_axis_c_to_w.tuser'length-1 downto 0); -- @suppress "signal nc_m_axi_wuser is never read"
component axis2mm
	generic(
		C_AXI_ADDR_WIDTH      : integer;
		C_AXI_DATA_WIDTH      : integer;
		C_AXI_ID_WIDTH        : integer;
		C_AXIS_TUSER_WIDTH    : integer;
		OPT_AXIS_SKIDBUFFER   : integer;
		OPT_AXIS_SKIDREGISTER : integer;
		OPT_TLAST_SYNC        : integer;
		OPT_TREADY_WHILE_IDLE : integer;
		ABORT_KEY             : integer;
		LGFIFO                : integer;
		LGLEN                 : integer;
		AXI_ID                : integer;
		OPT_LOWPOWER          : integer;
		OPT_CLKGATE           : integer;
		OPT_ASYNCMEM          : integer
	);
	port(
		S_AXI_ACLK     : in  std_logic;
		S_AXI_ARESETN  : in  std_logic;
		S_AXIS_TVALID  : in  std_logic;
		S_AXIS_TREADY  : out std_logic;
		S_AXIS_TDATA   : in  std_logic_vector(C_AXI_DATA_WIDTH-1 downto 0);
		S_AXIS_TLAST   : in  std_logic;
		S_AXIS_TUSER   : in  std_logic_vector(C_AXIS_TUSER_WIDTH-1 downto 0);
		S_AXIL_AWVALID : in  std_logic;
		S_AXIL_AWREADY : out std_logic;
		S_AXIL_AWADDR  : in  std_logic_vector(4 downto 0);
		S_AXIL_AWPROT  : in  std_logic_vector(2 downto 0);
		S_AXIL_WVALID  : in  std_logic;
		S_AXIL_WREADY  : out std_logic;
		S_AXIL_WDATA   : in  std_logic_vector(31 downto 0);
		S_AXIL_WSTRB   : in  std_logic_vector(3 downto 0);
		S_AXIL_BVALID  : out std_logic;
		S_AXIL_BREADY  : in  std_logic;
		S_AXIL_BRESP   : out std_logic_vector(1 downto 0);
		S_AXIL_ARVALID : in  std_logic;
		S_AXIL_ARREADY : out std_logic;
		S_AXIL_ARADDR  : in  std_logic_vector(4 downto 0);
		S_AXIL_ARPROT  : in  std_logic_vector(2 downto 0);
		S_AXIL_RVALID  : out std_logic;
		S_AXIL_RREADY  : in  std_logic;
		S_AXIL_RDATA   : out std_logic_vector(31 downto 0);
		S_AXIL_RRESP   : out std_logic_vector(1 downto 0);
		M_AXI_AWVALID  : out std_logic;
		M_AXI_AWREADY  : in  std_logic;
		M_AXI_AWID     : out std_logic_vector(C_AXI_ID_WIDTH-1 downto 0);
		M_AXI_AWADDR   : out std_logic_vector(C_AXI_ADDR_WIDTH-1 downto 0);
		M_AXI_AWLEN    : out std_logic_vector(7 downto 0);
		M_AXI_AWSIZE   : out std_logic_vector(2 downto 0);
		M_AXI_AWBURST  : out std_logic_vector(1 downto 0);
		M_AXI_AWLOCK   : out std_logic;
		M_AXI_AWCACHE  : out std_logic_vector(3 downto 0);
		M_AXI_AWPROT   : out std_logic_vector(2 downto 0);
		M_AXI_AWQOS    : out std_logic_vector(3 downto 0);
		M_AXI_WVALID   : out std_logic;
		M_AXI_WREADY   : in  std_logic;
		M_AXI_WDATA    : out std_logic_vector(C_AXI_DATA_WIDTH-1 downto 0);
		M_AXI_WSTRB    : out std_logic_vector((C_AXI_DATA_WIDTH/8)-1 downto 0);
		M_AXI_WLAST    : out std_logic;
		M_AXI_WUSER    : out std_logic_vector(C_AXIS_TUSER_WIDTH-1 downto 0);
		M_AXI_BVALID   : in  std_logic;
		M_AXI_BREADY   : out std_logic;
		M_AXI_BID      : in  std_logic_vector(C_AXI_ID_WIDTH-1 downto 0);
		M_AXI_BRESP    : in  std_logic_vector(1 downto 0);
		o_int          : out std_logic
	);
end component axis2mm;
begin

rst_gen_proc : process(i_axi_clk)
begin
  if rising_edge(i_axi_clk) then
    areset_n  <= not(i_axi_reset);
  end if;
end process rst_gen_proc;
o_aximm_c_to_w <= temp_axim_c_to_w;

-- be sure to tie off the arvalid
temp_axim_c_to_w.arvalid <= '0';

axil_cc : entity siriushdl.axilmm_cc_1_0
  generic map(
    g_ports_to_use        => 0
  )
  port map(
    i_worker_clk          => i_axil_clk,
    i_worker_reset        => i_axil_reset,
    i_worker_aximm_c_to_w => i_axil_c_to_w,
    o_worker_aximm_w_to_c => o_axil_w_to_c,
    i_ctrl_clk            => i_axi_clk,
    o_ctrl_reset          => open,
    o_ctrl_aximm_c_to_w   => axil_c_to_w,
    i_ctrl_aximm_w_to_c   => axil_w_to_c
  );

temp_axim_c_to_w.awid     <= unsigned(temp_m_axi_awid);
temp_axim_c_to_w.awaddr   <= unsigned(temp_m_axi_awaddr);
temp_axim_c_to_w.awlen    <= unsigned(temp_m_axi_awlen);
temp_axim_c_to_w.awsize   <= unsigned(temp_m_axi_awsize);

axis2mm_inst : component axis2mm
  generic map(
    C_AXI_ADDR_WIDTH                => g_ddr_addr_width,
    C_AXI_DATA_WIDTH                => c_data_width,
    C_AXI_ID_WIDTH                  => g_axi_id_width,
    C_AXIS_TUSER_WIDTH              => i_axis_c_to_w.tuser'length,
    OPT_AXIS_SKIDBUFFER             => 1,
    OPT_AXIS_SKIDREGISTER           => 1,
    OPT_TLAST_SYNC                  => 1,
    OPT_TREADY_WHILE_IDLE           => 1,
    ABORT_KEY                       => 38, -- 0x26
    LGFIFO                          => 9,
    LGLEN                           => g_max_write_bytes_log2,
    AXI_ID                          => to_integer(unsigned(g_axi_id)),
    OPT_LOWPOWER                    => 0,
    OPT_CLKGATE                     => 0,
    OPT_ASYNCMEM                    => 0
  )
  port map(
    S_AXI_ACLK                      => i_axi_clk,
    S_AXI_ARESETN                   => areset_n,
    S_AXIS_TVALID                   => i_axis_c_to_w.tvalid,
    S_AXIS_TREADY                   => o_axis_w_to_c.tready,
    S_AXIS_TDATA                    => i_axis_c_to_w.tdata,
    S_AXIS_TLAST                    => i_axis_c_to_w.tlast,
    S_AXIS_TUSER                    => i_axis_c_to_w.tuser,
    S_AXIL_AWVALID                  => axil_c_to_w.awvalid,
    S_AXIL_AWREADY                  => axil_w_to_c.awready,
    S_AXIL_AWADDR                   => std_logic_vector(axil_c_to_w.awaddr(4 downto 0)),
    S_AXIL_AWPROT                   => axil_c_to_w.awprot,
    S_AXIL_WVALID                   => axil_c_to_w.wvalid,
    S_AXIL_WREADY                   => axil_w_to_c.wready,
    S_AXIL_WDATA                    => axil_c_to_w.wdata,
    S_AXIL_WSTRB                    => axil_c_to_w.wstrb,
    S_AXIL_BVALID                   => axil_w_to_c.bvalid,
    S_AXIL_BREADY                   => axil_c_to_w.bready,
    S_AXIL_BRESP                    => axil_w_to_c.bresp,
    S_AXIL_ARVALID                  => axil_c_to_w.arvalid,
    S_AXIL_ARREADY                  => axil_w_to_c.arready,
    S_AXIL_ARADDR                   => std_logic_vector(axil_c_to_w.araddr(4 downto 0)),
    S_AXIL_ARPROT                   => axil_c_to_w.arprot,
    S_AXIL_RVALID                   => axil_w_to_c.rvalid,
    S_AXIL_RREADY                   => axil_c_to_w.rready,
    S_AXIL_RDATA                    => axil_w_to_c.rdata,
    S_AXIL_RRESP                    => axil_w_to_c.rresp,
    M_AXI_AWVALID                   => temp_axim_c_to_w.awvalid,
    M_AXI_AWREADY                   => i_aximm_w_to_c.awready,
    M_AXI_AWID                      => temp_m_axi_awid,
    M_AXI_AWADDR                    => temp_m_axi_awaddr(g_ddr_addr_width-1 downto 0),
    M_AXI_AWLEN                     => temp_m_axi_awlen,
    M_AXI_AWSIZE                    => temp_m_axi_awsize,
    M_AXI_AWBURST                   => temp_axim_c_to_w.awburst,
    M_AXI_AWLOCK                    => temp_axim_c_to_w.awlock,
    M_AXI_AWCACHE                   => temp_axim_c_to_w.awcache,
    M_AXI_AWPROT                    => temp_axim_c_to_w.awprot,
    M_AXI_AWQOS                     => temp_axim_c_to_w.awqos,
    M_AXI_WVALID                    => temp_axim_c_to_w.wvalid,
    M_AXI_WREADY                    => i_aximm_w_to_c.wready,
    M_AXI_WDATA                     => temp_axim_c_to_w.wdata,
    M_AXI_WSTRB                     => temp_axim_c_to_w.wstrb,
    M_AXI_WLAST                     => temp_axim_c_to_w.wlast,
    M_AXI_WUSER                     => nc_m_axi_wuser,
    M_AXI_BVALID                    => i_aximm_w_to_c.bvalid,
    M_AXI_BREADY                    => temp_axim_c_to_w.bready,
    M_AXI_BID                       => std_logic_vector(i_aximm_w_to_c.bid),
    M_AXI_BRESP                     => i_aximm_w_to_c.bresp,
    o_int                           => o_aximm_write_finished
  );

end architecture axis_to_aximm_1_0_arch;