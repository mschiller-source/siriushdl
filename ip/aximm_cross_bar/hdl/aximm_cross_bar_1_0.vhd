--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  aximm_cross_bar_1_0
-- Created by: Matthew Schiller
-- Created on: June 20, 2024
-- Description: Wraps the wb2axip axixbar.v file for easier VHDL use with structures etc, also uses the wrapped axixclk to do clock transitions.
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

entity aximm_cross_bar_1_0 is
  generic(
    g_upstream_controllers             : integer                                            := 2;
    g_upstream_controller_ports_to_use : integer_array(g_upstream_controllers - 1 downto 0) := (others => 0); --0=enable all ports, 1=Write Port Only (no reads can occur), 2=Read Port Only (no writes can occur)
    g_downstream_workers               : integer                                            := 2;
    g_downstream_worker_ports_to_use   : integer_array(g_downstream_workers - 1 downto 0)   := (others => 0); --0=enable all ports, 1=Write Port Only (no reads can occur), 2=Read Port Only (no writes can occur)
    g_axi_addr_width                   : integer                                            := 32;
    g_axi_data_width                   : integer                                            := 32;
    g_axi_id_width                     : integer                                            := 8;
    g_linger_cycles                    : integer                                            := 8; -- Set this to the number of clocks an idlechannel shall be left open before being closed.  Once
                                                                                                  -- closed, it will take a minimum of two clocks before the channel can be opened and data transmitted through it again.
    g_max_burst_log2                   : integer                                            := 3; -- Specifies the log based two of the maximum number of bursts transactions that may be outstanding at any
                                                                                                  -- given time.  This is different from the maximum number of
                                                                                                  -- outstanding beats.

    -- (~WORKER_MASK[i] & WORKER_ADDR[i]) == 0.
    --// WORKER_ADDR is an array of addresses, describing each of
    --// {{{
    --// the slave channels.  It works tightly with WORKER_MASK,
    --// so that when (ADDR & MASK == ADDR), the channel in question
    --// has been requested.
    --//
    --// It is an internal in the setup of this core to doubly map
    --// an address, such that (addr & WORKER_MASK[k])==WORKER_ADDR[k]
    --// for two separate values of k.
    --//
    --// Any attempt to access an address that is a hole in this
    --// address list will result in a returned xRESP value of
    --// INTERCONNECT_ERROR (2'b11)
    --//
    --// NOTE: This is only a nominal address set.  I expect that
    --// any design using the crossbar will need to adjust both
    --// WORKER_ADDR and WORKER_MASK, if not also NM and NS.
    --// }}}
    --//
    --// WORKER_MASK: is an array, much like SLAVE_ADDR, describing
    --// {{{
    --// which of the bits in SLAVE_ADDR are relevant.  It is
    --// important to maintain for every slave that
    --// 	(~SLAVE_MASK[i] & WORKER_ADDR[i]) == 0.
    --//
    --// NOTE: This value should be overridden by any implementation.

    g_worker_address                   : unsigned_array(g_downstream_workers - 1 downto 0)(g_axi_addr_width - 1 downto 0);
    g_worker_mask                      : unsigned_array(g_downstream_workers - 1 downto 0)(g_axi_addr_width - 1 downto 0);
    g_worker_clk_is_async              : std_logic_vector(g_upstream_controllers - 1 downto 0); -- When '1' indicates upstream controller is on a different clock domain than i_axixb_clk, when '0' indicates i_Worker_clk(idx) = i_axixb_clk
    g_controller_clk_is_async          : std_logic_vector(g_downstream_workers - 1 downto 0) -- When '1' indicates downstream worker is on a different clock domain than i_axixb_clk, when '0' indicates i_controller_clk(idx) = i_axixb_clk

  );
  port(
    --Worker Ports (to/from upstream controllers)
    i_worker_clk       : in  std_logic_vector(g_upstream_controllers - 1 downto 0);
    i_worker_reset     : in  std_logic_vector(g_upstream_controllers - 1 downto 0);
    i_aximm_c_to_w     : in  t_array_axi_mm_full_c_to_w(g_upstream_controllers - 1 downto 0);
    o_aximm_w_to_c     : out t_array_axi_mm_full_w_to_c(g_upstream_controllers - 1 downto 0);
    -- The crossbar runs on this clock.
    i_axixb_clk        : in  std_logic;
    i_axixb_reset      : in  std_logic;
    -- Controller Ports (to/from downstream Workers)
    i_controller_clk   : in  std_logic_vector(g_downstream_workers - 1 downto 0);
    i_controller_reset : in  std_logic_vector(g_downstream_workers - 1 downto 0); -- @suppress "Unused port: i_controller_reset is not used in siriushdl.aximm_cross_bar_1_0(aximm_cross_bar_1_0_arch)"
    o_aximm_c_to_w     : out t_array_axi_mm_full_c_to_w(g_downstream_workers - 1 downto 0);
    i_aximm_w_to_c     : in  t_array_axi_mm_full_w_to_c(g_downstream_workers - 1 downto 0)
  );
end entity aximm_cross_bar_1_0;

architecture aximm_cross_bar_1_0_arch of aximm_cross_bar_1_0 is
  constant c_strb_length            : integer := integer(ceil(real(g_axi_data_width) / 8.0));

  subtype t_aximm_c_to_w_xbar is t_axi_mm_full_c_to_w(awaddr(g_axi_addr_width - 1 downto 0), awid(g_axi_id_width - 1 downto 0), wdata(g_axi_data_width - 1 downto 0), wstrb(c_strb_length - 1 downto 0), araddr(g_axi_addr_width - 1 downto 0), arid(g_axi_id_width - 1 downto 0));
  type t_array_aximm_c_to_w_xbar is array (natural range <>) of t_aximm_c_to_w_xbar;

  subtype t_aximm_w_to_c_xbar is t_axi_mm_full_w_to_c(bid(g_axi_id_width - 1 downto 0), rdata(g_axi_data_width - 1 downto 0), rid(g_axi_id_width - 1 downto 0));

  type t_array_aximm_w_to_c_xbar is array (natural range <>) of t_aximm_w_to_c_xbar;

  signal upstream_controller_c_to_w : t_array_aximm_c_to_w_xbar(g_upstream_controllers-1 downto 0);
  signal upstream_controller_w_to_c : t_array_aximm_w_to_c_xbar(g_upstream_controllers-1 downto 0);

  signal downstream_worker_c_to_w   : t_array_aximm_c_to_w_xbar(g_downstream_workers-1 downto 0);
  signal downstream_worker_w_to_c   : t_array_aximm_w_to_c_xbar(g_downstream_workers-1 downto 0);
  signal areset_xb_n                : std_logic;

  -- I usually don't capitalize signal names, but this will make the wrapped port names match exactly.
  constant c_axi_length_width       : integer := upstream_controller_c_to_w(0).awlen'length;
  constant c_axi_size_width         : integer := upstream_controller_c_to_w(0).awsize'length;
  constant c_axi_burst_width        : integer := upstream_controller_c_to_w(0).awburst'length;
  constant c_axi_cache_width        : integer := upstream_controller_c_to_w(0).awcache'length;
  constant c_axi_prot_width         : integer := upstream_controller_c_to_w(0).awprot'length;
  constant c_axi_qos_width          : integer := upstream_controller_c_to_w(0).awqos'length;
  constant c_axi_bresp_width        : integer := upstream_controller_w_to_c(0).bresp'length;
  constant c_axi_rresp_width        : integer := upstream_controller_w_to_c(0).rresp'length;
  signal S_AXI_AWVALID              : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_AWREADY              : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_AWID                 : std_logic_vector((g_upstream_controllers*g_axi_id_width)-1 downto 0);
  signal S_AXI_AWADDR               : std_logic_vector((g_upstream_controllers*g_axi_addr_width)-1 downto 0);
  signal S_AXI_AWLEN                : std_logic_vector((g_upstream_controllers*c_axi_length_width)-1 downto 0);
  signal S_AXI_AWSIZE               : std_logic_vector((g_upstream_controllers*c_axi_size_width)-1 downto 0);
  signal S_AXI_AWBURST              : std_logic_vector((g_upstream_controllers*c_axi_burst_width)-1 downto 0);
  signal S_AXI_AWCACHE              : std_logic_vector((g_upstream_controllers*c_axi_cache_width)-1 downto 0);
  signal S_AXI_AWLOCK               : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_AWQOS                : std_logic_vector((g_upstream_controllers*c_axi_qos_width)-1 downto 0);
  signal S_AXI_AWPROT               : std_logic_vector((g_upstream_controllers*c_axi_prot_width)-1 downto 0);
  signal S_AXI_WVALID               : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_WREADY               : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_WDATA                : std_logic_vector((g_upstream_controllers*g_axi_data_width)-1 downto 0);
  signal S_AXI_WSTRB                : std_logic_vector((g_upstream_controllers*c_strb_length)-1 downto 0);
  signal S_AXI_WLAST                : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_BREADY               : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_BVALID               : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_BRESP                : std_logic_vector((g_upstream_controllers*c_axi_bresp_width)-1 downto 0);
  signal S_AXI_BID                  : std_logic_vector((g_upstream_controllers*g_axi_id_width)-1 downto 0);
  signal S_AXI_ARVALID              : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_ARREADY              : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_ARID                 : std_logic_vector((g_upstream_controllers*g_axi_id_width)-1 downto 0);
  signal S_AXI_ARADDR               : std_logic_vector((g_upstream_controllers*g_axi_addr_width)-1 downto 0);
  signal S_AXI_ARLEN                : std_logic_vector((g_upstream_controllers*c_axi_length_width)-1 downto 0);
  signal S_AXI_ARSIZE               : std_logic_vector((g_upstream_controllers*c_axi_size_width)-1 downto 0);
  signal S_AXI_ARBURST              : std_logic_vector((g_upstream_controllers*c_axi_burst_width)-1 downto 0);
  signal S_AXI_ARLOCK               : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_ARCACHE              : std_logic_vector((g_upstream_controllers*c_axi_cache_width)-1 downto 0);
  signal S_AXI_ARPROT               : std_logic_vector((g_upstream_controllers*c_axi_prot_width)-1 downto 0);
  signal S_AXI_ARQOS                : std_logic_vector((g_upstream_controllers*c_axi_qos_width)-1 downto 0);
  signal S_AXI_RVALID               : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_RREADY               : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_RID                  : std_logic_vector((g_upstream_controllers*g_axi_id_width)-1 downto 0);
  signal S_AXI_RRESP                : std_logic_vector((g_upstream_controllers*c_axi_rresp_width)-1 downto 0);
  signal S_AXI_RLAST                : std_logic_vector(g_upstream_controllers-1 downto 0);
  signal S_AXI_RDATA                : std_logic_vector((g_upstream_controllers*g_axi_data_width)-1 downto 0);
  signal M_AXI_AWVALID              : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_AWREADY              : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_AWADDR               : std_logic_vector((g_downstream_workers*g_axi_addr_width)-1 downto 0);
  signal M_AXI_AWID                 : std_logic_vector((g_downstream_workers*g_axi_id_width)-1 downto 0);
  signal M_AXI_AWLEN                : std_logic_vector((g_downstream_workers*c_axi_length_width)-1 downto 0);
  signal M_AXI_AWSIZE               : std_logic_vector((g_downstream_workers*c_axi_size_width)-1 downto 0);
  signal M_AXI_AWLOCK               : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_AWCACHE              : std_logic_vector((g_downstream_workers*c_axi_cache_width)-1 downto 0);
  signal M_AXI_AWQOS                : std_logic_vector((g_downstream_workers*c_axi_qos_width)-1 downto 0);
  signal M_AXI_AWBURST              : std_logic_vector((g_downstream_workers*c_axi_burst_width)-1 downto 0);
  signal M_AXI_AWPROT               : std_logic_vector((g_downstream_workers*c_axi_prot_width)-1 downto 0);
  signal M_AXI_WVALID               : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_WREADY               : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_WDATA                : std_logic_vector((g_downstream_workers*g_axi_data_width)-1 downto 0);
  signal M_AXI_WSTRB                : std_logic_vector((g_downstream_workers*c_strb_length)-1 downto 0);
  signal M_AXI_BVALID               : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_WLAST                : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_BREADY               : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_BID                  : std_logic_vector((g_downstream_workers*g_axi_id_width)-1 downto 0);
  signal M_AXI_BRESP                : std_logic_vector((g_downstream_workers*c_axi_bresp_width)-1 downto 0);
  signal M_AXI_ARVALID              : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_ARREADY              : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_ARID                 : std_logic_vector((g_downstream_workers*g_axi_id_width)-1 downto 0);
  signal M_AXI_ARADDR               : std_logic_vector((g_downstream_workers*g_axi_addr_width)-1 downto 0);
  signal M_AXI_ARLEN                : std_logic_vector((g_downstream_workers*c_axi_length_width)-1 downto 0);
  signal M_AXI_ARBURST              : std_logic_vector((g_downstream_workers*c_axi_burst_width)-1 downto 0);
  signal M_AXI_ARSIZE               : std_logic_vector((g_downstream_workers*c_axi_size_width)-1 downto 0);
  signal M_AXI_ARLOCK               : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_ARCACHE              : std_logic_vector((g_downstream_workers*c_axi_cache_width)-1 downto 0);
  signal M_AXI_ARQOS                : std_logic_vector((g_downstream_workers*c_axi_qos_width)-1 downto 0);
  signal M_AXI_ARPROT               : std_logic_vector((g_downstream_workers*c_axi_prot_width)-1 downto 0);
  signal M_AXI_RVALID               : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_RREADY               : std_logic_vector(g_downstream_workers-1 downto 0);
  signal M_AXI_RID                  : std_logic_vector((g_downstream_workers*g_axi_id_width)-1 downto 0);
  signal M_AXI_RDATA                : std_logic_vector((g_downstream_workers*g_axi_data_width)-1 downto 0);
  signal M_AXI_RRESP                : std_logic_vector((g_downstream_workers*c_axi_rresp_width)-1 downto 0);
  signal M_AXI_RLAST                : std_logic_vector(g_downstream_workers-1 downto 0);


component axixbar
	generic(
		C_AXI_DATA_WIDTH : integer;
		C_AXI_ADDR_WIDTH : integer;
		C_AXI_ID_WIDTH   : integer;
		NM               : integer;
		NS               : integer;
		SLAVE_ADDR       : std_logic_vector;
		SLAVE_MASK       : std_logic_vector;
		OPT_LOWPOWER     : integer;
		OPT_LINGER       : integer;
		OPT_QOS          : integer;
		LGMAXBURST       : integer
	);
	port(
		S_AXI_ACLK    : in  std_logic;
		S_AXI_ARESETN : in  std_logic;
		S_AXI_AWVALID : in  std_logic_vector(NM-1 downto 0);
		S_AXI_AWREADY : out std_logic_vector(NM-1 downto 0);
		S_AXI_AWID    : in  std_logic_vector((NM*C_AXI_ID_WIDTH)-1 downto 0);
		S_AXI_AWADDR  : in  std_logic_vector((NM*C_AXI_ADDR_WIDTH)-1 downto 0);
		S_AXI_AWLEN   : in  std_logic_vector((NM*8)-1 downto 0);
		S_AXI_AWSIZE  : in  std_logic_vector((NM*3)-1 downto 0);
		S_AXI_AWBURST : in  std_logic_vector((NM*2)-1 downto 0);
		S_AXI_AWLOCK  : in  std_logic_vector(NM-1 downto 0);
		S_AXI_AWCACHE : in  std_logic_vector((NM*4)-1 downto 0);
		S_AXI_AWPROT  : in  std_logic_vector((NM*3)-1 downto 0);
		S_AXI_AWQOS   : in  std_logic_vector((NM*4)-1 downto 0);
		S_AXI_WVALID  : in  std_logic_vector(NM-1 downto 0);
		S_AXI_WREADY  : out std_logic_vector(NM-1 downto 0);
		S_AXI_WDATA   : in  std_logic_vector((NM*C_AXI_DATA_WIDTH)-1 downto 0);
		S_AXI_WSTRB   : in  std_logic_vector((NM*(C_AXI_DATA_WIDTH/8))-1 downto 0);
		S_AXI_WLAST   : in  std_logic_vector(NM-1 downto 0);
		S_AXI_BVALID  : out std_logic_vector(NM-1 downto 0);
		S_AXI_BREADY  : in  std_logic_vector(NM-1 downto 0);
		S_AXI_BID     : out std_logic_vector((NM*C_AXI_ID_WIDTH)-1 downto 0);
		S_AXI_BRESP   : out std_logic_vector((NM*2)-1 downto 0);
		S_AXI_ARVALID : in  std_logic_vector(NM-1 downto 0);
		S_AXI_ARREADY : out std_logic_vector(NM-1 downto 0);
		S_AXI_ARID    : in  std_logic_vector((NM*C_AXI_ID_WIDTH)-1 downto 0);
		S_AXI_ARADDR  : in  std_logic_vector((NM*C_AXI_ADDR_WIDTH)-1 downto 0);
		S_AXI_ARLEN   : in  std_logic_vector((NM*8)-1 downto 0);
		S_AXI_ARSIZE  : in  std_logic_vector((NM*3)-1 downto 0);
		S_AXI_ARBURST : in  std_logic_vector((NM*2)-1 downto 0);
		S_AXI_ARLOCK  : in  std_logic_vector(NM-1 downto 0);
		S_AXI_ARCACHE : in  std_logic_vector((NM*4)-1 downto 0);
		S_AXI_ARPROT  : in  std_logic_vector((NM*3)-1 downto 0);
		S_AXI_ARQOS   : in  std_logic_vector((NM*4)-1 downto 0);
		S_AXI_RVALID  : out std_logic_vector(NM-1 downto 0);
		S_AXI_RREADY  : in  std_logic_vector(NM-1 downto 0);
		S_AXI_RID     : out std_logic_vector((NM*C_AXI_ID_WIDTH)-1 downto 0);
		S_AXI_RDATA   : out std_logic_vector((NM*C_AXI_DATA_WIDTH)-1 downto 0);
		S_AXI_RRESP   : out std_logic_vector((NM*2)-1 downto 0);
		S_AXI_RLAST   : out std_logic_vector(NM-1 downto 0);
		M_AXI_AWVALID : out std_logic_vector(NS-1 downto 0);
		M_AXI_AWREADY : in  std_logic_vector(NS-1 downto 0);
		M_AXI_AWID    : out std_logic_vector((NS*C_AXI_ID_WIDTH)-1 downto 0);
		M_AXI_AWADDR  : out std_logic_vector((NS*C_AXI_ADDR_WIDTH)-1 downto 0);
		M_AXI_AWLEN   : out std_logic_vector((NS*8)-1 downto 0);
		M_AXI_AWSIZE  : out std_logic_vector((NS*3)-1 downto 0);
		M_AXI_AWBURST : out std_logic_vector((NS*2)-1 downto 0);
		M_AXI_AWLOCK  : out std_logic_vector(NS-1 downto 0);
		M_AXI_AWCACHE : out std_logic_vector((NS*4)-1 downto 0);
		M_AXI_AWPROT  : out std_logic_vector((NS*3)-1 downto 0);
		M_AXI_AWQOS   : out std_logic_vector((NS*4)-1 downto 0);
		M_AXI_WVALID  : out std_logic_vector(NS-1 downto 0);
		M_AXI_WREADY  : in  std_logic_vector(NS-1 downto 0);
		M_AXI_WDATA   : out std_logic_vector((NS*C_AXI_DATA_WIDTH)-1 downto 0);
		M_AXI_WSTRB   : out std_logic_vector((NS*(C_AXI_DATA_WIDTH/8))-1 downto 0);
		M_AXI_WLAST   : out std_logic_vector(NS-1 downto 0);
		M_AXI_BVALID  : in  std_logic_vector(NS-1 downto 0);
		M_AXI_BREADY  : out std_logic_vector(NS-1 downto 0);
		M_AXI_BID     : in  std_logic_vector((NS*C_AXI_ID_WIDTH)-1 downto 0);
		M_AXI_BRESP   : in  std_logic_vector((NS*2)-1 downto 0);
		M_AXI_ARVALID : out std_logic_vector(NS-1 downto 0);
		M_AXI_ARREADY : in  std_logic_vector(NS-1 downto 0);
		M_AXI_ARID    : out std_logic_vector((NS*C_AXI_ID_WIDTH)-1 downto 0);
		M_AXI_ARADDR  : out std_logic_vector((NS*C_AXI_ADDR_WIDTH)-1 downto 0);
		M_AXI_ARLEN   : out std_logic_vector((NS*8)-1 downto 0);
		M_AXI_ARSIZE  : out std_logic_vector((NS*3)-1 downto 0);
		M_AXI_ARBURST : out std_logic_vector((NS*2)-1 downto 0);
		M_AXI_ARLOCK  : out std_logic_vector(NS-1 downto 0);
		M_AXI_ARCACHE : out std_logic_vector((NS*4)-1 downto 0);
		M_AXI_ARQOS   : out std_logic_vector((NS*4)-1 downto 0);
		M_AXI_ARPROT  : out std_logic_vector((NS*3)-1 downto 0);
		M_AXI_RVALID  : in  std_logic_vector(NS-1 downto 0);
		M_AXI_RREADY  : out std_logic_vector(NS-1 downto 0);
		M_AXI_RID     : in  std_logic_vector((NS*C_AXI_ID_WIDTH)-1 downto 0);
		M_AXI_RDATA   : in  std_logic_vector((NS*C_AXI_DATA_WIDTH)-1 downto 0);
		M_AXI_RRESP   : in  std_logic_vector((NS*2)-1 downto 0);
		M_AXI_RLAST   : in  std_logic_vector(NS-1 downto 0)
	);
end component axixbar;
function f_unroll (data : unsigned_array(g_downstream_workers-1 downto 0)) return std_logic_vector is
variable data_to_return : std_logic_vector((g_downstream_workers*g_axi_addr_width)-1 downto 0);
begin
  for idx in 0 to g_downstream_workers-1 loop
    data_to_return((idx*g_axi_addr_width)+g_axi_addr_width-1 downto idx*g_axi_addr_width) := std_logic_vector(data(idx));
  end loop;
  return data_to_return;
end function f_unroll;

--function f_unroll_to_string (data : unsigned_array(g_downstream_workers-1 downto 0)) return string is
--variable data_to_return_slv : std_logic_vector((g_downstream_workers*g_axi_addr_width)-1 downto 0);
--variable data_to_return_string : string(1 to (g_downstream_workers*g_axi_addr_width)/8);
--begin
--  data_to_return_slv := f_unroll(data);
--  for cidx in 1 to ((g_downstream_workers*g_axi_addr_width)/8) loop
--    data_to_return_string(((g_downstream_workers*g_axi_addr_width)/8)-(cidx-1)) := character'val(to_integer(unsigned(data_to_return_slv(cidx*8-1 downto cidx*8-8))));
--  end loop;
--  return data_to_return_string;
--end function f_unroll_to_string;

begin
  -- we want to ensure the type is constrained to the generic specified width at compile time.
  -- so we use the derived subtype and recreate the array version in the derived subtype
  -- these should fail spectacularly at compile time if the actual constrained version is not equal to the subtypes..
  upstream_parse_gen : for idx in 0 to g_upstream_controllers - 1 generate

    upstream_cc_generate : if g_worker_clk_is_async(idx) = '1' generate
    begin
      upstreamaximm_cc_inst : entity work.aximm_cc_1_0
        generic map(
          g_ports_to_use => g_upstream_controller_ports_to_use(idx)
        )
        port map(
          i_worker_clk          => i_worker_clk(idx),
          i_worker_reset        => i_worker_reset(idx),
          i_worker_aximm_c_to_w => i_aximm_c_to_w(idx),
          o_worker_aximm_w_to_c => o_aximm_w_to_c(idx),
          i_ctrl_clk            => i_axixb_clk,
          o_ctrl_reset          => open,
          o_ctrl_aximm_c_to_w   => upstream_controller_c_to_w(idx),
          i_ctrl_aximm_w_to_c   => upstream_controller_w_to_c(idx)
        );
    end generate upstream_cc_generate;

    upstream_nocc_generate : if g_worker_clk_is_async(idx) = '0' generate
    begin
      upstream_controller_c_to_w(idx) <= i_aximm_c_to_w(idx);
      o_aximm_w_to_c(idx)             <= upstream_controller_w_to_c(idx);

    end generate upstream_nocc_generate;


    S_AXI_AWVALID(idx)                                                                          <= upstream_controller_c_to_w(idx).awvalid;
    upstream_controller_w_to_c(idx).awready                                                     <= S_AXI_AWREADY(idx);
    S_AXI_AWID((idx*g_axi_id_width)+g_axi_id_width-1 downto (idx*g_axi_id_width))               <= std_logic_vector(upstream_controller_c_to_w(idx).awid);
    S_AXI_AWADDR((idx*g_axi_addr_width)+g_axi_addr_width-1 downto (idx*g_axi_addr_width))       <= std_logic_vector(upstream_controller_c_to_w(idx).awaddr);
    S_AXI_AWLEN((idx*c_axi_length_width)+c_axi_length_width-1 downto (idx*c_axi_length_width))  <= std_logic_vector(upstream_controller_c_to_w(idx).awlen);
    S_AXI_AWSIZE((idx*c_axi_size_width)+c_axi_size_width-1 downto (idx*c_axi_size_width))       <= std_logic_vector(upstream_controller_c_to_w(idx).awsize);
    S_AXI_AWBURST((idx*c_axi_burst_width)+c_axi_burst_width-1 downto (idx*c_axi_burst_width))   <= upstream_controller_c_to_w(idx).awburst;
    S_AXI_AWCACHE((idx*c_axi_cache_width)+c_axi_cache_width-1 downto (idx*c_axi_cache_width))   <= upstream_controller_c_to_w(idx).awcache;
    S_AXI_AWLOCK(idx)                                                                           <= upstream_controller_c_to_w(idx).awlock; 
    S_AXI_AWQOS((idx*c_axi_qos_width)+c_axi_qos_width-1 downto (idx*c_axi_qos_width))           <= upstream_controller_c_to_w(idx).awqos; 
    S_AXI_AWPROT((idx*c_axi_prot_width)+c_axi_prot_width-1 downto (idx*c_axi_prot_width))       <= upstream_controller_c_to_w(idx).awprot;  
    S_AXI_WVALID(idx)                                                                           <= upstream_controller_c_to_w(idx).wvalid; 
    upstream_controller_w_to_c(idx).wready                                                      <= S_AXI_WREADY(idx);
    S_AXI_WDATA((idx*g_axi_data_width)+g_axi_data_width-1 downto (idx*g_axi_data_width))        <= upstream_controller_c_to_w(idx).wdata;  
    S_AXI_WSTRB((idx*c_strb_length)+c_strb_length-1 downto (idx*c_strb_length))                 <= upstream_controller_c_to_w(idx).wstrb;   
    S_AXI_WLAST(idx)                                                                            <= upstream_controller_c_to_w(idx).wlast;
    S_AXI_BREADY(idx)                                                                           <= upstream_controller_c_to_w(idx).bready;
    upstream_controller_w_to_c(idx).bvalid                                                      <= S_AXI_BVALID(idx);
    upstream_controller_w_to_c(idx).bresp                                                       <= S_AXI_BRESP((idx*c_axi_bresp_width)+c_axi_bresp_width-1 downto (idx*c_axi_bresp_width));
    upstream_controller_w_to_c(idx).bid                                                         <= unsigned(S_AXI_BID((idx*g_axi_id_width)+g_axi_id_width-1 downto (idx*g_axi_id_width)));   
    S_AXI_ARVALID(idx)                                                                          <= upstream_controller_c_to_w(idx).arvalid;
    upstream_controller_w_to_c(idx).arready                                                     <= S_AXI_ARREADY(idx);
    S_AXI_ARID((idx*g_axi_id_width)+g_axi_id_width-1 downto (idx*g_axi_id_width))               <= std_logic_vector(upstream_controller_c_to_w(idx).arid);
    S_AXI_ARADDR((idx*g_axi_addr_width)+g_axi_addr_width-1 downto (idx*g_axi_addr_width))       <= std_logic_vector(upstream_controller_c_to_w(idx).araddr);
    S_AXI_ARLEN((idx*c_axi_length_width)+c_axi_length_width-1 downto (idx*c_axi_length_width))  <= std_logic_vector(upstream_controller_c_to_w(idx).arlen);
    S_AXI_ARSIZE((idx*c_axi_size_width)+c_axi_size_width-1 downto (idx*c_axi_size_width))       <= std_logic_vector(upstream_controller_c_to_w(idx).arsize);
    S_AXI_ARBURST((idx*c_axi_burst_width)+c_axi_burst_width-1 downto (idx*c_axi_burst_width))   <= upstream_controller_c_to_w(idx).arburst;
    S_AXI_ARCACHE((idx*c_axi_cache_width)+c_axi_cache_width-1 downto (idx*c_axi_cache_width))   <= upstream_controller_c_to_w(idx).arcache;
    S_AXI_ARLOCK(idx)                                                                           <= upstream_controller_c_to_w(idx).arlock; 
    S_AXI_ARQOS((idx*c_axi_qos_width)+c_axi_qos_width-1 downto (idx*c_axi_qos_width))           <= upstream_controller_c_to_w(idx).arqos; 
    S_AXI_ARPROT((idx*c_axi_prot_width)+c_axi_prot_width-1 downto (idx*c_axi_prot_width))       <= upstream_controller_c_to_w(idx).arprot;  
    upstream_controller_w_to_c(idx).rvalid                                                      <= S_AXI_RVALID(idx);
    S_AXI_RREADY(idx)                                                                           <= upstream_controller_c_to_w(idx).rready;
    upstream_controller_w_to_c(idx).rid                                                         <= unsigned(S_AXI_RID((idx*g_axi_id_width)+g_axi_id_width-1 downto (idx*g_axi_id_width)));
    upstream_controller_w_to_c(idx).rresp                                                       <= S_AXI_RRESP((idx*c_axi_rresp_width)+c_axi_rresp_width-1 downto (idx*c_axi_rresp_width));
    upstream_controller_w_to_c(idx).rlast                                                       <= S_AXI_RLAST(idx);  
    upstream_controller_w_to_c(idx).rdata                                                       <= S_AXI_RDATA((idx*g_axi_data_width)+g_axi_data_width-1 downto (idx*g_axi_data_width));  

  end generate upstream_parse_gen;

  downstream_parse_gen : for idx in 0 to g_downstream_workers - 1 generate

    downstream_cc_generate : if g_controller_clk_is_async(idx) = '1' generate
    begin
      downstreamaximm_cc_inst : entity siriushdl.aximm_cc_1_0
        generic map(
          g_ports_to_use => g_downstream_worker_ports_to_use(idx)
        )
        port map(
          i_worker_clk          => i_axixb_clk,
          i_worker_reset        => i_axixb_reset,
          i_worker_aximm_c_to_w => downstream_worker_c_to_w(idx),
          o_worker_aximm_w_to_c => downstream_worker_w_to_c(idx),
          i_ctrl_clk            => i_controller_clk(idx),
          o_ctrl_reset          => open,
          o_ctrl_aximm_c_to_w   => o_aximm_c_to_w(idx),
          i_ctrl_aximm_w_to_c   => i_aximm_w_to_c(idx)
        );
    end generate downstream_cc_generate;

    downstream_nocc_generate : if g_controller_clk_is_async(idx) = '0' generate
    begin

      downstream_worker_w_to_c(idx) <= i_aximm_w_to_c(idx);
      o_aximm_c_to_w(idx)           <= downstream_worker_c_to_w(idx);

    end generate downstream_nocc_generate;
    downstream_worker_c_to_w(idx).awvalid                                                       <= M_AXI_AWVALID(idx);
    M_AXI_AWREADY(idx)                                                                          <= downstream_worker_w_to_c(idx).awready;
    downstream_worker_c_to_w(idx).awid                                                          <= unsigned(M_AXI_AWID((idx*g_axi_id_width)+g_axi_id_width-1 downto (idx*g_axi_id_width)));
    downstream_worker_c_to_w(idx).awaddr                                                        <= unsigned(M_AXI_AWADDR((idx*g_axi_addr_width)+g_axi_addr_width-1 downto (idx*g_axi_addr_width)));
    downstream_worker_c_to_w(idx).awlen                                                         <= unsigned(M_AXI_AWLEN((idx*c_axi_length_width)+c_axi_length_width-1 downto (idx*c_axi_length_width)));
    downstream_worker_c_to_w(idx).awsize                                                        <= unsigned(M_AXI_AWSIZE((idx*c_axi_size_width)+c_axi_size_width-1 downto (idx*c_axi_size_width)));
    downstream_worker_c_to_w(idx).awburst                                                       <= M_AXI_AWBURST((idx*c_axi_burst_width)+c_axi_burst_width-1 downto (idx*c_axi_burst_width));
    downstream_worker_c_to_w(idx).awlock                                                        <= M_AXI_AWLOCK(idx);
    downstream_worker_c_to_w(idx).awcache                                                       <= M_AXI_AWCACHE((idx*c_axi_cache_width)+c_axi_cache_width-1 downto (idx*c_axi_cache_width));
    downstream_worker_c_to_w(idx).awprot                                                        <= M_AXI_AWPROT((idx*c_axi_prot_width)+c_axi_prot_width-1 downto (idx*c_axi_prot_width));
    downstream_worker_c_to_w(idx).awqos                                                         <= M_AXI_AWQOS((idx*c_axi_qos_width)+c_axi_qos_width-1 downto (idx*c_axi_qos_width));

    downstream_worker_c_to_w(idx).arvalid                                                       <= M_AXI_ARVALID(idx);
    M_AXI_ARREADY(idx)                                                                          <= downstream_worker_w_to_c(idx).arready;
    downstream_worker_c_to_w(idx).arid                                                          <= unsigned(M_AXI_ARID((idx*g_axi_id_width)+g_axi_id_width-1 downto (idx*g_axi_id_width)));
    downstream_worker_c_to_w(idx).araddr                                                        <= unsigned(M_AXI_ARADDR((idx*g_axi_addr_width)+g_axi_addr_width-1 downto (idx*g_axi_addr_width)));
    downstream_worker_c_to_w(idx).arlen                                                         <= unsigned(M_AXI_ARLEN((idx*c_axi_length_width)+c_axi_length_width-1 downto (idx*c_axi_length_width)));
    downstream_worker_c_to_w(idx).arsize                                                        <= unsigned(M_AXI_ARSIZE((idx*c_axi_size_width)+c_axi_size_width-1 downto (idx*c_axi_size_width)));
    downstream_worker_c_to_w(idx).arburst                                                       <= M_AXI_ARBURST((idx*c_axi_burst_width)+c_axi_burst_width-1 downto (idx*c_axi_burst_width));
    downstream_worker_c_to_w(idx).arlock                                                        <= M_AXI_ARLOCK(idx);
    downstream_worker_c_to_w(idx).arcache                                                       <= M_AXI_ARCACHE((idx*c_axi_cache_width)+c_axi_cache_width-1 downto (idx*c_axi_cache_width));
    downstream_worker_c_to_w(idx).arprot                                                        <= M_AXI_ARPROT((idx*c_axi_prot_width)+c_axi_prot_width-1 downto (idx*c_axi_prot_width));
    downstream_worker_c_to_w(idx).arqos                                                         <= M_AXI_ARQOS((idx*c_axi_qos_width)+c_axi_qos_width-1 downto (idx*c_axi_qos_width));


    downstream_worker_c_to_w(idx).wvalid                                                        <= M_AXI_WVALID(idx);
    M_AXI_WREADY(idx)                                                                           <= downstream_worker_w_to_c(idx).wready;
    downstream_worker_c_to_w(idx).wdata                                                         <= M_AXI_WDATA((idx*g_axi_data_width)+g_axi_data_width-1 downto (idx*g_axi_data_width));
    downstream_worker_c_to_w(idx).wstrb                                                         <= M_AXI_WSTRB((idx*c_strb_length)+c_strb_length-1 downto (idx*c_strb_length));
    downstream_worker_c_to_w(idx).wlast                                                         <= M_AXI_WLAST(idx);
    M_AXI_BVALID(idx)                                                                           <= downstream_worker_w_to_c(idx).bvalid;
    downstream_worker_c_to_w(idx).bready                                                        <= M_AXI_BREADY(idx);
    M_AXI_BID((idx*g_axi_id_width)+g_axi_id_width-1 downto (idx*g_axi_id_width))                <= std_logic_vector(downstream_worker_w_to_c(idx).bid);
    M_AXI_BRESP((idx*c_axi_bresp_width)+c_axi_bresp_width-1 downto (idx*c_axi_bresp_width))     <= downstream_worker_w_to_c(idx).bresp;
    M_AXI_RVALID(idx)                                                                           <= downstream_worker_w_to_c(idx).rvalid;
    downstream_worker_c_to_w(idx).rready                                                        <= M_AXI_RREADY(idx);
    M_AXI_RID((idx*g_axi_id_width)+g_axi_id_width-1 downto (idx*g_axi_id_width))                <= std_logic_vector(downstream_worker_w_to_c(idx).rid);
    M_AXI_RDATA((idx*g_axi_data_width)+g_axi_data_width-1 downto (idx*g_axi_data_width))        <= downstream_worker_w_to_c(idx).rdata;
    M_AXI_RRESP((idx*c_axi_rresp_width)+c_axi_rresp_width-1 downto (idx*c_axi_rresp_width))     <= downstream_worker_w_to_c(idx).rresp;
    M_AXI_RLAST(idx)                                                                            <= downstream_worker_w_to_c(idx).rlast;

  end generate downstream_parse_gen;

  rst_gen_proc : process(i_axixb_clk)
  begin
    if rising_edge(i_axixb_clk) then
      areset_xb_n <= not (i_axixb_reset);
    end if;
  end process rst_gen_proc;

  xbar_inst : component axixbar
    generic map(
      C_AXI_DATA_WIDTH => g_axi_data_width,
      C_AXI_ADDR_WIDTH => g_axi_addr_width,
      C_AXI_ID_WIDTH   => g_axi_id_width,
      NM               => g_upstream_controllers,
      NS               => g_downstream_workers,
      SLAVE_ADDR       => f_unroll(g_worker_address),
      SLAVE_MASK       => f_unroll(g_worker_mask),
      OPT_LOWPOWER     => 0,
      OPT_LINGER       => g_linger_cycles,
      OPT_QOS          => 0,
      LGMAXBURST       => g_max_burst_log2
    )
    port map(
      S_AXI_ACLK    => i_axixb_clk,
      S_AXI_ARESETN => areset_xb_n,
      S_AXI_AWVALID => S_AXI_AWVALID,
      S_AXI_AWREADY => S_AXI_AWREADY,
      S_AXI_AWID    => S_AXI_AWID,
      S_AXI_AWADDR  => S_AXI_AWADDR,
      S_AXI_AWLEN   => S_AXI_AWLEN,
      S_AXI_AWSIZE  => S_AXI_AWSIZE,
      S_AXI_AWBURST => S_AXI_AWBURST,
      S_AXI_AWLOCK  => S_AXI_AWLOCK,
      S_AXI_AWCACHE => S_AXI_AWCACHE,
      S_AXI_AWPROT  => S_AXI_AWPROT,
      S_AXI_AWQOS   => S_AXI_AWQOS,
      S_AXI_WVALID  => S_AXI_WVALID,
      S_AXI_WREADY  => S_AXI_WREADY,
      S_AXI_WDATA   => S_AXI_WDATA,
      S_AXI_WSTRB   => S_AXI_WSTRB,
      S_AXI_WLAST   => S_AXI_WLAST,
      S_AXI_BVALID  => S_AXI_BVALID,
      S_AXI_BREADY  => S_AXI_BREADY,
      S_AXI_BID     => S_AXI_BID,
      S_AXI_BRESP   => S_AXI_BRESP,
      S_AXI_ARVALID => S_AXI_ARVALID,
      S_AXI_ARREADY => S_AXI_ARREADY,
      S_AXI_ARID    => S_AXI_ARID,
      S_AXI_ARADDR  => S_AXI_ARADDR,
      S_AXI_ARLEN   => S_AXI_ARLEN,
      S_AXI_ARSIZE  => S_AXI_ARSIZE,
      S_AXI_ARBURST => S_AXI_ARBURST,
      S_AXI_ARLOCK  => S_AXI_ARLOCK,
      S_AXI_ARCACHE => S_AXI_ARCACHE,
      S_AXI_ARPROT  => S_AXI_ARPROT,
      S_AXI_ARQOS   => S_AXI_ARQOS,
      S_AXI_RVALID  => S_AXI_RVALID,
      S_AXI_RREADY  => S_AXI_RREADY,
      S_AXI_RID     => S_AXI_RID,
      S_AXI_RDATA   => S_AXI_RDATA,
      S_AXI_RRESP   => S_AXI_RRESP,
      S_AXI_RLAST   => S_AXI_RLAST,
      M_AXI_AWVALID => M_AXI_AWVALID,
      M_AXI_AWREADY => M_AXI_AWREADY,
      M_AXI_AWID    => M_AXI_AWID,
      M_AXI_AWADDR  => M_AXI_AWADDR,
      M_AXI_AWLEN   => M_AXI_AWLEN,
      M_AXI_AWSIZE  => M_AXI_AWSIZE,
      M_AXI_AWBURST => M_AXI_AWBURST,
      M_AXI_AWLOCK  => M_AXI_AWLOCK,
      M_AXI_AWCACHE => M_AXI_AWCACHE,
      M_AXI_AWPROT  => M_AXI_AWPROT,
      M_AXI_AWQOS   => M_AXI_AWQOS,
      M_AXI_WVALID  => M_AXI_WVALID,
      M_AXI_WREADY  => M_AXI_WREADY,
      M_AXI_WDATA   => M_AXI_WDATA,
      M_AXI_WSTRB   => M_AXI_WSTRB,
      M_AXI_WLAST   => M_AXI_WLAST,
      M_AXI_BVALID  => M_AXI_BVALID,
      M_AXI_BREADY  => M_AXI_BREADY,
      M_AXI_BID     => M_AXI_BID,
      M_AXI_BRESP   => M_AXI_BRESP,
      M_AXI_ARVALID => M_AXI_ARVALID,
      M_AXI_ARREADY => M_AXI_ARREADY,
      M_AXI_ARID    => M_AXI_ARID,
      M_AXI_ARADDR  => M_AXI_ARADDR,
      M_AXI_ARLEN   => M_AXI_ARLEN,
      M_AXI_ARSIZE  => M_AXI_ARSIZE,
      M_AXI_ARBURST => M_AXI_ARBURST,
      M_AXI_ARLOCK  => M_AXI_ARLOCK,
      M_AXI_ARCACHE => M_AXI_ARCACHE,
      M_AXI_ARQOS   => M_AXI_ARQOS,
      M_AXI_ARPROT  => M_AXI_ARPROT,
      M_AXI_RVALID  => M_AXI_RVALID,
      M_AXI_RREADY  => M_AXI_RREADY,
      M_AXI_RID     => M_AXI_RID,
      M_AXI_RDATA   => M_AXI_RDATA,
      M_AXI_RRESP   => M_AXI_RRESP,
      M_AXI_RLAST   => M_AXI_RLAST
    );

end architecture aximm_cross_bar_1_0_arch;
