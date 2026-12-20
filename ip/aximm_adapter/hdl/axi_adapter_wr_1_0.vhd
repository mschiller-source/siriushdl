--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  axi_adapter_wr_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: AXI4 data width adapter, write channels (AW, W, B)
--
-- A VHDL translation of rtl/axi_adapter_wr.v from the verilog-axi project (Alex Forencich,
-- MIT licence, https://github.com/alexforencich/verilog-axi). It behaves the same as the
-- Verilog on every clock cycle. Generics, ports and internal names are those of the Verilog,
-- and the code keeps its structure: one process works out the next state, one registers it.
--
-- One write burst is handled at a time. What happens to it depends on the two data widths:
--   same width      the burst is passed on unchanged
--   master wider    with CONVERT_BURST = 1 and awcache(1) set, a full-width burst (or any
--                   burst when CONVERT_NARROW_BURST = 1) is packed into fewer, wider beats.
--                   Any other burst is passed on as a narrow burst, with data and strobes
--                   moved to the byte lanes the address selects.
--   master narrower each beat wider than the master bus is cut into several beats. If the
--                   result is longer than 256 beats it is sent as several bursts. The
--                   response returned is that of the last of them that was not OKAY.
--
-- The W output has a register and a spare register, so m_axi_wready is not passed
-- combinationally to s_axi_wready.
--
--   S_STRB_WIDTH, M_STRB_WIDTH   bytes per data word; give them explicitly (the Verilog
--                                default is the data width / 8, here the default is 4)
--   *USER_ENABLE                 0: that user output is zero
--   CONVERT_BURST, CONVERT_NARROW_BURST   see "master wider" above
--   FORWARD_ID                   0: m_axi_awid is zero
--------------------------------------------------------------------------------
-- Copyright (c) 2018 Alex Forencich (original Verilog)
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA. (VHDL translation)
--
-- Permission is hereby granted, free of charge, to any person obtaining a copy
-- of this software and associated documentation files (the "Software"), to deal
-- in the Software without restriction, including without limitation the rights
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
-- copies of the Software, and to permit persons to whom the Software is
-- furnished to do so, subject to the following conditions:
--
-- The above copyright notice and this permission notice shall be included in
-- all copies or substantial portions of the Software.
--
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
-- THE SOFTWARE.
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

entity axi_adapter_wr_1_0 is
  generic (
    -- Width of address bus in bits
    ADDR_WIDTH           : integer              := 32;
    -- Width of input (slave) interface data bus in bits
    S_DATA_WIDTH         : integer              := 32;
    -- Width of input (slave) interface wstrb (width of data bus in words)
    S_STRB_WIDTH         : integer              := 4;
    -- Width of output (master) interface data bus in bits
    M_DATA_WIDTH         : integer              := 32;
    -- Width of output (master) interface wstrb (width of data bus in words)
    M_STRB_WIDTH         : integer              := 4;
    -- Width of ID signal
    ID_WIDTH             : integer              := 8;
    -- Propagate awuser signal
    AWUSER_ENABLE        : natural range 0 to 1 := 0;
    -- Width of awuser signal
    AWUSER_WIDTH         : integer              := 1;
    -- Propagate wuser signal
    WUSER_ENABLE         : natural range 0 to 1 := 0;
    -- Width of wuser signal
    WUSER_WIDTH          : integer              := 1;
    -- Propagate buser signal
    BUSER_ENABLE         : natural range 0 to 1 := 0;
    -- Width of buser signal
    BUSER_WIDTH          : integer              := 1;
    -- When adapting to a wider bus, re-pack full-width burst instead of passing through narrow burst if possible
    CONVERT_BURST        : natural range 0 to 1 := 1;
    -- When adapting to a wider bus, re-pack all bursts instead of passing through narrow burst if possible
    CONVERT_NARROW_BURST : natural range 0 to 1 := 0;
    -- Forward ID through adapter
    FORWARD_ID           : natural range 0 to 1 := 0
  );
  port (
    clk            : in  std_logic;
    rst            : in  std_logic;

    -- AXI slave interface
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

    -- AXI master interface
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
    m_axi_bready   : out std_logic
  );
end entity axi_adapter_wr_1_0;

architecture rtl of axi_adapter_wr_1_0 is

  -- Same result as the Verilog $clog2
  function f_clog2(n : positive) return natural is
    variable r : natural := 0;
  begin
    while 2**r < n loop
      r := r + 1;
    end loop;
    return r;
  end function;

  function f_pick(c : boolean; a, b : integer) return integer is
  begin
    if c then
      return a;
    end if;
    return b;
  end function;

  function f_max(a, b : integer) return integer is
  begin
    return f_pick(a > b, a, b);
  end function;

  -- Zero-extends or truncates, as a Verilog assignment between different widths does
  function f_fit(v : std_logic_vector; n : natural) return std_logic_vector is
  begin
    return std_logic_vector(resize(unsigned(v), n));
  end function;

  -- OR of all bits. A Verilog "v != 0" is true when this is '1', "v == 0" when it is '0'.
  function f_or(v : unsigned) return std_logic is
    variable r : std_logic := '0';
  begin
    for i in v'range loop
      r := r or v(i);
    end loop;
    return r;
  end function;

  -- A vector as a number. Zero when a bit is undefined, without the warning of to_integer.
  function f_int(v : unsigned) return natural is
  begin
    return to_integer(to_01(v));
  end function;

  -- Value of the address bits hi-1 downto lo, zero when that field is empty
  function f_field(a : unsigned; hi, lo : natural) return natural is
  begin
    if hi <= lo then
      return 0;
    end if;
    return f_int(a(hi-1 downto lo));
  end function;

  -- One bit of a vector, undefined when the vector does not have that bit
  function f_bit(a : unsigned; i : natural) return std_logic is
  begin
    if i > a'high then
      return 'X';
    end if;
    return a(i);
  end function;

  -- Shift left where a negative count shifts everything out. In the Verilog the count is an
  -- unsigned 32 bit value, so a negative count is a very large one.
  function f_shl(v : unsigned; n : integer) return unsigned is
    variable r : unsigned(v'length-1 downto 0) := (others => '0');
  begin
    if n >= 0 then
      r := shift_left(v, n);
    end if;
    return r;
  end function;

  -- Replicates a vector n times, as the Verilog {n{v}}
  function f_repeat(v : std_logic_vector; n : natural) return std_logic_vector is
    variable r : std_logic_vector(n*v'length-1 downto 0);
  begin
    for k in 0 to n-1 loop
      r((k+1)*v'length-1 downto k*v'length) := v;
    end loop;
    return r;
  end function;

  constant S_ADDR_BIT_OFFSET : natural := f_clog2(S_STRB_WIDTH);
  constant M_ADDR_BIT_OFFSET : natural := f_clog2(M_STRB_WIDTH);
  constant S_WORD_WIDTH      : integer := S_STRB_WIDTH;
  constant M_WORD_WIDTH      : integer := M_STRB_WIDTH;
  constant S_WORD_SIZE       : integer := S_DATA_WIDTH/S_WORD_WIDTH;
  constant M_WORD_SIZE       : integer := M_DATA_WIDTH/M_WORD_WIDTH;
  constant S_BURST_SIZE      : natural := f_clog2(S_STRB_WIDTH);
  constant M_BURST_SIZE      : natural := f_clog2(M_STRB_WIDTH);

  -- output bus is wider
  constant EXPAND     : boolean := M_STRB_WIDTH > S_STRB_WIDTH;
  constant DATA_WIDTH : integer := f_pick(EXPAND, M_DATA_WIDTH, S_DATA_WIDTH);
  constant STRB_WIDTH : integer := f_pick(EXPAND, M_STRB_WIDTH, S_STRB_WIDTH);
  -- required number of segments in wider bus
  constant SEGMENT_COUNT : integer := f_pick(EXPAND, M_STRB_WIDTH / S_STRB_WIDTH, S_STRB_WIDTH / M_STRB_WIDTH);
  -- data width and keep width per segment
  constant SEGMENT_DATA_WIDTH : integer := DATA_WIDTH / SEGMENT_COUNT;
  constant SEGMENT_STRB_WIDTH : integer := STRB_WIDTH / SEGMENT_COUNT;

  -- Widths the Verilog works in when it calculates the burst length of the master side.
  -- An expression there is as wide as its widest operand or its target.
  constant LEN_CALC_WIDTH   : integer := f_max(f_max(8, S_ADDR_BIT_OFFSET+9), M_ADDR_BIT_OFFSET);
  constant BURST_CALC_WIDTH : integer := f_max(8, ADDR_WIDTH);

  constant STATE_IDLE   : std_logic_vector(1 downto 0) := "00";
  constant STATE_DATA   : std_logic_vector(1 downto 0) := "01";
  constant STATE_DATA_2 : std_logic_vector(1 downto 0) := "10";
  constant STATE_RESP   : std_logic_vector(1 downto 0) := "11";

  signal state_reg  : std_logic_vector(1 downto 0) := STATE_IDLE;
  signal state_next : std_logic_vector(1 downto 0);

  -- Where the next-state process reads a value back after assigning it, that value is a
  -- variable of the process with the Verilog name (addr_next ...), and the signal that
  -- carries it to the register has the suffix _s.
  signal id_reg, id_next       : std_logic_vector(ID_WIDTH-1 downto 0)    := (others => '0');
  signal addr_reg, addr_next_s : unsigned(ADDR_WIDTH-1 downto 0)          := (others => '0');
  signal data_reg, data_next_s : std_logic_vector(DATA_WIDTH-1 downto 0)  := (others => '0');
  signal strb_reg, strb_next_s : std_logic_vector(STRB_WIDTH-1 downto 0)  := (others => '0');
  signal wuser_reg, wuser_next : std_logic_vector(WUSER_WIDTH-1 downto 0) := (others => '0');
  signal burst_reg, burst_next : unsigned(7 downto 0)                     := (others => '0');
  signal burst_size_reg, burst_size_next                 : unsigned(2 downto 0) := (others => '0');
  signal master_burst_reg, master_burst_next_s           : unsigned(7 downto 0) := (others => '0');
  signal master_burst_size_reg, master_burst_size_next_s : unsigned(2 downto 0) := (others => '0');
  signal burst_active_reg, burst_active_next     : std_logic := '0';
  signal first_transfer_reg, first_transfer_next : std_logic := '0';

  signal s_axi_awready_reg, s_axi_awready_next : std_logic := '0';
  signal s_axi_wready_reg, s_axi_wready_next   : std_logic := '0';
  signal s_axi_bid_reg, s_axi_bid_next         : std_logic_vector(ID_WIDTH-1 downto 0)    := (others => '0');
  signal s_axi_bresp_reg, s_axi_bresp_next     : std_logic_vector(1 downto 0)             := (others => '0');
  signal s_axi_buser_reg, s_axi_buser_next     : std_logic_vector(BUSER_WIDTH-1 downto 0) := (others => '0');
  signal s_axi_bvalid_reg, s_axi_bvalid_next   : std_logic := '0';

  signal m_axi_awid_reg, m_axi_awid_next         : std_logic_vector(ID_WIDTH-1 downto 0)     := (others => '0');
  signal m_axi_awaddr_reg, m_axi_awaddr_next     : std_logic_vector(ADDR_WIDTH-1 downto 0)   := (others => '0');
  signal m_axi_awlen_reg, m_axi_awlen_next       : std_logic_vector(7 downto 0)              := (others => '0');
  signal m_axi_awsize_reg, m_axi_awsize_next     : std_logic_vector(2 downto 0)              := (others => '0');
  signal m_axi_awburst_reg, m_axi_awburst_next   : std_logic_vector(1 downto 0)              := (others => '0');
  signal m_axi_awlock_reg, m_axi_awlock_next     : std_logic := '0';
  signal m_axi_awcache_reg, m_axi_awcache_next   : std_logic_vector(3 downto 0)              := (others => '0');
  signal m_axi_awprot_reg, m_axi_awprot_next     : std_logic_vector(2 downto 0)              := (others => '0');
  signal m_axi_awqos_reg, m_axi_awqos_next       : std_logic_vector(3 downto 0)              := (others => '0');
  signal m_axi_awregion_reg, m_axi_awregion_next : std_logic_vector(3 downto 0)              := (others => '0');
  signal m_axi_awuser_reg, m_axi_awuser_next     : std_logic_vector(AWUSER_WIDTH-1 downto 0) := (others => '0');
  signal m_axi_awvalid_reg, m_axi_awvalid_next   : std_logic := '0';
  signal m_axi_bready_reg, m_axi_bready_next     : std_logic := '0';

  -- internal datapath
  signal m_axi_wdata_int        : std_logic_vector(M_DATA_WIDTH-1 downto 0);
  signal m_axi_wstrb_int        : std_logic_vector(M_STRB_WIDTH-1 downto 0);
  signal m_axi_wlast_int        : std_logic;
  signal m_axi_wuser_int        : std_logic_vector(WUSER_WIDTH-1 downto 0);
  signal m_axi_wvalid_int       : std_logic;
  signal m_axi_wready_int_reg   : std_logic := '0';
  signal m_axi_wready_int_early : std_logic;

  -- output datapath logic
  signal m_axi_wdata_reg  : std_logic_vector(M_DATA_WIDTH-1 downto 0) := (others => '0');
  signal m_axi_wstrb_reg  : std_logic_vector(M_STRB_WIDTH-1 downto 0) := (others => '0');
  signal m_axi_wlast_reg  : std_logic := '0';
  signal m_axi_wuser_reg  : std_logic_vector(WUSER_WIDTH-1 downto 0) := (others => '0');
  signal m_axi_wvalid_reg, m_axi_wvalid_next : std_logic := '0';

  signal temp_m_axi_wdata_reg  : std_logic_vector(M_DATA_WIDTH-1 downto 0) := (others => '0');
  signal temp_m_axi_wstrb_reg  : std_logic_vector(M_STRB_WIDTH-1 downto 0) := (others => '0');
  signal temp_m_axi_wlast_reg  : std_logic := '0';
  signal temp_m_axi_wuser_reg  : std_logic_vector(WUSER_WIDTH-1 downto 0) := (others => '0');
  signal temp_m_axi_wvalid_reg, temp_m_axi_wvalid_next : std_logic := '0';

  -- datapath control
  signal store_axi_w_int_to_output  : std_logic;
  signal store_axi_w_int_to_temp    : std_logic;
  signal store_axi_w_temp_to_output : std_logic;

begin

  -- bus width assertions
  assert S_WORD_SIZE * S_STRB_WIDTH = S_DATA_WIDTH
    report "AXI slave interface data width not evenly divisible" severity failure;
  assert M_WORD_SIZE * M_STRB_WIDTH = M_DATA_WIDTH
    report "AXI master interface data width not evenly divisible" severity failure;
  assert S_WORD_SIZE = M_WORD_SIZE
    report "word size mismatch" severity failure;
  assert 2**f_clog2(S_WORD_WIDTH) = S_WORD_WIDTH
    report "AXI slave interface word width must be even power of two" severity failure;
  assert 2**f_clog2(M_WORD_WIDTH) = M_WORD_WIDTH
    report "AXI master interface word width must be even power of two" severity failure;
  -- Not checked by the Verilog, which does not work outside these limits either
  assert S_STRB_WIDTH <= 128 and M_STRB_WIDTH <= 128
    report "data buses wider than 1024 bits are not supported: awsize cannot describe them" severity failure;
  assert ADDR_WIDTH >= f_max(S_ADDR_BIT_OFFSET, M_ADDR_BIT_OFFSET)
    report "ADDR_WIDTH is not supported: it has to cover the byte lanes of the wider data bus" severity failure;

  s_axi_awready <= s_axi_awready_reg;
  s_axi_wready  <= s_axi_wready_reg;
  s_axi_bid     <= s_axi_bid_reg;
  s_axi_bresp   <= s_axi_bresp_reg;
  s_axi_buser   <= s_axi_buser_reg when BUSER_ENABLE = 1 else (others => '0');
  s_axi_bvalid  <= s_axi_bvalid_reg;

  m_axi_awid     <= m_axi_awid_reg when FORWARD_ID = 1 else (others => '0');
  m_axi_awaddr   <= m_axi_awaddr_reg;
  m_axi_awlen    <= m_axi_awlen_reg;
  m_axi_awsize   <= m_axi_awsize_reg;
  m_axi_awburst  <= m_axi_awburst_reg;
  m_axi_awlock   <= m_axi_awlock_reg;
  m_axi_awcache  <= m_axi_awcache_reg;
  m_axi_awprot   <= m_axi_awprot_reg;
  m_axi_awqos    <= m_axi_awqos_reg;
  m_axi_awregion <= m_axi_awregion_reg;
  m_axi_awuser   <= m_axi_awuser_reg when AWUSER_ENABLE = 1 else (others => '0');
  m_axi_awvalid  <= m_axi_awvalid_reg;
  m_axi_bready   <= m_axi_bready_reg;

  next_state_proc : process(all)
    variable addr_next              : unsigned(ADDR_WIDTH-1 downto 0);
    variable data_next              : std_logic_vector(DATA_WIDTH-1 downto 0);
    variable strb_next              : std_logic_vector(STRB_WIDTH-1 downto 0);
    variable master_burst_next      : unsigned(7 downto 0);
    variable master_burst_size_next : unsigned(2 downto 0);
    -- s_axi_awsize and the two size registers as numbers
    variable awsize_i            : natural range 0 to 7;
    variable burst_size_i        : natural range 0 to 7;
    variable master_burst_size_i : natural range 0 to 7;
    -- segment of the wider bus that the current address selects
    variable segment     : natural;
    variable len_calc    : unsigned(LEN_CALC_WIDTH-1 downto 0);
    variable len_calc_9  : unsigned(8 downto 0);
    variable low_beats   : unsigned(BURST_CALC_WIDTH-1 downto 0);
    variable addr_mask   : unsigned(ADDR_WIDTH-1 downto 0);
  begin
    state_next <= STATE_IDLE;

    id_next                <= id_reg;
    addr_next              := addr_reg;
    data_next              := data_reg;
    strb_next              := strb_reg;
    wuser_next             <= wuser_reg;
    burst_next             <= burst_reg;
    burst_size_next        <= burst_size_reg;
    master_burst_next      := master_burst_reg;
    master_burst_size_next := master_burst_size_reg;
    burst_active_next      <= burst_active_reg;
    first_transfer_next    <= first_transfer_reg;

    s_axi_awready_next  <= '0';
    s_axi_wready_next   <= '0';
    s_axi_bid_next      <= s_axi_bid_reg;
    s_axi_bresp_next    <= s_axi_bresp_reg;
    s_axi_buser_next    <= s_axi_buser_reg;
    s_axi_bvalid_next   <= s_axi_bvalid_reg and not s_axi_bready;
    m_axi_awid_next     <= m_axi_awid_reg;
    m_axi_awaddr_next   <= m_axi_awaddr_reg;
    m_axi_awlen_next    <= m_axi_awlen_reg;
    m_axi_awsize_next   <= m_axi_awsize_reg;
    m_axi_awburst_next  <= m_axi_awburst_reg;
    m_axi_awlock_next   <= m_axi_awlock_reg;
    m_axi_awcache_next  <= m_axi_awcache_reg;
    m_axi_awprot_next   <= m_axi_awprot_reg;
    m_axi_awqos_next    <= m_axi_awqos_reg;
    m_axi_awregion_next <= m_axi_awregion_reg;
    m_axi_awuser_next   <= m_axi_awuser_reg;
    m_axi_awvalid_next  <= m_axi_awvalid_reg and not m_axi_awready;
    m_axi_bready_next   <= '0';

    awsize_i            := f_int(unsigned(s_axi_awsize));
    burst_size_i        := f_int(burst_size_reg);
    master_burst_size_i := f_int(master_burst_size_reg);

    if SEGMENT_COUNT = 1 then
      -- master output is same width; direct transfer with no splitting/merging
      m_axi_wdata_int  <= f_fit(s_axi_wdata, M_DATA_WIDTH);
      m_axi_wstrb_int  <= f_fit(s_axi_wstrb, M_STRB_WIDTH);
      m_axi_wlast_int  <= s_axi_wlast;
      m_axi_wuser_int  <= s_axi_wuser;
      m_axi_wvalid_int <= '0';

      case state_reg is
        when STATE_IDLE =>
          -- idle state; wait for new burst
          s_axi_awready_next <= not m_axi_awvalid_reg;

          if s_axi_awready_reg = '1' and s_axi_awvalid = '1' then
            s_axi_awready_next  <= '0';
            id_next             <= s_axi_awid;
            m_axi_awid_next     <= s_axi_awid;
            m_axi_awaddr_next   <= s_axi_awaddr;
            m_axi_awlen_next    <= s_axi_awlen;
            m_axi_awsize_next   <= s_axi_awsize;
            m_axi_awburst_next  <= s_axi_awburst;
            m_axi_awlock_next   <= s_axi_awlock;
            m_axi_awcache_next  <= s_axi_awcache;
            m_axi_awprot_next   <= s_axi_awprot;
            m_axi_awqos_next    <= s_axi_awqos;
            m_axi_awregion_next <= s_axi_awregion;
            m_axi_awuser_next   <= s_axi_awuser;
            m_axi_awvalid_next  <= '1';
            s_axi_wready_next   <= m_axi_wready_int_early;
            state_next          <= STATE_DATA;
          else
            state_next <= STATE_IDLE;
          end if;

        when STATE_DATA =>
          -- data state; transfer write data
          s_axi_wready_next <= m_axi_wready_int_early;

          if s_axi_wready_reg = '1' and s_axi_wvalid = '1' then
            m_axi_wdata_int  <= f_fit(s_axi_wdata, M_DATA_WIDTH);
            m_axi_wstrb_int  <= f_fit(s_axi_wstrb, M_STRB_WIDTH);
            m_axi_wlast_int  <= s_axi_wlast;
            m_axi_wuser_int  <= s_axi_wuser;
            m_axi_wvalid_int <= '1';
            if s_axi_wlast = '1' then
              -- last data word, wait for response
              s_axi_wready_next <= '0';
              m_axi_bready_next <= not s_axi_bvalid_reg;
              state_next        <= STATE_RESP;
            else
              state_next <= STATE_DATA;
            end if;
          else
            state_next <= STATE_DATA;
          end if;

        when STATE_RESP =>
          -- resp state; transfer write response
          m_axi_bready_next <= not s_axi_bvalid_reg;

          if m_axi_bready_reg = '1' and m_axi_bvalid = '1' then
            m_axi_bready_next  <= '0';
            s_axi_bid_next     <= id_reg;
            s_axi_bresp_next   <= m_axi_bresp;
            s_axi_buser_next   <= m_axi_buser;
            s_axi_bvalid_next  <= '1';
            s_axi_awready_next <= not m_axi_awvalid_reg;
            state_next         <= STATE_IDLE;
          else
            state_next <= STATE_RESP;
          end if;

        when others =>
          -- STATE_DATA_2 is not used with equal widths; the defaults return to idle
          null;
      end case;

    elsif EXPAND then
      -- master output is wider; merge writes
      m_axi_wdata_int  <= f_fit(f_repeat(s_axi_wdata, M_WORD_WIDTH/S_WORD_WIDTH), M_DATA_WIDTH);
      m_axi_wstrb_int  <= f_fit(s_axi_wstrb, M_STRB_WIDTH);
      m_axi_wlast_int  <= s_axi_wlast;
      m_axi_wuser_int  <= s_axi_wuser;
      m_axi_wvalid_int <= '0';

      segment := f_field(addr_reg, M_ADDR_BIT_OFFSET, S_ADDR_BIT_OFFSET);

      case state_reg is
        when STATE_IDLE =>
          -- idle state; wait for new burst
          s_axi_awready_next <= not m_axi_awvalid_reg;

          data_next := (others => '0');
          strb_next := (others => '0');

          if s_axi_awready_reg = '1' and s_axi_awvalid = '1' then
            s_axi_awready_next <= '0';
            id_next            <= s_axi_awid;
            m_axi_awid_next    <= s_axi_awid;
            m_axi_awaddr_next  <= s_axi_awaddr;
            addr_next          := unsigned(s_axi_awaddr);
            burst_next         <= unsigned(s_axi_awlen);
            burst_size_next    <= unsigned(s_axi_awsize);
            if CONVERT_BURST = 1 and s_axi_awcache(1) = '1'
               and (CONVERT_NARROW_BURST = 1 or s_axi_awsize = std_logic_vector(to_unsigned(S_BURST_SIZE, 3))) then
              -- merge writes
              -- require CONVERT_BURST and awcache[1] set
              master_burst_size_next := to_unsigned(M_BURST_SIZE, 3);
              if CONVERT_NARROW_BURST = 1 then
                -- (bytes in the burst after the first + offset of the first byte in the wide word) / bytes per wide word
                len_calc := shift_left(resize(unsigned(s_axi_awlen), LEN_CALC_WIDTH), awsize_i)
                            + to_unsigned(f_field(unsigned(s_axi_awaddr), M_ADDR_BIT_OFFSET, 0), LEN_CALC_WIDTH);
                m_axi_awlen_next <= std_logic_vector(resize(shift_right(len_calc, M_BURST_SIZE), 8));
              else
                -- (beats after the first + segment of the first beat) / segments per wide word
                len_calc_9 := resize(unsigned(s_axi_awlen), 9)
                              + to_unsigned(f_field(unsigned(s_axi_awaddr), M_ADDR_BIT_OFFSET, S_ADDR_BIT_OFFSET), 9);
                m_axi_awlen_next <= std_logic_vector(resize(shift_right(len_calc_9, f_clog2(SEGMENT_COUNT)), 8));
              end if;
              m_axi_awsize_next <= std_logic_vector(to_unsigned(M_BURST_SIZE, 3));
              state_next        <= STATE_DATA_2;
            else
              -- output narrow burst
              master_burst_size_next := unsigned(s_axi_awsize);
              m_axi_awlen_next       <= s_axi_awlen;
              m_axi_awsize_next      <= s_axi_awsize;
              state_next             <= STATE_DATA;
            end if;
            m_axi_awburst_next  <= s_axi_awburst;
            m_axi_awlock_next   <= s_axi_awlock;
            m_axi_awcache_next  <= s_axi_awcache;
            m_axi_awprot_next   <= s_axi_awprot;
            m_axi_awqos_next    <= s_axi_awqos;
            m_axi_awregion_next <= s_axi_awregion;
            m_axi_awuser_next   <= s_axi_awuser;
            m_axi_awvalid_next  <= '1';
            s_axi_wready_next   <= m_axi_wready_int_early;
          else
            state_next <= STATE_IDLE;
          end if;

        when STATE_DATA =>
          -- data state; transfer write data
          s_axi_wready_next <= m_axi_wready_int_early;

          if s_axi_wready_reg = '1' and s_axi_wvalid = '1' then
            m_axi_wdata_int  <= f_fit(f_repeat(s_axi_wdata, M_WORD_WIDTH/S_WORD_WIDTH), M_DATA_WIDTH);
            m_axi_wstrb_int  <= std_logic_vector(shift_left(resize(unsigned(s_axi_wstrb), M_STRB_WIDTH), segment * S_STRB_WIDTH));
            m_axi_wlast_int  <= s_axi_wlast;
            m_axi_wuser_int  <= s_axi_wuser;
            m_axi_wvalid_int <= '1';
            addr_next        := addr_reg + shift_left(to_unsigned(1, ADDR_WIDTH), burst_size_i);
            if s_axi_wlast = '1' then
              s_axi_wready_next <= '0';
              m_axi_bready_next <= not s_axi_bvalid_reg;
              state_next        <= STATE_RESP;
            else
              state_next <= STATE_DATA;
            end if;
          else
            state_next <= STATE_DATA;
          end if;

        when STATE_DATA_2 =>
          s_axi_wready_next <= m_axi_wready_int_early;

          if s_axi_wready_reg = '1' and s_axi_wvalid = '1' then
            -- Put the input word into its segment of the wide word. (With a wider master
            -- SEGMENT_STRB_WIDTH is the S_WORD_WIDTH of the Verilog loop.)
            for seg in 0 to SEGMENT_COUNT-1 loop
              if seg = segment then
                if CONVERT_NARROW_BURST = 1 then
                  for i in 0 to SEGMENT_STRB_WIDTH-1 loop
                    if s_axi_wstrb(i) = '1' then
                      data_next(seg*SEGMENT_DATA_WIDTH + i*M_WORD_SIZE + M_WORD_SIZE-1 downto seg*SEGMENT_DATA_WIDTH + i*M_WORD_SIZE)
                        := s_axi_wdata(i*M_WORD_SIZE + M_WORD_SIZE-1 downto i*M_WORD_SIZE);
                      strb_next(seg*SEGMENT_STRB_WIDTH + i) := '1';
                    end if;
                  end loop;
                else
                  data_next((seg+1)*SEGMENT_DATA_WIDTH-1 downto seg*SEGMENT_DATA_WIDTH) := f_fit(s_axi_wdata, SEGMENT_DATA_WIDTH);
                  strb_next((seg+1)*SEGMENT_STRB_WIDTH-1 downto seg*SEGMENT_STRB_WIDTH) := f_fit(s_axi_wstrb, SEGMENT_STRB_WIDTH);
                end if;
              end if;
            end loop;
            m_axi_wdata_int <= f_fit(data_next, M_DATA_WIDTH);
            m_axi_wstrb_int <= f_fit(strb_next, M_STRB_WIDTH);
            m_axi_wlast_int <= s_axi_wlast;
            m_axi_wuser_int <= s_axi_wuser;
            burst_next      <= burst_reg - 1;
            addr_next       := addr_reg + shift_left(to_unsigned(1, ADDR_WIDTH), burst_size_i);
            if (f_bit(addr_next, master_burst_size_i) xor f_bit(addr_reg, master_burst_size_i)) = '1' then
              data_next        := (others => '0');
              strb_next        := (others => '0');
              m_axi_wvalid_int <= '1';
            end if;
            if f_or(burst_reg) = '0' then
              m_axi_wvalid_int  <= '1';
              s_axi_wready_next <= '0';
              m_axi_bready_next <= not s_axi_bvalid_reg;
              state_next        <= STATE_RESP;
            else
              state_next <= STATE_DATA_2;
            end if;
          else
            state_next <= STATE_DATA_2;
          end if;

        when STATE_RESP =>
          -- resp state; transfer write response
          m_axi_bready_next <= not s_axi_bvalid_reg;

          if m_axi_bready_reg = '1' and m_axi_bvalid = '1' then
            m_axi_bready_next  <= '0';
            s_axi_bid_next     <= id_reg;
            s_axi_bresp_next   <= m_axi_bresp;
            s_axi_buser_next   <= m_axi_buser;
            s_axi_bvalid_next  <= '1';
            s_axi_awready_next <= not m_axi_awvalid_reg;
            state_next         <= STATE_IDLE;
          else
            state_next <= STATE_RESP;
          end if;

        when others =>
          null;
      end case;

    else
      -- master output is narrower; split writes, and possibly split burst
      m_axi_wdata_int  <= f_fit(data_reg, M_DATA_WIDTH);
      m_axi_wstrb_int  <= f_fit(strb_reg, M_STRB_WIDTH);
      m_axi_wlast_int  <= '0';
      m_axi_wuser_int  <= wuser_reg;
      m_axi_wvalid_int <= '0';

      segment   := f_field(addr_reg, S_ADDR_BIT_OFFSET, M_ADDR_BIT_OFFSET);
      addr_mask := shift_left(to_unsigned(0, ADDR_WIDTH) - 1, master_burst_size_i);

      case state_reg is
        when STATE_IDLE =>
          -- idle state; wait for new burst
          s_axi_awready_next <= not m_axi_awvalid_reg;

          first_transfer_next <= '1';

          if s_axi_awready_reg = '1' and s_axi_awvalid = '1' then
            s_axi_awready_next <= '0';
            id_next            <= s_axi_awid;
            m_axi_awid_next    <= s_axi_awid;
            m_axi_awaddr_next  <= s_axi_awaddr;
            addr_next          := unsigned(s_axi_awaddr);
            burst_next         <= unsigned(s_axi_awlen);
            burst_size_next    <= unsigned(s_axi_awsize);
            burst_active_next  <= '1';
            if awsize_i > M_BURST_SIZE then
              -- need to adjust burst size
              -- narrow beats left in the first input beat, after the one the address points at
              low_beats := shift_right((not resize(unsigned(s_axi_awaddr), BURST_CALC_WIDTH))
                                       and shift_right(to_unsigned(255, BURST_CALC_WIDTH), 8 - awsize_i), M_BURST_SIZE);
              if f_or(shift_right(unsigned(s_axi_awlen), 8 + M_BURST_SIZE - awsize_i)) = '1' then
                -- limit burst length to max
                master_burst_next := shift_left(to_unsigned(255, 8), awsize_i - M_BURST_SIZE) or low_beats(7 downto 0);
              else
                master_burst_next := shift_left(unsigned(s_axi_awlen), awsize_i - M_BURST_SIZE) or low_beats(7 downto 0);
              end if;
              master_burst_size_next := to_unsigned(M_BURST_SIZE, 3);
              m_axi_awlen_next       <= std_logic_vector(master_burst_next);
              m_axi_awsize_next      <= std_logic_vector(master_burst_size_next);
            else
              -- pass through narrow (enough) burst
              master_burst_next      := unsigned(s_axi_awlen);
              master_burst_size_next := unsigned(s_axi_awsize);
              m_axi_awlen_next       <= s_axi_awlen;
              m_axi_awsize_next      <= s_axi_awsize;
            end if;
            m_axi_awburst_next  <= s_axi_awburst;
            m_axi_awlock_next   <= s_axi_awlock;
            m_axi_awcache_next  <= s_axi_awcache;
            m_axi_awprot_next   <= s_axi_awprot;
            m_axi_awqos_next    <= s_axi_awqos;
            m_axi_awregion_next <= s_axi_awregion;
            m_axi_awuser_next   <= s_axi_awuser;
            m_axi_awvalid_next  <= '1';
            s_axi_wready_next   <= m_axi_wready_int_early;
            state_next          <= STATE_DATA;
          else
            state_next <= STATE_IDLE;
          end if;

        when STATE_DATA =>
          s_axi_wready_next <= m_axi_wready_int_early;

          if s_axi_wready_reg = '1' and s_axi_wvalid = '1' then
            data_next         := f_fit(s_axi_wdata, DATA_WIDTH);
            strb_next         := f_fit(s_axi_wstrb, STRB_WIDTH);
            wuser_next        <= s_axi_wuser;
            m_axi_wdata_int   <= f_fit(std_logic_vector(shift_right(unsigned(s_axi_wdata), segment * M_DATA_WIDTH)), M_DATA_WIDTH);
            m_axi_wstrb_int   <= f_fit(std_logic_vector(shift_right(unsigned(s_axi_wstrb), segment * M_STRB_WIDTH)), M_STRB_WIDTH);
            m_axi_wlast_int   <= '0';
            m_axi_wuser_int   <= s_axi_wuser;
            m_axi_wvalid_int  <= '1';
            burst_next        <= burst_reg - 1;
            burst_active_next <= f_or(burst_reg);
            master_burst_next := master_burst_reg - 1;
            addr_next         := (addr_reg + shift_left(to_unsigned(1, ADDR_WIDTH), master_burst_size_i)) and addr_mask;
            if f_or(master_burst_reg) = '0' then
              s_axi_wready_next <= '0';
              -- s_axi_awvalid here is what the Verilog has (the two other places use m_axi_awvalid)
              m_axi_bready_next <= not s_axi_bvalid_reg and not s_axi_awvalid;
              m_axi_wlast_int   <= '1';
              state_next        <= STATE_RESP;
            elsif (f_bit(addr_next, burst_size_i) xor f_bit(addr_reg, burst_size_i)) = '1' then
              state_next <= STATE_DATA;
            else
              s_axi_wready_next <= '0';
              state_next        <= STATE_DATA_2;
            end if;
          else
            state_next <= STATE_DATA;
          end if;

        when STATE_DATA_2 =>
          s_axi_wready_next <= '0';

          if m_axi_wready_int_reg = '1' then
            m_axi_wdata_int   <= f_fit(std_logic_vector(shift_right(unsigned(data_reg), segment * M_DATA_WIDTH)), M_DATA_WIDTH);
            m_axi_wstrb_int   <= f_fit(std_logic_vector(shift_right(unsigned(strb_reg), segment * M_STRB_WIDTH)), M_STRB_WIDTH);
            m_axi_wlast_int   <= '0';
            m_axi_wuser_int   <= wuser_reg;
            m_axi_wvalid_int  <= '1';
            master_burst_next := master_burst_reg - 1;
            addr_next         := (addr_reg + shift_left(to_unsigned(1, ADDR_WIDTH), master_burst_size_i)) and addr_mask;
            if f_or(master_burst_reg) = '0' then
              -- burst on master interface finished; transfer response
              s_axi_wready_next <= '0';
              m_axi_bready_next <= not s_axi_bvalid_reg and not m_axi_awvalid_reg;
              m_axi_wlast_int   <= '1';
              state_next        <= STATE_RESP;
            elsif (f_bit(addr_next, burst_size_i) xor f_bit(addr_reg, burst_size_i)) = '1' then
              state_next <= STATE_DATA;
            else
              s_axi_wready_next <= '0';
              state_next        <= STATE_DATA_2;
            end if;
          else
            state_next <= STATE_DATA_2;
          end if;

        when STATE_RESP =>
          -- resp state; transfer write response
          m_axi_bready_next <= not s_axi_bvalid_reg and not m_axi_awvalid_reg;

          if m_axi_bready_reg = '1' and m_axi_bvalid = '1' then
            first_transfer_next <= '0';
            m_axi_bready_next   <= '0';
            s_axi_bid_next      <= id_reg;
            if first_transfer_reg = '1' or f_or(unsigned(m_axi_bresp)) = '1' then
              s_axi_bresp_next <= m_axi_bresp;
            end if;

            if f_or(shift_right(burst_reg, 8 + M_BURST_SIZE - burst_size_i)) = '1' then
              -- limit burst length to max
              master_burst_next := to_unsigned(255, 8);
            else
              master_burst_next := f_shl(burst_reg, burst_size_i - M_BURST_SIZE)
                                   or shift_right(shift_right(to_unsigned(255, 8), 8 - burst_size_i), M_BURST_SIZE);
            end if;
            master_burst_size_next := to_unsigned(M_BURST_SIZE, 3);
            m_axi_awaddr_next      <= std_logic_vector(addr_reg);
            m_axi_awlen_next       <= std_logic_vector(master_burst_next);
            m_axi_awsize_next      <= std_logic_vector(master_burst_size_next);
            if burst_active_reg = '1' then
              -- burst on slave interface still active; start new burst
              m_axi_awvalid_next <= '1';
              state_next         <= STATE_DATA;
            else
              -- burst on slave interface finished; return to idle
              s_axi_bvalid_next  <= '1';
              s_axi_awready_next <= not m_axi_awvalid_reg;
              state_next         <= STATE_IDLE;
            end if;
          else
            state_next <= STATE_RESP;
          end if;

        when others =>
          null;
      end case;
    end if;

    addr_next_s              <= addr_next;
    data_next_s              <= data_next;
    strb_next_s              <= strb_next;
    master_burst_next_s      <= master_burst_next;
    master_burst_size_next_s <= master_burst_size_next;
  end process next_state_proc;

  state_reg_proc : process(clk)
  begin
    if rising_edge(clk) then
      state_reg <= state_next;

      id_reg                <= id_next;
      addr_reg              <= addr_next_s;
      data_reg              <= data_next_s;
      strb_reg              <= strb_next_s;
      wuser_reg             <= wuser_next;
      burst_reg             <= burst_next;
      burst_size_reg        <= burst_size_next;
      master_burst_reg      <= master_burst_next_s;
      master_burst_size_reg <= master_burst_size_next_s;
      burst_active_reg      <= burst_active_next;
      first_transfer_reg    <= first_transfer_next;

      s_axi_awready_reg <= s_axi_awready_next;
      s_axi_wready_reg  <= s_axi_wready_next;
      s_axi_bid_reg     <= s_axi_bid_next;
      s_axi_bresp_reg   <= s_axi_bresp_next;
      s_axi_buser_reg   <= s_axi_buser_next;
      s_axi_bvalid_reg  <= s_axi_bvalid_next;

      m_axi_awid_reg     <= m_axi_awid_next;
      m_axi_awaddr_reg   <= m_axi_awaddr_next;
      m_axi_awlen_reg    <= m_axi_awlen_next;
      m_axi_awsize_reg   <= m_axi_awsize_next;
      m_axi_awburst_reg  <= m_axi_awburst_next;
      m_axi_awlock_reg   <= m_axi_awlock_next;
      m_axi_awcache_reg  <= m_axi_awcache_next;
      m_axi_awprot_reg   <= m_axi_awprot_next;
      m_axi_awqos_reg    <= m_axi_awqos_next;
      m_axi_awregion_reg <= m_axi_awregion_next;
      m_axi_awuser_reg   <= m_axi_awuser_next;
      m_axi_awvalid_reg  <= m_axi_awvalid_next;
      m_axi_bready_reg   <= m_axi_bready_next;

      if rst = '1' then
        state_reg <= STATE_IDLE;

        s_axi_awready_reg <= '0';
        s_axi_wready_reg  <= '0';
        s_axi_bvalid_reg  <= '0';

        m_axi_awvalid_reg <= '0';
        m_axi_bready_reg  <= '0';
      end if;
    end if;
  end process state_reg_proc;

  m_axi_wdata  <= m_axi_wdata_reg;
  m_axi_wstrb  <= m_axi_wstrb_reg;
  m_axi_wlast  <= m_axi_wlast_reg;
  m_axi_wuser  <= m_axi_wuser_reg when WUSER_ENABLE = 1 else (others => '0');
  m_axi_wvalid <= m_axi_wvalid_reg;

  -- enable ready input next cycle if output is ready or the temp reg will not be filled on the next cycle (output reg empty or no input)
  m_axi_wready_int_early <= m_axi_wready or (not temp_m_axi_wvalid_reg and (not m_axi_wvalid_reg or not m_axi_wvalid_int));

  datapath_control_proc : process(all)
  begin
    -- transfer sink ready state to source
    m_axi_wvalid_next      <= m_axi_wvalid_reg;
    temp_m_axi_wvalid_next <= temp_m_axi_wvalid_reg;

    store_axi_w_int_to_output  <= '0';
    store_axi_w_int_to_temp    <= '0';
    store_axi_w_temp_to_output <= '0';

    if m_axi_wready_int_reg = '1' then
      -- input is ready
      if (m_axi_wready or not m_axi_wvalid_reg) = '1' then
        -- output is ready or currently not valid, transfer data to output
        m_axi_wvalid_next         <= m_axi_wvalid_int;
        store_axi_w_int_to_output <= '1';
      else
        -- output is not ready, store input in temp
        temp_m_axi_wvalid_next  <= m_axi_wvalid_int;
        store_axi_w_int_to_temp <= '1';
      end if;
    elsif m_axi_wready = '1' then
      -- input is not ready, but output is ready
      m_axi_wvalid_next          <= temp_m_axi_wvalid_reg;
      temp_m_axi_wvalid_next     <= '0';
      store_axi_w_temp_to_output <= '1';
    end if;
  end process datapath_control_proc;

  datapath_reg_proc : process(clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        m_axi_wvalid_reg      <= '0';
        m_axi_wready_int_reg  <= '0';
        temp_m_axi_wvalid_reg <= '0';
      else
        m_axi_wvalid_reg      <= m_axi_wvalid_next;
        m_axi_wready_int_reg  <= m_axi_wready_int_early;
        temp_m_axi_wvalid_reg <= temp_m_axi_wvalid_next;
      end if;

      -- datapath
      if store_axi_w_int_to_output = '1' then
        m_axi_wdata_reg <= m_axi_wdata_int;
        m_axi_wstrb_reg <= m_axi_wstrb_int;
        m_axi_wlast_reg <= m_axi_wlast_int;
        m_axi_wuser_reg <= m_axi_wuser_int;
      elsif store_axi_w_temp_to_output = '1' then
        m_axi_wdata_reg <= temp_m_axi_wdata_reg;
        m_axi_wstrb_reg <= temp_m_axi_wstrb_reg;
        m_axi_wlast_reg <= temp_m_axi_wlast_reg;
        m_axi_wuser_reg <= temp_m_axi_wuser_reg;
      end if;

      if store_axi_w_int_to_temp = '1' then
        temp_m_axi_wdata_reg <= m_axi_wdata_int;
        temp_m_axi_wstrb_reg <= m_axi_wstrb_int;
        temp_m_axi_wlast_reg <= m_axi_wlast_int;
        temp_m_axi_wuser_reg <= m_axi_wuser_int;
      end if;
    end if;
  end process datapath_reg_proc;

end architecture rtl;
