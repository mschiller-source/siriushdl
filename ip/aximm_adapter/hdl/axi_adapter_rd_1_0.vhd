--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  axi_adapter_rd_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: AXI4 data width adapter, read channels (AR, R)
--
-- A VHDL translation of rtl/axi_adapter_rd.v from the verilog-axi project (Alex Forencich,
-- MIT licence, https://github.com/alexforencich/verilog-axi). It behaves the same as the
-- Verilog on every clock cycle. Generics, ports and internal names are those of the Verilog,
-- and the code keeps its structure: one process works out the next state, one registers it.
--
-- One read burst is handled at a time. What happens to it depends on the two data widths:
--   same width      the burst is passed on unchanged
--   master wider    with CONVERT_BURST = 1 and arcache(1) set, a full-width burst (or any
--                   burst when CONVERT_NARROW_BURST = 1) is read as fewer, wider beats, and
--                   each of them is handed out in pieces. Any other burst is passed on as a
--                   narrow burst, and the byte lanes the address selects are returned.
--   master narrower each beat wider than the master bus is put together from several beats.
--                   If that needs more than 256 beats, several bursts are read. A response
--                   that is not OKAY is also returned with the later beats of the burst.
--
-- The R output has a register and a spare register, so s_axi_rready is not passed
-- combinationally to m_axi_rready.
--
--   S_STRB_WIDTH, M_STRB_WIDTH   bytes per data word; give them explicitly (the Verilog
--                                default is the data width / 8, here the default is 4)
--   *USER_ENABLE                 0: that user output is zero
--   CONVERT_BURST, CONVERT_NARROW_BURST   see "master wider" above
--   FORWARD_ID                   0: m_axi_arid is zero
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

entity axi_adapter_rd_1_0 is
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
    -- Propagate aruser signal
    ARUSER_ENABLE        : natural range 0 to 1 := 0;
    -- Width of aruser signal
    ARUSER_WIDTH         : integer              := 1;
    -- Propagate ruser signal
    RUSER_ENABLE         : natural range 0 to 1 := 0;
    -- Width of ruser signal
    RUSER_WIDTH          : integer              := 1;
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

    -- AXI master interface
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
end entity axi_adapter_rd_1_0;

architecture rtl of axi_adapter_rd_1_0 is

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

  constant STATE_IDLE       : std_logic_vector(1 downto 0) := "00";
  constant STATE_DATA       : std_logic_vector(1 downto 0) := "01";
  constant STATE_DATA_READ  : std_logic_vector(1 downto 0) := "10";
  constant STATE_DATA_SPLIT : std_logic_vector(1 downto 0) := "11";

  signal state_reg  : std_logic_vector(1 downto 0) := STATE_IDLE;
  signal state_next : std_logic_vector(1 downto 0);

  -- Where the next-state process reads a value back after assigning it, that value is a
  -- variable of the process with the Verilog name (addr_next ...), and the signal that
  -- carries it to the register has the suffix _s.
  signal id_reg, id_next         : std_logic_vector(ID_WIDTH-1 downto 0)    := (others => '0');
  signal addr_reg, addr_next_s   : unsigned(ADDR_WIDTH-1 downto 0)          := (others => '0');
  signal data_reg, data_next_s   : std_logic_vector(DATA_WIDTH-1 downto 0)  := (others => '0');
  signal resp_reg, resp_next_s   : std_logic_vector(1 downto 0)             := (others => '0');
  signal ruser_reg, ruser_next   : std_logic_vector(RUSER_WIDTH-1 downto 0) := (others => '0');
  signal burst_reg, burst_next_s : unsigned(7 downto 0)                     := (others => '0');
  signal burst_size_reg, burst_size_next                 : unsigned(2 downto 0) := (others => '0');
  signal master_burst_reg, master_burst_next_s           : unsigned(7 downto 0) := (others => '0');
  signal master_burst_size_reg, master_burst_size_next_s : unsigned(2 downto 0) := (others => '0');

  signal s_axi_arready_reg, s_axi_arready_next : std_logic := '0';

  signal m_axi_arid_reg, m_axi_arid_next         : std_logic_vector(ID_WIDTH-1 downto 0)     := (others => '0');
  signal m_axi_araddr_reg, m_axi_araddr_next     : std_logic_vector(ADDR_WIDTH-1 downto 0)   := (others => '0');
  signal m_axi_arlen_reg, m_axi_arlen_next       : std_logic_vector(7 downto 0)              := (others => '0');
  signal m_axi_arsize_reg, m_axi_arsize_next     : std_logic_vector(2 downto 0)              := (others => '0');
  signal m_axi_arburst_reg, m_axi_arburst_next   : std_logic_vector(1 downto 0)              := (others => '0');
  signal m_axi_arlock_reg, m_axi_arlock_next     : std_logic := '0';
  signal m_axi_arcache_reg, m_axi_arcache_next   : std_logic_vector(3 downto 0)              := (others => '0');
  signal m_axi_arprot_reg, m_axi_arprot_next     : std_logic_vector(2 downto 0)              := (others => '0');
  signal m_axi_arqos_reg, m_axi_arqos_next       : std_logic_vector(3 downto 0)              := (others => '0');
  signal m_axi_arregion_reg, m_axi_arregion_next : std_logic_vector(3 downto 0)              := (others => '0');
  signal m_axi_aruser_reg, m_axi_aruser_next     : std_logic_vector(ARUSER_WIDTH-1 downto 0) := (others => '0');
  signal m_axi_arvalid_reg, m_axi_arvalid_next   : std_logic := '0';
  signal m_axi_rready_reg, m_axi_rready_next     : std_logic := '0';

  -- internal datapath
  signal s_axi_rid_int          : std_logic_vector(ID_WIDTH-1 downto 0);
  signal s_axi_rdata_int        : std_logic_vector(S_DATA_WIDTH-1 downto 0);
  signal s_axi_rresp_int        : std_logic_vector(1 downto 0);
  signal s_axi_rlast_int        : std_logic;
  signal s_axi_ruser_int        : std_logic_vector(RUSER_WIDTH-1 downto 0);
  signal s_axi_rvalid_int       : std_logic;
  signal s_axi_rready_int_reg   : std_logic := '0';
  signal s_axi_rready_int_early : std_logic;

  -- output datapath logic
  signal s_axi_rid_reg    : std_logic_vector(ID_WIDTH-1 downto 0)     := (others => '0');
  signal s_axi_rdata_reg  : std_logic_vector(S_DATA_WIDTH-1 downto 0) := (others => '0');
  signal s_axi_rresp_reg  : std_logic_vector(1 downto 0)              := (others => '0');
  signal s_axi_rlast_reg  : std_logic := '0';
  signal s_axi_ruser_reg  : std_logic_vector(RUSER_WIDTH-1 downto 0)  := (others => '0');
  signal s_axi_rvalid_reg, s_axi_rvalid_next : std_logic := '0';

  signal temp_s_axi_rid_reg    : std_logic_vector(ID_WIDTH-1 downto 0)     := (others => '0');
  signal temp_s_axi_rdata_reg  : std_logic_vector(S_DATA_WIDTH-1 downto 0) := (others => '0');
  signal temp_s_axi_rresp_reg  : std_logic_vector(1 downto 0)              := (others => '0');
  signal temp_s_axi_rlast_reg  : std_logic := '0';
  signal temp_s_axi_ruser_reg  : std_logic_vector(RUSER_WIDTH-1 downto 0)  := (others => '0');
  signal temp_s_axi_rvalid_reg, temp_s_axi_rvalid_next : std_logic := '0';

  -- datapath control
  signal store_axi_r_int_to_output  : std_logic;
  signal store_axi_r_int_to_temp    : std_logic;
  signal store_axi_r_temp_to_output : std_logic;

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
    report "data buses wider than 1024 bits are not supported: arsize cannot describe them" severity failure;
  assert ADDR_WIDTH >= f_max(S_ADDR_BIT_OFFSET, M_ADDR_BIT_OFFSET)
    report "ADDR_WIDTH is not supported: it has to cover the byte lanes of the wider data bus" severity failure;

  s_axi_arready <= s_axi_arready_reg;

  m_axi_arid     <= m_axi_arid_reg when FORWARD_ID = 1 else (others => '0');
  m_axi_araddr   <= m_axi_araddr_reg;
  m_axi_arlen    <= m_axi_arlen_reg;
  m_axi_arsize   <= m_axi_arsize_reg;
  m_axi_arburst  <= m_axi_arburst_reg;
  m_axi_arlock   <= m_axi_arlock_reg;
  m_axi_arcache  <= m_axi_arcache_reg;
  m_axi_arprot   <= m_axi_arprot_reg;
  m_axi_arqos    <= m_axi_arqos_reg;
  m_axi_arregion <= m_axi_arregion_reg;
  m_axi_aruser   <= m_axi_aruser_reg when ARUSER_ENABLE = 1 else (others => '0');
  m_axi_arvalid  <= m_axi_arvalid_reg;
  m_axi_rready   <= m_axi_rready_reg;

  next_state_proc : process(all)
    variable addr_next              : unsigned(ADDR_WIDTH-1 downto 0);
    variable data_next              : std_logic_vector(DATA_WIDTH-1 downto 0);
    variable resp_next              : std_logic_vector(1 downto 0);
    variable burst_next             : unsigned(7 downto 0);
    variable master_burst_next      : unsigned(7 downto 0);
    variable master_burst_size_next : unsigned(2 downto 0);
    -- s_axi_arsize and the two size registers as numbers
    variable arsize_i            : natural range 0 to 7;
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
    resp_next              := resp_reg;
    ruser_next             <= ruser_reg;
    burst_next             := burst_reg;
    burst_size_next        <= burst_size_reg;
    master_burst_next      := master_burst_reg;
    master_burst_size_next := master_burst_size_reg;

    s_axi_arready_next  <= '0';
    m_axi_arid_next     <= m_axi_arid_reg;
    m_axi_araddr_next   <= m_axi_araddr_reg;
    m_axi_arlen_next    <= m_axi_arlen_reg;
    m_axi_arsize_next   <= m_axi_arsize_reg;
    m_axi_arburst_next  <= m_axi_arburst_reg;
    m_axi_arlock_next   <= m_axi_arlock_reg;
    m_axi_arcache_next  <= m_axi_arcache_reg;
    m_axi_arprot_next   <= m_axi_arprot_reg;
    m_axi_arqos_next    <= m_axi_arqos_reg;
    m_axi_arregion_next <= m_axi_arregion_reg;
    m_axi_aruser_next   <= m_axi_aruser_reg;
    m_axi_arvalid_next  <= m_axi_arvalid_reg and not m_axi_arready;
    m_axi_rready_next   <= '0';

    arsize_i            := f_int(unsigned(s_axi_arsize));
    burst_size_i        := f_int(burst_size_reg);
    master_burst_size_i := f_int(master_burst_size_reg);

    if SEGMENT_COUNT = 1 then
      -- master output is same width; direct transfer with no splitting/merging
      s_axi_rid_int    <= id_reg;
      s_axi_rdata_int  <= f_fit(m_axi_rdata, S_DATA_WIDTH);
      s_axi_rresp_int  <= m_axi_rresp;
      s_axi_rlast_int  <= m_axi_rlast;
      s_axi_ruser_int  <= m_axi_ruser;
      s_axi_rvalid_int <= '0';

      case state_reg is
        when STATE_IDLE =>
          -- idle state; wait for new burst
          s_axi_arready_next <= not m_axi_arvalid_reg;

          if s_axi_arready_reg = '1' and s_axi_arvalid = '1' then
            s_axi_arready_next  <= '0';
            id_next             <= s_axi_arid;
            m_axi_arid_next     <= s_axi_arid;
            m_axi_araddr_next   <= s_axi_araddr;
            m_axi_arlen_next    <= s_axi_arlen;
            m_axi_arsize_next   <= s_axi_arsize;
            m_axi_arburst_next  <= s_axi_arburst;
            m_axi_arlock_next   <= s_axi_arlock;
            m_axi_arcache_next  <= s_axi_arcache;
            m_axi_arprot_next   <= s_axi_arprot;
            m_axi_arqos_next    <= s_axi_arqos;
            m_axi_arregion_next <= s_axi_arregion;
            m_axi_aruser_next   <= s_axi_aruser;
            m_axi_arvalid_next  <= '1';
            m_axi_rready_next   <= s_axi_rready_int_early;
            state_next          <= STATE_DATA;
          else
            state_next <= STATE_IDLE;
          end if;

        when STATE_DATA =>
          -- data state; transfer read data
          m_axi_rready_next <= s_axi_rready_int_early;

          if m_axi_rready_reg = '1' and m_axi_rvalid = '1' then
            s_axi_rid_int    <= id_reg;
            s_axi_rdata_int  <= f_fit(m_axi_rdata, S_DATA_WIDTH);
            s_axi_rresp_int  <= m_axi_rresp;
            s_axi_rlast_int  <= m_axi_rlast;
            s_axi_ruser_int  <= m_axi_ruser;
            s_axi_rvalid_int <= '1';
            if m_axi_rlast = '1' then
              -- last data word, return to idle
              m_axi_rready_next  <= '0';
              s_axi_arready_next <= not m_axi_arvalid_reg;
              state_next         <= STATE_IDLE;
            else
              state_next <= STATE_DATA;
            end if;
          else
            state_next <= STATE_DATA;
          end if;

        when others =>
          -- the two other states are not used with equal widths; the defaults return to idle
          null;
      end case;

    elsif EXPAND then
      -- master output is wider; split reads
      s_axi_rid_int    <= id_reg;
      s_axi_rdata_int  <= f_fit(m_axi_rdata, S_DATA_WIDTH);
      s_axi_rresp_int  <= m_axi_rresp;
      s_axi_rlast_int  <= m_axi_rlast;
      s_axi_ruser_int  <= m_axi_ruser;
      s_axi_rvalid_int <= '0';

      segment := f_field(addr_reg, M_ADDR_BIT_OFFSET, S_ADDR_BIT_OFFSET);

      case state_reg is
        when STATE_IDLE =>
          -- idle state; wait for new burst
          s_axi_arready_next <= not m_axi_arvalid_reg;

          if s_axi_arready_reg = '1' and s_axi_arvalid = '1' then
            s_axi_arready_next <= '0';
            id_next            <= s_axi_arid;
            m_axi_arid_next    <= s_axi_arid;
            m_axi_araddr_next  <= s_axi_araddr;
            addr_next          := unsigned(s_axi_araddr);
            burst_next         := unsigned(s_axi_arlen);
            burst_size_next    <= unsigned(s_axi_arsize);
            if CONVERT_BURST = 1 and s_axi_arcache(1) = '1'
               and (CONVERT_NARROW_BURST = 1 or s_axi_arsize = std_logic_vector(to_unsigned(S_BURST_SIZE, 3))) then
              -- split reads
              -- require CONVERT_BURST and arcache[1] set
              master_burst_size_next := to_unsigned(M_BURST_SIZE, 3);
              if CONVERT_NARROW_BURST = 1 then
                -- (bytes in the burst after the first + offset of the first byte in the wide word) / bytes per wide word
                len_calc := shift_left(resize(unsigned(s_axi_arlen), LEN_CALC_WIDTH), arsize_i)
                            + to_unsigned(f_field(unsigned(s_axi_araddr), M_ADDR_BIT_OFFSET, 0), LEN_CALC_WIDTH);
                m_axi_arlen_next <= std_logic_vector(resize(shift_right(len_calc, M_BURST_SIZE), 8));
              else
                -- (beats after the first + segment of the first beat) / segments per wide word
                len_calc_9 := resize(unsigned(s_axi_arlen), 9)
                              + to_unsigned(f_field(unsigned(s_axi_araddr), M_ADDR_BIT_OFFSET, S_ADDR_BIT_OFFSET), 9);
                m_axi_arlen_next <= std_logic_vector(resize(shift_right(len_calc_9, f_clog2(SEGMENT_COUNT)), 8));
              end if;
              m_axi_arsize_next <= std_logic_vector(to_unsigned(M_BURST_SIZE, 3));
              state_next        <= STATE_DATA_READ;
            else
              -- output narrow burst
              master_burst_size_next := unsigned(s_axi_arsize);
              m_axi_arlen_next       <= s_axi_arlen;
              m_axi_arsize_next      <= s_axi_arsize;
              state_next             <= STATE_DATA;
            end if;
            m_axi_arburst_next  <= s_axi_arburst;
            m_axi_arlock_next   <= s_axi_arlock;
            m_axi_arcache_next  <= s_axi_arcache;
            m_axi_arprot_next   <= s_axi_arprot;
            m_axi_arqos_next    <= s_axi_arqos;
            m_axi_arregion_next <= s_axi_arregion;
            m_axi_aruser_next   <= s_axi_aruser;
            m_axi_arvalid_next  <= '1';
            m_axi_rready_next   <= s_axi_rready_int_early;
          else
            state_next <= STATE_IDLE;
          end if;

        when STATE_DATA =>
          m_axi_rready_next <= s_axi_rready_int_early;

          if m_axi_rready_reg = '1' and m_axi_rvalid = '1' then
            s_axi_rid_int    <= id_reg;
            s_axi_rdata_int  <= f_fit(std_logic_vector(shift_right(unsigned(m_axi_rdata), segment * S_DATA_WIDTH)), S_DATA_WIDTH);
            s_axi_rresp_int  <= m_axi_rresp;
            s_axi_rlast_int  <= m_axi_rlast;
            s_axi_ruser_int  <= m_axi_ruser;
            s_axi_rvalid_int <= '1';
            addr_next        := addr_reg + shift_left(to_unsigned(1, ADDR_WIDTH), burst_size_i);
            if m_axi_rlast = '1' then
              m_axi_rready_next  <= '0';
              s_axi_arready_next <= not m_axi_arvalid_reg;
              state_next         <= STATE_IDLE;
            else
              state_next <= STATE_DATA;
            end if;
          else
            state_next <= STATE_DATA;
          end if;

        when STATE_DATA_READ =>
          m_axi_rready_next <= s_axi_rready_int_early;

          if m_axi_rready_reg = '1' and m_axi_rvalid = '1' then
            s_axi_rid_int    <= id_reg;
            data_next        := f_fit(m_axi_rdata, DATA_WIDTH);
            resp_next        := m_axi_rresp;
            ruser_next       <= m_axi_ruser;
            s_axi_rdata_int  <= f_fit(std_logic_vector(shift_right(unsigned(m_axi_rdata), segment * S_DATA_WIDTH)), S_DATA_WIDTH);
            s_axi_rresp_int  <= m_axi_rresp;
            s_axi_rlast_int  <= '0';
            s_axi_ruser_int  <= m_axi_ruser;
            s_axi_rvalid_int <= '1';
            burst_next       := burst_reg - 1;
            addr_next        := addr_reg + shift_left(to_unsigned(1, ADDR_WIDTH), burst_size_i);
            if f_or(burst_reg) = '0' then
              m_axi_rready_next  <= '0';
              s_axi_arready_next <= not m_axi_arvalid_reg;
              s_axi_rlast_int    <= '1';
              state_next         <= STATE_IDLE;
            elsif (f_bit(addr_next, master_burst_size_i) xor f_bit(addr_reg, master_burst_size_i)) = '1' then
              state_next <= STATE_DATA_READ;
            else
              m_axi_rready_next <= '0';
              state_next        <= STATE_DATA_SPLIT;
            end if;
          else
            state_next <= STATE_DATA_READ;
          end if;

        when STATE_DATA_SPLIT =>
          m_axi_rready_next <= '0';

          if s_axi_rready_int_reg = '1' then
            s_axi_rid_int    <= id_reg;
            s_axi_rdata_int  <= f_fit(std_logic_vector(shift_right(unsigned(data_reg), segment * S_DATA_WIDTH)), S_DATA_WIDTH);
            s_axi_rresp_int  <= resp_reg;
            s_axi_rlast_int  <= '0';
            s_axi_ruser_int  <= ruser_reg;
            s_axi_rvalid_int <= '1';
            burst_next       := burst_reg - 1;
            addr_next        := addr_reg + shift_left(to_unsigned(1, ADDR_WIDTH), burst_size_i);
            if f_or(burst_reg) = '0' then
              s_axi_arready_next <= not m_axi_arvalid_reg;
              s_axi_rlast_int    <= '1';
              state_next         <= STATE_IDLE;
            elsif (f_bit(addr_next, master_burst_size_i) xor f_bit(addr_reg, master_burst_size_i)) = '1' then
              m_axi_rready_next <= s_axi_rready_int_early;
              state_next        <= STATE_DATA_READ;
            else
              state_next <= STATE_DATA_SPLIT;
            end if;
          else
            state_next <= STATE_DATA_SPLIT;
          end if;

        when others =>
          null;
      end case;

    else
      -- master output is narrower; merge reads and possibly split burst
      s_axi_rid_int    <= id_reg;
      s_axi_rdata_int  <= f_fit(data_reg, S_DATA_WIDTH);
      s_axi_rresp_int  <= resp_reg;
      s_axi_rlast_int  <= '0';
      s_axi_ruser_int  <= m_axi_ruser;
      s_axi_rvalid_int <= '0';

      segment   := f_field(addr_reg, S_ADDR_BIT_OFFSET, M_ADDR_BIT_OFFSET);
      addr_mask := shift_left(to_unsigned(0, ADDR_WIDTH) - 1, master_burst_size_i);

      case state_reg is
        when STATE_IDLE =>
          -- idle state; wait for new burst
          s_axi_arready_next <= not m_axi_arvalid_reg;

          resp_next := "00";

          if s_axi_arready_reg = '1' and s_axi_arvalid = '1' then
            s_axi_arready_next <= '0';
            id_next            <= s_axi_arid;
            m_axi_arid_next    <= s_axi_arid;
            m_axi_araddr_next  <= s_axi_araddr;
            addr_next          := unsigned(s_axi_araddr);
            burst_next         := unsigned(s_axi_arlen);
            burst_size_next    <= unsigned(s_axi_arsize);
            if arsize_i > M_BURST_SIZE then
              -- need to adjust burst size
              -- narrow beats left in the first input beat, after the one the address points at
              low_beats := shift_right((not resize(unsigned(s_axi_araddr), BURST_CALC_WIDTH))
                                       and shift_right(to_unsigned(255, BURST_CALC_WIDTH), 8 - arsize_i), M_BURST_SIZE);
              if f_or(shift_right(unsigned(s_axi_arlen), 8 + M_BURST_SIZE - arsize_i)) = '1' then
                -- limit burst length to max
                master_burst_next := shift_left(to_unsigned(255, 8), arsize_i - M_BURST_SIZE) or low_beats(7 downto 0);
              else
                master_burst_next := shift_left(unsigned(s_axi_arlen), arsize_i - M_BURST_SIZE) or low_beats(7 downto 0);
              end if;
              master_burst_size_next := to_unsigned(M_BURST_SIZE, 3);
              m_axi_arlen_next       <= std_logic_vector(master_burst_next);
              m_axi_arsize_next      <= std_logic_vector(master_burst_size_next);
            else
              -- pass through narrow (enough) burst
              master_burst_next      := unsigned(s_axi_arlen);
              master_burst_size_next := unsigned(s_axi_arsize);
              m_axi_arlen_next       <= s_axi_arlen;
              m_axi_arsize_next      <= s_axi_arsize;
            end if;
            m_axi_arburst_next  <= s_axi_arburst;
            m_axi_arlock_next   <= s_axi_arlock;
            m_axi_arcache_next  <= s_axi_arcache;
            m_axi_arprot_next   <= s_axi_arprot;
            m_axi_arqos_next    <= s_axi_arqos;
            m_axi_arregion_next <= s_axi_arregion;
            m_axi_aruser_next   <= s_axi_aruser;
            m_axi_arvalid_next  <= '1';
            m_axi_rready_next   <= '0';
            state_next          <= STATE_DATA;
          else
            state_next <= STATE_IDLE;
          end if;

        when STATE_DATA =>
          m_axi_rready_next <= s_axi_rready_int_early and not m_axi_arvalid_reg;

          if m_axi_rready_reg = '1' and m_axi_rvalid = '1' then
            -- put the narrow word into its segment of the wide word
            for seg in 0 to SEGMENT_COUNT-1 loop
              if seg = segment then
                data_next((seg+1)*SEGMENT_DATA_WIDTH-1 downto seg*SEGMENT_DATA_WIDTH) := f_fit(m_axi_rdata, SEGMENT_DATA_WIDTH);
              end if;
            end loop;
            if f_or(unsigned(m_axi_rresp)) = '1' then
              resp_next := m_axi_rresp;
            end if;
            s_axi_rid_int     <= id_reg;
            s_axi_rdata_int   <= f_fit(data_next, S_DATA_WIDTH);
            s_axi_rresp_int   <= resp_next;
            s_axi_rlast_int   <= '0';
            s_axi_ruser_int   <= m_axi_ruser;
            s_axi_rvalid_int  <= '0';
            master_burst_next := master_burst_reg - 1;
            addr_next         := (addr_reg + shift_left(to_unsigned(1, ADDR_WIDTH), master_burst_size_i)) and addr_mask;
            m_axi_araddr_next <= std_logic_vector(addr_next);
            if (f_bit(addr_next, burst_size_i) xor f_bit(addr_reg, burst_size_i)) = '1' then
              data_next        := (others => '0');
              burst_next       := burst_reg - 1;
              s_axi_rvalid_int <= '1';
            end if;
            if f_or(master_burst_reg) = '0' then
              if f_or(shift_right(burst_next, 8 + M_BURST_SIZE - burst_size_i)) = '1' then
                -- limit burst length to max
                master_burst_next := to_unsigned(255, 8);
              else
                master_burst_next := f_shl(burst_next, burst_size_i - M_BURST_SIZE)
                                     or shift_right(shift_right(to_unsigned(255, 8), 8 - burst_size_i), M_BURST_SIZE);
              end if;
              m_axi_arlen_next <= std_logic_vector(master_burst_next);

              if f_or(burst_reg) = '0' then
                m_axi_rready_next  <= '0';
                s_axi_rlast_int    <= '1';
                s_axi_rvalid_int   <= '1';
                s_axi_arready_next <= not m_axi_arvalid_reg;
                state_next         <= STATE_IDLE;
              else
                -- start new burst
                m_axi_arvalid_next <= '1';
                m_axi_rready_next  <= '0';
                state_next         <= STATE_DATA;
              end if;
            else
              state_next <= STATE_DATA;
            end if;
          else
            state_next <= STATE_DATA;
          end if;

        when others =>
          null;
      end case;
    end if;

    addr_next_s              <= addr_next;
    data_next_s              <= data_next;
    resp_next_s              <= resp_next;
    burst_next_s             <= burst_next;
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
      resp_reg              <= resp_next_s;
      ruser_reg             <= ruser_next;
      burst_reg             <= burst_next_s;
      burst_size_reg        <= burst_size_next;
      master_burst_reg      <= master_burst_next_s;
      master_burst_size_reg <= master_burst_size_next_s;

      s_axi_arready_reg <= s_axi_arready_next;

      m_axi_arid_reg     <= m_axi_arid_next;
      m_axi_araddr_reg   <= m_axi_araddr_next;
      m_axi_arlen_reg    <= m_axi_arlen_next;
      m_axi_arsize_reg   <= m_axi_arsize_next;
      m_axi_arburst_reg  <= m_axi_arburst_next;
      m_axi_arlock_reg   <= m_axi_arlock_next;
      m_axi_arcache_reg  <= m_axi_arcache_next;
      m_axi_arprot_reg   <= m_axi_arprot_next;
      m_axi_arqos_reg    <= m_axi_arqos_next;
      m_axi_arregion_reg <= m_axi_arregion_next;
      m_axi_aruser_reg   <= m_axi_aruser_next;
      m_axi_arvalid_reg  <= m_axi_arvalid_next;
      m_axi_rready_reg   <= m_axi_rready_next;

      if rst = '1' then
        state_reg <= STATE_IDLE;

        s_axi_arready_reg <= '0';

        m_axi_arvalid_reg <= '0';
        m_axi_rready_reg  <= '0';
      end if;
    end if;
  end process state_reg_proc;

  s_axi_rid    <= s_axi_rid_reg;
  s_axi_rdata  <= s_axi_rdata_reg;
  s_axi_rresp  <= s_axi_rresp_reg;
  s_axi_rlast  <= s_axi_rlast_reg;
  s_axi_ruser  <= s_axi_ruser_reg when RUSER_ENABLE = 1 else (others => '0');
  s_axi_rvalid <= s_axi_rvalid_reg;

  -- enable ready input next cycle if output is ready or the temp reg will not be filled on the next cycle (output reg empty or no input)
  s_axi_rready_int_early <= s_axi_rready or (not temp_s_axi_rvalid_reg and (not s_axi_rvalid_reg or not s_axi_rvalid_int));

  datapath_control_proc : process(all)
  begin
    -- transfer sink ready state to source
    s_axi_rvalid_next      <= s_axi_rvalid_reg;
    temp_s_axi_rvalid_next <= temp_s_axi_rvalid_reg;

    store_axi_r_int_to_output  <= '0';
    store_axi_r_int_to_temp    <= '0';
    store_axi_r_temp_to_output <= '0';

    if s_axi_rready_int_reg = '1' then
      -- input is ready
      if (s_axi_rready or not s_axi_rvalid_reg) = '1' then
        -- output is ready or currently not valid, transfer data to output
        s_axi_rvalid_next         <= s_axi_rvalid_int;
        store_axi_r_int_to_output <= '1';
      else
        -- output is not ready, store input in temp
        temp_s_axi_rvalid_next  <= s_axi_rvalid_int;
        store_axi_r_int_to_temp <= '1';
      end if;
    elsif s_axi_rready = '1' then
      -- input is not ready, but output is ready
      s_axi_rvalid_next          <= temp_s_axi_rvalid_reg;
      temp_s_axi_rvalid_next     <= '0';
      store_axi_r_temp_to_output <= '1';
    end if;
  end process datapath_control_proc;

  datapath_reg_proc : process(clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        s_axi_rvalid_reg      <= '0';
        s_axi_rready_int_reg  <= '0';
        temp_s_axi_rvalid_reg <= '0';
      else
        s_axi_rvalid_reg      <= s_axi_rvalid_next;
        s_axi_rready_int_reg  <= s_axi_rready_int_early;
        temp_s_axi_rvalid_reg <= temp_s_axi_rvalid_next;
      end if;

      -- datapath
      if store_axi_r_int_to_output = '1' then
        s_axi_rid_reg   <= s_axi_rid_int;
        s_axi_rdata_reg <= s_axi_rdata_int;
        s_axi_rresp_reg <= s_axi_rresp_int;
        s_axi_rlast_reg <= s_axi_rlast_int;
        s_axi_ruser_reg <= s_axi_ruser_int;
      elsif store_axi_r_temp_to_output = '1' then
        s_axi_rid_reg   <= temp_s_axi_rid_reg;
        s_axi_rdata_reg <= temp_s_axi_rdata_reg;
        s_axi_rresp_reg <= temp_s_axi_rresp_reg;
        s_axi_rlast_reg <= temp_s_axi_rlast_reg;
        s_axi_ruser_reg <= temp_s_axi_ruser_reg;
      end if;

      if store_axi_r_int_to_temp = '1' then
        temp_s_axi_rid_reg   <= s_axi_rid_int;
        temp_s_axi_rdata_reg <= s_axi_rdata_int;
        temp_s_axi_rresp_reg <= s_axi_rresp_int;
        temp_s_axi_rlast_reg <= s_axi_rlast_int;
        temp_s_axi_ruser_reg <= s_axi_ruser_int;
      end if;
    end if;
  end process datapath_reg_proc;

end architecture rtl;
