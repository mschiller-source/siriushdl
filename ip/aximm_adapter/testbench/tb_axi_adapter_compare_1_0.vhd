--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  tb_axi_adapter_compare_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Compares axi_adapter_1_0 (VHDL) with axi_adapter.v (verilog-axi), cycle by cycle
--
-- Both get the same inputs. Every output of the two is compared in every clock cycle, at the
-- falling edge. Needs a mixed language simulator. The testbench does not check that the
-- adapter is a correct AXI bridge, only that the two descriptions do the same thing.
--
-- An AXI master on the s_axi side and an AXI slave on the m_axi side are modelled in the
-- main process. Both follow the AXI4 rules: valid stays high with a stable payload until
-- ready, strobes only in the byte lanes of the beat, a response only after its burst. They
-- react to the outputs of the Verilog adapter.
--
--   random          random bursts in both directions (INCR, FIXED and WRAP, every size,
--                   unaligned addresses, random strobes), random back-pressure on all
--                   channels that changes every 512 cycles, random responses with errors,
--                   and a reset now and then
--   fuzz            every input is random in every cycle, without regard for the AXI rules
--   bursts          each burst type at each size, one beat and the longest burst, once
--                   without and once with back-pressure
--   unaligned       INCR and FIXED bursts of each size starting at every byte offset
--   errors          a response that is not OKAY on each beat of a read burst and on each
--                   of the write bursts a long write is split into
--   reset_mid_burst reset after 1 to 60 cycles of a write and a read burst, then a new burst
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
library verilog_axi;

entity tb_axi_adapter_compare_1_0 is
  generic (
    runner_cfg             : string;
    g_addr_width           : natural := 32;
    g_s_data_width         : natural := 32;
    g_m_data_width         : natural := 64;
    g_id_width             : natural := 4;
    -- 1: all five USER signals are enabled, each with a different width
    g_user_enable          : natural := 0;
    g_convert_burst        : natural := 1;
    g_convert_narrow_burst : natural := 0;
    g_forward_id           : natural := 1;
    g_cycles               : natural := 50000
  );
end entity tb_axi_adapter_compare_1_0;

architecture tb of tb_axi_adapter_compare_1_0 is

  function f_pick(c : boolean; a, b : integer) return integer is
  begin
    if c then return a; end if;
    return b;
  end function;

  function f_clog2(n : positive) return natural is
    variable r : natural := 0;
  begin
    while 2**r < n loop r := r + 1; end loop;
    return r;
  end function;

  constant c_s_strb : natural := g_s_data_width/8;
  constant c_m_strb : natural := g_m_data_width/8;
  -- largest value of the size field on the s_axi side
  constant c_s_size : natural := f_clog2(c_s_strb);
  -- beats on the narrow side for one full beat on the wide side
  constant c_ratio_down : natural := f_pick(c_s_strb > c_m_strb, c_s_strb/c_m_strb, 1);
  constant c_ratio_up   : natural := f_pick(c_m_strb > c_s_strb, c_m_strb/c_s_strb, 1);

  constant c_awuser_width : natural := f_pick(g_user_enable = 1, 3, 1);
  constant c_wuser_width  : natural := f_pick(g_user_enable = 1, 2, 1);
  constant c_buser_width  : natural := f_pick(g_user_enable = 1, 4, 1);
  constant c_aruser_width : natural := f_pick(g_user_enable = 1, 5, 1);
  constant c_ruser_width  : natural := f_pick(g_user_enable = 1, 3, 1);

  component axi_adapter
    generic (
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
    port (
      clk            : in  std_logic;
      rst            : in  std_logic;
      s_axi_awid     : in  std_logic_vector(ID_WIDTH-1 downto 0);
      s_axi_awaddr   : in  std_logic_vector(ADDR_WIDTH-1 downto 0);
      s_axi_awlen    : in  std_logic_vector(7 downto 0);
      s_axi_awsize   : in  std_logic_vector(2 downto 0);
      s_axi_awburst  : in  std_logic_vector(1 downto 0);
      s_axi_awlock   : in  std_logic;
      s_axi_awcache  : in  std_logic_vector(3 downto 0);
      s_axi_awprot   : in  std_logic_vector(2 downto 0);
      s_axi_awqos    : in  std_logic_vector(3 downto 0);
      s_axi_awregion : in  std_logic_vector(3 downto 0);
      s_axi_awuser   : in  std_logic_vector(AWUSER_WIDTH-1 downto 0);
      s_axi_awvalid  : in  std_logic;
      s_axi_awready  : out std_logic;
      s_axi_wdata    : in  std_logic_vector(S_DATA_WIDTH-1 downto 0);
      s_axi_wstrb    : in  std_logic_vector(S_STRB_WIDTH-1 downto 0);
      s_axi_wlast    : in  std_logic;
      s_axi_wuser    : in  std_logic_vector(WUSER_WIDTH-1 downto 0);
      s_axi_wvalid   : in  std_logic;
      s_axi_wready   : out std_logic;
      s_axi_bid      : out std_logic_vector(ID_WIDTH-1 downto 0);
      s_axi_bresp    : out std_logic_vector(1 downto 0);
      s_axi_buser    : out std_logic_vector(BUSER_WIDTH-1 downto 0);
      s_axi_bvalid   : out std_logic;
      s_axi_bready   : in  std_logic;
      s_axi_arid     : in  std_logic_vector(ID_WIDTH-1 downto 0);
      s_axi_araddr   : in  std_logic_vector(ADDR_WIDTH-1 downto 0);
      s_axi_arlen    : in  std_logic_vector(7 downto 0);
      s_axi_arsize   : in  std_logic_vector(2 downto 0);
      s_axi_arburst  : in  std_logic_vector(1 downto 0);
      s_axi_arlock   : in  std_logic;
      s_axi_arcache  : in  std_logic_vector(3 downto 0);
      s_axi_arprot   : in  std_logic_vector(2 downto 0);
      s_axi_arqos    : in  std_logic_vector(3 downto 0);
      s_axi_arregion : in  std_logic_vector(3 downto 0);
      s_axi_aruser   : in  std_logic_vector(ARUSER_WIDTH-1 downto 0);
      s_axi_arvalid  : in  std_logic;
      s_axi_arready  : out std_logic;
      s_axi_rid      : out std_logic_vector(ID_WIDTH-1 downto 0);
      s_axi_rdata    : out std_logic_vector(S_DATA_WIDTH-1 downto 0);
      s_axi_rresp    : out std_logic_vector(1 downto 0);
      s_axi_rlast    : out std_logic;
      s_axi_ruser    : out std_logic_vector(RUSER_WIDTH-1 downto 0);
      s_axi_rvalid   : out std_logic;
      s_axi_rready   : in  std_logic;
      m_axi_awid     : out std_logic_vector(ID_WIDTH-1 downto 0);
      m_axi_awaddr   : out std_logic_vector(ADDR_WIDTH-1 downto 0);
      m_axi_awlen    : out std_logic_vector(7 downto 0);
      m_axi_awsize   : out std_logic_vector(2 downto 0);
      m_axi_awburst  : out std_logic_vector(1 downto 0);
      m_axi_awlock   : out std_logic;
      m_axi_awcache  : out std_logic_vector(3 downto 0);
      m_axi_awprot   : out std_logic_vector(2 downto 0);
      m_axi_awqos    : out std_logic_vector(3 downto 0);
      m_axi_awregion : out std_logic_vector(3 downto 0);
      m_axi_awuser   : out std_logic_vector(AWUSER_WIDTH-1 downto 0);
      m_axi_awvalid  : out std_logic;
      m_axi_awready  : in  std_logic;
      m_axi_wdata    : out std_logic_vector(M_DATA_WIDTH-1 downto 0);
      m_axi_wstrb    : out std_logic_vector(M_STRB_WIDTH-1 downto 0);
      m_axi_wlast    : out std_logic;
      m_axi_wuser    : out std_logic_vector(WUSER_WIDTH-1 downto 0);
      m_axi_wvalid   : out std_logic;
      m_axi_wready   : in  std_logic;
      m_axi_bid      : in  std_logic_vector(ID_WIDTH-1 downto 0);
      m_axi_bresp    : in  std_logic_vector(1 downto 0);
      m_axi_buser    : in  std_logic_vector(BUSER_WIDTH-1 downto 0);
      m_axi_bvalid   : in  std_logic;
      m_axi_bready   : out std_logic;
      m_axi_arid     : out std_logic_vector(ID_WIDTH-1 downto 0);
      m_axi_araddr   : out std_logic_vector(ADDR_WIDTH-1 downto 0);
      m_axi_arlen    : out std_logic_vector(7 downto 0);
      m_axi_arsize   : out std_logic_vector(2 downto 0);
      m_axi_arburst  : out std_logic_vector(1 downto 0);
      m_axi_arlock   : out std_logic;
      m_axi_arcache  : out std_logic_vector(3 downto 0);
      m_axi_arprot   : out std_logic_vector(2 downto 0);
      m_axi_arqos    : out std_logic_vector(3 downto 0);
      m_axi_arregion : out std_logic_vector(3 downto 0);
      m_axi_aruser   : out std_logic_vector(ARUSER_WIDTH-1 downto 0);
      m_axi_arvalid  : out std_logic;
      m_axi_arready  : in  std_logic;
      m_axi_rid      : in  std_logic_vector(ID_WIDTH-1 downto 0);
      m_axi_rdata    : in  std_logic_vector(M_DATA_WIDTH-1 downto 0);
      m_axi_rresp    : in  std_logic_vector(1 downto 0);
      m_axi_rlast    : in  std_logic;
      m_axi_ruser    : in  std_logic_vector(RUSER_WIDTH-1 downto 0);
      m_axi_rvalid   : in  std_logic;
      m_axi_rready   : out std_logic
    );
  end component;

  constant c_clk_period : time := 10 ns;

  signal clk       : std_logic := '0';
  signal test_done : boolean := false;
  signal rst       : std_logic := '1';

  signal s_axi_awid     : std_logic_vector(g_id_width-1 downto 0) := (others => '0');
  signal s_axi_awaddr   : std_logic_vector(g_addr_width-1 downto 0) := (others => '0');
  signal s_axi_awlen    : std_logic_vector(7 downto 0) := (others => '0');
  signal s_axi_awsize   : std_logic_vector(2 downto 0) := (others => '0');
  signal s_axi_awburst  : std_logic_vector(1 downto 0) := (others => '0');
  signal s_axi_awlock   : std_logic := '0';
  signal s_axi_awcache  : std_logic_vector(3 downto 0) := (others => '0');
  signal s_axi_awprot   : std_logic_vector(2 downto 0) := (others => '0');
  signal s_axi_awqos    : std_logic_vector(3 downto 0) := (others => '0');
  signal s_axi_awregion : std_logic_vector(3 downto 0) := (others => '0');
  signal s_axi_awuser   : std_logic_vector(c_awuser_width-1 downto 0) := (others => '0');
  signal s_axi_awvalid  : std_logic := '0';
  signal s_axi_wdata    : std_logic_vector(g_s_data_width-1 downto 0) := (others => '0');
  signal s_axi_wstrb    : std_logic_vector(c_s_strb-1 downto 0) := (others => '0');
  signal s_axi_wlast    : std_logic := '0';
  signal s_axi_wuser    : std_logic_vector(c_wuser_width-1 downto 0) := (others => '0');
  signal s_axi_wvalid   : std_logic := '0';
  signal s_axi_bready   : std_logic := '0';
  signal s_axi_arid     : std_logic_vector(g_id_width-1 downto 0) := (others => '0');
  signal s_axi_araddr   : std_logic_vector(g_addr_width-1 downto 0) := (others => '0');
  signal s_axi_arlen    : std_logic_vector(7 downto 0) := (others => '0');
  signal s_axi_arsize   : std_logic_vector(2 downto 0) := (others => '0');
  signal s_axi_arburst  : std_logic_vector(1 downto 0) := (others => '0');
  signal s_axi_arlock   : std_logic := '0';
  signal s_axi_arcache  : std_logic_vector(3 downto 0) := (others => '0');
  signal s_axi_arprot   : std_logic_vector(2 downto 0) := (others => '0');
  signal s_axi_arqos    : std_logic_vector(3 downto 0) := (others => '0');
  signal s_axi_arregion : std_logic_vector(3 downto 0) := (others => '0');
  signal s_axi_aruser   : std_logic_vector(c_aruser_width-1 downto 0) := (others => '0');
  signal s_axi_arvalid  : std_logic := '0';
  signal s_axi_rready   : std_logic := '0';
  signal m_axi_awready  : std_logic := '0';
  signal m_axi_wready   : std_logic := '0';
  signal m_axi_bid      : std_logic_vector(g_id_width-1 downto 0) := (others => '0');
  signal m_axi_bresp    : std_logic_vector(1 downto 0) := (others => '0');
  signal m_axi_buser    : std_logic_vector(c_buser_width-1 downto 0) := (others => '0');
  signal m_axi_bvalid   : std_logic := '0';
  signal m_axi_arready  : std_logic := '0';
  signal m_axi_rid      : std_logic_vector(g_id_width-1 downto 0) := (others => '0');
  signal m_axi_rdata    : std_logic_vector(g_m_data_width-1 downto 0) := (others => '0');
  signal m_axi_rresp    : std_logic_vector(1 downto 0) := (others => '0');
  signal m_axi_rlast    : std_logic := '0';
  signal m_axi_ruser    : std_logic_vector(c_ruser_width-1 downto 0) := (others => '0');
  signal m_axi_rvalid   : std_logic := '0';

  -- Outputs: v_ from the Verilog, h_ from the VHDL
  signal v_s_axi_awready, h_s_axi_awready : std_logic;
  signal v_s_axi_wready, h_s_axi_wready : std_logic;
  signal v_s_axi_bid, h_s_axi_bid : std_logic_vector(g_id_width-1 downto 0);
  signal v_s_axi_bresp, h_s_axi_bresp : std_logic_vector(1 downto 0);
  signal v_s_axi_buser, h_s_axi_buser : std_logic_vector(c_buser_width-1 downto 0);
  signal v_s_axi_bvalid, h_s_axi_bvalid : std_logic;
  signal v_s_axi_arready, h_s_axi_arready : std_logic;
  signal v_s_axi_rid, h_s_axi_rid : std_logic_vector(g_id_width-1 downto 0);
  signal v_s_axi_rdata, h_s_axi_rdata : std_logic_vector(g_s_data_width-1 downto 0);
  signal v_s_axi_rresp, h_s_axi_rresp : std_logic_vector(1 downto 0);
  signal v_s_axi_rlast, h_s_axi_rlast : std_logic;
  signal v_s_axi_ruser, h_s_axi_ruser : std_logic_vector(c_ruser_width-1 downto 0);
  signal v_s_axi_rvalid, h_s_axi_rvalid : std_logic;
  signal v_m_axi_awid, h_m_axi_awid : std_logic_vector(g_id_width-1 downto 0);
  signal v_m_axi_awaddr, h_m_axi_awaddr : std_logic_vector(g_addr_width-1 downto 0);
  signal v_m_axi_awlen, h_m_axi_awlen : std_logic_vector(7 downto 0);
  signal v_m_axi_awsize, h_m_axi_awsize : std_logic_vector(2 downto 0);
  signal v_m_axi_awburst, h_m_axi_awburst : std_logic_vector(1 downto 0);
  signal v_m_axi_awlock, h_m_axi_awlock : std_logic;
  signal v_m_axi_awcache, h_m_axi_awcache : std_logic_vector(3 downto 0);
  signal v_m_axi_awprot, h_m_axi_awprot : std_logic_vector(2 downto 0);
  signal v_m_axi_awqos, h_m_axi_awqos : std_logic_vector(3 downto 0);
  signal v_m_axi_awregion, h_m_axi_awregion : std_logic_vector(3 downto 0);
  signal v_m_axi_awuser, h_m_axi_awuser : std_logic_vector(c_awuser_width-1 downto 0);
  signal v_m_axi_awvalid, h_m_axi_awvalid : std_logic;
  signal v_m_axi_wdata, h_m_axi_wdata : std_logic_vector(g_m_data_width-1 downto 0);
  signal v_m_axi_wstrb, h_m_axi_wstrb : std_logic_vector(c_m_strb-1 downto 0);
  signal v_m_axi_wlast, h_m_axi_wlast : std_logic;
  signal v_m_axi_wuser, h_m_axi_wuser : std_logic_vector(c_wuser_width-1 downto 0);
  signal v_m_axi_wvalid, h_m_axi_wvalid : std_logic;
  signal v_m_axi_bready, h_m_axi_bready : std_logic;
  signal v_m_axi_arid, h_m_axi_arid : std_logic_vector(g_id_width-1 downto 0);
  signal v_m_axi_araddr, h_m_axi_araddr : std_logic_vector(g_addr_width-1 downto 0);
  signal v_m_axi_arlen, h_m_axi_arlen : std_logic_vector(7 downto 0);
  signal v_m_axi_arsize, h_m_axi_arsize : std_logic_vector(2 downto 0);
  signal v_m_axi_arburst, h_m_axi_arburst : std_logic_vector(1 downto 0);
  signal v_m_axi_arlock, h_m_axi_arlock : std_logic;
  signal v_m_axi_arcache, h_m_axi_arcache : std_logic_vector(3 downto 0);
  signal v_m_axi_arprot, h_m_axi_arprot : std_logic_vector(2 downto 0);
  signal v_m_axi_arqos, h_m_axi_arqos : std_logic_vector(3 downto 0);
  signal v_m_axi_arregion, h_m_axi_arregion : std_logic_vector(3 downto 0);
  signal v_m_axi_aruser, h_m_axi_aruser : std_logic_vector(c_aruser_width-1 downto 0);
  signal v_m_axi_arvalid, h_m_axi_arvalid : std_logic;
  signal v_m_axi_rready, h_m_axi_rready : std_logic;

  signal cycles_compared : natural := 0;

  -- Handshakes seen, counted from the outputs of the Verilog adapter
  signal n_s_aw, n_s_w, n_s_b, n_s_b_err, n_s_ar, n_s_r, n_s_rlast, n_s_r_err : natural := 0;
  signal n_m_aw, n_m_w, n_m_b, n_m_ar, n_m_r                                  : natural := 0;
  signal n_resets                                                             : natural := 0;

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

  procedure cmp(name : string; v, h : std_logic) is
  begin
    -- the message is only put together when it is needed: that keeps the simulation fast
    if to_x01(v) /= to_x01(h) then
      check_failed(name & " differs: Verilog " & to_string(v) & " VHDL " & to_string(h));
    end if;
  end procedure;

  procedure cmp(name : string; v, h : std_logic_vector) is
  begin
    if not f_same(v, h) then
      check_failed(name & " differs: Verilog " & to_hstring(v) & " VHDL " & to_hstring(h));
    end if;
  end procedure;

begin

  clk <= not clk after c_clk_period/2 when not test_done;

  verilog_inst : component axi_adapter
    generic map (
      ADDR_WIDTH           => g_addr_width,
      S_DATA_WIDTH         => g_s_data_width,
      S_STRB_WIDTH         => c_s_strb,
      M_DATA_WIDTH         => g_m_data_width,
      M_STRB_WIDTH         => c_m_strb,
      ID_WIDTH             => g_id_width,
      AWUSER_ENABLE        => g_user_enable,
      AWUSER_WIDTH         => c_awuser_width,
      WUSER_ENABLE         => g_user_enable,
      WUSER_WIDTH          => c_wuser_width,
      BUSER_ENABLE         => g_user_enable,
      BUSER_WIDTH          => c_buser_width,
      ARUSER_ENABLE        => g_user_enable,
      ARUSER_WIDTH         => c_aruser_width,
      RUSER_ENABLE         => g_user_enable,
      RUSER_WIDTH          => c_ruser_width,
      CONVERT_BURST        => g_convert_burst,
      CONVERT_NARROW_BURST => g_convert_narrow_burst,
      FORWARD_ID           => g_forward_id
    )
    port map (
      clk            => clk,
      rst            => rst,
      s_axi_awid     => s_axi_awid,
      s_axi_awaddr   => s_axi_awaddr,
      s_axi_awlen    => s_axi_awlen,
      s_axi_awsize   => s_axi_awsize,
      s_axi_awburst  => s_axi_awburst,
      s_axi_awlock   => s_axi_awlock,
      s_axi_awcache  => s_axi_awcache,
      s_axi_awprot   => s_axi_awprot,
      s_axi_awqos    => s_axi_awqos,
      s_axi_awregion => s_axi_awregion,
      s_axi_awuser   => s_axi_awuser,
      s_axi_awvalid  => s_axi_awvalid,
      s_axi_awready  => v_s_axi_awready,
      s_axi_wdata    => s_axi_wdata,
      s_axi_wstrb    => s_axi_wstrb,
      s_axi_wlast    => s_axi_wlast,
      s_axi_wuser    => s_axi_wuser,
      s_axi_wvalid   => s_axi_wvalid,
      s_axi_wready   => v_s_axi_wready,
      s_axi_bid      => v_s_axi_bid,
      s_axi_bresp    => v_s_axi_bresp,
      s_axi_buser    => v_s_axi_buser,
      s_axi_bvalid   => v_s_axi_bvalid,
      s_axi_bready   => s_axi_bready,
      s_axi_arid     => s_axi_arid,
      s_axi_araddr   => s_axi_araddr,
      s_axi_arlen    => s_axi_arlen,
      s_axi_arsize   => s_axi_arsize,
      s_axi_arburst  => s_axi_arburst,
      s_axi_arlock   => s_axi_arlock,
      s_axi_arcache  => s_axi_arcache,
      s_axi_arprot   => s_axi_arprot,
      s_axi_arqos    => s_axi_arqos,
      s_axi_arregion => s_axi_arregion,
      s_axi_aruser   => s_axi_aruser,
      s_axi_arvalid  => s_axi_arvalid,
      s_axi_arready  => v_s_axi_arready,
      s_axi_rid      => v_s_axi_rid,
      s_axi_rdata    => v_s_axi_rdata,
      s_axi_rresp    => v_s_axi_rresp,
      s_axi_rlast    => v_s_axi_rlast,
      s_axi_ruser    => v_s_axi_ruser,
      s_axi_rvalid   => v_s_axi_rvalid,
      s_axi_rready   => s_axi_rready,
      m_axi_awid     => v_m_axi_awid,
      m_axi_awaddr   => v_m_axi_awaddr,
      m_axi_awlen    => v_m_axi_awlen,
      m_axi_awsize   => v_m_axi_awsize,
      m_axi_awburst  => v_m_axi_awburst,
      m_axi_awlock   => v_m_axi_awlock,
      m_axi_awcache  => v_m_axi_awcache,
      m_axi_awprot   => v_m_axi_awprot,
      m_axi_awqos    => v_m_axi_awqos,
      m_axi_awregion => v_m_axi_awregion,
      m_axi_awuser   => v_m_axi_awuser,
      m_axi_awvalid  => v_m_axi_awvalid,
      m_axi_awready  => m_axi_awready,
      m_axi_wdata    => v_m_axi_wdata,
      m_axi_wstrb    => v_m_axi_wstrb,
      m_axi_wlast    => v_m_axi_wlast,
      m_axi_wuser    => v_m_axi_wuser,
      m_axi_wvalid   => v_m_axi_wvalid,
      m_axi_wready   => m_axi_wready,
      m_axi_bid      => m_axi_bid,
      m_axi_bresp    => m_axi_bresp,
      m_axi_buser    => m_axi_buser,
      m_axi_bvalid   => m_axi_bvalid,
      m_axi_bready   => v_m_axi_bready,
      m_axi_arid     => v_m_axi_arid,
      m_axi_araddr   => v_m_axi_araddr,
      m_axi_arlen    => v_m_axi_arlen,
      m_axi_arsize   => v_m_axi_arsize,
      m_axi_arburst  => v_m_axi_arburst,
      m_axi_arlock   => v_m_axi_arlock,
      m_axi_arcache  => v_m_axi_arcache,
      m_axi_arprot   => v_m_axi_arprot,
      m_axi_arqos    => v_m_axi_arqos,
      m_axi_arregion => v_m_axi_arregion,
      m_axi_aruser   => v_m_axi_aruser,
      m_axi_arvalid  => v_m_axi_arvalid,
      m_axi_arready  => m_axi_arready,
      m_axi_rid      => m_axi_rid,
      m_axi_rdata    => m_axi_rdata,
      m_axi_rresp    => m_axi_rresp,
      m_axi_rlast    => m_axi_rlast,
      m_axi_ruser    => m_axi_ruser,
      m_axi_rvalid   => m_axi_rvalid,
      m_axi_rready   => v_m_axi_rready
    );

  vhdl_inst : entity siriushdl.axi_adapter_1_0
    generic map (
      ADDR_WIDTH           => g_addr_width,
      S_DATA_WIDTH         => g_s_data_width,
      S_STRB_WIDTH         => c_s_strb,
      M_DATA_WIDTH         => g_m_data_width,
      M_STRB_WIDTH         => c_m_strb,
      ID_WIDTH             => g_id_width,
      AWUSER_ENABLE        => g_user_enable,
      AWUSER_WIDTH         => c_awuser_width,
      WUSER_ENABLE         => g_user_enable,
      WUSER_WIDTH          => c_wuser_width,
      BUSER_ENABLE         => g_user_enable,
      BUSER_WIDTH          => c_buser_width,
      ARUSER_ENABLE        => g_user_enable,
      ARUSER_WIDTH         => c_aruser_width,
      RUSER_ENABLE         => g_user_enable,
      RUSER_WIDTH          => c_ruser_width,
      CONVERT_BURST        => g_convert_burst,
      CONVERT_NARROW_BURST => g_convert_narrow_burst,
      FORWARD_ID           => g_forward_id
    )
    port map (
      clk            => clk,
      rst            => rst,
      s_axi_awid     => s_axi_awid,
      s_axi_awaddr   => s_axi_awaddr,
      s_axi_awlen    => s_axi_awlen,
      s_axi_awsize   => s_axi_awsize,
      s_axi_awburst  => s_axi_awburst,
      s_axi_awlock   => s_axi_awlock,
      s_axi_awcache  => s_axi_awcache,
      s_axi_awprot   => s_axi_awprot,
      s_axi_awqos    => s_axi_awqos,
      s_axi_awregion => s_axi_awregion,
      s_axi_awuser   => s_axi_awuser,
      s_axi_awvalid  => s_axi_awvalid,
      s_axi_awready  => h_s_axi_awready,
      s_axi_wdata    => s_axi_wdata,
      s_axi_wstrb    => s_axi_wstrb,
      s_axi_wlast    => s_axi_wlast,
      s_axi_wuser    => s_axi_wuser,
      s_axi_wvalid   => s_axi_wvalid,
      s_axi_wready   => h_s_axi_wready,
      s_axi_bid      => h_s_axi_bid,
      s_axi_bresp    => h_s_axi_bresp,
      s_axi_buser    => h_s_axi_buser,
      s_axi_bvalid   => h_s_axi_bvalid,
      s_axi_bready   => s_axi_bready,
      s_axi_arid     => s_axi_arid,
      s_axi_araddr   => s_axi_araddr,
      s_axi_arlen    => s_axi_arlen,
      s_axi_arsize   => s_axi_arsize,
      s_axi_arburst  => s_axi_arburst,
      s_axi_arlock   => s_axi_arlock,
      s_axi_arcache  => s_axi_arcache,
      s_axi_arprot   => s_axi_arprot,
      s_axi_arqos    => s_axi_arqos,
      s_axi_arregion => s_axi_arregion,
      s_axi_aruser   => s_axi_aruser,
      s_axi_arvalid  => s_axi_arvalid,
      s_axi_arready  => h_s_axi_arready,
      s_axi_rid      => h_s_axi_rid,
      s_axi_rdata    => h_s_axi_rdata,
      s_axi_rresp    => h_s_axi_rresp,
      s_axi_rlast    => h_s_axi_rlast,
      s_axi_ruser    => h_s_axi_ruser,
      s_axi_rvalid   => h_s_axi_rvalid,
      s_axi_rready   => s_axi_rready,
      m_axi_awid     => h_m_axi_awid,
      m_axi_awaddr   => h_m_axi_awaddr,
      m_axi_awlen    => h_m_axi_awlen,
      m_axi_awsize   => h_m_axi_awsize,
      m_axi_awburst  => h_m_axi_awburst,
      m_axi_awlock   => h_m_axi_awlock,
      m_axi_awcache  => h_m_axi_awcache,
      m_axi_awprot   => h_m_axi_awprot,
      m_axi_awqos    => h_m_axi_awqos,
      m_axi_awregion => h_m_axi_awregion,
      m_axi_awuser   => h_m_axi_awuser,
      m_axi_awvalid  => h_m_axi_awvalid,
      m_axi_awready  => m_axi_awready,
      m_axi_wdata    => h_m_axi_wdata,
      m_axi_wstrb    => h_m_axi_wstrb,
      m_axi_wlast    => h_m_axi_wlast,
      m_axi_wuser    => h_m_axi_wuser,
      m_axi_wvalid   => h_m_axi_wvalid,
      m_axi_wready   => m_axi_wready,
      m_axi_bid      => m_axi_bid,
      m_axi_bresp    => m_axi_bresp,
      m_axi_buser    => m_axi_buser,
      m_axi_bvalid   => m_axi_bvalid,
      m_axi_bready   => h_m_axi_bready,
      m_axi_arid     => h_m_axi_arid,
      m_axi_araddr   => h_m_axi_araddr,
      m_axi_arlen    => h_m_axi_arlen,
      m_axi_arsize   => h_m_axi_arsize,
      m_axi_arburst  => h_m_axi_arburst,
      m_axi_arlock   => h_m_axi_arlock,
      m_axi_arcache  => h_m_axi_arcache,
      m_axi_arprot   => h_m_axi_arprot,
      m_axi_arqos    => h_m_axi_arqos,
      m_axi_arregion => h_m_axi_arregion,
      m_axi_aruser   => h_m_axi_aruser,
      m_axi_arvalid  => h_m_axi_arvalid,
      m_axi_arready  => m_axi_arready,
      m_axi_rid      => m_axi_rid,
      m_axi_rdata    => m_axi_rdata,
      m_axi_rresp    => m_axi_rresp,
      m_axi_rlast    => m_axi_rlast,
      m_axi_ruser    => m_axi_ruser,
      m_axi_rvalid   => m_axi_rvalid,
      m_axi_rready   => h_m_axi_rready
    );

  ------------------------------------------------------------------------------
  -- The comparison, in every cycle
  ------------------------------------------------------------------------------
  compare_proc : process(clk)
  begin
    if falling_edge(clk) then
      cmp("s_axi_awready", v_s_axi_awready, h_s_axi_awready);
      cmp("s_axi_wready", v_s_axi_wready, h_s_axi_wready);
      cmp("s_axi_bid", v_s_axi_bid, h_s_axi_bid);
      cmp("s_axi_bresp", v_s_axi_bresp, h_s_axi_bresp);
      cmp("s_axi_buser", v_s_axi_buser, h_s_axi_buser);
      cmp("s_axi_bvalid", v_s_axi_bvalid, h_s_axi_bvalid);
      cmp("s_axi_arready", v_s_axi_arready, h_s_axi_arready);
      cmp("s_axi_rid", v_s_axi_rid, h_s_axi_rid);
      cmp("s_axi_rdata", v_s_axi_rdata, h_s_axi_rdata);
      cmp("s_axi_rresp", v_s_axi_rresp, h_s_axi_rresp);
      cmp("s_axi_rlast", v_s_axi_rlast, h_s_axi_rlast);
      cmp("s_axi_ruser", v_s_axi_ruser, h_s_axi_ruser);
      cmp("s_axi_rvalid", v_s_axi_rvalid, h_s_axi_rvalid);
      cmp("m_axi_awid", v_m_axi_awid, h_m_axi_awid);
      cmp("m_axi_awaddr", v_m_axi_awaddr, h_m_axi_awaddr);
      cmp("m_axi_awlen", v_m_axi_awlen, h_m_axi_awlen);
      cmp("m_axi_awsize", v_m_axi_awsize, h_m_axi_awsize);
      cmp("m_axi_awburst", v_m_axi_awburst, h_m_axi_awburst);
      cmp("m_axi_awlock", v_m_axi_awlock, h_m_axi_awlock);
      cmp("m_axi_awcache", v_m_axi_awcache, h_m_axi_awcache);
      cmp("m_axi_awprot", v_m_axi_awprot, h_m_axi_awprot);
      cmp("m_axi_awqos", v_m_axi_awqos, h_m_axi_awqos);
      cmp("m_axi_awregion", v_m_axi_awregion, h_m_axi_awregion);
      cmp("m_axi_awuser", v_m_axi_awuser, h_m_axi_awuser);
      cmp("m_axi_awvalid", v_m_axi_awvalid, h_m_axi_awvalid);
      cmp("m_axi_wdata", v_m_axi_wdata, h_m_axi_wdata);
      cmp("m_axi_wstrb", v_m_axi_wstrb, h_m_axi_wstrb);
      cmp("m_axi_wlast", v_m_axi_wlast, h_m_axi_wlast);
      cmp("m_axi_wuser", v_m_axi_wuser, h_m_axi_wuser);
      cmp("m_axi_wvalid", v_m_axi_wvalid, h_m_axi_wvalid);
      cmp("m_axi_bready", v_m_axi_bready, h_m_axi_bready);
      cmp("m_axi_arid", v_m_axi_arid, h_m_axi_arid);
      cmp("m_axi_araddr", v_m_axi_araddr, h_m_axi_araddr);
      cmp("m_axi_arlen", v_m_axi_arlen, h_m_axi_arlen);
      cmp("m_axi_arsize", v_m_axi_arsize, h_m_axi_arsize);
      cmp("m_axi_arburst", v_m_axi_arburst, h_m_axi_arburst);
      cmp("m_axi_arlock", v_m_axi_arlock, h_m_axi_arlock);
      cmp("m_axi_arcache", v_m_axi_arcache, h_m_axi_arcache);
      cmp("m_axi_arprot", v_m_axi_arprot, h_m_axi_arprot);
      cmp("m_axi_arqos", v_m_axi_arqos, h_m_axi_arqos);
      cmp("m_axi_arregion", v_m_axi_arregion, h_m_axi_arregion);
      cmp("m_axi_aruser", v_m_axi_aruser, h_m_axi_aruser);
      cmp("m_axi_arvalid", v_m_axi_arvalid, h_m_axi_arvalid);
      cmp("m_axi_rready", v_m_axi_rready, h_m_axi_rready);
      cycles_compared <= cycles_compared + 1;
    end if;
  end process compare_proc;

  ------------------------------------------------------------------------------
  -- Counts what went through, to show that a test did exercise the adapters
  ------------------------------------------------------------------------------
  monitor_proc : process(clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        n_resets <= n_resets + 1;
      else
        if s_axi_awvalid = '1' and v_s_axi_awready = '1' then n_s_aw <= n_s_aw + 1; end if;
        if s_axi_wvalid = '1' and v_s_axi_wready = '1' then n_s_w <= n_s_w + 1; end if;
        if v_s_axi_bvalid = '1' and s_axi_bready = '1' then
          n_s_b <= n_s_b + 1;
          if v_s_axi_bresp /= "00" then n_s_b_err <= n_s_b_err + 1; end if;
        end if;
        if s_axi_arvalid = '1' and v_s_axi_arready = '1' then n_s_ar <= n_s_ar + 1; end if;
        if v_s_axi_rvalid = '1' and s_axi_rready = '1' then
          n_s_r <= n_s_r + 1;
          if v_s_axi_rlast = '1' then n_s_rlast <= n_s_rlast + 1; end if;
          if v_s_axi_rresp /= "00" then n_s_r_err <= n_s_r_err + 1; end if;
        end if;
        if v_m_axi_awvalid = '1' and m_axi_awready = '1' then n_m_aw <= n_m_aw + 1; end if;
        if v_m_axi_wvalid = '1' and m_axi_wready = '1' then n_m_w <= n_m_w + 1; end if;
        if m_axi_bvalid = '1' and v_m_axi_bready = '1' then n_m_b <= n_m_b + 1; end if;
        if v_m_axi_arvalid = '1' and m_axi_arready = '1' then n_m_ar <= n_m_ar + 1; end if;
        if m_axi_rvalid = '1' and v_m_axi_rready = '1' then n_m_r <= n_m_r + 1; end if;
      end if;
    end if;
  end process monitor_proc;

  ------------------------------------------------------------------------------
  -- Stimulus
  ------------------------------------------------------------------------------
  main : process
    variable rnd : RandomPType;

    constant c_fixed : natural := 0;
    constant c_incr  : natural := 1;
    constant c_wrap  : natural := 2;

    -- One burst to send. The address is split: only the low 12 bits matter for the byte lanes.
    type t_req is record
      addr  : natural;                       -- low 12 bits of the address
      len   : natural;                       -- beats - 1
      size  : natural;
      burst : natural;
      cache : std_logic_vector(3 downto 0);
    end record;
    type t_req_array is array (0 to 15) of t_req;
    type t_nat_array is array (natural range <>) of natural;

    -- Bursts waiting to be put on AW, bursts whose data still has to go out on W, bursts
    -- waiting to be put on AR
    variable aw_q, w_q, ar_q                               : t_req_array;
    variable aw_head, aw_count, w_head, w_count            : natural := 0;
    variable ar_head, ar_count                             : natural := 0;
    variable w_beat, w_addr                                : natural := 0;
    -- The slave on the m_axi side: write bursts that still need a response, and the lengths
    -- of the read bursts it has accepted
    variable b_pending                                     : natural := 0;
    variable r_q                                           : t_nat_array(0 to 3);
    variable r_head, r_count, r_beat                       : natural := 0;
    -- State of the valid signals this process drives
    variable aw_v, w_v, ar_v, mb_v, mr_v                   : boolean := false;
    -- Bursts sent on the s_axi side that have not finished
    variable wr_out, rd_out                                : natural := 0;

    -- Share of cycles, in percent, in which each valid or ready is offered
    variable pct_s_aw, pct_s_w, pct_s_b, pct_s_ar, pct_s_r : natural := 100;
    variable pct_m_aw, pct_m_w, pct_m_b, pct_m_ar, pct_m_r : natural := 100;

    -- auto: new random bursts are made whenever a queue is empty
    variable auto      : boolean := false;
    -- auto_resp: responses are random. Otherwise they are OKAY, except response number
    -- err_b_at on B and beat number err_r_at on R, which get err_resp.
    variable auto_resp : boolean := false;
    variable err_b_at, err_r_at   : integer := -1;
    variable m_b_index, m_r_index : natural := 0;
    variable err_resp             : std_logic_vector(1 downto 0) := "10";
    variable timeouts             : natural := 0;

    impure function chance(pct : natural) return boolean is
    begin
      return rnd.RandInt(0, 99) < pct;
    end function;

    impure function rand_pct return natural is
      constant c_set : t_nat_array(0 to 5) := (10, 25, 50, 75, 100, 100);
    begin
      return c_set(rnd.RandInt(0, 5));
    end function;

    procedure random_pcts is
    begin
      pct_s_aw := rand_pct; pct_s_w := rand_pct; pct_s_b := rand_pct; pct_s_ar := rand_pct; pct_s_r := rand_pct;
      pct_m_aw := rand_pct; pct_m_w := rand_pct; pct_m_b := rand_pct; pct_m_ar := rand_pct; pct_m_r := rand_pct;
    end procedure;

    procedure set_pcts(p : natural) is
    begin
      pct_s_aw := p; pct_s_w := p; pct_s_b := p; pct_s_ar := p; pct_s_r := p;
      pct_m_aw := p; pct_m_w := p; pct_m_b := p; pct_m_ar := p; pct_m_r := p;
    end procedure;

    -- A random legal burst that stays inside one 4 KB page
    impure function rand_req return t_req is
      variable q     : t_req;
      variable n, k  : natural;
      variable beats : natural;
    begin
      if rnd.RandInt(0, 1) = 0 then
        q.size := c_s_size;
      else
        q.size := rnd.RandInt(0, c_s_size);
      end if;
      n := 2**q.size;
      k := rnd.RandInt(0, 9);
      if k < 6 then
        q.burst := c_incr;
        k := rnd.RandInt(0, 99);
        if k < 50 then
          beats := rnd.RandInt(1, 4);
        elsif k < 80 then
          beats := rnd.RandInt(5, 16);
        elsif k < 95 then
          beats := rnd.RandInt(17, 64);
        else
          beats := rnd.RandInt(65, 256);
        end if;
        beats  := minimum(beats, 4096/n);
        q.addr := rnd.RandInt(0, 4096/n - beats) * n;
        if rnd.RandInt(0, 1) = 0 then
          q.addr := q.addr + rnd.RandInt(0, n-1);
        end if;
      elsif k < 8 then
        q.burst := c_fixed;
        beats   := rnd.RandInt(1, 16);
        q.addr  := rnd.RandInt(0, 4095);
      else
        q.burst := c_wrap;
        beats   := 2**rnd.RandInt(1, 4);
        q.addr  := rnd.RandInt(0, 4096/n - 1) * n;
      end if;
      q.len   := beats - 1;
      q.cache := rnd.RandSlv(4);
      q.cache(1) := f_sl(rnd.RandInt(0, 3) /= 0);
      return q;
    end function;

    -- Address of the beat after the one at addr
    function next_addr(addr : natural; q : t_req) return natural is
      constant n     : natural := 2**q.size;
      constant total : natural := n * (q.len + 1);
      variable r     : natural;
    begin
      if q.burst = c_fixed then
        return addr;
      end if;
      r := addr - (addr mod n) + n;
      if q.burst = c_wrap and r >= (addr/total)*total + total then
        r := (addr/total)*total;
      end if;
      return r;
    end function;

    -- Random strobes in the byte lanes that a beat at addr may use; all of them most of the time
    impure function rand_strb(addr, size : natural) return std_logic_vector is
      constant n  : natural := 2**size;
      constant lo : natural := addr mod c_s_strb;
      constant hi : natural := (addr - (addr mod n)) mod c_s_strb + n - 1;
      variable s  : std_logic_vector(c_s_strb-1 downto 0) := (others => '0');
      variable r  : std_logic_vector(c_s_strb-1 downto 0);
    begin
      r := rnd.RandSlv(c_s_strb);
      if rnd.RandInt(0, 9) < 6 then
        r := (others => '1');
      end if;
      for i in lo to hi loop
        s(i) := r(i);
      end loop;
      return s;
    end function;

    impure function full_addr(low : natural) return std_logic_vector is
      variable a : std_logic_vector(g_addr_width-1 downto 0);
    begin
      a := rnd.RandSlv(g_addr_width);
      a(11 downto 0) := std_logic_vector(to_unsigned(low mod 4096, 12));
      return a;
    end function;

    impure function pick_resp(index : natural; err_at : integer) return std_logic_vector is
    begin
      if auto_resp then
        if rnd.RandInt(0, 99) < 85 then
          return "00";
        end if;
        return rnd.RandSlv(1, 3, 2);
      elsif index = err_at then
        return err_resp;
      end if;
      return "00";
    end function;

    procedure issue_wr(addr, beats, size, burst : natural; cache1 : std_logic) is
      variable q : t_req;
    begin
      q := (addr, beats - 1, size, burst, rnd.RandSlv(4));
      q.cache(1) := cache1;
      check(aw_count < 16, "testbench: write queue is full");
      aw_q((aw_head + aw_count) mod 16) := q;
      aw_count := aw_count + 1;
      wr_out   := wr_out + 1;
    end procedure;

    procedure issue_rd(addr, beats, size, burst : natural; cache1 : std_logic) is
      variable q : t_req;
    begin
      q := (addr, beats - 1, size, burst, rnd.RandSlv(4));
      q.cache(1) := cache1;
      check(ar_count < 16, "testbench: read queue is full");
      ar_q((ar_head + ar_count) mod 16) := q;
      ar_count := ar_count + 1;
      rd_out   := rd_out + 1;
    end procedure;

    -- One clock cycle of both bus models
    procedure step is
      variable q : t_req;
    begin
      wait until rising_edge(clk);

      if rst = '1' then
        -- the adapters were in reset at this edge: nothing was transferred
        rst <= '0';
      else
        -- what the edge transferred
        if aw_v and v_s_axi_awready = '1' then
          aw_v := false;
        end if;
        if w_v and v_s_axi_wready = '1' then
          w_v := false;
          if w_beat = w_q(w_head).len then
            w_head  := (w_head + 1) mod 16;
            w_count := w_count - 1;
            w_beat  := 0;
          else
            w_beat := w_beat + 1;
            w_addr := next_addr(w_addr, w_q(w_head));
          end if;
        end if;
        if v_s_axi_bvalid = '1' and s_axi_bready = '1' then
          check(wr_out > 0, "testbench: write response without a write burst");
          wr_out := wr_out - f_pick(wr_out > 0, 1, 0);
        end if;
        if ar_v and v_s_axi_arready = '1' then
          ar_v := false;
        end if;
        if v_s_axi_rvalid = '1' and s_axi_rready = '1' and v_s_axi_rlast = '1' then
          check(rd_out > 0, "testbench: last read beat without a read burst");
          rd_out := rd_out - f_pick(rd_out > 0, 1, 0);
        end if;
        if v_m_axi_wvalid = '1' and m_axi_wready = '1' and v_m_axi_wlast = '1' then
          b_pending := b_pending + 1;
        end if;
        if mb_v and v_m_axi_bready = '1' then
          mb_v := false;
        end if;
        if v_m_axi_arvalid = '1' and m_axi_arready = '1' then
          check(r_count < 4, "testbench: more read bursts on m_axi than expected");
          r_q((r_head + r_count) mod 4) := to_integer(unsigned(v_m_axi_arlen));
          r_count := r_count + 1;
        end if;
        if mr_v and v_m_axi_rready = '1' then
          mr_v := false;
          if r_beat = r_q(r_head) then
            r_head  := (r_head + 1) mod 4;
            r_count := r_count - 1;
            r_beat  := 0;
          else
            r_beat := r_beat + 1;
          end if;
        end if;
      end if;

      -- what is offered in the next cycle
      if auto and aw_count = 0 then
        aw_q(aw_head) := rand_req;
        aw_count := 1;
        wr_out   := wr_out + 1;
      end if;
      if auto and ar_count = 0 then
        ar_q(ar_head) := rand_req;
        ar_count := 1;
        rd_out   := rd_out + 1;
      end if;

      if not aw_v and aw_count > 0 and w_count < 16 and chance(pct_s_aw) then
        q := aw_q(aw_head);
        aw_head  := (aw_head + 1) mod 16;
        aw_count := aw_count - 1;
        w_q((w_head + w_count) mod 16) := q;
        w_count := w_count + 1;
        s_axi_awid     <= rnd.RandSlv(g_id_width);
        s_axi_awaddr   <= full_addr(q.addr);
        s_axi_awlen    <= std_logic_vector(to_unsigned(q.len, 8));
        s_axi_awsize   <= std_logic_vector(to_unsigned(q.size, 3));
        s_axi_awburst  <= std_logic_vector(to_unsigned(q.burst, 2));
        s_axi_awlock   <= f_sl(rnd.RandInt(0, 1) = 1);
        s_axi_awcache  <= q.cache;
        s_axi_awprot   <= rnd.RandSlv(3);
        s_axi_awqos    <= rnd.RandSlv(4);
        s_axi_awregion <= rnd.RandSlv(4);
        s_axi_awuser   <= rnd.RandSlv(c_awuser_width);
        aw_v := true;
      end if;
      s_axi_awvalid <= f_sl(aw_v);

      -- write data may be offered before its address has been accepted
      if not w_v and w_count > 0 and chance(pct_s_w) then
        q := w_q(w_head);
        if w_beat = 0 then
          w_addr := q.addr;
        end if;
        s_axi_wdata <= rnd.RandSlv(g_s_data_width);
        s_axi_wstrb <= rand_strb(w_addr, q.size);
        s_axi_wlast <= f_sl(w_beat = q.len);
        s_axi_wuser <= rnd.RandSlv(c_wuser_width);
        w_v := true;
      end if;
      s_axi_wvalid <= f_sl(w_v);

      s_axi_bready <= f_sl(chance(pct_s_b));

      if not ar_v and ar_count > 0 and chance(pct_s_ar) then
        q := ar_q(ar_head);
        ar_head  := (ar_head + 1) mod 16;
        ar_count := ar_count - 1;
        s_axi_arid     <= rnd.RandSlv(g_id_width);
        s_axi_araddr   <= full_addr(q.addr);
        s_axi_arlen    <= std_logic_vector(to_unsigned(q.len, 8));
        s_axi_arsize   <= std_logic_vector(to_unsigned(q.size, 3));
        s_axi_arburst  <= std_logic_vector(to_unsigned(q.burst, 2));
        s_axi_arlock   <= f_sl(rnd.RandInt(0, 1) = 1);
        s_axi_arcache  <= q.cache;
        s_axi_arprot   <= rnd.RandSlv(3);
        s_axi_arqos    <= rnd.RandSlv(4);
        s_axi_arregion <= rnd.RandSlv(4);
        s_axi_aruser   <= rnd.RandSlv(c_aruser_width);
        ar_v := true;
      end if;
      s_axi_arvalid <= f_sl(ar_v);

      s_axi_rready <= f_sl(chance(pct_s_r));

      m_axi_awready <= f_sl(chance(pct_m_aw));
      m_axi_wready  <= f_sl(chance(pct_m_w));

      if not mb_v and b_pending > 0 and chance(pct_m_b) then
        b_pending := b_pending - 1;
        -- the adapter has to ignore the ID that comes back, so it is random
        m_axi_bid   <= rnd.RandSlv(g_id_width);
        m_axi_bresp <= pick_resp(m_b_index, err_b_at);
        m_axi_buser <= rnd.RandSlv(c_buser_width);
        m_b_index := m_b_index + 1;
        mb_v := true;
      end if;
      m_axi_bvalid <= f_sl(mb_v);

      m_axi_arready <= f_sl(chance(pct_m_ar));

      if not mr_v and r_count > 0 and chance(pct_m_r) then
        m_axi_rid   <= rnd.RandSlv(g_id_width);
        m_axi_rdata <= rnd.RandSlv(g_m_data_width);
        m_axi_rresp <= pick_resp(m_r_index, err_r_at);
        m_axi_rlast <= f_sl(r_beat = r_q(r_head));
        m_axi_ruser <= rnd.RandSlv(c_ruser_width);
        m_r_index := m_r_index + 1;
        mr_v := true;
      end if;
      m_axi_rvalid <= f_sl(mr_v);
    end procedure;

    -- One cycle of reset. Both bus models forget everything, as the adapters do.
    procedure do_reset is
    begin
      wait until rising_edge(clk);
      rst <= '1';
      aw_v := false; w_v := false; ar_v := false; mb_v := false; mr_v := false;
      s_axi_awvalid <= '0'; s_axi_wvalid <= '0'; s_axi_bready <= '0'; s_axi_arvalid <= '0'; s_axi_rready <= '0';
      m_axi_awready <= '0'; m_axi_wready <= '0'; m_axi_bvalid <= '0'; m_axi_arready <= '0'; m_axi_rvalid <= '0';
      aw_count := 0; w_count := 0; ar_count := 0; w_beat := 0;
      b_pending := 0; r_count := 0; r_beat := 0;
      wr_out := 0; rd_out := 0;
    end procedure;

    -- Runs until every burst that was sent has finished
    procedure run_until_done(max_cycles : natural := 200000) is
      variable n : natural := 0;
    begin
      while (wr_out > 0 or rd_out > 0) and n < max_cycles loop
        step;
        n := n + 1;
      end loop;
      if wr_out > 0 or rd_out > 0 then
        timeouts := timeouts + 1;
      end if;
      check(wr_out = 0 and rd_out = 0, "bursts did not finish within " & to_string(max_cycles) & " cycles");
      for i in 0 to 3 loop
        step;
      end loop;
    end procedure;

    variable beats   : natural;
    variable n_bytes : natural;
    variable ctl     : std_logic_vector(9 downto 0);
    variable fuzz_pct : t_nat_array(0 to 9) := (others => 50);
    constant c_fuzz_set : t_nat_array(0 to 4) := (5, 25, 50, 75, 95);
  begin
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(get_string_seed(runner_cfg));
    check(g_addr_width >= 12, "testbench: needs an address of at least 12 bits");

    for i in 0 to 3 loop
      wait until rising_edge(clk);
    end loop;

    while test_suite loop

      if run("random") then
        auto      := true;
        auto_resp := true;
        for i in 0 to g_cycles-1 loop
          if i mod 512 = 0 then
            random_pcts;
          end if;
          if rnd.RandInt(0, 2999) = 0 then
            do_reset;
          else
            step;
          end if;
        end loop;
        wait until rising_edge(clk);
        check(n_s_b >= g_cycles/2000 and n_s_rlast >= g_cycles/2000,
              "too few bursts finished: " & to_string(n_s_b) & " writes, " & to_string(n_s_rlast) & " reads");
        check(n_s_w >= g_cycles/100 and n_s_r >= g_cycles/100 and n_m_w >= g_cycles/100 and n_m_r >= g_cycles/100,
              "too few data beats: " & to_string(n_s_w) & " s W, " & to_string(n_s_r) & " s R, "
              & to_string(n_m_w) & " m W, " & to_string(n_m_r) & " m R");
        check(n_m_aw >= n_s_b and n_m_ar >= n_s_rlast and n_m_b >= n_s_b, "fewer bursts on m_axi than on s_axi");
        check(n_s_b_err > 0 and n_s_r_err > 0, "no error response came back");
        check(n_resets > 8, "too few resets: " & to_string(n_resets));

      elsif run("fuzz") then
        -- Not AXI: valid may drop, payloads change while waiting, sizes may be wider than
        -- the bus, responses come unasked. The two adapters still have to agree.
        for i in 0 to g_cycles-1 loop
          if i mod 256 = 0 then
            for k in fuzz_pct'range loop
              fuzz_pct(k) := c_fuzz_set(rnd.RandInt(0, 4));
            end loop;
          end if;
          wait until rising_edge(clk);
          for k in ctl'range loop
            ctl(k) := f_sl(chance(fuzz_pct(k)));
          end loop;
          rst           <= f_sl(i < 2 or rnd.RandInt(0, 999) = 0);
          s_axi_awvalid <= ctl(0); s_axi_wvalid <= ctl(1); s_axi_bready <= ctl(2); s_axi_arvalid <= ctl(3); s_axi_rready <= ctl(4);
          m_axi_awready <= ctl(5); m_axi_wready <= ctl(6); m_axi_bvalid <= ctl(7); m_axi_arready <= ctl(8); m_axi_rvalid <= ctl(9);
          s_axi_awid     <= rnd.RandSlv(g_id_width);
          s_axi_awaddr   <= rnd.RandSlv(g_addr_width);
          s_axi_awlen    <= rnd.RandSlv(8);
          s_axi_awsize   <= rnd.RandSlv(3);
          s_axi_awburst  <= rnd.RandSlv(2);
          s_axi_awlock   <= f_sl(rnd.RandInt(0, 1) = 1);
          s_axi_awcache  <= rnd.RandSlv(4);
          s_axi_awprot   <= rnd.RandSlv(3);
          s_axi_awqos    <= rnd.RandSlv(4);
          s_axi_awregion <= rnd.RandSlv(4);
          s_axi_awuser   <= rnd.RandSlv(c_awuser_width);
          s_axi_wdata    <= rnd.RandSlv(g_s_data_width);
          s_axi_wstrb    <= rnd.RandSlv(c_s_strb);
          s_axi_wlast    <= f_sl(chance(20));
          s_axi_wuser    <= rnd.RandSlv(c_wuser_width);
          s_axi_arid     <= rnd.RandSlv(g_id_width);
          s_axi_araddr   <= rnd.RandSlv(g_addr_width);
          s_axi_arlen    <= rnd.RandSlv(8);
          s_axi_arsize   <= rnd.RandSlv(3);
          s_axi_arburst  <= rnd.RandSlv(2);
          s_axi_arlock   <= f_sl(rnd.RandInt(0, 1) = 1);
          s_axi_arcache  <= rnd.RandSlv(4);
          s_axi_arprot   <= rnd.RandSlv(3);
          s_axi_arqos    <= rnd.RandSlv(4);
          s_axi_arregion <= rnd.RandSlv(4);
          s_axi_aruser   <= rnd.RandSlv(c_aruser_width);
          m_axi_bid      <= rnd.RandSlv(g_id_width);
          m_axi_bresp    <= rnd.RandSlv(2);
          m_axi_buser    <= rnd.RandSlv(c_buser_width);
          m_axi_rid      <= rnd.RandSlv(g_id_width);
          m_axi_rdata    <= rnd.RandSlv(g_m_data_width);
          m_axi_rresp    <= rnd.RandSlv(2);
          m_axi_rlast    <= f_sl(chance(20));
          m_axi_ruser    <= rnd.RandSlv(c_ruser_width);
          -- short bursts and sizes that fit the bus most of the time, so that bursts finish
          if chance(70) then
            s_axi_awlen  <= std_logic_vector(to_unsigned(rnd.RandInt(0, 7), 8));
            s_axi_arlen  <= std_logic_vector(to_unsigned(rnd.RandInt(0, 7), 8));
            s_axi_awsize <= std_logic_vector(to_unsigned(rnd.RandInt(0, c_s_size), 3));
            s_axi_arsize <= std_logic_vector(to_unsigned(rnd.RandInt(0, c_s_size), 3));
          end if;
        end loop;
        wait until rising_edge(clk);
        check(n_s_aw >= g_cycles/1000 and n_s_ar >= g_cycles/1000 and n_s_b >= g_cycles/2000 and n_s_rlast >= g_cycles/2000,
              "too few bursts: " & to_string(n_s_aw) & " AW, " & to_string(n_s_ar) & " AR, "
              & to_string(n_s_b) & " B, " & to_string(n_s_rlast) & " last R");
        check(n_m_w >= g_cycles/200 and n_s_r >= g_cycles/200,
              "too few data beats: " & to_string(n_m_w) & " m W, " & to_string(n_s_r) & " s R");

      elsif run("bursts") then
        for pass in 0 to 1 loop
          for burst in c_fixed to c_wrap loop
            for size in 0 to c_s_size loop
              for cache1 in 0 to 1 loop
                for long in 0 to 1 loop
                  if pass = 0 then
                    set_pcts(100);
                  else
                    random_pcts;
                  end if;
                  beats := f_pick(burst = c_wrap, 2, 1);
                  if long = 1 then
                    beats := f_pick(burst = c_incr, 256, 16);
                  end if;
                  -- aligned to the size and to the whole burst, as WRAP needs
                  issue_wr(1024, beats, size, burst, f_sl(cache1 = 1));
                  issue_rd(2048, beats, size, burst, f_sl(cache1 = 1));
                  run_until_done;
                end loop;
              end loop;
            end loop;
          end loop;
        end loop;
        check(n_s_b = 24*(c_s_size+1) and n_s_rlast = 24*(c_s_size+1),
              "not every burst finished: " & to_string(n_s_b) & " writes, " & to_string(n_s_rlast) & " reads");
        check(n_s_w = 4*(c_s_size+1)*(1+16+1+256+2+16) and n_s_r = n_s_w,
              "unexpected number of beats: " & to_string(n_s_w) & " W, " & to_string(n_s_r) & " R");

      elsif run("unaligned") then
        n_bytes := 2 * maximum(c_s_strb, c_m_strb);
        for size in 0 to c_s_size loop
          for cache1 in 0 to 1 loop
            for offset in 0 to n_bytes-1 loop
              if offset mod 8 = 5 then
                random_pcts;
              else
                set_pcts(100);
              end if;
              -- INCR bursts of 2 to 7 beats, and a FIXED one at every third offset
              issue_wr(1024 + offset, 2 + offset mod 6, size, c_incr, f_sl(cache1 = 1));
              issue_rd(2048 + offset, 2 + (offset + 3) mod 6, size, c_incr, f_sl(cache1 = 1));
              if offset mod 3 = 0 then
                issue_wr(512 + offset, 3, size, c_fixed, f_sl(cache1 = 1));
                issue_rd(256 + offset, 3, size, c_fixed, f_sl(cache1 = 1));
              end if;
              run_until_done;
            end loop;
          end loop;
        end loop;
        check(n_s_b >= 2*(c_s_size+1)*n_bytes and n_s_rlast >= 2*(c_s_size+1)*n_bytes,
              "not every burst finished: " & to_string(n_s_b) & " writes, " & to_string(n_s_rlast) & " reads");

      elsif run("errors") then
        -- reads of 4 beats: an error on each beat the m_axi side can see
        for pass in 0 to 1 loop
          for size in 0 to c_s_size loop
            for cache1 in 0 to 1 loop
              for k in 0 to 4*c_ratio_down-1 loop
                if pass = 0 then
                  set_pcts(100);
                else
                  random_pcts;
                end if;
                err_resp  := std_logic_vector(to_unsigned(1 + (k + size) mod 3, 2));
                err_r_at  := k;
                m_r_index := 0;
                err_b_at  := 0;
                m_b_index := 0;
                issue_rd(1024, 4, size, c_incr, f_sl(cache1 = 1));
                issue_wr(2048, 4, size, c_incr, f_sl(cache1 = 1));
                run_until_done;
              end loop;
            end loop;
          end loop;
        end loop;
        -- The longest full-width bursts. A narrower m_axi side gets them as c_ratio_down
        -- bursts: an error in each of those in turn, for the read on its first, a middle
        -- and its last beat.
        for cache1 in 0 to 1 loop
          for k in 0 to c_ratio_down-1 loop
            random_pcts;
            err_resp  := std_logic_vector(to_unsigned(1 + k mod 3, 2));
            err_b_at  := k;
            m_b_index := 0;
            err_r_at  := k*256 + (k mod 3)*127 + k mod 2;
            if k = c_ratio_down-1 then
              err_r_at := 256*c_ratio_down/c_ratio_up - 1;
            end if;
            m_r_index := 0;
            issue_wr(0, 256, c_s_size, c_incr, f_sl(cache1 = 1));
            issue_rd(0, 256, c_s_size, c_incr, f_sl(cache1 = 1));
            run_until_done;
          end loop;
        end loop;
        check(n_s_b_err >= 4*(c_s_size+1) and n_s_r_err >= 4*(c_s_size+1),
              "too few error responses came back: " & to_string(n_s_b_err) & " B, " & to_string(n_s_r_err) & " R beats");

      elsif run("reset_mid_burst") then
        for pass in 0 to 1 loop
          for n in 1 to 60 loop
            if pass = 0 then
              set_pcts(100);
            else
              random_pcts;
            end if;
            issue_wr(1024 + n, 16, c_s_size, c_incr, f_sl(n mod 2 = 0));
            issue_rd(2048 + n, 16, c_s_size, c_incr, f_sl(n mod 2 = 0));
            for i in 1 to n loop
              step;
            end loop;
            do_reset;
            issue_wr(n, 3, c_s_size, c_incr, f_sl(n mod 4 < 2));
            issue_rd(n, 3, c_s_size, c_incr, f_sl(n mod 4 < 2));
            run_until_done;
          end loop;
        end loop;
        check(n_resets >= 120, "resets are missing");
        check(n_s_b >= 120 and n_s_rlast >= 120,
              "bursts after a reset did not finish: " & to_string(n_s_b) & " writes, " & to_string(n_s_rlast) & " reads");
      end if;
    end loop;

    wait until rising_edge(clk);
    info("Compared " & to_string(cycles_compared) & " cycles. s_axi: " & to_string(n_s_aw) & " AW, " & to_string(n_s_w) & " W, "
         & to_string(n_s_b) & " B (" & to_string(n_s_b_err) & " not OKAY), " & to_string(n_s_ar) & " AR, " & to_string(n_s_r)
         & " R (" & to_string(n_s_r_err) & " not OKAY), " & to_string(n_s_rlast) & " last R. m_axi: " & to_string(n_m_aw) & " AW, "
         & to_string(n_m_w) & " W, " & to_string(n_m_b) & " B, " & to_string(n_m_ar) & " AR, " & to_string(n_m_r) & " R. "
         & to_string(n_resets) & " reset cycles.");
    test_done <= true;
    test_runner_cleanup(runner);
  end process main;

  test_runner_watchdog(runner, 100 ms);

end architecture tb;
