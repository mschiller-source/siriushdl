--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  tb_axixclk_compare_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Compares axixclk_1_0 (VHDL) with axixclk.v (WB2AXIP), cycle by cycle
--
-- Both get the same inputs on two unrelated clocks. Every output of the upstream (S_AXI) side
-- is compared in every cycle of S_AXI_ACLK and every output of the downstream (M_AXI) side in
-- every cycle of M_AXI_ACLK, at the falling edge so that combinational outputs have settled.
-- Needs a mixed language simulator.
--
-- An AXI master drives the upstream side: write bursts with the right number of beats and
-- WLAST, read requests, valid and payload held until ready. An AXI slave drives the downstream
-- side: one response for each write burst it has received and the right number of read beats
-- with RLAST for each read request, with the ID of the request. Ready on every channel is
-- random. With OPT_WRITE_ONLY or OPT_READ_ONLY the master still offers requests on the
-- channels that are switched off; they are never taken.
--   random    the share of valid and of ready cycles of every channel changes every few
--             hundred cycles, with a reset now and then
--   directed  free flow of reads and writes together, every FIFO filled to full and drained
--             to empty, reset while the FIFOs are full, one cycle resets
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

entity tb_axixclk_compare_1_0 is
  generic (
    runner_cfg        : string;
    g_id_width        : natural := 4;
    g_data_width      : natural := 32;
    g_addr_width      : natural := 32;
    g_opt_write_only  : natural := 0;
    g_opt_read_only   : natural := 0;
    g_xclock_ffs      : natural := 3;
    g_lgfifo          : natural := 5;
    -- Clock periods and the delay of the downstream clock, in picoseconds (even numbers)
    g_s_clk_period_ps : natural := 10000;
    g_m_clk_period_ps : natural := 7310;
    g_m_clk_phase_ps  : natural := 1700;
    g_cycles          : natural := 30000
  );
end entity tb_axixclk_compare_1_0;

architecture tb of tb_axixclk_compare_1_0 is

  component axixclk
    generic (
      C_S_AXI_ID_WIDTH   : integer;
      C_S_AXI_DATA_WIDTH : integer;
      C_S_AXI_ADDR_WIDTH : integer;
      OPT_WRITE_ONLY     : integer;
      OPT_READ_ONLY      : integer;
      XCLOCK_FFS         : integer;
      LGFIFO             : integer
    );
    port (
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
      S_AXI_WSTRB   : in  std_logic_vector(C_S_AXI_DATA_WIDTH/8-1 downto 0);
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
      M_AXI_WSTRB   : out std_logic_vector(C_S_AXI_DATA_WIDTH/8-1 downto 0);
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
  end component;

  constant IW : natural := g_id_width;
  constant DW : natural := g_data_width;
  constant AW : natural := g_addr_width;
  constant SW : natural := g_data_width/8;

  constant c_s_clk_period : time := g_s_clk_period_ps * 1 ps;
  constant c_m_clk_period : time := g_m_clk_period_ps * 1 ps;
  constant c_m_clk_phase  : time := g_m_clk_phase_ps * 1 ps;

  -- In this testbench each channel is one vector, so that it can be made and compared in
  -- one piece. The fields, from the top:
  --   address channels  id, addr, len(8), size(3), burst(2), lock(1), cache(4), prot(3), qos(4)
  --   write data        data, strb, last
  --   write response    id, resp(2)
  --   read data         id, data, resp(2), last
  constant c_axw : natural := IW + AW + 25;
  constant c_ww  : natural := DW + SW + 1;
  constant c_bw  : natural := IW + 2;
  constant c_rw  : natural := IW + DW + 3;

  signal s_clk     : std_logic := '0';
  signal m_clk     : std_logic := '0';
  signal test_done : boolean := false;

  -- What the test asks of the master and the slave: the share of cycles, in percent, in
  -- which a channel that could start a transfer does so, or in which ready is high
  signal s_rst_req : boolean := true;
  signal k_aw      : integer := 0;
  signal k_w       : integer := 0;
  signal k_ar      : integer := 0;
  signal k_bready  : integer := 0;
  signal k_rready  : integer := 0;
  signal k_awready : integer := 0;
  signal k_wready  : integer := 0;
  signal k_arready : integer := 0;
  signal k_b       : integer := 0;
  signal k_r       : integer := 0;
  signal k_maxlen  : integer := 255;   -- longest burst, as AxLEN

  -- Inputs of both
  signal s_aresetn : std_logic := '0';
  signal s_aw      : std_logic_vector(c_axw-1 downto 0) := (others => '0');
  signal s_awvalid : std_logic := '0';
  signal s_w       : std_logic_vector(c_ww-1 downto 0) := (others => '0');
  signal s_wvalid  : std_logic := '0';
  signal s_bready  : std_logic := '0';
  signal s_ar      : std_logic_vector(c_axw-1 downto 0) := (others => '0');
  signal s_arvalid : std_logic := '0';
  signal s_rready  : std_logic := '0';
  signal m_awready : std_logic := '0';
  signal m_wready  : std_logic := '0';
  signal m_b       : std_logic_vector(c_bw-1 downto 0) := (others => '0');
  signal m_bvalid  : std_logic := '0';
  signal m_arready : std_logic := '0';
  signal m_r       : std_logic_vector(c_rw-1 downto 0) := (others => '0');
  signal m_rvalid  : std_logic := '0';

  -- Outputs: v_ of the Verilog, h_ of the VHDL
  signal v_s_awready, h_s_awready : std_logic;
  signal v_s_wready,  h_s_wready  : std_logic;
  signal v_s_b,       h_s_b       : std_logic_vector(c_bw-1 downto 0);
  signal v_s_bvalid,  h_s_bvalid  : std_logic;
  signal v_s_arready, h_s_arready : std_logic;
  signal v_s_r,       h_s_r       : std_logic_vector(c_rw-1 downto 0);
  signal v_s_rvalid,  h_s_rvalid  : std_logic;
  signal v_m_aresetn, h_m_aresetn : std_logic;
  signal v_m_aw,      h_m_aw      : std_logic_vector(c_axw-1 downto 0);
  signal v_m_awvalid, h_m_awvalid : std_logic;
  signal v_m_w,       h_m_w       : std_logic_vector(c_ww-1 downto 0);
  signal v_m_wvalid,  h_m_wvalid  : std_logic;
  signal v_m_bready,  h_m_bready  : std_logic;
  signal v_m_ar,      h_m_ar      : std_logic_vector(c_axw-1 downto 0);
  signal v_m_arvalid, h_m_arvalid : std_logic;
  signal v_m_rready,  h_m_rready  : std_logic;

  -- The master still has beats to issue for write bursts it has announced
  signal s_busy : boolean := false;
  -- The slave still owes a write response or read beats
  signal m_busy : boolean := false;

  -- What the test has exercised
  signal s_cycles : natural := 0;
  signal m_cycles : natural := 0;
  signal resets   : natural := 0;
  -- Transfers at the output of each FIFO
  signal n_aw, n_w, n_wlast, n_b, n_ar, n_r, n_rlast : natural := 0;
  -- Cycles out of reset in which each FIFO was full
  signal f_aw, f_w, f_b, f_ar, f_r : natural := 0;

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

  procedure compare(name : string; v, h : std_logic_vector) is
  begin
    check(f_same(v, h), name & " differs: Verilog " & to_hstring(v) & " VHDL " & to_hstring(h));
  end procedure;

  procedure compare(name : string; v, h : std_logic) is
  begin
    check(f_same((0 => v), (0 => h)), name & " differs: Verilog " & to_string(v) & " VHDL " & to_string(h));
  end procedure;

begin

  -- With a phase of zero and equal periods the edges of the two clocks coincide. Both clocks
  -- are made with "after" so that coinciding edges also fall in the same simulation delta.
  s_clk <= not s_clk after c_s_clk_period/2 when not test_done;

  m_clk_proc : process
  begin
    wait for c_m_clk_phase;
    while not test_done loop
      m_clk <= '1' after c_m_clk_period/2, '0' after c_m_clk_period;
      wait for c_m_clk_period;
    end loop;
    wait;
  end process m_clk_proc;

  verilog_inst : component axixclk
    generic map (
      C_S_AXI_ID_WIDTH => IW, C_S_AXI_DATA_WIDTH => DW, C_S_AXI_ADDR_WIDTH => AW,
      OPT_WRITE_ONLY => g_opt_write_only, OPT_READ_ONLY => g_opt_read_only,
      XCLOCK_FFS => g_xclock_ffs, LGFIFO => g_lgfifo)
    port map (
      S_AXI_ACLK    => s_clk,
      S_AXI_ARESETN => s_aresetn,
      S_AXI_AWID    => s_aw(c_axw-1 downto AW+25),
      S_AXI_AWADDR  => s_aw(AW+24 downto 25),
      S_AXI_AWLEN   => s_aw(24 downto 17),
      S_AXI_AWSIZE  => s_aw(16 downto 14),
      S_AXI_AWBURST => s_aw(13 downto 12),
      S_AXI_AWLOCK  => s_aw(11),
      S_AXI_AWCACHE => s_aw(10 downto 7),
      S_AXI_AWPROT  => s_aw(6 downto 4),
      S_AXI_AWQOS   => s_aw(3 downto 0),
      S_AXI_AWVALID => s_awvalid,
      S_AXI_AWREADY => v_s_awready,
      S_AXI_WDATA   => s_w(c_ww-1 downto SW+1),
      S_AXI_WSTRB   => s_w(SW downto 1),
      S_AXI_WLAST   => s_w(0),
      S_AXI_WVALID  => s_wvalid,
      S_AXI_WREADY  => v_s_wready,
      S_AXI_BID     => v_s_b(c_bw-1 downto 2),
      S_AXI_BRESP   => v_s_b(1 downto 0),
      S_AXI_BVALID  => v_s_bvalid,
      S_AXI_BREADY  => s_bready,
      S_AXI_ARID    => s_ar(c_axw-1 downto AW+25),
      S_AXI_ARADDR  => s_ar(AW+24 downto 25),
      S_AXI_ARLEN   => s_ar(24 downto 17),
      S_AXI_ARSIZE  => s_ar(16 downto 14),
      S_AXI_ARBURST => s_ar(13 downto 12),
      S_AXI_ARLOCK  => s_ar(11),
      S_AXI_ARCACHE => s_ar(10 downto 7),
      S_AXI_ARPROT  => s_ar(6 downto 4),
      S_AXI_ARQOS   => s_ar(3 downto 0),
      S_AXI_ARVALID => s_arvalid,
      S_AXI_ARREADY => v_s_arready,
      S_AXI_RID     => v_s_r(c_rw-1 downto DW+3),
      S_AXI_RDATA   => v_s_r(DW+2 downto 3),
      S_AXI_RRESP   => v_s_r(2 downto 1),
      S_AXI_RLAST   => v_s_r(0),
      S_AXI_RVALID  => v_s_rvalid,
      S_AXI_RREADY  => s_rready,
      M_AXI_ACLK    => m_clk,
      M_AXI_ARESETN => v_m_aresetn,
      M_AXI_AWID    => v_m_aw(c_axw-1 downto AW+25),
      M_AXI_AWADDR  => v_m_aw(AW+24 downto 25),
      M_AXI_AWLEN   => v_m_aw(24 downto 17),
      M_AXI_AWSIZE  => v_m_aw(16 downto 14),
      M_AXI_AWBURST => v_m_aw(13 downto 12),
      M_AXI_AWLOCK  => v_m_aw(11),
      M_AXI_AWCACHE => v_m_aw(10 downto 7),
      M_AXI_AWPROT  => v_m_aw(6 downto 4),
      M_AXI_AWQOS   => v_m_aw(3 downto 0),
      M_AXI_AWVALID => v_m_awvalid,
      M_AXI_AWREADY => m_awready,
      M_AXI_WDATA   => v_m_w(c_ww-1 downto SW+1),
      M_AXI_WSTRB   => v_m_w(SW downto 1),
      M_AXI_WLAST   => v_m_w(0),
      M_AXI_WVALID  => v_m_wvalid,
      M_AXI_WREADY  => m_wready,
      M_AXI_BID     => m_b(c_bw-1 downto 2),
      M_AXI_BRESP   => m_b(1 downto 0),
      M_AXI_BVALID  => m_bvalid,
      M_AXI_BREADY  => v_m_bready,
      M_AXI_ARID    => v_m_ar(c_axw-1 downto AW+25),
      M_AXI_ARADDR  => v_m_ar(AW+24 downto 25),
      M_AXI_ARLEN   => v_m_ar(24 downto 17),
      M_AXI_ARSIZE  => v_m_ar(16 downto 14),
      M_AXI_ARBURST => v_m_ar(13 downto 12),
      M_AXI_ARLOCK  => v_m_ar(11),
      M_AXI_ARCACHE => v_m_ar(10 downto 7),
      M_AXI_ARPROT  => v_m_ar(6 downto 4),
      M_AXI_ARQOS   => v_m_ar(3 downto 0),
      M_AXI_ARVALID => v_m_arvalid,
      M_AXI_ARREADY => m_arready,
      M_AXI_RID     => m_r(c_rw-1 downto DW+3),
      M_AXI_RDATA   => m_r(DW+2 downto 3),
      M_AXI_RRESP   => m_r(2 downto 1),
      M_AXI_RLAST   => m_r(0),
      M_AXI_RVALID  => m_rvalid,
      M_AXI_RREADY  => v_m_rready);

  vhdl_inst : entity siriushdl.axixclk_1_0
    generic map (
      C_S_AXI_ID_WIDTH => IW, C_S_AXI_DATA_WIDTH => DW, C_S_AXI_ADDR_WIDTH => AW,
      OPT_WRITE_ONLY => g_opt_write_only, OPT_READ_ONLY => g_opt_read_only,
      XCLOCK_FFS => g_xclock_ffs, LGFIFO => g_lgfifo)
    port map (
      S_AXI_ACLK    => s_clk,
      S_AXI_ARESETN => s_aresetn,
      S_AXI_AWID    => s_aw(c_axw-1 downto AW+25),
      S_AXI_AWADDR  => s_aw(AW+24 downto 25),
      S_AXI_AWLEN   => s_aw(24 downto 17),
      S_AXI_AWSIZE  => s_aw(16 downto 14),
      S_AXI_AWBURST => s_aw(13 downto 12),
      S_AXI_AWLOCK  => s_aw(11),
      S_AXI_AWCACHE => s_aw(10 downto 7),
      S_AXI_AWPROT  => s_aw(6 downto 4),
      S_AXI_AWQOS   => s_aw(3 downto 0),
      S_AXI_AWVALID => s_awvalid,
      S_AXI_AWREADY => h_s_awready,
      S_AXI_WDATA   => s_w(c_ww-1 downto SW+1),
      S_AXI_WSTRB   => s_w(SW downto 1),
      S_AXI_WLAST   => s_w(0),
      S_AXI_WVALID  => s_wvalid,
      S_AXI_WREADY  => h_s_wready,
      S_AXI_BID     => h_s_b(c_bw-1 downto 2),
      S_AXI_BRESP   => h_s_b(1 downto 0),
      S_AXI_BVALID  => h_s_bvalid,
      S_AXI_BREADY  => s_bready,
      S_AXI_ARID    => s_ar(c_axw-1 downto AW+25),
      S_AXI_ARADDR  => s_ar(AW+24 downto 25),
      S_AXI_ARLEN   => s_ar(24 downto 17),
      S_AXI_ARSIZE  => s_ar(16 downto 14),
      S_AXI_ARBURST => s_ar(13 downto 12),
      S_AXI_ARLOCK  => s_ar(11),
      S_AXI_ARCACHE => s_ar(10 downto 7),
      S_AXI_ARPROT  => s_ar(6 downto 4),
      S_AXI_ARQOS   => s_ar(3 downto 0),
      S_AXI_ARVALID => s_arvalid,
      S_AXI_ARREADY => h_s_arready,
      S_AXI_RID     => h_s_r(c_rw-1 downto DW+3),
      S_AXI_RDATA   => h_s_r(DW+2 downto 3),
      S_AXI_RRESP   => h_s_r(2 downto 1),
      S_AXI_RLAST   => h_s_r(0),
      S_AXI_RVALID  => h_s_rvalid,
      S_AXI_RREADY  => s_rready,
      M_AXI_ACLK    => m_clk,
      M_AXI_ARESETN => h_m_aresetn,
      M_AXI_AWID    => h_m_aw(c_axw-1 downto AW+25),
      M_AXI_AWADDR  => h_m_aw(AW+24 downto 25),
      M_AXI_AWLEN   => h_m_aw(24 downto 17),
      M_AXI_AWSIZE  => h_m_aw(16 downto 14),
      M_AXI_AWBURST => h_m_aw(13 downto 12),
      M_AXI_AWLOCK  => h_m_aw(11),
      M_AXI_AWCACHE => h_m_aw(10 downto 7),
      M_AXI_AWPROT  => h_m_aw(6 downto 4),
      M_AXI_AWQOS   => h_m_aw(3 downto 0),
      M_AXI_AWVALID => h_m_awvalid,
      M_AXI_AWREADY => m_awready,
      M_AXI_WDATA   => h_m_w(c_ww-1 downto SW+1),
      M_AXI_WSTRB   => h_m_w(SW downto 1),
      M_AXI_WLAST   => h_m_w(0),
      M_AXI_WVALID  => h_m_wvalid,
      M_AXI_WREADY  => m_wready,
      M_AXI_BID     => m_b(c_bw-1 downto 2),
      M_AXI_BRESP   => m_b(1 downto 0),
      M_AXI_BVALID  => m_bvalid,
      M_AXI_BREADY  => h_m_bready,
      M_AXI_ARID    => h_m_ar(c_axw-1 downto AW+25),
      M_AXI_ARADDR  => h_m_ar(AW+24 downto 25),
      M_AXI_ARLEN   => h_m_ar(24 downto 17),
      M_AXI_ARSIZE  => h_m_ar(16 downto 14),
      M_AXI_ARBURST => h_m_ar(13 downto 12),
      M_AXI_ARLOCK  => h_m_ar(11),
      M_AXI_ARCACHE => h_m_ar(10 downto 7),
      M_AXI_ARPROT  => h_m_ar(6 downto 4),
      M_AXI_ARQOS   => h_m_ar(3 downto 0),
      M_AXI_ARVALID => h_m_arvalid,
      M_AXI_ARREADY => m_arready,
      M_AXI_RID     => m_r(c_rw-1 downto DW+3),
      M_AXI_RDATA   => m_r(DW+2 downto 3),
      M_AXI_RRESP   => m_r(2 downto 1),
      M_AXI_RLAST   => m_r(0),
      M_AXI_RVALID  => m_rvalid,
      M_AXI_RREADY  => h_m_rready);

  ------------------------------------------------------------------------------
  -- The comparison, in every cycle of each clock
  ------------------------------------------------------------------------------
  s_compare_proc : process(s_clk)
  begin
    if falling_edge(s_clk) then
      compare("S_AXI_AWREADY", v_s_awready, h_s_awready);
      compare("S_AXI_WREADY", v_s_wready, h_s_wready);
      compare("S_AXI_BVALID", v_s_bvalid, h_s_bvalid);
      compare("S_AXI_BID & BRESP", v_s_b, h_s_b);
      compare("S_AXI_ARREADY", v_s_arready, h_s_arready);
      compare("S_AXI_RVALID", v_s_rvalid, h_s_rvalid);
      compare("S_AXI_RID & RDATA & RRESP & RLAST", v_s_r, h_s_r);
      s_cycles <= s_cycles + 1;
      if s_aresetn = '1' then
        if h_s_bvalid = '1' and s_bready = '1' then
          n_b <= n_b + 1;
        end if;
        if h_s_rvalid = '1' and s_rready = '1' then
          n_r <= n_r + 1;
          if h_s_r(0) = '1' then
            n_rlast <= n_rlast + 1;
          end if;
        end if;
        if h_s_awready = '0' then f_aw <= f_aw + 1; end if;
        if h_s_wready = '0'  then f_w  <= f_w + 1;  end if;
        if h_s_arready = '0' then f_ar <= f_ar + 1; end if;
      end if;
    end if;
  end process s_compare_proc;

  m_compare_proc : process(m_clk)
  begin
    if falling_edge(m_clk) then
      compare("M_AXI_ARESETN", v_m_aresetn, h_m_aresetn);
      compare("M_AXI_AWVALID", v_m_awvalid, h_m_awvalid);
      compare("M_AXI_AW payload", v_m_aw, h_m_aw);
      compare("M_AXI_WVALID", v_m_wvalid, h_m_wvalid);
      compare("M_AXI_WDATA & WSTRB & WLAST", v_m_w, h_m_w);
      compare("M_AXI_BREADY", v_m_bready, h_m_bready);
      compare("M_AXI_ARVALID", v_m_arvalid, h_m_arvalid);
      compare("M_AXI_AR payload", v_m_ar, h_m_ar);
      compare("M_AXI_RREADY", v_m_rready, h_m_rready);
      m_cycles <= m_cycles + 1;
      if h_m_aresetn = '1' then
        if h_m_awvalid = '1' and m_awready = '1' then
          n_aw <= n_aw + 1;
        end if;
        if h_m_wvalid = '1' and m_wready = '1' then
          n_w <= n_w + 1;
          if h_m_w(0) = '1' then
            n_wlast <= n_wlast + 1;
          end if;
        end if;
        if h_m_arvalid = '1' and m_arready = '1' then
          n_ar <= n_ar + 1;
        end if;
        if h_m_bready = '0' then f_b <= f_b + 1; end if;
        if h_m_rready = '0' then f_r <= f_r + 1; end if;
      end if;
    end if;
  end process m_compare_proc;

  ------------------------------------------------------------------------------
  -- The AXI master on the upstream side
  ------------------------------------------------------------------------------
  s_master_proc : process
    variable rnd     : RandomPType;
    -- Lengths of the write bursts whose address has been issued and whose data has not
    type t_len_queue is array (0 to 255) of natural;
    variable wq      : t_len_queue;
    variable wq_wr   : natural := 0;
    variable wq_rd   : natural := 0;
    variable wq_cnt  : natural := 0;
    variable w_left  : natural := 0;   -- beats still to issue in the current write burst
    variable v_ax    : std_logic_vector(c_axw-1 downto 0);
    variable v_w     : std_logic_vector(c_ww-1 downto 0);

    -- Mostly short bursts, some of medium length, a few long ones
    impure function f_len return natural is
      variable pick : integer := rnd.RandInt(0, 99);
      variable len  : natural;
    begin
      if pick < 60 then
        len := rnd.RandInt(0, 3);
      elsif pick < 95 then
        len := rnd.RandInt(0, 15);
      else
        len := rnd.RandInt(0, 255);
      end if;
      return minimum(len, k_maxlen);
    end function;
  begin
    rnd.InitSeed(get_string_seed(runner_cfg) & "master");
    loop
      wait until rising_edge(s_clk);
      if s_rst_req then
        s_aresetn <= '0';
        s_awvalid <= '0';
        s_wvalid  <= '0';
        s_arvalid <= '0';
        s_bready  <= '0';
        s_rready  <= '0';
        wq_wr     := 0;
        wq_rd     := 0;
        wq_cnt    := 0;
        w_left    := 0;
      else
        s_aresetn <= '1';

        -- Write address: a new one only when the last one has been taken
        if s_awvalid = '0' or h_s_awready = '1' then
          if wq_cnt < wq'length and rnd.RandInt(0, 99) < k_aw then
            v_ax               := rnd.RandSlv(c_axw);
            wq(wq_wr)          := f_len;
            v_ax(24 downto 17) := std_logic_vector(to_unsigned(wq(wq_wr), 8));
            wq_wr              := (wq_wr + 1) mod wq'length;
            wq_cnt             := wq_cnt + 1;
            s_aw               <= v_ax;
            s_awvalid          <= '1';
          else
            s_awvalid <= '0';
          end if;
        end if;

        -- Write data: the beats of the bursts in the order of their addresses
        if s_wvalid = '0' or h_s_wready = '1' then
          if w_left = 0 and wq_cnt > 0 then
            w_left := wq(wq_rd) + 1;
            wq_rd  := (wq_rd + 1) mod wq'length;
            wq_cnt := wq_cnt - 1;
          end if;
          if w_left > 0 and rnd.RandInt(0, 99) < k_w then
            v_w      := rnd.RandSlv(c_ww);
            v_w(0)   := f_sl(w_left = 1);
            w_left   := w_left - 1;
            s_w      <= v_w;
            s_wvalid <= '1';
          else
            s_wvalid <= '0';
          end if;
        end if;

        -- Read address
        if s_arvalid = '0' or h_s_arready = '1' then
          if rnd.RandInt(0, 99) < k_ar then
            v_ax               := rnd.RandSlv(c_axw);
            v_ax(24 downto 17) := std_logic_vector(to_unsigned(f_len, 8));
            s_ar               <= v_ax;
            s_arvalid          <= '1';
          else
            s_arvalid <= '0';
          end if;
        end if;

        s_bready <= f_sl(rnd.RandInt(0, 99) < k_bready);
        s_rready <= f_sl(rnd.RandInt(0, 99) < k_rready);
      end if;
      s_busy <= wq_cnt > 0 or w_left > 0;
    end loop;
  end process s_master_proc;

  ------------------------------------------------------------------------------
  -- The AXI slave on the downstream side
  ------------------------------------------------------------------------------
  m_slave_proc : process
    variable rnd      : RandomPType;
    constant c_depth  : natural := 256;
    type t_id_queue  is array (0 to c_depth-1) of std_logic_vector(IW-1 downto 0);
    type t_len_queue is array (0 to c_depth-1) of natural;
    -- IDs of the write addresses received and not yet answered
    variable bq       : t_id_queue;
    variable bq_wr    : natural := 0;
    variable bq_rd    : natural := 0;
    variable bq_cnt   : natural := 0;
    variable wlasts   : natural := 0;   -- write bursts whose last beat has been received
    -- Read requests received and not yet answered
    variable rq_id    : t_id_queue;
    variable rq_len   : t_len_queue;
    variable rq_wr    : natural := 0;
    variable rq_rd    : natural := 0;
    variable rq_cnt   : natural := 0;
    variable r_left   : natural := 0;   -- beats still to issue in the current read burst
    variable r_id     : std_logic_vector(IW-1 downto 0);
    variable v_r      : std_logic_vector(c_rw-1 downto 0);
  begin
    rnd.InitSeed(get_string_seed(runner_cfg) & "slave");
    loop
      wait until rising_edge(m_clk);
      if h_m_aresetn /= '1' then
        m_awready <= '0';
        m_wready  <= '0';
        m_arready <= '0';
        m_bvalid  <= '0';
        m_rvalid  <= '0';
        bq_wr     := 0;
        bq_rd     := 0;
        bq_cnt    := 0;
        wlasts    := 0;
        rq_wr     := 0;
        rq_rd     := 0;
        rq_cnt    := 0;
        r_left    := 0;
      else
        -- What was received in the cycle that just ended
        if h_m_awvalid = '1' and m_awready = '1' then
          bq(bq_wr) := h_m_aw(c_axw-1 downto AW+25);
          bq_wr     := (bq_wr + 1) mod c_depth;
          bq_cnt    := bq_cnt + 1;
        end if;
        if h_m_wvalid = '1' and m_wready = '1' and h_m_w(0) = '1' then
          wlasts := wlasts + 1;
        end if;
        if h_m_arvalid = '1' and m_arready = '1' then
          rq_id(rq_wr)  := h_m_ar(c_axw-1 downto AW+25);
          rq_len(rq_wr) := to_integer(unsigned(h_m_ar(24 downto 17)));
          rq_wr         := (rq_wr + 1) mod c_depth;
          rq_cnt        := rq_cnt + 1;
        end if;

        -- Write response: one for each burst that has its address and its last beat
        if m_bvalid = '0' or h_m_bready = '1' then
          if wlasts > 0 and bq_cnt > 0 and rnd.RandInt(0, 99) < k_b then
            m_b      <= bq(bq_rd) & rnd.RandSlv(2);
            bq_rd    := (bq_rd + 1) mod c_depth;
            bq_cnt   := bq_cnt - 1;
            wlasts   := wlasts - 1;
            m_bvalid <= '1';
          else
            m_bvalid <= '0';
          end if;
        end if;

        -- Read data: the beats of each request, in the order of the requests
        if m_rvalid = '0' or h_m_rready = '1' then
          if r_left = 0 and rq_cnt > 0 then
            r_id   := rq_id(rq_rd);
            r_left := rq_len(rq_rd) + 1;
            rq_rd  := (rq_rd + 1) mod c_depth;
            rq_cnt := rq_cnt - 1;
          end if;
          if r_left > 0 and rnd.RandInt(0, 99) < k_r then
            v_r                         := rnd.RandSlv(c_rw);
            v_r(c_rw-1 downto DW+3)     := r_id;
            v_r(0)                      := f_sl(r_left = 1);
            r_left                      := r_left - 1;
            m_r                         <= v_r;
            m_rvalid                    <= '1';
          else
            m_rvalid <= '0';
          end if;
        end if;

        -- Ready only while there is room to note what comes in
        m_awready <= f_sl(rnd.RandInt(0, 99) < k_awready and bq_cnt < c_depth - 2);
        m_wready  <= f_sl(rnd.RandInt(0, 99) < k_wready);
        m_arready <= f_sl(rnd.RandInt(0, 99) < k_arready and rq_cnt < c_depth - 2);
      end if;
      m_busy <= bq_cnt > 0 or rq_cnt > 0 or r_left > 0;
    end loop;
  end process m_slave_proc;

  ------------------------------------------------------------------------------
  -- The tests
  ------------------------------------------------------------------------------
  main : process
    variable rnd : RandomPType;
    constant c_writes : boolean := g_opt_read_only = 0;
    constant c_reads  : boolean := g_opt_write_only = 0;
    -- Cycles of the upstream clock that let either side move four FIFOs of words and more
    constant c_phase  : natural :=
      (4 * 2**g_lgfifo + 200) * (1 + g_m_clk_period_ps / g_s_clk_period_ps);

    procedure run_s(n : natural) is
    begin
      for i in 1 to n loop
        wait until rising_edge(s_clk);
      end loop;
    end procedure;

    procedure reset(n : natural := 3) is
    begin
      s_rst_req <= true;
      run_s(n);
      s_rst_req <= false;
      resets    <= resets + 1;
    end procedure;

    -- Master: share of cycles with valid on its three channels and ready on its two.
    -- Slave: ready on its three channels and valid on its two.
    procedure rates(s_valid, s_ready, m_ready, m_valid : integer; maxlen : integer := 255) is
    begin
      k_aw <= s_valid; k_w <= s_valid; k_ar <= s_valid;
      k_bready <= s_ready; k_rready <= s_ready;
      k_awready <= m_ready; k_wready <= m_ready; k_arready <= m_ready;
      k_b <= m_valid; k_r <= m_valid;
      k_maxlen <= maxlen;
    end procedure;

    -- The three FIFOs towards the slave fill when the slave takes nothing
    procedure fill_downstream is
      variable aw0, w0, ar0 : natural;
    begin
      aw0 := f_aw; w0 := f_w; ar0 := f_ar;
      rates(100, 100, 0, 100, 1);
      run_s(c_phase);
      if c_writes then
        check(f_aw > aw0 and h_s_awready = '0', "the write address FIFO did not fill");
        check(f_w > w0 and h_s_wready = '0', "the write data FIFO did not fill");
      end if;
      if c_reads then
        check(f_ar > ar0 and h_s_arready = '0', "the read address FIFO did not fill");
      end if;
    end procedure;

    -- The two FIFOs towards the master fill when the master takes nothing
    procedure fill_upstream is
      variable b0, r0 : natural;
    begin
      b0 := f_b; r0 := f_r;
      rates(100, 0, 100, 100, 0);
      run_s(c_phase);
      if c_writes then
        check(f_b > b0 and h_m_bready = '0', "the write response FIFO did not fill");
      end if;
      if c_reads then
        check(f_r > r0 and h_m_rready = '0', "the read data FIFO did not fill");
      end if;
    end procedure;

    -- No new requests from the master, everything else at full speed, until the bursts
    -- that are under way have gone through
    procedure drain is
    begin
      rates(0, 100, 100, 100);
      k_w <= 100;   -- the beats of the write bursts already announced still go out
      run_s(2);
      while c_writes and s_busy loop
        run_s(1);
      end loop;
      run_s(c_phase);
      while m_busy loop
        run_s(1);
      end loop;
      run_s(c_phase);
      if c_writes then
        check(h_m_awvalid = '0' and h_m_wvalid = '0' and h_s_bvalid = '0', "the write FIFOs did not drain: AWVALID " & to_string(h_m_awvalid)
              & " WVALID " & to_string(h_m_wvalid) & " BVALID " & to_string(h_s_bvalid));
      end if;
      if c_reads then
        check(h_m_arvalid = '0' and h_s_rvalid = '0', "the read FIFOs did not drain: ARVALID "
              & to_string(h_m_arvalid) & " RVALID " & to_string(h_s_rvalid));
      end if;
    end procedure;
  begin
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(get_string_seed(runner_cfg));

    while test_suite loop
      if run("random") then
        reset;
        while s_cycles < g_cycles or m_cycles < g_cycles loop
          k_aw      <= rnd.RandInt(0, 4) * 25;
          k_w       <= rnd.RandInt(0, 4) * 25;
          k_ar      <= rnd.RandInt(0, 4) * 25;
          k_bready  <= rnd.RandInt(0, 4) * 25;
          k_rready  <= rnd.RandInt(0, 4) * 25;
          k_awready <= rnd.RandInt(0, 4) * 25;
          k_wready  <= rnd.RandInt(0, 4) * 25;
          k_arready <= rnd.RandInt(0, 4) * 25;
          k_b       <= rnd.RandInt(0, 4) * 25;
          k_r       <= rnd.RandInt(0, 4) * 25;
          if rnd.RandInt(0, 2) = 0 then
            k_maxlen <= 255;
          else
            k_maxlen <= rnd.RandInt(0, 4);
          end if;
          if rnd.RandInt(0, 9) = 0 then
            reset(rnd.RandInt(1, 6));
          end if;
          run_s(rnd.RandInt(20, 500));
        end loop;
        check(resets > 5, "too few resets: " & to_string(resets));
        if c_writes then
          check(n_aw > g_cycles/100 and n_b > g_cycles/100,
                "too few write bursts: " & to_string(n_aw) & " addresses, " & to_string(n_b) & " responses");
          check(n_w > g_cycles/20, "too few write beats: " & to_string(n_w));
          check(f_aw > 0 and f_w > 0 and f_b > 0, "a write FIFO was never full");
        end if;
        if c_reads then
          check(n_ar > g_cycles/100, "too few read requests: " & to_string(n_ar));
          check(n_r > g_cycles/20, "too few read beats: " & to_string(n_r));
          check(f_ar > 0 and f_r > 0, "a read FIFO was never full");
        end if;

      elsif run("directed") then
        reset(5);
        -- reads and writes together at full speed. The bursts are kept short in this test
        -- so that the master does not get far ahead with addresses of bursts whose data is
        -- still to come: each drain below has to finish them.
        rates(100, 100, 100, 100, 1);
        run_s(c_phase);
        drain;
        -- fill to full and drain to empty, in each direction
        fill_downstream;
        drain;
        fill_upstream;
        drain;
        -- reset while the FIFOs towards the slave are full, then they fill again
        fill_downstream;
        reset;
        run_s(c_phase);
        if c_writes then
          check(h_s_awready = '0' and h_s_wready = '0', "the write FIFOs did not fill again after the reset");
        end if;
        drain;
        -- reset while the FIFOs towards the master are full, then run on
        fill_upstream;
        reset;
        rates(100, 100, 100, 100, 1);
        run_s(c_phase);
        -- resets of one cycle while words flow, and two close together
        reset(1);
        run_s(c_phase / 4);
        reset(1);
        run_s(2);
        reset(1);
        run_s(c_phase);
        -- a slow slave, then a slow master
        rates(100, 100, 25, 25, 1);
        run_s(c_phase);
        rates(25, 25, 100, 100, 1);
        run_s(c_phase);
        drain;
        if c_writes then
          check(n_aw > 4 * 2**g_lgfifo and n_w > 4 * 2**g_lgfifo and n_b > 4 * 2**g_lgfifo,
                "too few write transfers: " & to_string(n_aw) & " addresses, " & to_string(n_w)
                & " beats, " & to_string(n_b) & " responses");
        end if;
        if c_reads then
          check(n_ar > 4 * 2**g_lgfifo and n_r > 4 * 2**g_lgfifo,
                "too few read transfers: " & to_string(n_ar) & " requests, " & to_string(n_r) & " beats");
        end if;
      end if;
    end loop;

    -- With a side switched off, nothing may have gone through it
    if not c_writes then
      check(n_aw = 0 and n_w = 0 and n_b = 0, "write transfers with OPT_READ_ONLY");
    end if;
    if not c_reads then
      check(n_ar = 0 and n_r = 0, "read transfers with OPT_WRITE_ONLY");
    end if;

    run_s(2);
    info("Compared " & to_string(s_cycles) & " S_AXI_ACLK cycles and " & to_string(m_cycles)
         & " M_AXI_ACLK cycles in " & to_string(now) & ", " & to_string(resets) & " resets. Transfers: AW "
         & to_string(n_aw) & ", W " & to_string(n_w) & " (" & to_string(n_wlast) & " last), B "
         & to_string(n_b) & ", AR " & to_string(n_ar) & ", R " & to_string(n_r) & " (" & to_string(n_rlast)
         & " last). Cycles full: AW " & to_string(f_aw) & ", W " & to_string(f_w) & ", B " & to_string(f_b)
         & ", AR " & to_string(f_ar) & ", R " & to_string(f_r));
    test_done <= true;
    test_runner_cleanup(runner);
  end process main;

  test_runner_watchdog(runner, 500 ms);

end architecture tb;
