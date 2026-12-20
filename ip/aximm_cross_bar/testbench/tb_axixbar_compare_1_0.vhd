--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  tb_axixbar_compare_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Compares axixbar_1_0 (VHDL) with axixbar.v (WB2AXIP), cycle by cycle
--
-- Both crossbars get the same inputs. Every output of the two is compared in every clock
-- cycle, at the falling edge, so that combinational outputs have settled. Needs a mixed
-- language simulator.
--
-- One process drives everything. On the master side it keeps, per master, a queue of write
-- bursts and a queue of read bursts and sends them as an AXI4 master would: valid stays
-- high and the payload stays the same until ready, write data may come before its address.
-- On the slave side it answers, per slave, the bursts that came out of the crossbar: one B
-- per write burst after its last data beat, the read beats with RLAST on the last one.
-- How often each valid and ready is given is set by percentages. The handshakes are taken
-- from the outputs of the Verilog crossbar.
--
--   random           bursts with random ID, length and address (each slave, and addresses
--                    of no slave) from all masters at once, random back-pressure everywhere,
--                    random responses including errors, the percentages change every few
--                    hundred cycles, a reset now and then. AWQOS is random; with OPT_QOS that
--                    is so only for the first quarter, see pick_qos. At the end it checks that every
--                    master reached every slave, that masters competed for a slave and that
--                    everything was answered.
--   arbitration      all masters ask for the same slave in the same cycle, and one, two and
--                    three cycles apart
--   linger           one master, same slave again after 0 to OPT_LINGER+4 idle cycles, then
--                    another slave, then another master to the first slave
--   decode_error     bursts of several lengths to an address of no slave, with and without
--                    back-pressure on the responses
--   max_outstanding  the slaves hold back their responses until the masters have reached
--                    the maximum number of bursts without a response
--   reset_mid_burst  a reset 2 to 24 cycles after bursts have started
--
-- g_map picks the address map:
--   0  slave k has the addresses whose top four bits are k, the rest belongs to no slave
--   1  as 0, but slave 0 is the default slave (mask zero): no address is without a slave
--   2  slave k has the addresses whose top g_aw/2-1 bits are k (for one slave, 64 bits:
--      address 0, mask FFFFFFFE00000000, as used with the DDR memories)
--------------------------------------------------------------------------------
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA.
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib;
context vunit_lib.vunit_context;

library osvvm;
use osvvm.RandomPkg.all;

library siriushdl;
library wb2axip;

entity tb_axixbar_compare_1_0 is
  generic (
    runner_cfg   : string;
    g_nm         : natural := 2;
    g_ns         : natural := 1;
    g_aw         : natural := 64;
    g_dw         : natural := 512;
    g_iw         : natural := 4;
    g_linger     : natural := 8;
    g_lgmaxburst : natural := 3;
    g_lowpower   : natural := 0;
    g_qos        : natural := 0;
    g_map        : natural := 2;
    g_cycles     : natural := 40000
  );
end entity tb_axixbar_compare_1_0;

architecture tb of tb_axixbar_compare_1_0 is

  component axixbar
    generic (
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
    port (
      S_AXI_ACLK    : in  std_logic;
      S_AXI_ARESETN : in  std_logic;
      S_AXI_AWVALID : in  std_logic_vector(NM-1 downto 0);
      S_AXI_AWREADY : out std_logic_vector(NM-1 downto 0);
      S_AXI_AWID    : in  std_logic_vector(NM*C_AXI_ID_WIDTH-1 downto 0);
      S_AXI_AWADDR  : in  std_logic_vector(NM*C_AXI_ADDR_WIDTH-1 downto 0);
      S_AXI_AWLEN   : in  std_logic_vector(NM*8-1 downto 0);
      S_AXI_AWSIZE  : in  std_logic_vector(NM*3-1 downto 0);
      S_AXI_AWBURST : in  std_logic_vector(NM*2-1 downto 0);
      S_AXI_AWLOCK  : in  std_logic_vector(NM-1 downto 0);
      S_AXI_AWCACHE : in  std_logic_vector(NM*4-1 downto 0);
      S_AXI_AWPROT  : in  std_logic_vector(NM*3-1 downto 0);
      S_AXI_AWQOS   : in  std_logic_vector(NM*4-1 downto 0);
      S_AXI_WVALID  : in  std_logic_vector(NM-1 downto 0);
      S_AXI_WREADY  : out std_logic_vector(NM-1 downto 0);
      S_AXI_WDATA   : in  std_logic_vector(NM*C_AXI_DATA_WIDTH-1 downto 0);
      S_AXI_WSTRB   : in  std_logic_vector(NM*C_AXI_DATA_WIDTH/8-1 downto 0);
      S_AXI_WLAST   : in  std_logic_vector(NM-1 downto 0);
      S_AXI_BVALID  : out std_logic_vector(NM-1 downto 0);
      S_AXI_BREADY  : in  std_logic_vector(NM-1 downto 0);
      S_AXI_BID     : out std_logic_vector(NM*C_AXI_ID_WIDTH-1 downto 0);
      S_AXI_BRESP   : out std_logic_vector(NM*2-1 downto 0);
      S_AXI_ARVALID : in  std_logic_vector(NM-1 downto 0);
      S_AXI_ARREADY : out std_logic_vector(NM-1 downto 0);
      S_AXI_ARID    : in  std_logic_vector(NM*C_AXI_ID_WIDTH-1 downto 0);
      S_AXI_ARADDR  : in  std_logic_vector(NM*C_AXI_ADDR_WIDTH-1 downto 0);
      S_AXI_ARLEN   : in  std_logic_vector(NM*8-1 downto 0);
      S_AXI_ARSIZE  : in  std_logic_vector(NM*3-1 downto 0);
      S_AXI_ARBURST : in  std_logic_vector(NM*2-1 downto 0);
      S_AXI_ARLOCK  : in  std_logic_vector(NM-1 downto 0);
      S_AXI_ARCACHE : in  std_logic_vector(NM*4-1 downto 0);
      S_AXI_ARPROT  : in  std_logic_vector(NM*3-1 downto 0);
      S_AXI_ARQOS   : in  std_logic_vector(NM*4-1 downto 0);
      S_AXI_RVALID  : out std_logic_vector(NM-1 downto 0);
      S_AXI_RREADY  : in  std_logic_vector(NM-1 downto 0);
      S_AXI_RID     : out std_logic_vector(NM*C_AXI_ID_WIDTH-1 downto 0);
      S_AXI_RDATA   : out std_logic_vector(NM*C_AXI_DATA_WIDTH-1 downto 0);
      S_AXI_RRESP   : out std_logic_vector(NM*2-1 downto 0);
      S_AXI_RLAST   : out std_logic_vector(NM-1 downto 0);
      M_AXI_AWVALID : out std_logic_vector(NS-1 downto 0);
      M_AXI_AWREADY : in  std_logic_vector(NS-1 downto 0);
      M_AXI_AWID    : out std_logic_vector(NS*C_AXI_ID_WIDTH-1 downto 0);
      M_AXI_AWADDR  : out std_logic_vector(NS*C_AXI_ADDR_WIDTH-1 downto 0);
      M_AXI_AWLEN   : out std_logic_vector(NS*8-1 downto 0);
      M_AXI_AWSIZE  : out std_logic_vector(NS*3-1 downto 0);
      M_AXI_AWBURST : out std_logic_vector(NS*2-1 downto 0);
      M_AXI_AWLOCK  : out std_logic_vector(NS-1 downto 0);
      M_AXI_AWCACHE : out std_logic_vector(NS*4-1 downto 0);
      M_AXI_AWPROT  : out std_logic_vector(NS*3-1 downto 0);
      M_AXI_AWQOS   : out std_logic_vector(NS*4-1 downto 0);
      M_AXI_WVALID  : out std_logic_vector(NS-1 downto 0);
      M_AXI_WREADY  : in  std_logic_vector(NS-1 downto 0);
      M_AXI_WDATA   : out std_logic_vector(NS*C_AXI_DATA_WIDTH-1 downto 0);
      M_AXI_WSTRB   : out std_logic_vector(NS*C_AXI_DATA_WIDTH/8-1 downto 0);
      M_AXI_WLAST   : out std_logic_vector(NS-1 downto 0);
      M_AXI_BVALID  : in  std_logic_vector(NS-1 downto 0);
      M_AXI_BREADY  : out std_logic_vector(NS-1 downto 0);
      M_AXI_BID     : in  std_logic_vector(NS*C_AXI_ID_WIDTH-1 downto 0);
      M_AXI_BRESP   : in  std_logic_vector(NS*2-1 downto 0);
      M_AXI_ARVALID : out std_logic_vector(NS-1 downto 0);
      M_AXI_ARREADY : in  std_logic_vector(NS-1 downto 0);
      M_AXI_ARID    : out std_logic_vector(NS*C_AXI_ID_WIDTH-1 downto 0);
      M_AXI_ARADDR  : out std_logic_vector(NS*C_AXI_ADDR_WIDTH-1 downto 0);
      M_AXI_ARLEN   : out std_logic_vector(NS*8-1 downto 0);
      M_AXI_ARSIZE  : out std_logic_vector(NS*3-1 downto 0);
      M_AXI_ARBURST : out std_logic_vector(NS*2-1 downto 0);
      M_AXI_ARLOCK  : out std_logic_vector(NS-1 downto 0);
      M_AXI_ARCACHE : out std_logic_vector(NS*4-1 downto 0);
      M_AXI_ARQOS   : out std_logic_vector(NS*4-1 downto 0);
      M_AXI_ARPROT  : out std_logic_vector(NS*3-1 downto 0);
      M_AXI_RVALID  : in  std_logic_vector(NS-1 downto 0);
      M_AXI_RREADY  : out std_logic_vector(NS-1 downto 0);
      M_AXI_RID     : in  std_logic_vector(NS*C_AXI_ID_WIDTH-1 downto 0);
      M_AXI_RDATA   : in  std_logic_vector(NS*C_AXI_DATA_WIDTH-1 downto 0);
      M_AXI_RRESP   : in  std_logic_vector(NS*2-1 downto 0);
      M_AXI_RLAST   : in  std_logic_vector(NS-1 downto 0)
    );
  end component;

  -- Short names
  constant c_nm : natural := g_nm;
  constant c_ns : natural := g_ns;
  constant c_aw : natural := g_aw;
  constant c_dw : natural := g_dw;
  constant c_iw : natural := g_iw;
  constant c_sw : natural := g_dw/8;

  -- The address (mask = false) or the mask (mask = true) of all slaves
  function f_map(mask : boolean) return std_logic_vector is
    variable r : std_logic_vector(c_ns*c_aw-1 downto 0) := (others => '0');
    variable w : natural := 4;
    variable a : std_logic_vector(c_aw-1 downto 0);
  begin
    if g_map = 2 then
      w := c_aw/2 - 1;
    end if;
    for k in 0 to c_ns-1 loop
      a := (others => '0');
      if mask then
        a(c_aw-1 downto c_aw-w) := (others => '1');
      else
        a(c_aw-1 downto c_aw-w) := std_logic_vector(to_unsigned(k, w));
      end if;
      if g_map = 1 and k = 0 then
        a := (others => '0');
      end if;
      r(k*c_aw+c_aw-1 downto k*c_aw) := a;
    end loop;
    return r;
  end function;

  constant c_slave_addr : std_logic_vector(c_ns*c_aw-1 downto 0) := f_map(false);
  constant c_slave_mask : std_logic_vector(c_ns*c_aw-1 downto 0) := f_map(true);
  -- There are addresses that belong to no slave
  constant c_has_hole   : boolean := (g_map = 0 and c_ns < 16) or g_map = 2;

  -- The slave that the address belongs to, c_ns for none
  function f_decode(a : std_logic_vector(c_aw-1 downto 0)) return natural is
  begin
    for k in c_ns-1 downto 0 loop
      if ((a xor c_slave_addr(k*c_aw+c_aw-1 downto k*c_aw)) and c_slave_mask(k*c_aw+c_aw-1 downto k*c_aw))
         = (c_aw-1 downto 0 => '0') then
        return k;
      end if;
    end loop;
    return c_ns;
  end function;

  constant c_clk_period : time := 10 ns;

  signal clk       : std_logic := '0';
  signal test_done : boolean := false;

  -- Inputs of both crossbars. The reset starts undefined, as it does behind a register.
  signal resetn    : std_logic := 'U';
  signal s_awvalid : std_logic_vector(c_nm-1 downto 0)      := (others => '0');
  signal s_awid    : std_logic_vector(c_nm*c_iw-1 downto 0) := (others => '0');
  signal s_awaddr  : std_logic_vector(c_nm*c_aw-1 downto 0) := (others => '0');
  signal s_awlen   : std_logic_vector(c_nm*8-1 downto 0)    := (others => '0');
  signal s_awsize  : std_logic_vector(c_nm*3-1 downto 0)    := (others => '0');
  signal s_awburst : std_logic_vector(c_nm*2-1 downto 0)    := (others => '0');
  signal s_awlock  : std_logic_vector(c_nm-1 downto 0)      := (others => '0');
  signal s_awcache : std_logic_vector(c_nm*4-1 downto 0)    := (others => '0');
  signal s_awprot  : std_logic_vector(c_nm*3-1 downto 0)    := (others => '0');
  signal s_awqos   : std_logic_vector(c_nm*4-1 downto 0)    := (others => '0');
  signal s_wvalid  : std_logic_vector(c_nm-1 downto 0)      := (others => '0');
  signal s_wdata   : std_logic_vector(c_nm*c_dw-1 downto 0) := (others => '0');
  signal s_wstrb   : std_logic_vector(c_nm*c_sw-1 downto 0) := (others => '0');
  signal s_wlast   : std_logic_vector(c_nm-1 downto 0)      := (others => '0');
  signal s_bready  : std_logic_vector(c_nm-1 downto 0)      := (others => '0');
  signal s_arvalid : std_logic_vector(c_nm-1 downto 0)      := (others => '0');
  signal s_arid    : std_logic_vector(c_nm*c_iw-1 downto 0) := (others => '0');
  signal s_araddr  : std_logic_vector(c_nm*c_aw-1 downto 0) := (others => '0');
  signal s_arlen   : std_logic_vector(c_nm*8-1 downto 0)    := (others => '0');
  signal s_arsize  : std_logic_vector(c_nm*3-1 downto 0)    := (others => '0');
  signal s_arburst : std_logic_vector(c_nm*2-1 downto 0)    := (others => '0');
  signal s_arlock  : std_logic_vector(c_nm-1 downto 0)      := (others => '0');
  signal s_arcache : std_logic_vector(c_nm*4-1 downto 0)    := (others => '0');
  signal s_arprot  : std_logic_vector(c_nm*3-1 downto 0)    := (others => '0');
  signal s_arqos   : std_logic_vector(c_nm*4-1 downto 0)    := (others => '0');
  signal s_rready  : std_logic_vector(c_nm-1 downto 0)      := (others => '0');
  signal m_awready : std_logic_vector(c_ns-1 downto 0)      := (others => '0');
  signal m_wready  : std_logic_vector(c_ns-1 downto 0)      := (others => '0');
  signal m_bvalid  : std_logic_vector(c_ns-1 downto 0)      := (others => '0');
  signal m_bid     : std_logic_vector(c_ns*c_iw-1 downto 0) := (others => '0');
  signal m_bresp   : std_logic_vector(c_ns*2-1 downto 0)    := (others => '0');
  signal m_arready : std_logic_vector(c_ns-1 downto 0)      := (others => '0');
  signal m_rvalid  : std_logic_vector(c_ns-1 downto 0)      := (others => '0');
  signal m_rid     : std_logic_vector(c_ns*c_iw-1 downto 0) := (others => '0');
  signal m_rdata   : std_logic_vector(c_ns*c_dw-1 downto 0) := (others => '0');
  signal m_rresp   : std_logic_vector(c_ns*2-1 downto 0)    := (others => '0');
  signal m_rlast   : std_logic_vector(c_ns-1 downto 0)      := (others => '0');

  -- Outputs: v_ of the Verilog crossbar, h_ of the VHDL crossbar
  signal v_s_awready, h_s_awready : std_logic_vector(c_nm-1 downto 0);
  signal v_s_wready,  h_s_wready  : std_logic_vector(c_nm-1 downto 0);
  signal v_s_bvalid,  h_s_bvalid  : std_logic_vector(c_nm-1 downto 0);
  signal v_s_bid,     h_s_bid     : std_logic_vector(c_nm*c_iw-1 downto 0);
  signal v_s_bresp,   h_s_bresp   : std_logic_vector(c_nm*2-1 downto 0);
  signal v_s_arready, h_s_arready : std_logic_vector(c_nm-1 downto 0);
  signal v_s_rvalid,  h_s_rvalid  : std_logic_vector(c_nm-1 downto 0);
  signal v_s_rid,     h_s_rid     : std_logic_vector(c_nm*c_iw-1 downto 0);
  signal v_s_rdata,   h_s_rdata   : std_logic_vector(c_nm*c_dw-1 downto 0);
  signal v_s_rresp,   h_s_rresp   : std_logic_vector(c_nm*2-1 downto 0);
  signal v_s_rlast,   h_s_rlast   : std_logic_vector(c_nm-1 downto 0);
  signal v_m_awvalid, h_m_awvalid : std_logic_vector(c_ns-1 downto 0);
  signal v_m_awid,    h_m_awid    : std_logic_vector(c_ns*c_iw-1 downto 0);
  signal v_m_awaddr,  h_m_awaddr  : std_logic_vector(c_ns*c_aw-1 downto 0);
  signal v_m_awlen,   h_m_awlen   : std_logic_vector(c_ns*8-1 downto 0);
  signal v_m_awsize,  h_m_awsize  : std_logic_vector(c_ns*3-1 downto 0);
  signal v_m_awburst, h_m_awburst : std_logic_vector(c_ns*2-1 downto 0);
  signal v_m_awlock,  h_m_awlock  : std_logic_vector(c_ns-1 downto 0);
  signal v_m_awcache, h_m_awcache : std_logic_vector(c_ns*4-1 downto 0);
  signal v_m_awprot,  h_m_awprot  : std_logic_vector(c_ns*3-1 downto 0);
  signal v_m_awqos,   h_m_awqos   : std_logic_vector(c_ns*4-1 downto 0);
  signal v_m_wvalid,  h_m_wvalid  : std_logic_vector(c_ns-1 downto 0);
  signal v_m_wdata,   h_m_wdata   : std_logic_vector(c_ns*c_dw-1 downto 0);
  signal v_m_wstrb,   h_m_wstrb   : std_logic_vector(c_ns*c_sw-1 downto 0);
  signal v_m_wlast,   h_m_wlast   : std_logic_vector(c_ns-1 downto 0);
  signal v_m_bready,  h_m_bready  : std_logic_vector(c_ns-1 downto 0);
  signal v_m_arvalid, h_m_arvalid : std_logic_vector(c_ns-1 downto 0);
  signal v_m_arid,    h_m_arid    : std_logic_vector(c_ns*c_iw-1 downto 0);
  signal v_m_araddr,  h_m_araddr  : std_logic_vector(c_ns*c_aw-1 downto 0);
  signal v_m_arlen,   h_m_arlen   : std_logic_vector(c_ns*8-1 downto 0);
  signal v_m_arsize,  h_m_arsize  : std_logic_vector(c_ns*3-1 downto 0);
  signal v_m_arburst, h_m_arburst : std_logic_vector(c_ns*2-1 downto 0);
  signal v_m_arlock,  h_m_arlock  : std_logic_vector(c_ns-1 downto 0);
  signal v_m_arcache, h_m_arcache : std_logic_vector(c_ns*4-1 downto 0);
  signal v_m_arqos,   h_m_arqos   : std_logic_vector(c_ns*4-1 downto 0);
  signal v_m_arprot,  h_m_arprot  : std_logic_vector(c_ns*3-1 downto 0);
  signal v_m_rready,  h_m_rready  : std_logic_vector(c_ns-1 downto 0);

  signal cycles_compared : natural := 0;

  -- Bits that are not 0 or 1 count as equal to each other: Verilog shows X where VHDL shows U
  function f_same(a, b : std_logic_vector) return boolean is
    variable xa : std_logic_vector(a'length-1 downto 0) := to_x01(a);
    variable xb : std_logic_vector(b'length-1 downto 0) := to_x01(b);
  begin
    return xa = xb;
  end function;

  function f_sl(b : boolean) return std_logic is
  begin
    if b then return '1'; end if;
    return '0';
  end function;

begin

  clk <= not clk after c_clk_period/2 when not test_done;

  verilog_inst : component axixbar
    generic map (
      C_AXI_DATA_WIDTH => c_dw, C_AXI_ADDR_WIDTH => c_aw, C_AXI_ID_WIDTH => c_iw,
      NM => c_nm, NS => c_ns, SLAVE_ADDR => c_slave_addr, SLAVE_MASK => c_slave_mask,
      OPT_LOWPOWER => g_lowpower, OPT_LINGER => g_linger, OPT_QOS => g_qos, LGMAXBURST => g_lgmaxburst)
    port map (
      S_AXI_ACLK => clk, S_AXI_ARESETN => resetn,
      S_AXI_AWVALID => s_awvalid, S_AXI_AWREADY => v_s_awready, S_AXI_AWID => s_awid,
      S_AXI_AWADDR => s_awaddr, S_AXI_AWLEN => s_awlen, S_AXI_AWSIZE => s_awsize,
      S_AXI_AWBURST => s_awburst, S_AXI_AWLOCK => s_awlock, S_AXI_AWCACHE => s_awcache,
      S_AXI_AWPROT => s_awprot, S_AXI_AWQOS => s_awqos,
      S_AXI_WVALID => s_wvalid, S_AXI_WREADY => v_s_wready, S_AXI_WDATA => s_wdata,
      S_AXI_WSTRB => s_wstrb, S_AXI_WLAST => s_wlast,
      S_AXI_BVALID => v_s_bvalid, S_AXI_BREADY => s_bready, S_AXI_BID => v_s_bid, S_AXI_BRESP => v_s_bresp,
      S_AXI_ARVALID => s_arvalid, S_AXI_ARREADY => v_s_arready, S_AXI_ARID => s_arid,
      S_AXI_ARADDR => s_araddr, S_AXI_ARLEN => s_arlen, S_AXI_ARSIZE => s_arsize,
      S_AXI_ARBURST => s_arburst, S_AXI_ARLOCK => s_arlock, S_AXI_ARCACHE => s_arcache,
      S_AXI_ARPROT => s_arprot, S_AXI_ARQOS => s_arqos,
      S_AXI_RVALID => v_s_rvalid, S_AXI_RREADY => s_rready, S_AXI_RID => v_s_rid,
      S_AXI_RDATA => v_s_rdata, S_AXI_RRESP => v_s_rresp, S_AXI_RLAST => v_s_rlast,
      M_AXI_AWVALID => v_m_awvalid, M_AXI_AWREADY => m_awready, M_AXI_AWID => v_m_awid,
      M_AXI_AWADDR => v_m_awaddr, M_AXI_AWLEN => v_m_awlen, M_AXI_AWSIZE => v_m_awsize,
      M_AXI_AWBURST => v_m_awburst, M_AXI_AWLOCK => v_m_awlock, M_AXI_AWCACHE => v_m_awcache,
      M_AXI_AWPROT => v_m_awprot, M_AXI_AWQOS => v_m_awqos,
      M_AXI_WVALID => v_m_wvalid, M_AXI_WREADY => m_wready, M_AXI_WDATA => v_m_wdata,
      M_AXI_WSTRB => v_m_wstrb, M_AXI_WLAST => v_m_wlast,
      M_AXI_BVALID => m_bvalid, M_AXI_BREADY => v_m_bready, M_AXI_BID => m_bid, M_AXI_BRESP => m_bresp,
      M_AXI_ARVALID => v_m_arvalid, M_AXI_ARREADY => m_arready, M_AXI_ARID => v_m_arid,
      M_AXI_ARADDR => v_m_araddr, M_AXI_ARLEN => v_m_arlen, M_AXI_ARSIZE => v_m_arsize,
      M_AXI_ARBURST => v_m_arburst, M_AXI_ARLOCK => v_m_arlock, M_AXI_ARCACHE => v_m_arcache,
      M_AXI_ARQOS => v_m_arqos, M_AXI_ARPROT => v_m_arprot,
      M_AXI_RVALID => m_rvalid, M_AXI_RREADY => v_m_rready, M_AXI_RID => m_rid,
      M_AXI_RDATA => m_rdata, M_AXI_RRESP => m_rresp, M_AXI_RLAST => m_rlast);

  vhdl_inst : entity siriushdl.axixbar_1_0
    generic map (
      C_AXI_DATA_WIDTH => c_dw, C_AXI_ADDR_WIDTH => c_aw, C_AXI_ID_WIDTH => c_iw,
      NM => c_nm, NS => c_ns, SLAVE_ADDR => c_slave_addr, SLAVE_MASK => c_slave_mask,
      OPT_LOWPOWER => g_lowpower, OPT_LINGER => g_linger, OPT_QOS => g_qos, LGMAXBURST => g_lgmaxburst)
    port map (
      S_AXI_ACLK => clk, S_AXI_ARESETN => resetn,
      S_AXI_AWVALID => s_awvalid, S_AXI_AWREADY => h_s_awready, S_AXI_AWID => s_awid,
      S_AXI_AWADDR => s_awaddr, S_AXI_AWLEN => s_awlen, S_AXI_AWSIZE => s_awsize,
      S_AXI_AWBURST => s_awburst, S_AXI_AWLOCK => s_awlock, S_AXI_AWCACHE => s_awcache,
      S_AXI_AWPROT => s_awprot, S_AXI_AWQOS => s_awqos,
      S_AXI_WVALID => s_wvalid, S_AXI_WREADY => h_s_wready, S_AXI_WDATA => s_wdata,
      S_AXI_WSTRB => s_wstrb, S_AXI_WLAST => s_wlast,
      S_AXI_BVALID => h_s_bvalid, S_AXI_BREADY => s_bready, S_AXI_BID => h_s_bid, S_AXI_BRESP => h_s_bresp,
      S_AXI_ARVALID => s_arvalid, S_AXI_ARREADY => h_s_arready, S_AXI_ARID => s_arid,
      S_AXI_ARADDR => s_araddr, S_AXI_ARLEN => s_arlen, S_AXI_ARSIZE => s_arsize,
      S_AXI_ARBURST => s_arburst, S_AXI_ARLOCK => s_arlock, S_AXI_ARCACHE => s_arcache,
      S_AXI_ARPROT => s_arprot, S_AXI_ARQOS => s_arqos,
      S_AXI_RVALID => h_s_rvalid, S_AXI_RREADY => s_rready, S_AXI_RID => h_s_rid,
      S_AXI_RDATA => h_s_rdata, S_AXI_RRESP => h_s_rresp, S_AXI_RLAST => h_s_rlast,
      M_AXI_AWVALID => h_m_awvalid, M_AXI_AWREADY => m_awready, M_AXI_AWID => h_m_awid,
      M_AXI_AWADDR => h_m_awaddr, M_AXI_AWLEN => h_m_awlen, M_AXI_AWSIZE => h_m_awsize,
      M_AXI_AWBURST => h_m_awburst, M_AXI_AWLOCK => h_m_awlock, M_AXI_AWCACHE => h_m_awcache,
      M_AXI_AWPROT => h_m_awprot, M_AXI_AWQOS => h_m_awqos,
      M_AXI_WVALID => h_m_wvalid, M_AXI_WREADY => m_wready, M_AXI_WDATA => h_m_wdata,
      M_AXI_WSTRB => h_m_wstrb, M_AXI_WLAST => h_m_wlast,
      M_AXI_BVALID => m_bvalid, M_AXI_BREADY => h_m_bready, M_AXI_BID => m_bid, M_AXI_BRESP => m_bresp,
      M_AXI_ARVALID => h_m_arvalid, M_AXI_ARREADY => m_arready, M_AXI_ARID => h_m_arid,
      M_AXI_ARADDR => h_m_araddr, M_AXI_ARLEN => h_m_arlen, M_AXI_ARSIZE => h_m_arsize,
      M_AXI_ARBURST => h_m_arburst, M_AXI_ARLOCK => h_m_arlock, M_AXI_ARCACHE => h_m_arcache,
      M_AXI_ARQOS => h_m_arqos, M_AXI_ARPROT => h_m_arprot,
      M_AXI_RVALID => m_rvalid, M_AXI_RREADY => h_m_rready, M_AXI_RID => m_rid,
      M_AXI_RDATA => m_rdata, M_AXI_RRESP => m_rresp, M_AXI_RLAST => m_rlast);

  ------------------------------------------------------------------------------
  -- The comparison, in every cycle
  ------------------------------------------------------------------------------
  compare_proc : process(clk)
    procedure cmp(name : string; v, h : std_logic_vector) is
    begin
      if not f_same(v, h) then
        check(false, name & " differs in cycle " & to_string(cycles_compared) & ": Verilog " & to_hstring(v) & " VHDL " & to_hstring(h));
      end if;
    end procedure;
  begin
    if falling_edge(clk) then
      cmp("S_AXI_AWREADY", v_s_awready, h_s_awready);
      cmp("S_AXI_WREADY", v_s_wready, h_s_wready);
      cmp("S_AXI_BVALID", v_s_bvalid, h_s_bvalid);
      cmp("S_AXI_BID", v_s_bid, h_s_bid);
      cmp("S_AXI_BRESP", v_s_bresp, h_s_bresp);
      cmp("S_AXI_ARREADY", v_s_arready, h_s_arready);
      cmp("S_AXI_RVALID", v_s_rvalid, h_s_rvalid);
      cmp("S_AXI_RID", v_s_rid, h_s_rid);
      cmp("S_AXI_RDATA", v_s_rdata, h_s_rdata);
      cmp("S_AXI_RRESP", v_s_rresp, h_s_rresp);
      cmp("S_AXI_RLAST", v_s_rlast, h_s_rlast);
      cmp("M_AXI_AWVALID", v_m_awvalid, h_m_awvalid);
      cmp("M_AXI_AWID", v_m_awid, h_m_awid);
      cmp("M_AXI_AWADDR", v_m_awaddr, h_m_awaddr);
      cmp("M_AXI_AWLEN", v_m_awlen, h_m_awlen);
      cmp("M_AXI_AWSIZE", v_m_awsize, h_m_awsize);
      cmp("M_AXI_AWBURST", v_m_awburst, h_m_awburst);
      cmp("M_AXI_AWLOCK", v_m_awlock, h_m_awlock);
      cmp("M_AXI_AWCACHE", v_m_awcache, h_m_awcache);
      cmp("M_AXI_AWPROT", v_m_awprot, h_m_awprot);
      cmp("M_AXI_AWQOS", v_m_awqos, h_m_awqos);
      cmp("M_AXI_WVALID", v_m_wvalid, h_m_wvalid);
      cmp("M_AXI_WDATA", v_m_wdata, h_m_wdata);
      cmp("M_AXI_WSTRB", v_m_wstrb, h_m_wstrb);
      cmp("M_AXI_WLAST", v_m_wlast, h_m_wlast);
      cmp("M_AXI_BREADY", v_m_bready, h_m_bready);
      cmp("M_AXI_ARVALID", v_m_arvalid, h_m_arvalid);
      cmp("M_AXI_ARID", v_m_arid, h_m_arid);
      cmp("M_AXI_ARADDR", v_m_araddr, h_m_araddr);
      cmp("M_AXI_ARLEN", v_m_arlen, h_m_arlen);
      cmp("M_AXI_ARSIZE", v_m_arsize, h_m_arsize);
      cmp("M_AXI_ARBURST", v_m_arburst, h_m_arburst);
      cmp("M_AXI_ARLOCK", v_m_arlock, h_m_arlock);
      cmp("M_AXI_ARCACHE", v_m_arcache, h_m_arcache);
      cmp("M_AXI_ARQOS", v_m_arqos, h_m_arqos);
      cmp("M_AXI_ARPROT", v_m_arprot, h_m_arprot);
      cmp("M_AXI_RREADY", v_m_rready, h_m_rready);
      cycles_compared <= cycles_compared + 1;
    end if;
  end process compare_proc;

  ------------------------------------------------------------------------------
  -- Stimulus: the masters, the slaves and the tests
  ------------------------------------------------------------------------------
  main : process
    constant c_qd  : natural := 64;  -- depth of every queue
    constant c_max : natural := 2**g_lgmaxburst - 1;

    -- How often things happen, in percent per cycle
    type t_cfg is record
      gen_w, gen_r         : natural;  -- a master makes up a new write, read burst
      aw, w, ar            : natural;  -- a master presents a waiting address, data beat
      bready, rready       : natural;  -- a master is ready for a response
      s_awready, s_wready  : natural;  -- a slave is ready
      s_arready            : natural;
      s_b, s_r             : natural;  -- a slave presents a waiting response
      hole                 : natural;  -- a new burst goes to an address of no slave
      hot                  : integer;  -- a slave that gets more bursts than the others, -1: none
      hot_pct              : natural;
      long                 : natural;  -- a new burst is longer than 16 beats
    end record;
    constant c_cfg_fast : t_cfg := (gen_w => 0, gen_r => 0, aw => 100, w => 100, ar => 100, bready => 100,
                                    rready => 100, s_awready => 100, s_wready => 100, s_arready => 100,
                                    s_b => 100, s_r => 100, hole => 0, hot => -1, hot_pct => 0, long => 0);
    variable cfg : t_cfg := c_cfg_fast;

    type t_burst is record
      id   : std_logic_vector(c_iw-1 downto 0);
      addr : std_logic_vector(c_aw-1 downto 0);
      len  : natural;
      tgt  : natural;  -- the slave, c_ns for none
    end record;
    type t_burst_q is array (0 to c_nm-1, 0 to c_qd-1) of t_burst;
    type t_nat_q   is array (natural range <>, natural range <>) of natural;
    type t_id_q    is array (0 to c_ns-1, 0 to c_qd-1) of std_logic_vector(c_iw-1 downto 0);
    type t_nat_m   is array (0 to c_nm-1) of natural;
    type t_int_m   is array (0 to c_nm-1) of integer;
    type t_bool_m  is array (0 to c_nm-1) of boolean;
    type t_nat_s   is array (0 to c_ns-1) of natural;
    type t_bool_s  is array (0 to c_ns-1) of boolean;

    variable rnd : RandomPType;

    -- The masters. A queue holds the entries from _rd up to _wr (both count up forever).
    variable awq          : t_burst_q;
    variable aw_wr, aw_rd : t_nat_m := (others => 0);
    variable wq           : t_nat_q(0 to c_nm-1, 0 to c_qd-1);  -- the lengths
    variable w_wr, w_rd   : t_nat_m := (others => 0);
    variable w_beat       : t_nat_m := (others => 0);
    variable arq          : t_burst_q;
    variable ar_wr, ar_rd : t_nat_m := (others => 0);
    variable awv, wv, arv : t_bool_m := (others => false);  -- valid is high
    variable w_out, r_out : t_int_m := (others => 0);       -- bursts accepted and not answered

    -- The slaves
    variable sl_aw_id             : t_id_q;
    variable sl_aw, sl_wl, sl_b   : t_nat_s := (others => 0);  -- AW taken, last W taken, B given
    variable sl_ar_id             : t_id_q;
    variable sl_ar_len            : t_nat_q(0 to c_ns-1, 0 to c_qd-1);
    variable sl_ar, sl_r          : t_nat_s := (others => 0);  -- AR taken, read bursts finished
    variable sl_r_beat            : t_nat_s := (others => 0);
    variable sl_bv, sl_rv         : t_bool_s := (others => false);

    variable rst_cnt     : natural := 3;
    variable qos_ordered : boolean := true;

    -- What happened
    variable aw_hs, ar_hs     : t_nat_q(0 to c_nm-1, 0 to c_ns) := (others => (others => 0));
    variable b_hs, b_err      : t_nat_m := (others => 0);
    variable rl_hs, r_err     : t_nat_m := (others => 0);
    variable contention_w     : natural := 0;
    variable contention_r     : natural := 0;
    variable resets           : natural := 0;
    variable sl_w_max         : natural := 0;
    variable sl_r_max         : natural := 0;
    variable hole_w, hole_r   : natural := 0;

    impure function chance(pct : natural) return boolean is
    begin
      return rnd.RandInt(0, 99) < pct;
    end function;

    -- A random address of slave t, or of no slave for t = c_ns (if there is such an address)
    impure function f_addr_of(t : natural) return std_logic_vector is
      variable r : std_logic_vector(c_aw-1 downto 0);
    begin
      for try in 0 to 199 loop
        r := rnd.RandSlv(c_aw);
        if t < c_ns then
          r := (r and not c_slave_mask(t*c_aw+c_aw-1 downto t*c_aw)) or c_slave_addr(t*c_aw+c_aw-1 downto t*c_aw);
        end if;
        exit when f_decode(r) = t;
      end loop;
      return r;
    end function;

    impure function pick_tgt return natural is
    begin
      if c_has_hole and chance(cfg.hole) then
        return c_ns;
      elsif cfg.hot >= 0 and chance(cfg.hot_pct) then
        return cfg.hot;
      end if;
      return rnd.RandInt(0, c_ns-1);
    end function;

    impure function pick_len return natural is
      variable r : natural := rnd.RandInt(0, 99);
    begin
      if r < cfg.long then
        return rnd.RandInt(16, 255);
      elsif r < 50 then
        return 0;
      elsif r < 80 then
        return rnd.RandInt(1, 3);
      end if;
      return rnd.RandInt(4, 15);
    end function;

    -- AWQOS of master n. With OPT_QOS the Verilog crossbar (and so the VHDL one) gets stuck for
    -- good when a master asks for the same slave as a master with a higher number and a higher
    -- QOS: the first is locked out by QOS, the second never gets past the standing request of
    -- the first. With qos_ordered a master never has a lower QOS than a master with a higher
    -- number, so that this does not happen.
    impure function pick_qos(n : natural) return std_logic_vector is
      variable q : integer;
    begin
      if g_qos = 1 and qos_ordered then
        q := 15 - 2*n - rnd.RandInt(0, 1);
        if q < 0 then
          q := 0;
        end if;
        return std_logic_vector(to_unsigned(q, 4));
      end if;
      return rnd.RandSlv(4);
    end function;

    impure function pick_resp return std_logic_vector is
    begin
      if chance(85) then
        return "00";
      end if;
      return rnd.RandSlv(2);
    end function;

    impure function new_burst(t, len : natural) return t_burst is
      variable b : t_burst;
    begin
      b.id   := rnd.RandSlv(c_iw);
      b.addr := f_addr_of(t);
      b.len  := len;
      b.tgt  := f_decode(b.addr);
      return b;
    end function;

    -- Put a write burst, a read burst, of master n to slave t (c_ns: no slave) in its queue
    procedure enqueue_w(n, t, len : natural) is
    begin
      check(aw_wr(n) - aw_rd(n) < c_qd and w_wr(n) - w_rd(n) < c_qd, "testbench: write queue is full");
      awq(n, aw_wr(n) mod c_qd) := new_burst(t, len);
      aw_wr(n) := aw_wr(n) + 1;
      wq(n, w_wr(n) mod c_qd) := len;
      w_wr(n) := w_wr(n) + 1;
    end procedure;

    procedure enqueue_r(n, t, len : natural) is
    begin
      check(ar_wr(n) - ar_rd(n) < c_qd, "testbench: read queue is full");
      arq(n, ar_wr(n) mod c_qd) := new_burst(t, len);
      ar_wr(n) := ar_wr(n) + 1;
    end procedure;

    procedure clear_state is
    begin
      aw_wr := (others => 0); aw_rd := (others => 0);
      w_wr  := (others => 0); w_rd  := (others => 0); w_beat := (others => 0);
      ar_wr := (others => 0); ar_rd := (others => 0);
      awv := (others => false); wv := (others => false); arv := (others => false);
      w_out := (others => 0); r_out := (others => 0);
      sl_aw := (others => 0); sl_wl := (others => 0); sl_b := (others => 0);
      sl_ar := (others => 0); sl_r := (others => 0); sl_r_beat := (others => 0);
      sl_bv := (others => false); sl_rv := (others => false);
      s_awvalid <= (others => '0');
      s_wvalid  <= (others => '0');
      s_arvalid <= (others => '0');
      m_bvalid  <= (others => '0');
      m_rvalid  <= (others => '0');
    end procedure;

    -- Everything sent has been answered and nothing waits to be sent
    impure function is_idle return boolean is
    begin
      for n in 0 to c_nm-1 loop
        if aw_wr(n) /= aw_rd(n) or w_wr(n) /= w_rd(n) or ar_wr(n) /= ar_rd(n) or awv(n) or wv(n) or arv(n)
           or w_out(n) /= 0 or r_out(n) /= 0 then
          return false;
        end if;
      end loop;
      for m in 0 to c_ns-1 loop
        if sl_b(m) /= sl_aw(m) or sl_wl(m) /= sl_aw(m) or sl_r(m) /= sl_ar(m) or sl_bv(m) or sl_rv(m) then
          return false;
        end if;
      end loop;
      return true;
    end function;

    -- One clock cycle of the masters and the slaves
    procedure step is
      variable b    : t_burst;
      variable cw   : natural;
      variable cr   : natural;
    begin
      wait until rising_edge(clk);

      if rst_cnt > 0 then
        -- Reset: everything is forgotten, all valids go low
        rst_cnt := rst_cnt - 1;
        if resetn /= '0' then
          resets := resets + 1;
        end if;
        resetn <= '0';
        clear_state;
        return;
      elsif resetn /= '1' then
        -- The crossbars see the reset at this edge, their outputs are still the old ones
        resetn <= '1';
        return;
      end if;

      for n in 0 to c_nm-1 loop
        -- AW
        if awv(n) and v_s_awready(n) = '1' then
          b := awq(n, aw_rd(n) mod c_qd);
          aw_hs(n, b.tgt) := aw_hs(n, b.tgt) + 1;
          w_out(n) := w_out(n) + 1;
          aw_rd(n) := aw_rd(n) + 1;
          awv(n)   := false;
          s_awvalid(n) <= '0';
        end if;
        if (not awv(n)) and aw_wr(n) /= aw_rd(n) and chance(cfg.aw) then
          b := awq(n, aw_rd(n) mod c_qd);
          s_awid(n*c_iw+c_iw-1 downto n*c_iw)   <= b.id;
          s_awaddr(n*c_aw+c_aw-1 downto n*c_aw) <= b.addr;
          s_awlen(n*8+7 downto n*8)             <= std_logic_vector(to_unsigned(b.len, 8));
          s_awsize(n*3+2 downto n*3)            <= rnd.RandSlv(3);
          s_awburst(n*2+1 downto n*2)           <= rnd.RandSlv(2);
          s_awlock(n)                           <= f_sl(chance(50));
          s_awcache(n*4+3 downto n*4)           <= rnd.RandSlv(4);
          s_awprot(n*3+2 downto n*3)            <= rnd.RandSlv(3);
          s_awqos(n*4+3 downto n*4)             <= pick_qos(n);
          s_awvalid(n) <= '1';
          awv(n)       := true;
        elsif (not awv(n)) and chance(30) then
          -- What the signals carry while valid is low must not matter
          s_awid(n*c_iw+c_iw-1 downto n*c_iw)   <= rnd.RandSlv(c_iw);
          s_awaddr(n*c_aw+c_aw-1 downto n*c_aw) <= rnd.RandSlv(c_aw);
          s_awlen(n*8+7 downto n*8)             <= rnd.RandSlv(8);
          s_awqos(n*4+3 downto n*4)             <= rnd.RandSlv(4);
        end if;

        -- W
        if wv(n) and v_s_wready(n) = '1' then
          if w_beat(n) = wq(n, w_rd(n) mod c_qd) then
            w_rd(n)   := w_rd(n) + 1;
            w_beat(n) := 0;
          else
            w_beat(n) := w_beat(n) + 1;
          end if;
          wv(n) := false;
          s_wvalid(n) <= '0';
        end if;
        if (not wv(n)) and w_wr(n) /= w_rd(n) and chance(cfg.w) then
          s_wdata(n*c_dw+c_dw-1 downto n*c_dw) <= rnd.RandSlv(c_dw);
          s_wstrb(n*c_sw+c_sw-1 downto n*c_sw) <= rnd.RandSlv(c_sw);
          s_wlast(n)  <= f_sl(w_beat(n) = wq(n, w_rd(n) mod c_qd));
          s_wvalid(n) <= '1';
          wv(n)       := true;
        elsif (not wv(n)) and chance(30) then
          s_wdata(n*c_dw+c_dw-1 downto n*c_dw) <= rnd.RandSlv(c_dw);
          s_wlast(n) <= f_sl(chance(50));
        end if;

        -- B
        if v_s_bvalid(n) = '1' and s_bready(n) = '1' then
          b_hs(n)  := b_hs(n) + 1;
          w_out(n) := w_out(n) - 1;
          if v_s_bresp(n*2+1 downto n*2) = "11" then
            b_err(n) := b_err(n) + 1;
          end if;
        end if;
        s_bready(n) <= f_sl(chance(cfg.bready));

        -- AR
        if arv(n) and v_s_arready(n) = '1' then
          b := arq(n, ar_rd(n) mod c_qd);
          ar_hs(n, b.tgt) := ar_hs(n, b.tgt) + 1;
          r_out(n) := r_out(n) + 1;
          ar_rd(n) := ar_rd(n) + 1;
          arv(n)   := false;
          s_arvalid(n) <= '0';
        end if;
        if (not arv(n)) and ar_wr(n) /= ar_rd(n) and chance(cfg.ar) then
          b := arq(n, ar_rd(n) mod c_qd);
          s_arid(n*c_iw+c_iw-1 downto n*c_iw)   <= b.id;
          s_araddr(n*c_aw+c_aw-1 downto n*c_aw) <= b.addr;
          s_arlen(n*8+7 downto n*8)             <= std_logic_vector(to_unsigned(b.len, 8));
          s_arsize(n*3+2 downto n*3)            <= rnd.RandSlv(3);
          s_arburst(n*2+1 downto n*2)           <= rnd.RandSlv(2);
          s_arlock(n)                           <= f_sl(chance(50));
          s_arcache(n*4+3 downto n*4)           <= rnd.RandSlv(4);
          s_arprot(n*3+2 downto n*3)            <= rnd.RandSlv(3);
          s_arqos(n*4+3 downto n*4)             <= rnd.RandSlv(4);
          s_arvalid(n) <= '1';
          arv(n)       := true;
        elsif (not arv(n)) and chance(30) then
          s_arid(n*c_iw+c_iw-1 downto n*c_iw)   <= rnd.RandSlv(c_iw);
          s_araddr(n*c_aw+c_aw-1 downto n*c_aw) <= rnd.RandSlv(c_aw);
          s_arlen(n*8+7 downto n*8)             <= rnd.RandSlv(8);
          s_arqos(n*4+3 downto n*4)             <= rnd.RandSlv(4);
        end if;

        -- R
        if v_s_rvalid(n) = '1' and s_rready(n) = '1' then
          if v_s_rresp(n*2+1 downto n*2) = "11" then
            r_err(n) := r_err(n) + 1;
          end if;
          if v_s_rlast(n) = '1' then
            rl_hs(n) := rl_hs(n) + 1;
            r_out(n) := r_out(n) - 1;
          end if;
        end if;
        s_rready(n) <= f_sl(chance(cfg.rready));

        -- New bursts
        if aw_wr(n) - aw_rd(n) < 4 and w_wr(n) - w_rd(n) < 4 and chance(cfg.gen_w) then
          enqueue_w(n, pick_tgt, pick_len);
        end if;
        if ar_wr(n) - ar_rd(n) < 4 and chance(cfg.gen_r) then
          enqueue_r(n, pick_tgt, pick_len);
        end if;
      end loop;

      for m in 0 to c_ns-1 loop
        -- AW and W
        if v_m_awvalid(m) = '1' and m_awready(m) = '1' then
          sl_aw_id(m, sl_aw(m) mod c_qd) := v_m_awid(m*c_iw+c_iw-1 downto m*c_iw);
          sl_aw(m) := sl_aw(m) + 1;
          if sl_aw(m) - sl_b(m) > sl_w_max then
            sl_w_max := sl_aw(m) - sl_b(m);
          end if;
        end if;
        if v_m_wvalid(m) = '1' and m_wready(m) = '1' and v_m_wlast(m) = '1' then
          sl_wl(m) := sl_wl(m) + 1;
        end if;
        m_awready(m) <= f_sl(chance(cfg.s_awready));
        m_wready(m)  <= f_sl(chance(cfg.s_wready));

        -- B: one for every burst that has both its address and its last data beat
        if sl_bv(m) and v_m_bready(m) = '1' then
          sl_bv(m) := false;
          sl_b(m)  := sl_b(m) + 1;
          m_bvalid(m) <= '0';
        end if;
        if (not sl_bv(m)) and sl_b(m) < sl_aw(m) and sl_b(m) < sl_wl(m) and chance(cfg.s_b) then
          m_bid(m*c_iw+c_iw-1 downto m*c_iw) <= sl_aw_id(m, sl_b(m) mod c_qd);
          m_bresp(m*2+1 downto m*2)          <= pick_resp;
          m_bvalid(m) <= '1';
          sl_bv(m)    := true;
        elsif (not sl_bv(m)) and chance(30) then
          m_bid(m*c_iw+c_iw-1 downto m*c_iw) <= rnd.RandSlv(c_iw);
          m_bresp(m*2+1 downto m*2)          <= rnd.RandSlv(2);
        end if;

        -- AR
        if v_m_arvalid(m) = '1' and m_arready(m) = '1' then
          sl_ar_id(m, sl_ar(m) mod c_qd)  := v_m_arid(m*c_iw+c_iw-1 downto m*c_iw);
          sl_ar_len(m, sl_ar(m) mod c_qd) := to_integer(unsigned(v_m_arlen(m*8+7 downto m*8)));
          sl_ar(m) := sl_ar(m) + 1;
          if sl_ar(m) - sl_r(m) > sl_r_max then
            sl_r_max := sl_ar(m) - sl_r(m);
          end if;
        end if;
        m_arready(m) <= f_sl(chance(cfg.s_arready));

        -- R: the beats of the oldest read burst
        if sl_rv(m) and v_m_rready(m) = '1' then
          if sl_r_beat(m) = sl_ar_len(m, sl_r(m) mod c_qd) then
            sl_r(m)      := sl_r(m) + 1;
            sl_r_beat(m) := 0;
          else
            sl_r_beat(m) := sl_r_beat(m) + 1;
          end if;
          sl_rv(m) := false;
          m_rvalid(m) <= '0';
        end if;
        if (not sl_rv(m)) and sl_r(m) < sl_ar(m) and chance(cfg.s_r) then
          m_rid(m*c_iw+c_iw-1 downto m*c_iw)   <= sl_ar_id(m, sl_r(m) mod c_qd);
          m_rdata(m*c_dw+c_dw-1 downto m*c_dw) <= rnd.RandSlv(c_dw);
          m_rresp(m*2+1 downto m*2)            <= pick_resp;
          m_rlast(m)  <= f_sl(sl_r_beat(m) = sl_ar_len(m, sl_r(m) mod c_qd));
          m_rvalid(m) <= '1';
          sl_rv(m)    := true;
        elsif (not sl_rv(m)) and chance(30) then
          m_rid(m*c_iw+c_iw-1 downto m*c_iw)   <= rnd.RandSlv(c_iw);
          m_rdata(m*c_dw+c_dw-1 downto m*c_dw) <= rnd.RandSlv(c_dw);
          m_rresp(m*2+1 downto m*2)            <= rnd.RandSlv(2);
          m_rlast(m) <= f_sl(chance(50));
        end if;

        -- Two or more masters have their next burst waiting for this slave
        cw := 0;
        cr := 0;
        for n in 0 to c_nm-1 loop
          if aw_wr(n) /= aw_rd(n) then
            if awq(n, aw_rd(n) mod c_qd).tgt = m then
              cw := cw + 1;
            end if;
          end if;
          if ar_wr(n) /= ar_rd(n) then
            if arq(n, ar_rd(n) mod c_qd).tgt = m then
              cr := cr + 1;
            end if;
          end if;
        end loop;
        if cw >= 2 then
          contention_w := contention_w + 1;
        end if;
        if cr >= 2 then
          contention_r := contention_r + 1;
        end if;
      end loop;
    end procedure;

    procedure run_cycles(n : natural) is
    begin
      for i in 1 to n loop
        step;
      end loop;
    end procedure;

    procedure do_reset(n : natural) is
    begin
      rst_cnt := n;
      run_cycles(n + 1);
    end procedure;

    -- Run until everything has been answered
    procedure wait_idle(max_cycles : natural := 20000) is
      variable quiet : natural := 0;
    begin
      for i in 1 to max_cycles loop
        step;
        if is_idle then
          quiet := quiet + 1;
        else
          quiet := 0;
        end if;
        exit when quiet = 3;
      end loop;
      check(quiet = 3, "not everything was answered after " & to_string(max_cycles) & " cycles");
    end procedure;

    -- A value out of a few, for the percentages
    impure function pick(a, b, c, d, e : natural) return natural is
    begin
      case rnd.RandInt(0, 4) is
        when 0      => return a;
        when 1      => return b;
        when 2      => return c;
        when 3      => return d;
        when others => return e;
      end case;
    end function;

    variable total : natural;
    variable len   : natural;
  begin
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(get_string_seed(runner_cfg));

    while test_suite loop
      -- Every test starts with the reset undefined for a cycle, then three cycles of reset
      rst_cnt := 3;
      cfg     := c_cfg_fast;
      run_cycles(5);

      if run("random") then
        -- With OPT_QOS the first quarter has any QOS from any master: the crossbars get stuck
        -- (see pick_qos) and have to get stuck in the same way. Then a reset, and ordered QOS.
        qos_ordered := false;
        for i in 0 to g_cycles-1 loop
          if i = g_cycles/4 and g_qos = 1 then
            qos_ordered := true;
            rst_cnt     := 2;
          end if;
          if i mod 400 = 0 then
            cfg.gen_w     := pick(0, 10, 30, 60, 100);
            cfg.gen_r     := pick(0, 10, 30, 60, 100);
            cfg.aw        := pick(10, 50, 100, 100, 100);
            cfg.w         := pick(10, 50, 100, 100, 100);
            cfg.ar        := pick(10, 50, 100, 100, 100);
            cfg.bready    := pick(5, 30, 70, 100, 100);
            cfg.rready    := pick(5, 30, 70, 100, 100);
            cfg.s_awready := pick(5, 30, 70, 100, 100);
            cfg.s_wready  := pick(5, 30, 70, 100, 100);
            cfg.s_arready := pick(5, 30, 70, 100, 100);
            cfg.s_b       := pick(1, 10, 50, 100, 100);
            cfg.s_r       := pick(3, 20, 60, 100, 100);
            cfg.hole      := pick(0, 5, 10, 20, 50);
            cfg.hot       := rnd.RandInt(-1, c_ns-1);
            cfg.hot_pct   := pick(30, 60, 80, 100, 100);
            cfg.long      := pick(0, 0, 0, 2, 5);
          end if;
          if rnd.RandInt(0, 2999) = 0 or i = g_cycles/3 or i = (2*g_cycles)/3 then
            rst_cnt := rnd.RandInt(1, 3);
          end if;
          step;
        end loop;

        -- Let everything finish
        cfg := c_cfg_fast;
        wait_idle;

        -- Did the test do what it is for?
        for n in 0 to c_nm-1 loop
          for t in 0 to c_ns loop
            if t < c_ns or c_has_hole then
              check(aw_hs(n, t) >= 5, "only " & to_string(aw_hs(n, t)) & " write bursts from master "
                    & to_string(n) & " to slave " & to_string(t));
              check(ar_hs(n, t) >= 5, "only " & to_string(ar_hs(n, t)) & " read bursts from master "
                    & to_string(n) & " to slave " & to_string(t));
            end if;
          end loop;
          check(b_hs(n) >= g_cycles/2000, "only " & to_string(b_hs(n)) & " write responses to master " & to_string(n));
          check(rl_hs(n) >= g_cycles/2000, "only " & to_string(rl_hs(n)) & " read bursts back to master " & to_string(n));
          if c_has_hole then
            check(b_err(n) >= 5 and r_err(n) >= 5, "too few error responses to master " & to_string(n));
          end if;
        end loop;
        if c_nm > 1 then
          check(contention_w >= g_cycles/40 and contention_r >= g_cycles/40,
                "masters competed for a slave in too few cycles: " & to_string(contention_w) & " write, "
                & to_string(contention_r) & " read");
        end if;
        check(resets >= 3, "only " & to_string(resets) & " resets");

      elsif run("arbitration") then
        for pass in 0 to 3 loop
          if pass >= 2 then
            -- the same again with slow slaves and slow masters
            cfg.s_awready := 40; cfg.s_wready := 40; cfg.s_arready := 40; cfg.s_b := 30; cfg.s_r := 50;
            cfg.bready := 50; cfg.rready := 50;
          end if;
          len := (pass mod 2) * 3;
          -- all masters ask for slave 0 in the same cycle
          for n in 0 to c_nm-1 loop
            enqueue_w(n, 0, len); enqueue_r(n, 0, len);
          end loop;
          wait_idle;
          -- the last master asks first, the others 1 to 3 cycles later
          for gap in 1 to 3 loop
            enqueue_w(c_nm-1, 0, len); enqueue_r(c_nm-1, 0, len);
            run_cycles(gap);
            for n in 0 to c_nm-2 loop
              enqueue_w(n, 0, len); enqueue_r(n, 0, len);
            end loop;
            wait_idle;
          end loop;
          -- every master has two bursts for the last slave, then one for a slave of its own
          for n in 0 to c_nm-1 loop
            enqueue_w(n, c_ns-1, len); enqueue_w(n, c_ns-1, 0); enqueue_w(n, n mod c_ns, len);
            enqueue_r(n, c_ns-1, len); enqueue_r(n, c_ns-1, 0); enqueue_r(n, n mod c_ns, len);
          end loop;
          wait_idle;
          -- writes to one slave while reads go to another
          for n in 0 to c_nm-1 loop
            enqueue_w(n, 0, 1); enqueue_r(n, c_ns-1, 1);
          end loop;
          wait_idle;
        end loop;
        for n in 0 to c_nm-1 loop
          check(b_hs(n) = 32 and rl_hs(n) = 32, "master " & to_string(n) & " did not get all its responses");
        end loop;

      elsif run("linger") then
        for gap in 0 to g_linger+4 loop
          -- the same slave again after a number of idle cycles
          enqueue_w(0, 0, 1); enqueue_r(0, 0, 1);
          wait_idle;
          run_cycles(gap);
          enqueue_w(0, 0, 0); enqueue_r(0, 0, 0);
          wait_idle;
          run_cycles(gap);
          -- another slave (or no slave, when there is only one)
          enqueue_w(0, 1, 0); enqueue_r(0, 1, 0);
          wait_idle;
          run_cycles(gap);
          -- another master wants the slave that master 0 still holds
          enqueue_w(0, 0, 0); enqueue_r(0, 0, 0);
          wait_idle;
          run_cycles(gap);
          enqueue_w(c_nm-1, 0, 0); enqueue_r(c_nm-1, 0, 0);
          wait_idle;
        end loop;
        -- back to back: slave 0, slave 1, slave 0, no slave, slave 0
        for n in 0 to c_nm-1 loop
          enqueue_w(n, 0, 2); enqueue_w(n, 1, 0); enqueue_w(n, 0, 0); enqueue_w(n, c_ns, 1); enqueue_w(n, 0, 0);
          enqueue_r(n, 0, 2); enqueue_r(n, 1, 0); enqueue_r(n, 0, 0); enqueue_r(n, c_ns, 1); enqueue_r(n, 0, 0);
        end loop;
        wait_idle;

      elsif run("decode_error") then
        for pass in 0 to 2 loop
          if pass = 1 then
            cfg.bready := 20; cfg.rready := 30;
          elsif pass = 2 then
            cfg.w := 40; cfg.aw := 50; cfg.ar := 50; cfg.bready := 60; cfg.rready := 60;
          end if;
          for n in 0 to c_nm-1 loop
            enqueue_w(n, c_ns, 0); enqueue_w(n, c_ns, 1); enqueue_w(n, c_ns, 7); enqueue_w(n, c_ns, 255);
            enqueue_r(n, c_ns, 0); enqueue_r(n, c_ns, 1); enqueue_r(n, c_ns, 7); enqueue_r(n, c_ns, 255);
            -- no slave, a slave, no slave
            enqueue_w(n, c_ns, 2); enqueue_w(n, n mod c_ns, 2); enqueue_w(n, c_ns, 0);
            enqueue_r(n, c_ns, 2); enqueue_r(n, n mod c_ns, 2); enqueue_r(n, c_ns, 0);
            hole_w := hole_w + 6;
            hole_r := hole_r + 1 + 2 + 8 + 256 + 3 + 1;
          end loop;
          wait_idle;
        end loop;
        if c_has_hole then
          for n in 0 to c_nm-1 loop
            check(b_err(n) >= hole_w/c_nm, "master " & to_string(n) & " got " & to_string(b_err(n)) & " write error responses");
            check(r_err(n) >= hole_r/c_nm, "master " & to_string(n) & " got " & to_string(r_err(n)) & " read error beats");
          end loop;
        end if;

      elsif run("max_outstanding") then
        for pass in 0 to 2 loop
          -- the slaves take every request but give no response: the masters run into the limit
          cfg := c_cfg_fast;
          cfg.s_b := 0; cfg.s_r := 0;
          if pass = 1 then
            -- the slaves respond, the masters do not take the responses
            cfg.s_b := 100; cfg.s_r := 100; cfg.bready := 0; cfg.rready := 0;
          end if;
          for n in 0 to c_nm-1 loop
            for i in 1 to c_max+4 loop
              if pass = 2 then
                enqueue_w(n, n mod c_ns, i mod 3); enqueue_r(n, n mod c_ns, i mod 3);
              else
                enqueue_w(n, 0, 0); enqueue_r(n, 0, 0);
              end if;
            end loop;
          end loop;
          run_cycles(60 + 8*c_max);
          if pass = 0 then
            check_equal(sl_w_max, c_max, "write bursts without a response at a slave");
            check_equal(sl_r_max, c_max, "read bursts without a response at a slave");
          end if;
          cfg := c_cfg_fast;
          wait_idle;
        end loop;

      elsif run("reset_mid_burst") then
        for offset in 2 to 24 loop
          if offset mod 4 = 0 then
            cfg.s_wready := 50; cfg.s_r := 50; cfg.rready := 50;
          else
            cfg := c_cfg_fast;
          end if;
          for n in 0 to c_nm-1 loop
            enqueue_w(n, n mod c_ns, 7); enqueue_r(n, 0, 7);
            if offset mod 2 = 1 then
              enqueue_w(n, c_ns, 9); enqueue_r(n, c_ns, 9);
            end if;
          end loop;
          run_cycles(offset);
          do_reset(1 + offset mod 3);
          run_cycles(offset mod 4);
          for n in 0 to c_nm-1 loop
            enqueue_w(n, 0, 1); enqueue_r(n, 0, 1);
          end loop;
          wait_idle;
        end loop;
      end if;
    end loop;

    run_cycles(2);
    total := 0;
    for n in 0 to c_nm-1 loop
      total := total + b_hs(n) + rl_hs(n);
    end loop;
    info("Compared " & to_string(cycles_compared) & " cycles, " & to_string(total) & " bursts answered, "
         & to_string(resets) & " resets, competition for a slave in " & to_string(contention_w) & " (write) and "
         & to_string(contention_r) & " (read) cycles, most bursts without response at a slave "
         & to_string(sl_w_max) & " (write) " & to_string(sl_r_max) & " (read)");
    for n in 0 to c_nm-1 loop
      for t in 0 to c_ns loop
        info("  master " & to_string(n) & " to slave " & to_string(t) & ": " & to_string(aw_hs(n, t))
             & " write bursts, " & to_string(ar_hs(n, t)) & " read bursts");
      end loop;
      info("  master " & to_string(n) & ": " & to_string(b_err(n)) & " write responses and "
           & to_string(r_err(n)) & " read beats with response 11");
    end loop;
    test_done <= true;
    test_runner_cleanup(runner);
  end process main;

  test_runner_watchdog(runner, 100 ms);

end architecture tb;
