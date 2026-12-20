--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  tb_axis2mm_compare_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Compares axis2mm_1_0 (VHDL) with axis2mm.v (WB2AXIP), cycle by cycle
--
-- Both get the same inputs. Every output of the two is compared in every clock cycle, at the
-- falling edge, so that combinational outputs have settled. Needs a mixed language simulator.
--
-- One process drives all inputs, one clock cycle per call of "step":
--   stream    random words, TLAST and gaps; either holding a word until it is taken or
--             (against the AXI stream rules, as a source that cannot wait) changing anyway
--   control   AXI4-Lite writes and reads, address and data channel with separate delays,
--             random BREADY and RREADY
--   memory    AWREADY and WREADY random; one response per burst, after its address and last
--             word were taken, with a random delay and now and then an error
-- The memory and control side follow the outputs of the VHDL copy; the Verilog copy gets
-- the very same inputs, and a difference between the two shows in the comparison.
--
--   random               all of the above at once, with the shares changing every few
--                        thousand cycles: register writes with random addresses and lengths
--                        (many around a 4 kB boundary), starts, continuous mode, fixed
--                        address, aborts with the right and with a wrong key, resets
--   directed_lengths     lengths that are not a multiple of the burst size, start addresses
--                        just below a 4 kB boundary
--   directed_fixed_addr  every burst to the same address
--   directed_tlast_sync  a transfer started in the middle of a packet
--   directed_overflow    the FIFO runs full with a source that cannot wait
--   directed_abort       wrong key, abort in the middle of a burst, abort before any data
--   directed_error       slave error and decode error from the memory, start with the error
--                        still set
--   directed_reset       reset in the middle of a transfer
--   directed_continuous  continuous mode, transfers one after the other
--   directed_full_fifo   continuous mode, a transfer shorter than a burst started with the
--                        FIFO full
--
-- Two things the original does, which the directed tests work around and the random test
-- runs into (the two copies have to agree on them, like on everything else):
--   * The last, short burst of a transfer starts when the low bits of the count of words in
--     the FIFO reach the number of words left. With the FIFO completely full these bits are
--     zero, the stream is stalled, and the transfer waits forever (until an abort). This
--     happens when the FIFO fills up before the short burst can start: see
--     directed_full_fifo. The directed tests that need a transfer to end therefore keep the
--     stream slower than the memory, or use whole bursts.
--   * The internal stream error flag is only updated while the stream is stalled. After a
--     stream error it usually stays set, and every transfer started after it ends with a
--     stream error at once, until a reset: see directed_overflow.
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

entity tb_axis2mm_compare_1_0 is
  generic (
    runner_cfg          : string;
    g_addr_width        : natural := 33;
    g_data_width        : natural := 512;
    g_id_width          : natural := 4;
    g_tuser_width       : natural := 1;
    g_skidbuffer        : natural := 1;
    g_skidregister      : natural := 1;
    g_tlast_sync        : natural := 1;
    g_tready_while_idle : natural := 1;
    g_abort_key         : natural := 38;
    g_lgfifo            : natural := 9;
    g_lglen             : natural := 33;
    g_axi_id            : natural := 0;
    g_lowpower          : natural := 0;
    g_asyncmem          : natural := 0;
    g_cycles            : natural := 60000
  );
end entity tb_axis2mm_compare_1_0;

architecture tb of tb_axis2mm_compare_1_0 is

  function f_clog2(n : positive) return natural is
    variable r : natural := 0;
  begin
    while 2**r < n loop
      r := r + 1;
    end loop;
    return r;
  end function;

  -- Largest burst of the core, as log2 of the number of words (see axis2mm)
  function f_lgmaxburst return natural is
    variable tmp : natural;
  begin
    if g_lgfifo > 8 then
      tmp := 8;
    else
      tmp := g_lgfifo - 1;
    end if;
    if 4096 / (g_data_width / 8) > 2**tmp then
      return tmp;
    end if;
    return f_clog2(4096 * 8 / g_data_width);
  end function;

  constant c_clk_period : time := 10 ns;
  constant c_tuserw     : natural := maximum(g_tuser_width, 1);
  constant c_bytes      : natural := g_data_width / 8;
  constant c_addrlsb    : natural := f_clog2(g_data_width) - 3;
  constant c_lgmaxburst : natural := f_lgmaxburst;
  constant c_maxburst   : natural := 2**c_lgmaxburst;
  constant c_fifo       : natural := 2**g_lgfifo;
  -- Longest transfer in words (kept below what an integer holds)
  constant c_maxwords   : natural := 2**minimum(g_lglen - c_addrlsb, 24) - 1;

  component axis2mm
    generic (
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
    port (
      S_AXI_ACLK     : in  std_logic;
      S_AXI_ARESETN  : in  std_logic;
      S_AXIS_TVALID  : in  std_logic;
      S_AXIS_TREADY  : out std_logic;
      S_AXIS_TDATA   : in  std_logic_vector(g_data_width-1 downto 0);
      S_AXIS_TLAST   : in  std_logic;
      S_AXIS_TUSER   : in  std_logic_vector(c_tuserw-1 downto 0);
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
      M_AXI_AWID     : out std_logic_vector(g_id_width-1 downto 0);
      M_AXI_AWADDR   : out std_logic_vector(g_addr_width-1 downto 0);
      M_AXI_AWLEN    : out std_logic_vector(7 downto 0);
      M_AXI_AWSIZE   : out std_logic_vector(2 downto 0);
      M_AXI_AWBURST  : out std_logic_vector(1 downto 0);
      M_AXI_AWLOCK   : out std_logic;
      M_AXI_AWCACHE  : out std_logic_vector(3 downto 0);
      M_AXI_AWPROT   : out std_logic_vector(2 downto 0);
      M_AXI_AWQOS    : out std_logic_vector(3 downto 0);
      M_AXI_WVALID   : out std_logic;
      M_AXI_WREADY   : in  std_logic;
      M_AXI_WDATA    : out std_logic_vector(g_data_width-1 downto 0);
      M_AXI_WSTRB    : out std_logic_vector(g_data_width/8-1 downto 0);
      M_AXI_WLAST    : out std_logic;
      M_AXI_WUSER    : out std_logic_vector(c_tuserw-1 downto 0);
      M_AXI_BVALID   : in  std_logic;
      M_AXI_BREADY   : out std_logic;
      M_AXI_BID      : in  std_logic_vector(g_id_width-1 downto 0);
      M_AXI_BRESP    : in  std_logic_vector(1 downto 0);
      o_int          : out std_logic
    );
  end component;

  -- All outputs of one copy
  type t_out is record
    tready    : std_logic;
    l_awready : std_logic;
    l_wready  : std_logic;
    l_bvalid  : std_logic;
    l_bresp   : std_logic_vector(1 downto 0);
    l_arready : std_logic;
    l_rvalid  : std_logic;
    l_rdata   : std_logic_vector(31 downto 0);
    l_rresp   : std_logic_vector(1 downto 0);
    awvalid   : std_logic;
    awid      : std_logic_vector(g_id_width-1 downto 0);
    awaddr    : std_logic_vector(g_addr_width-1 downto 0);
    awlen     : std_logic_vector(7 downto 0);
    awsize    : std_logic_vector(2 downto 0);
    awburst   : std_logic_vector(1 downto 0);
    awlock    : std_logic;
    awcache   : std_logic_vector(3 downto 0);
    awprot    : std_logic_vector(2 downto 0);
    awqos     : std_logic_vector(3 downto 0);
    wvalid    : std_logic;
    wdata     : std_logic_vector(g_data_width-1 downto 0);
    wstrb     : std_logic_vector(g_data_width/8-1 downto 0);
    wlast     : std_logic;
    wuser     : std_logic_vector(c_tuserw-1 downto 0);
    bready    : std_logic;
    int       : std_logic;
  end record;

  signal clk       : std_logic := '0';
  signal test_done : boolean := false;

  -- Inputs of both copies
  signal aresetn   : std_logic := '0';
  signal s_tvalid  : std_logic := '0';
  signal s_tdata   : std_logic_vector(g_data_width-1 downto 0) := (others => '0');
  signal s_tlast   : std_logic := '0';
  signal s_tuser   : std_logic_vector(c_tuserw-1 downto 0) := (others => '0');
  signal l_awvalid : std_logic := '0';
  signal l_awaddr  : std_logic_vector(4 downto 0) := (others => '0');
  signal l_awprot  : std_logic_vector(2 downto 0) := (others => '0');
  signal l_wvalid  : std_logic := '0';
  signal l_wdata   : std_logic_vector(31 downto 0) := (others => '0');
  signal l_wstrb   : std_logic_vector(3 downto 0) := (others => '0');
  signal l_bready  : std_logic := '0';
  signal l_arvalid : std_logic := '0';
  signal l_araddr  : std_logic_vector(4 downto 0) := (others => '0');
  signal l_arprot  : std_logic_vector(2 downto 0) := (others => '0');
  signal l_rready  : std_logic := '0';
  signal m_awready : std_logic := '0';
  signal m_wready  : std_logic := '0';
  signal m_bvalid  : std_logic := '0';
  signal m_bid     : std_logic_vector(g_id_width-1 downto 0) := (others => '0');
  signal m_bresp   : std_logic_vector(1 downto 0) := "00";

  -- Outputs: v from the Verilog, h from the VHDL
  signal v, h : t_out;

  signal cycles_compared : natural := 0;

  -- Bits that are not 0 or 1 count as equal to each other: Verilog shows X where VHDL shows U
  function f_same(a, b : std_logic_vector) return boolean is
    variable xa : std_logic_vector(a'length-1 downto 0) := to_x01(a);
    variable xb : std_logic_vector(b'length-1 downto 0) := to_x01(b);
  begin
    return xa = xb;
  end function;

  function f_same(a, b : std_logic) return boolean is
  begin
    return to_x01(a) = to_x01(b);
  end function;

  procedure cmp(name : string; a, b : std_logic_vector) is
  begin
    if not f_same(a, b) then
      check_failed(name & " differs: Verilog " & to_hstring(a) & " VHDL " & to_hstring(b));
    end if;
  end procedure;

  procedure cmp(name : string; a, b : std_logic) is
  begin
    if not f_same(a, b) then
      check_failed(name & " differs: Verilog " & to_string(a) & " VHDL " & to_string(b));
    end if;
  end procedure;

begin

  clk <= not clk after c_clk_period/2 when not test_done;

  verilog_inst : component axis2mm
    generic map (
      C_AXI_ADDR_WIDTH => g_addr_width, C_AXI_DATA_WIDTH => g_data_width, C_AXI_ID_WIDTH => g_id_width,
      C_AXIS_TUSER_WIDTH => g_tuser_width, OPT_AXIS_SKIDBUFFER => g_skidbuffer,
      OPT_AXIS_SKIDREGISTER => g_skidregister, OPT_TLAST_SYNC => g_tlast_sync,
      OPT_TREADY_WHILE_IDLE => g_tready_while_idle, ABORT_KEY => g_abort_key, LGFIFO => g_lgfifo,
      LGLEN => g_lglen, AXI_ID => g_axi_id, OPT_LOWPOWER => g_lowpower, OPT_CLKGATE => 0,
      OPT_ASYNCMEM => g_asyncmem)
    port map (
      S_AXI_ACLK => clk, S_AXI_ARESETN => aresetn,
      S_AXIS_TVALID => s_tvalid, S_AXIS_TREADY => v.tready, S_AXIS_TDATA => s_tdata,
      S_AXIS_TLAST => s_tlast, S_AXIS_TUSER => s_tuser,
      S_AXIL_AWVALID => l_awvalid, S_AXIL_AWREADY => v.l_awready, S_AXIL_AWADDR => l_awaddr,
      S_AXIL_AWPROT => l_awprot, S_AXIL_WVALID => l_wvalid, S_AXIL_WREADY => v.l_wready,
      S_AXIL_WDATA => l_wdata, S_AXIL_WSTRB => l_wstrb, S_AXIL_BVALID => v.l_bvalid,
      S_AXIL_BREADY => l_bready, S_AXIL_BRESP => v.l_bresp, S_AXIL_ARVALID => l_arvalid,
      S_AXIL_ARREADY => v.l_arready, S_AXIL_ARADDR => l_araddr, S_AXIL_ARPROT => l_arprot,
      S_AXIL_RVALID => v.l_rvalid, S_AXIL_RREADY => l_rready, S_AXIL_RDATA => v.l_rdata,
      S_AXIL_RRESP => v.l_rresp,
      M_AXI_AWVALID => v.awvalid, M_AXI_AWREADY => m_awready, M_AXI_AWID => v.awid,
      M_AXI_AWADDR => v.awaddr, M_AXI_AWLEN => v.awlen, M_AXI_AWSIZE => v.awsize,
      M_AXI_AWBURST => v.awburst, M_AXI_AWLOCK => v.awlock, M_AXI_AWCACHE => v.awcache,
      M_AXI_AWPROT => v.awprot, M_AXI_AWQOS => v.awqos, M_AXI_WVALID => v.wvalid,
      M_AXI_WREADY => m_wready, M_AXI_WDATA => v.wdata, M_AXI_WSTRB => v.wstrb,
      M_AXI_WLAST => v.wlast, M_AXI_WUSER => v.wuser, M_AXI_BVALID => m_bvalid,
      M_AXI_BREADY => v.bready, M_AXI_BID => m_bid, M_AXI_BRESP => m_bresp,
      o_int => v.int);

  vhdl_inst : entity siriushdl.axis2mm_1_0
    generic map (
      C_AXI_ADDR_WIDTH => g_addr_width, C_AXI_DATA_WIDTH => g_data_width, C_AXI_ID_WIDTH => g_id_width,
      C_AXIS_TUSER_WIDTH => g_tuser_width, OPT_AXIS_SKIDBUFFER => g_skidbuffer,
      OPT_AXIS_SKIDREGISTER => g_skidregister, OPT_TLAST_SYNC => g_tlast_sync,
      OPT_TREADY_WHILE_IDLE => g_tready_while_idle, ABORT_KEY => g_abort_key, LGFIFO => g_lgfifo,
      LGLEN => g_lglen, AXI_ID => g_axi_id, OPT_LOWPOWER => g_lowpower, OPT_CLKGATE => 0,
      OPT_ASYNCMEM => g_asyncmem)
    port map (
      S_AXI_ACLK => clk, S_AXI_ARESETN => aresetn,
      S_AXIS_TVALID => s_tvalid, S_AXIS_TREADY => h.tready, S_AXIS_TDATA => s_tdata,
      S_AXIS_TLAST => s_tlast, S_AXIS_TUSER => s_tuser,
      S_AXIL_AWVALID => l_awvalid, S_AXIL_AWREADY => h.l_awready, S_AXIL_AWADDR => l_awaddr,
      S_AXIL_AWPROT => l_awprot, S_AXIL_WVALID => l_wvalid, S_AXIL_WREADY => h.l_wready,
      S_AXIL_WDATA => l_wdata, S_AXIL_WSTRB => l_wstrb, S_AXIL_BVALID => h.l_bvalid,
      S_AXIL_BREADY => l_bready, S_AXIL_BRESP => h.l_bresp, S_AXIL_ARVALID => l_arvalid,
      S_AXIL_ARREADY => h.l_arready, S_AXIL_ARADDR => l_araddr, S_AXIL_ARPROT => l_arprot,
      S_AXIL_RVALID => h.l_rvalid, S_AXIL_RREADY => l_rready, S_AXIL_RDATA => h.l_rdata,
      S_AXIL_RRESP => h.l_rresp,
      M_AXI_AWVALID => h.awvalid, M_AXI_AWREADY => m_awready, M_AXI_AWID => h.awid,
      M_AXI_AWADDR => h.awaddr, M_AXI_AWLEN => h.awlen, M_AXI_AWSIZE => h.awsize,
      M_AXI_AWBURST => h.awburst, M_AXI_AWLOCK => h.awlock, M_AXI_AWCACHE => h.awcache,
      M_AXI_AWPROT => h.awprot, M_AXI_AWQOS => h.awqos, M_AXI_WVALID => h.wvalid,
      M_AXI_WREADY => m_wready, M_AXI_WDATA => h.wdata, M_AXI_WSTRB => h.wstrb,
      M_AXI_WLAST => h.wlast, M_AXI_WUSER => h.wuser, M_AXI_BVALID => m_bvalid,
      M_AXI_BREADY => h.bready, M_AXI_BID => m_bid, M_AXI_BRESP => m_bresp,
      o_int => h.int);

  ------------------------------------------------------------------------------
  -- The comparison, in every cycle, of every output
  ------------------------------------------------------------------------------
  compare_proc : process(clk)
  begin
    if falling_edge(clk) then
      cmp("S_AXIS_TREADY", v.tready, h.tready);
      cmp("S_AXIL_AWREADY", v.l_awready, h.l_awready);
      cmp("S_AXIL_WREADY", v.l_wready, h.l_wready);
      cmp("S_AXIL_BVALID", v.l_bvalid, h.l_bvalid);
      cmp("S_AXIL_BRESP", v.l_bresp, h.l_bresp);
      cmp("S_AXIL_ARREADY", v.l_arready, h.l_arready);
      cmp("S_AXIL_RVALID", v.l_rvalid, h.l_rvalid);
      cmp("S_AXIL_RDATA", v.l_rdata, h.l_rdata);
      cmp("S_AXIL_RRESP", v.l_rresp, h.l_rresp);
      cmp("M_AXI_AWVALID", v.awvalid, h.awvalid);
      cmp("M_AXI_AWID", v.awid, h.awid);
      cmp("M_AXI_AWADDR", v.awaddr, h.awaddr);
      cmp("M_AXI_AWLEN", v.awlen, h.awlen);
      cmp("M_AXI_AWSIZE", v.awsize, h.awsize);
      cmp("M_AXI_AWBURST", v.awburst, h.awburst);
      cmp("M_AXI_AWLOCK", v.awlock, h.awlock);
      cmp("M_AXI_AWCACHE", v.awcache, h.awcache);
      cmp("M_AXI_AWPROT", v.awprot, h.awprot);
      cmp("M_AXI_AWQOS", v.awqos, h.awqos);
      cmp("M_AXI_WVALID", v.wvalid, h.wvalid);
      cmp("M_AXI_WDATA", v.wdata, h.wdata);
      cmp("M_AXI_WSTRB", v.wstrb, h.wstrb);
      cmp("M_AXI_WLAST", v.wlast, h.wlast);
      cmp("M_AXI_WUSER", v.wuser, h.wuser);
      cmp("M_AXI_BREADY", v.bready, h.bready);
      cmp("o_int", v.int, h.int);
      cycles_compared <= cycles_compared + 1;
    end if;
  end process compare_proc;

  ------------------------------------------------------------------------------
  -- Stimulus
  ------------------------------------------------------------------------------
  main : process
    variable rnd : RandomPType;

    -- Reset: rst_hold is the number of cycles of reset still to come; with rst_chance = N a
    -- reset starts in one of N cycles
    variable rst_hold   : integer := 3;
    variable rst_chance : integer := 0;

    -- Stream source
    variable s_quota       : integer := 0;      -- words still to send, -1: no end
    variable s_valid_pct   : integer := 100;    -- share of cycles with a new word
    variable s_last_pct    : integer := 0;      -- share of words with TLAST
    variable s_last_at_end : boolean := false;  -- TLAST on the last word of the quota
    variable s_hold        : boolean := true;   -- false: does not wait for TREADY

    -- Control interface
    variable auto_axil  : boolean := false;     -- random register accesses
    variable axil_wr_pm : integer := 0;         -- chance per idle cycle of a write, in 1/1000
    variable axil_rd_pm : integer := 0;
    variable bready_pct : integer := 100;
    variable rready_pct : integer := 100;
    variable wr_req     : boolean := false;
    variable wr_busy    : boolean := false;
    variable wr_addr    : std_logic_vector(4 downto 0);
    variable wr_data    : std_logic_vector(31 downto 0);
    variable wr_strb    : std_logic_vector(3 downto 0);
    variable aw_todo    : boolean := false;
    variable w_todo     : boolean := false;
    variable aw_dly     : integer := 0;
    variable w_dly      : integer := 0;
    variable rd_req     : boolean := false;
    variable rd_busy    : boolean := false;
    variable rd_addr    : std_logic_vector(4 downto 0);
    variable rd_data    : std_logic_vector(31 downto 0);
    variable ar_todo    : boolean := false;
    variable ar_dly     : integer := 0;

    -- Memory side
    variable awready_pct : integer := 100;
    variable wready_pct  : integer := 100;
    variable b_pct       : integer := 100;      -- chance per cycle that a due response is sent
    variable err_pm      : integer := 0;        -- share of responses with an error, in 1/1000
    variable err_at      : integer := 0;        -- N: the Nth response from now is err_code
    variable err_code    : std_logic_vector(1 downto 0) := "10";
    variable chk_4k      : boolean := false;    -- check that no burst crosses a 4 kB boundary
    variable aw_cnt      : integer := 0;        -- since the last reset: addresses taken,
    variable wl_cnt      : integer := 0;        -- last words taken,
    variable b_sent      : integer := 0;        -- responses sent,
    variable beats_sum   : integer := 0;        -- words taken,
    variable awlen_sum   : integer := 0;        -- words announced by the addresses taken

    -- What happened, to check that the test did something
    variable n_words      : integer := 0;       -- stream words taken
    variable n_bursts     : integer := 0;
    variable n_beats      : integer := 0;
    variable n_resp_err   : integer := 0;
    variable n_axil_wr    : integer := 0;
    variable n_axil_rd    : integer := 0;
    variable n_int        : integer := 0;
    variable n_resets     : integer := 0;
    variable n_abort_wr   : integer := 0;
    variable n_start_wr   : integer := 0;
    variable n_fixed      : integer := 0;       -- bursts with a fixed address
    variable n_strobe_off : integer := 0;       -- words written with the strobes off (after an abort)
    variable status_seen  : std_logic_vector(31 downto 0) := (others => '0');

    variable b0, b1 : integer;
    variable i0     : integer;
    variable addr_exp : unsigned(31 downto 0);
    variable words  : integer;

    impure function chance(pct : integer) return boolean is
    begin
      return rnd.RandInt(0, 99) < pct;
    end function;

    impure function chance_pm(pm : integer) return boolean is
    begin
      return rnd.RandInt(0, 999) < pm;
    end function;

    function f_sl(b : boolean) return std_logic is
    begin
      if b then return '1'; end if;
      return '0';
    end function;

    function f_len(n : natural) return std_logic_vector is
    begin
      return std_logic_vector(shift_left(to_unsigned(n, 32), c_addrlsb));
    end function;

    -- A random register write
    procedure random_write_op is
      variable sel : integer := rnd.RandInt(0, 99);
      variable sub : integer := rnd.RandInt(0, 99);
      variable d   : std_logic_vector(31 downto 0) := rnd.RandSlv(32);
      variable a   : std_logic_vector(4 downto 0) := rnd.RandSlv(5);
      variable k   : integer;
    begin
      if sel < 42 then
        -- control
        a(4 downto 2) := "000";
        if sub < 65 then
          -- start, mostly clearing the error too
          d(31) := '1';
          d(30) := f_sl(chance(80));
          d(28) := f_sl(chance(25));
          d(27) := f_sl(chance(20));
          n_start_wr := n_start_wr + 1;
        elsif sub < 71 then
          d(31 downto 24) := std_logic_vector(to_unsigned(g_abort_key, 8));
          n_abort_wr := n_abort_wr + 1;
        elsif sub < 85 then
          -- clear the error, change the mode
          d(31) := '0';
          d(30) := '1';
          d(28) := f_sl(chance(25));
          d(27) := f_sl(chance(20));
        end if;
      elsif sel < 55 then
        -- address, low word: half of them a few words below a 4 kB boundary
        a(4 downto 2) := "100";
        if sub < 50 then
          k := rnd.RandInt(0, c_maxburst + 2);
          d(11 downto 0) := std_logic_vector(to_unsigned((4096 - k*c_bytes) mod 4096, 12));
        end if;
      elsif sel < 60 then
        a(4 downto 2) := "101";
      elsif sel < 90 then
        -- length, low word
        a(4 downto 2) := "110";
        if sub < 35 then
          k := rnd.RandInt(1, 20);
        elsif sub < 65 then
          k := rnd.RandInt(1, 2*c_maxburst + 3);
        elsif sub < 80 then
          k := rnd.RandInt(1, maximum(3*c_fifo, 200));
        elsif sub < 90 then
          k := 0;
        else
          k := -1;
        end if;
        if k >= 0 then
          d(31 downto c_addrlsb) := std_logic_vector(to_unsigned(k, 32 - c_addrlsb));
        end if;
      elsif sel < 95 then
        -- length, high word
        a(4 downto 2) := "111";
        if sub < 85 then
          d := (others => '0');
        end if;
      else
        -- a register that does not exist
        a(4 downto 2) := std_logic_vector(to_unsigned(rnd.RandInt(1, 3), 3));
      end if;
      wr_addr := a;
      wr_data := d;
      if chance(85) then
        wr_strb := "1111";
      else
        wr_strb := rnd.RandSlv(4);
      end if;
    end procedure;

    -- One clock cycle: looks at what happened at this clock edge and drives the inputs for
    -- the next
    procedure step is
      variable in_reset : boolean;
      variable hold     : boolean;
      variable is_err   : boolean;
    begin
      wait until rising_edge(clk);

      ---- reset
      if rst_chance > 0 and rst_hold = 0 then
        if rnd.RandInt(1, rst_chance) = 1 then
          rst_hold := rnd.RandInt(1, 3);
        end if;
      end if;
      -- Also the cycle after the reset is given: the outputs seen at this edge are from
      -- before the reset took effect
      in_reset := rst_hold > 0 or aresetn = '0';
      if rst_hold > 0 then
        if aresetn = '1' then
          n_resets := n_resets + 1;
        end if;
        aresetn  <= '0';
        rst_hold := rst_hold - 1;
      else
        aresetn <= '1';
      end if;

      ---- stream source
      if s_tvalid = '1' and h.tready = '1' then
        n_words := n_words + 1;
        if s_quota > 0 then
          s_quota := s_quota - 1;
        end if;
      end if;
      hold := s_hold and s_tvalid = '1' and h.tready = '0';
      if not hold then
        if s_quota /= 0 and chance(s_valid_pct) then
          s_tvalid <= '1';
          s_tdata  <= rnd.RandSlv(g_data_width);
          s_tuser  <= rnd.RandSlv(c_tuserw);
          if s_quota = 1 and s_last_at_end then
            s_tlast <= '1';
          else
            s_tlast <= f_sl(chance(s_last_pct));
          end if;
        else
          s_tvalid <= '0';
          if not s_hold then
            s_tdata <= rnd.RandSlv(g_data_width);
            s_tlast <= f_sl(chance(s_last_pct));
          end if;
        end if;
      end if;

      ---- memory side ready
      m_awready <= f_sl(chance(awready_pct));
      m_wready  <= f_sl(chance(wready_pct));
      m_bid     <= rnd.RandSlv(g_id_width);
      l_bready  <= f_sl(chance(bready_pct));
      l_rready  <= f_sl(chance(rready_pct));

      if in_reset then
        -- Everything in flight is forgotten
        l_awvalid <= '0';
        l_wvalid  <= '0';
        l_arvalid <= '0';
        m_bvalid  <= '0';
        wr_req := false; wr_busy := false; aw_todo := false; w_todo := false;
        rd_req := false; rd_busy := false; ar_todo := false;
        aw_cnt := 0; wl_cnt := 0; b_sent := 0; beats_sum := 0; awlen_sum := 0;
        return;
      end if;

      if h.int = '1' then
        n_int := n_int + 1;
      end if;

      ---- control interface, writes
      if l_awvalid = '1' and h.l_awready = '1' then
        l_awvalid <= '0';
      end if;
      if l_wvalid = '1' and h.l_wready = '1' then
        l_wvalid <= '0';
      end if;
      if wr_busy and h.l_bvalid = '1' and l_bready = '1' then
        wr_busy   := false;
        n_axil_wr := n_axil_wr + 1;
      end if;
      if not wr_busy then
        if not wr_req and auto_axil then
          if chance_pm(axil_wr_pm) then
            random_write_op;
            wr_req := true;
          end if;
        end if;
        if wr_req then
          wr_req  := false;
          wr_busy := true;
          aw_todo := true;
          w_todo  := true;
          aw_dly  := rnd.RandInt(0, 3) * rnd.RandInt(0, 1);
          w_dly   := rnd.RandInt(0, 3) * rnd.RandInt(0, 1);
        end if;
      end if;
      if aw_todo then
        if aw_dly = 0 then
          l_awvalid <= '1';
          l_awaddr  <= wr_addr;
          l_awprot  <= rnd.RandSlv(3);
          aw_todo   := false;
        else
          aw_dly := aw_dly - 1;
        end if;
      end if;
      if w_todo then
        if w_dly = 0 then
          l_wvalid <= '1';
          l_wdata  <= wr_data;
          l_wstrb  <= wr_strb;
          w_todo   := false;
        else
          w_dly := w_dly - 1;
        end if;
      end if;

      ---- control interface, reads
      if l_arvalid = '1' and h.l_arready = '1' then
        l_arvalid <= '0';
      end if;
      if rd_busy and h.l_rvalid = '1' and l_rready = '1' then
        rd_busy   := false;
        rd_data   := h.l_rdata;
        n_axil_rd := n_axil_rd + 1;
        if rd_addr(4 downto 2) = "000" then
          status_seen := status_seen or rd_data;
        end if;
      end if;
      if not rd_busy then
        if not rd_req and auto_axil then
          if chance_pm(axil_rd_pm) then
            rd_addr := rnd.RandSlv(5);
            if chance(40) then
              rd_addr(4 downto 2) := "000";
            elsif chance(80) then
              rd_addr(4) := '1';
            end if;
            rd_req := true;
          end if;
        end if;
        if rd_req then
          rd_req  := false;
          rd_busy := true;
          ar_todo := true;
          ar_dly  := rnd.RandInt(0, 3) * rnd.RandInt(0, 1);
        end if;
      end if;
      if ar_todo then
        if ar_dly = 0 then
          l_arvalid <= '1';
          l_araddr  <= rd_addr;
          l_arprot  <= rnd.RandSlv(3);
          ar_todo   := false;
        else
          ar_dly := ar_dly - 1;
        end if;
      end if;

      ---- memory side: one response per burst, after its address and its last word
      if h.awvalid = '1' and m_awready = '1' then
        aw_cnt    := aw_cnt + 1;
        n_bursts  := n_bursts + 1;
        awlen_sum := awlen_sum + to_integer(unsigned(h.awlen)) + 1;
        if h.awburst = "00" then
          n_fixed := n_fixed + 1;
        end if;
        if chk_4k and h.awburst = "01" then
          check(to_integer(unsigned(h.awaddr(11 downto 0))) + (to_integer(unsigned(h.awlen)) + 1) * c_bytes <= 4096,
                "a burst crosses a 4 kB boundary: address " & to_hstring(h.awaddr) & " AWLEN " & to_hstring(h.awlen));
        end if;
      end if;
      if h.wvalid = '1' and m_wready = '1' then
        n_beats   := n_beats + 1;
        beats_sum := beats_sum + 1;
        if h.wlast = '1' then
          wl_cnt := wl_cnt + 1;
        end if;
        if h.wstrb(0) = '0' then
          n_strobe_off := n_strobe_off + 1;
        end if;
      end if;
      if m_bvalid = '1' then
        b_sent := b_sent + 1;
      end if;
      if minimum(aw_cnt, wl_cnt) - b_sent > 0 and chance(b_pct) then
        m_bvalid <= '1';
        is_err   := false;
        if err_at > 0 then
          err_at := err_at - 1;
          if err_at = 0 then
            is_err  := true;
            m_bresp <= err_code;
          end if;
        elsif chance_pm(err_pm) then
          is_err  := true;
          m_bresp <= '1' & f_sl(chance(50));
        end if;
        if is_err then
          n_resp_err := n_resp_err + 1;
        else
          m_bresp <= '0' & f_sl(chance(5));
        end if;
      else
        m_bvalid <= '0';
        m_bresp  <= rnd.RandSlv(2);
      end if;
    end procedure;

    procedure idle(n : natural) is
    begin
      for i in 1 to n loop
        step;
      end loop;
    end procedure;

    procedure axil_write(addr : natural; data : std_logic_vector(31 downto 0); strb : std_logic_vector(3 downto 0) := "1111") is
      variable n : natural := 0;
    begin
      wr_addr := std_logic_vector(to_unsigned(addr, 5));
      wr_data := data;
      wr_strb := strb;
      wr_req  := true;
      step;
      while wr_busy or wr_req loop
        step;
        n := n + 1;
        check(n < 2000, "register write did not finish");
      end loop;
    end procedure;

    -- The result is in rd_data
    procedure axil_read(addr : natural) is
      variable n : natural := 0;
    begin
      rd_addr := std_logic_vector(to_unsigned(addr, 5));
      rd_req  := true;
      step;
      while rd_busy or rd_req loop
        step;
        n := n + 1;
        check(n < 2000, "register read did not finish");
      end loop;
    end procedure;

    procedure start_transfer(addr : std_logic_vector(31 downto 0); nwords : natural;
                             ctrl : std_logic_vector(31 downto 0) := x"C0000000") is
    begin
      axil_write(16#10#, addr);
      axil_write(16#18#, f_len(nwords));
      axil_write(16#00#, ctrl);
    end procedure;

    -- Waits for the next interrupt after the one numbered "since" (n_int counts them)
    procedure wait_int(since : integer; max_cycles : natural := 50000) is
      variable n : natural := 0;
    begin
      while n_int <= since loop
        step;
        n := n + 1;
        if n >= max_cycles then
          check_failed("no interrupt after " & to_string(max_cycles) & " cycles");
          exit;
        end if;
      end loop;
    end procedure;

    procedure wait_beats(target : integer) is
      variable n : natural := 0;
    begin
      while n_beats < target loop
        step;
        n := n + 1;
        check(n < 50000, "the transfer does not advance");
        exit when n >= 50000;
      end loop;
    end procedure;

    -- Reads all registers (for the comparison) and leaves the status in rd_data
    procedure read_all is
    begin
      axil_read(16#10#);
      axil_read(16#14#);
      axil_read(16#18#);
      axil_read(16#1C#);
      axil_read(16#04#);
      axil_read(16#00#);
    end procedure;

    -- The transfer has ended: status complete, not busy, error as given
    procedure check_ended(err : std_logic; what : string) is
    begin
      idle(3);
      read_all;
      check_equal(rd_data(31), '0', what & ": busy");
      check_equal(rd_data(29), '1', what & ": complete");
      check_equal(rd_data(30), err, what & ": error (status " & to_hstring(rd_data) & ")");
      check_equal(beats_sum, awlen_sum, what & ": words written against words announced");
      check_equal(b_sent, aw_cnt, what & ": responses against bursts");
    end procedure;

    -- A whole transfer that has to end without an error after exactly nwords words
    procedure good_transfer(addr : std_logic_vector(31 downto 0); nwords : natural;
                            ctrl : std_logic_vector(31 downto 0); what : string) is
      variable beats_before : integer;
      variable ints_before  : integer;
    begin
      beats_before := n_beats;
      ints_before  := n_int;
      start_transfer(addr, nwords, ctrl);
      read_all;
      wait_int(ints_before);
      check_ended('0', what);
      check_equal(n_beats - beats_before, nwords, what & ": words written");
    end procedure;

    procedure set_ready(aw, w, b, valid : integer) is
    begin
      awready_pct := aw;
      wready_pct  := w;
      b_pct       := b;
      s_valid_pct := valid;
    end procedure;

    type t_int_array is array (natural range <>) of integer;
    -- Words between the start address and the next 4 kB boundary (0: on the boundary), and
    -- the length in words
    constant c_before : t_int_array := (0, 0, 0, 3, 3, 3, 3, 1, c_maxburst-1, 2, 1);
    constant c_words  : t_int_array := (1, c_maxburst, 2*c_maxburst+3, 2, 3, 4, c_maxburst+5, 3*c_maxburst,
                                        c_maxburst+1, c_maxburst, 1);
  begin
    test_runner_setup(runner, runner_cfg);
    rnd.InitSeed(get_string_seed(runner_cfg));

    while test_suite loop
      if run("random") then
        auto_axil := true;
        for i in 0 to g_cycles-1 loop
          if i mod 3000 = 0 then
            -- After a stretch with a source that does not wait the core mostly stays in its
            -- stream error until a reset (see directed_overflow), so one is usually given
            if not s_hold and chance(80) then
              rst_hold := 2;
            end if;
            if i = 0 then
              -- to start with, everything at full speed and nothing unusual
              s_quota := -1; s_hold := true; s_last_pct := 20;
              set_ready(100, 100, 100, 100);
              axil_wr_pm := 40; axil_rd_pm := 40; bready_pct := 100; rready_pct := 100;
              err_pm := 0; rst_chance := 0;
            else
              s_hold      := not chance(20);
              s_last_pct  := rnd.RandInt(0, 9) * rnd.RandInt(1, 6);
              set_ready(rnd.RandInt(1, 4) * 25, rnd.RandInt(1, 4) * 25, rnd.RandInt(1, 4) * 25,
                        rnd.RandInt(1, 5) * 20);
              axil_wr_pm  := rnd.RandInt(1, 6) * rnd.RandInt(1, 10);
              axil_rd_pm  := rnd.RandInt(1, 6) * rnd.RandInt(1, 10);
              bready_pct  := rnd.RandInt(1, 4) * 25;
              rready_pct  := rnd.RandInt(1, 4) * 25;
              err_pm      := rnd.RandInt(0, 2) * rnd.RandInt(0, 1) * 40;
              rst_chance  := rnd.RandInt(0, 2) * rnd.RandInt(0, 1) * 1500;
              -- whatever the seed: one stretch with bus errors, one with a memory that
              -- hardly takes data and a source that does not wait, and one with resets
              if i = 3000 then
                s_hold := true; s_last_pct := 30;
                set_ready(100, 100, 100, 100);
                axil_wr_pm := 15; axil_rd_pm := 60; bready_pct := 100; rready_pct := 100;
                err_pm := 400; rst_chance := 0;
              elsif i = 6000 or chance(10) then
                s_hold := false; s_last_pct := 30; wready_pct := 3; s_valid_pct := 100;
                axil_wr_pm := 40; axil_rd_pm := 40;
                rst_chance := 0;
              elsif i = 9000 then
                rst_chance := 700;
              end if;
            end if;
          end if;
          step;
        end loop;
        info("random: " & to_string(n_words) & " stream words, " & to_string(n_bursts) & " bursts (" &
             to_string(n_fixed) & " fixed address), " & to_string(n_beats) & " words written (" &
             to_string(n_strobe_off) & " with strobes off), " & to_string(n_resp_err) & " error responses, " &
             to_string(n_axil_wr) & " register writes (" & to_string(n_start_wr) & " starts, " &
             to_string(n_abort_wr) & " aborts), " & to_string(n_axil_rd) & " register reads, " &
             to_string(n_int) & " interrupts, " & to_string(n_resets) & " resets, status bits seen " &
             to_hstring(status_seen));
        check(n_words > g_cycles/20, "too few stream words: " & to_string(n_words));
        check(n_bursts > g_cycles/1000, "too few bursts: " & to_string(n_bursts));
        check(n_beats > g_cycles/60, "too few words written: " & to_string(n_beats));
        check(n_axil_wr > g_cycles/100, "too few register writes: " & to_string(n_axil_wr));
        check(n_axil_rd > g_cycles/100, "too few register reads: " & to_string(n_axil_rd));
        check(n_int > g_cycles/3000, "too few transfers ended: " & to_string(n_int));
        check(n_resp_err > 0, "no error response");
        check(n_resets > 0, "no reset");
        check(n_fixed > 0, "no burst with a fixed address");
        check(n_strobe_off > 0, "no word written after an abort");
        -- busy, error, complete, continuous, fixed address, an error from the memory and the
        -- stream error have all been read back as 1 (the abort bit is only up for a few
        -- cycles: directed_abort looks at it)
        check(status_seen(31 downto 27) = "11111", "status bits 31:27 not all seen: " & to_hstring(status_seen));
        check((status_seen(25) or status_seen(24)) = '1', "no bus error seen in the status");
        check(status_seen(23) = '1', "no stream error seen in the status");
        check(n_abort_wr > 0, "no abort written");
        -- (a core that stalls the stream while idle never loses its place in a packet)
        if g_tlast_sync = 1 and g_tready_while_idle = 1 then
          check(status_seen(26) = '1', "waiting for TLAST never seen in the status");
        end if;

      elsif run("directed_lengths") then
        chk_4k := true;
        s_quota := -1; s_last_pct := 100;
        idle(6);
        for pass in 0 to 1 loop
          if pass = 1 then
            set_ready(50, 80, 50, 40);
            bready_pct := 50; rready_pct := 50;
          end if;
          for i in c_before'range loop
            good_transfer(std_logic_vector(to_unsigned(16#30000# - c_before(i)*c_bytes, 32)),
                          minimum(c_words(i), c_maxwords), x"C0000000",
                          "transfer " & to_string(i) & " of pass " & to_string(pass));
          end loop;
        end loop;
        check(n_bursts >= 2*17, "too few bursts: " & to_string(n_bursts));

      elsif run("directed_fixed_addr") then
        s_quota := -1; s_last_pct := 100;
        idle(6);
        good_transfer(x"00012000", minimum(40, c_maxwords), x"C8000000", "fixed address, 40 words");
        good_transfer(x"00012340", minimum(16, c_maxwords), x"C8000000", "fixed address, 16 words");
        set_ready(40, 80, 60, 40);
        good_transfer(x"00012FC0", minimum(37, c_maxwords), x"C8000000", "fixed address, 37 words");
        good_transfer(x"00012FC0", 1, x"C8000000", "fixed address, 1 word");
        check_equal(n_fixed, n_bursts, "bursts with a fixed address");
        -- and back to an incrementing address
        good_transfer(x"00012FC0", minimum(20, c_maxwords), x"C0000000", "incrementing again");

      elsif run("directed_tlast_sync") then
        -- Words without TLAST while idle: the core is in the middle of a packet
        s_quota := -1; s_last_pct := 0;
        idle(30);
        axil_read(16#00#);
        if g_tlast_sync = 1 and g_tready_while_idle = 1 then
          check_equal(rd_data(26), '1', "waiting for TLAST");
        end if;
        b0 := n_beats;
        i0 := n_int;
        words := minimum(c_maxburst + 3, c_maxwords);
        start_transfer(x"00020000", words);
        -- still the same packet: with OPT_TLAST_SYNC nothing may be written
        idle(3*c_maxburst + 40);
        axil_read(16#00#);
        if g_tlast_sync = 1 and g_tready_while_idle = 1 then
          check_equal(n_beats, b0, "words written before the TLAST");
          check_equal(rd_data(31), '1', "busy");
          check_equal(rd_data(26), '1', "waiting for TLAST while busy");
        end if;
        -- the packet ends (a core that stalls the stream while idle may not take these
        -- words: it has then finished already)
        s_quota := 4; s_last_at_end := true;
        for i in 1 to 2000 loop
          exit when s_quota = 0;
          step;
        end loop;
        s_quota := -1; s_last_at_end := false;
        wait_int(i0);
        check_ended('0', "after the TLAST");
        if g_tlast_sync = 1 and g_tready_while_idle = 1 then
          check_equal(n_beats - b0, words, "words written");
        end if;
        -- a second one, with TLAST on the very word before the start is seen
        s_last_pct := 100;
        idle(10);
        good_transfer(x"00021000", minimum(c_maxburst, c_maxwords), x"C0000000", "second transfer");

      elsif run("directed_overflow") then
        idle(6);
        -- The memory takes no data, the source does not wait: the FIFO fills, then words are lost
        words := minimum(4*c_fifo, c_maxwords);
        i0 := n_int;
        start_transfer(x"00040000", words);
        wready_pct := 0;
        s_hold := false; s_quota := -1; s_last_pct := 100;
        idle(c_fifo + 300);
        axil_read(16#00#);
        check_equal(rd_data(30), '1', "error while the memory is stalled");
        check_equal(rd_data(23), '1', "stream error while the memory is stalled");
        check_equal(n_int, i0, "interrupts while the memory is stalled");
        wready_pct := 100;
        wait_int(i0);
        check_ended('1', "after the stream error");
        check_equal(rd_data(25 downto 23), std_logic_vector'("001"), "error code");
        -- clear the error
        s_hold := true;
        axil_write(16#00#, x"40000000");
        axil_read(16#00#);
        check_equal(rd_data(30), '0', "error after clearing it");
        -- The core's internal overflow flag is only looked at again in a cycle in which the
        -- stream is stalled, so it can still be set here, and the next transfer then ends
        -- with the stream error at once. Whether it does depends on the options; the two
        -- copies have to agree.
        i0 := n_int;
        start_transfer(x"00041000", minimum(2*c_maxburst + 1, c_maxwords));
        wait_int(i0);
        idle(3);
        read_all;
        -- a reset does clear it
        rst_hold := 2;
        idle(10);
        good_transfer(x"00041000", minimum(2*c_maxburst + 1, c_maxwords), x"C0000000", "after the reset");
        -- continuous mode and idle: the FIFO is not cleared, fills, and the error shows
        -- without a transfer
        b0 := n_int;
        axil_write(16#00#, x"10000000");
        s_hold := false;
        idle(c_fifo + 300);
        axil_read(16#00#);
        check_equal(rd_data(30), '1', "error in continuous mode while idle");
        check_equal(rd_data(28), '0', "continuous mode after the error");
        check(n_int > b0, "no interrupt for the error in continuous mode");
        read_all;

      elsif run("directed_abort") then
        s_quota := -1; s_last_pct := 100;
        set_ready(60, 30, 60, 100);
        idle(6);
        words := minimum(maximum(8*c_maxburst, 400), c_maxwords);
        b0 := n_beats;
        i0 := n_int;
        start_transfer(x"00050000", words);
        -- into the second burst
        wait_beats(b0 + c_maxburst + c_maxburst/2);
        -- a wrong key does nothing
        axil_write(16#00#, std_logic_vector(to_unsigned((g_abort_key + 1) mod 128, 8)) & x"000000");
        idle(4);
        axil_read(16#00#);
        check_equal(rd_data(31), '1', "busy after a wrong key");
        check_equal(rd_data(22), '0', "abort after a wrong key");
        -- the key with the strobe of its byte off does nothing either
        axil_write(16#00#, std_logic_vector(to_unsigned(g_abort_key, 8)) & x"000000", "0111");
        idle(4);
        axil_read(16#00#);
        check_equal(rd_data(31), '1', "busy after the key without its strobe");
        -- the abort
        axil_write(16#00#, std_logic_vector(to_unsigned(g_abort_key, 8)) & x"000000");
        read_all;
        wait_int(i0);
        check_ended('0', "after the abort");
        check(n_beats - b0 < words, "the abort did not shorten the transfer");
        b1 := n_bursts;
        idle(50);
        check_equal(n_bursts, b1, "bursts after the abort");

        -- abort before there is any data
        s_quota := 0;
        idle(10);
        b0 := n_beats;
        i0 := n_int;
        start_transfer(x"00051000", words);
        idle(10);
        axil_write(16#00#, std_logic_vector(to_unsigned(g_abort_key, 8)) & x"000000");
        wait_int(i0);
        check_ended('0', "after the abort without data");
        check_equal(n_beats, b0, "words written without data");

        -- and a whole transfer after it
        s_quota := -1;
        set_ready(100, 100, 100, 100);
        good_transfer(x"00052000", minimum(2*c_maxburst + 2, c_maxwords), x"C0000000", "after the aborts");

      elsif run("directed_error") then
        s_quota := -1; s_last_pct := 100;
        idle(6);
        words := minimum(6*c_maxburst, c_maxwords);
        -- slave error on the second burst
        err_at := 2; err_code := "10";
        b0 := n_beats;
        i0 := n_int;
        start_transfer(x"00060000", words);
        wait_int(i0);
        check_ended('1', "after the slave error");
        check_equal(rd_data(25 downto 23), std_logic_vector'("010"), "error code after the slave error");
        check(n_beats - b0 < words, "the error did not shorten the transfer");
        -- a start that does not clear the error is ignored
        axil_write(16#18#, f_len(words));
        axil_write(16#00#, x"80000000");
        idle(20);
        axil_read(16#00#);
        check_equal(rd_data(31), '0', "busy after a start with the error set");
        check_equal(rd_data(30), '1', "error after a start that does not clear it");
        -- decode error on the first burst, with slow handshakes
        set_ready(50, 50, 30, 100);
        err_at := 1; err_code := "11";
        i0 := n_int;
        start_transfer(x"00061000", words);
        wait_int(i0);
        check_ended('1', "after the decode error");
        check_equal(rd_data(25 downto 23), std_logic_vector'("100"), "error code after the decode error");
        check_equal(n_resp_err, 2, "error responses sent");
        -- clear and run a clean transfer
        set_ready(100, 100, 100, 100);
        good_transfer(x"00062000", minimum(2*c_maxburst + 2, c_maxwords), x"C0000000", "after the errors");

      elsif run("directed_reset") then
        s_quota := -1; s_last_pct := 100;
        set_ready(40, 40, 60, 100);
        idle(6);
        -- whole bursts: the stream is faster than the memory here
        words := 2*c_maxburst;
        b0 := n_beats;
        start_transfer(x"00070000", words);
        wait_beats(b0 + c_maxburst/2 + 1);
        rst_hold := 2;
        idle(12);
        read_all;
        check_equal(rd_data(31 downto 27), std_logic_vector'("00000"), "status after the reset");
        b1 := n_bursts;
        idle(100);
        check_equal(n_bursts, b1, "bursts after the reset");
        good_transfer(x"00071000", words, x"C0000000", "after the reset");
        -- reset while the address of a burst waits
        awready_pct := 0;
        b0 := n_bursts;
        start_transfer(x"00072000", words);
        idle(c_maxburst + 60);
        rst_hold := 1;
        idle(10);
        awready_pct := 40;
        idle(50);
        check_equal(n_bursts, b0, "bursts taken");
        good_transfer(x"00073000", words, x"C0000000", "after the second reset");

      elsif run("directed_continuous") then
        s_quota := -1; s_last_pct := 10;
        idle(6);
        words := minimum(c_maxburst + 3, c_maxwords);
        b0 := n_beats;
        i0 := n_int;
        start_transfer(x"00080000", words, x"D0000000");
        read_all;
        wait_int(i0);
        check_ended('0', "first continuous transfer");
        check_equal(rd_data(28), '1', "continuous mode");
        -- the address register has moved on to where the next one starts
        axil_read(16#10#);
        addr_exp := to_unsigned(16#80000# + words*c_bytes, 32);
        if g_addr_width < 32 then
          addr_exp(31 downto g_addr_width) := (others => '0');
        end if;
        check_equal(rd_data, std_logic_vector(addr_exp), "address after the first");
        idle(c_fifo + 50);
        i0 := n_int;
        axil_write(16#00#, x"D0000000");
        wait_int(i0);
        check_ended('0', "second continuous transfer");
        check_equal(n_beats - b0, 2*words, "words written");
        set_ready(100, 100, 50, 50);
        i0 := n_int;
        axil_write(16#00#, x"90000000");
        wait_int(i0);
        check_ended('0', "third continuous transfer");
        check_equal(n_beats - b0, 3*words, "words written");
        -- back to a single transfer: the FIFO is cleared first
        axil_write(16#00#, x"00000000");
        idle(5);
        good_transfer(x"00081000", words, x"C0000000", "after continuous mode");

      elsif run("directed_full_fifo") then
        -- Continuous mode while idle: the FIFO keeps what the stream brings and fills up
        s_quota := -1; s_last_pct := 100;
        idle(6);
        axil_write(16#00#, x"10000000");
        idle(c_fifo + 30);
        -- A transfer shorter than a burst now waits for the low bits of the fill count to
        -- reach its length, which a full FIFO never does: nothing is written
        b0 := n_beats;
        i0 := n_int;
        words := maximum(c_maxburst - 1, 1);
        start_transfer(x"00090000", words, x"D0000000");
        idle(4*c_maxburst + 300);
        read_all;
        info("full FIFO, transfer of " & to_string(words) & " words: " & to_string(n_beats - b0) &
             " written, " & to_string(n_int - i0) & " interrupts, status " & to_hstring(rd_data));
        if n_int = i0 then
          -- an abort ends it
          axil_write(16#00#, std_logic_vector(to_unsigned(g_abort_key, 8)) & x"000000");
          wait_int(i0);
        end if;
        check_ended('0', "after the transfer with a full FIFO");
        -- a transfer of whole bursts does run with a full FIFO
        idle(c_fifo + 30);
        b0 := n_beats;
        i0 := n_int;
        axil_write(16#10#, x"00091000");
        axil_write(16#18#, f_len(2*c_maxburst));
        axil_write(16#00#, x"D0000000");
        wait_int(i0);
        check_ended('0', "whole bursts with a full FIFO");
        check_equal(n_beats - b0, 2*c_maxburst, "words written");
        -- out of continuous mode: the FIFO is cleared
        axil_write(16#00#, x"00000000");
        idle(5);
        good_transfer(x"00092000", minimum(c_maxburst + 3, c_maxwords), x"C0000000", "after continuous mode");
      end if;
    end loop;

    idle(4);
    info("Compared " & to_string(cycles_compared) & " cycles: " & to_string(n_bursts) & " bursts, " &
         to_string(n_beats) & " words written, " & to_string(n_axil_wr) & " register writes, " &
         to_string(n_axil_rd) & " register reads, " & to_string(n_int) & " interrupts");
    check(n_axil_wr > 0 and n_axil_rd > 0 and n_bursts > 0 and n_beats > 0 and n_int > 0,
          "the test did not use the control interface or wrote nothing");
    test_done <= true;
    test_runner_cleanup(runner);
  end process main;

  test_runner_watchdog(runner, 100 ms);

end architecture tb;
