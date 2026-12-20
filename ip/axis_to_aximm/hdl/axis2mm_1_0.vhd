--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  axis2mm_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Writes an AXI stream to memory over AXI4, controlled over AXI4-Lite
--
-- A VHDL translation of axis2mm.v from the WB2AXIP project (Gisselquist Technology, LLC,
-- Apache License 2.0, https://github.com/ZipCPU/wb2axip), as it is in
-- external_ip/wb2axip of SiriusHDL (the stream skid buffer is cleared by the reset only),
-- without its formal properties. It behaves the same as the Verilog on every clock cycle.
-- Generics and ports keep the names of the Verilog; the one-bit parameters are 0 or 1.
--
-- Stream words go through a FIFO and are written to memory in AXI4 bursts. A burst starts
-- only when the FIFO holds all of its words, never crosses a 4 kB boundary and is at most
-- 256 words, half the FIFO or 4 kB long, whichever is smallest (16 words when the address
-- is fixed). All bursts use one AXI ID.
--
-- Control registers (AXI4-Lite, 32 bit):
--   0x00  control and status
--           31     busy. Write 1 to start a transfer
--           30     error. Write 1 while idle to clear it; no transfer starts while it is set
--                  (0xC0000000 clears it and starts)
--           29     complete: a transfer has ended, normally or not. Any write to this
--                  register clears it
--           28     continuous: the FIFO is not cleared between transfers. Written while idle
--           27     1: every burst goes to the same address, 0: the address increments.
--                  Written while idle
--           26     read only. 1: waiting for the TLAST that marks the start of a packet
--                  (only with OPT_TLAST_SYNC)
--           25     read only. A decode error came back from the memory
--           24     read only. A slave error came back from the memory
--           23     read only. The stream broke the handshake rules while it was stalled
--                  (the source could not wait: data was lost)
--           22     read only. An abort is in progress
--           20:16  read only. LGFIFO
--         Writing ABORT_KEY to bits 31:24 while busy aborts the transfer: bursts already
--         requested are finished, no new ones are started.
--   0x10  address, low 32 bits. Idle: where the next transfer starts. Busy: where the next
--   0x14  address, high bits    word goes. Always a whole number of data words.
--   0x18  length in bytes, low 32 bits. Always a whole number of data words. Busy: what is
--   0x1C  length in bytes, high bits    still to be written. Write all ones and read back to
--                                       find the largest length.
-- o_int is high for one cycle when a transfer ends, and on a stream error in continuous mode.
--
-- Differences from the Verilog in what the generics accept:
--   OPT_CLKGATE  must be 0 (no clock gating)
--   LGLEN        defaults to 31, not to C_AXI_ADDR_WIDTH-1
--   C_AXI_DATA_WIDTH a power of two from 16 to 1024, C_AXI_ADDR_WIDTH and LGLEN below 64,
--   LGLEN large enough to hold more than two bursts (checked at elaboration)
--------------------------------------------------------------------------------
-- Copyright (C) 2019-2024 Gisselquist Technology, LLC (original Verilog)
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA. (VHDL translation)
-- Licensed under the Apache License, Version 2.0: http://www.apache.org/licenses/LICENSE-2.0
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;

entity axis2mm_1_0 is
  generic (
    -- Width of the memory address, in bits; addresses count bytes
    C_AXI_ADDR_WIDTH      : natural              := 32;
    -- Width of the stream and memory data
    C_AXI_DATA_WIDTH      : natural              := 32;
    C_AXI_ID_WIDTH        : natural              := 1;
    -- 0: no TUSER (the TUSER ports are then one unused bit)
    C_AXIS_TUSER_WIDTH    : natural              := 0;
    -- 1: a skid buffer on the stream input, so that TREADY is registered
    OPT_AXIS_SKIDBUFFER   : natural range 0 to 1 := 1;
    -- 1: the outputs of that skid buffer are registered too
    OPT_AXIS_SKIDREGISTER : natural range 0 to 1 := 0;
    -- 1: a transfer starts with the first word after a TLAST
    OPT_TLAST_SYNC        : natural range 0 to 1 := 1;
    -- 1: stream words are accepted and dropped while idle, 0: the stream stalls while idle
    OPT_TREADY_WHILE_IDLE : natural range 0 to 1 := 1;
    -- Written to bits 31:24 of the control register to abort a transfer
    ABORT_KEY             : natural range 0 to 255 := 16#26#;
    -- log2 of the FIFO size in words
    LGFIFO                : natural              := 9;
    -- log2 of the largest transfer in bytes
    LGLEN                 : natural              := 31;
    -- The AXI ID of every burst
    AXI_ID                : natural              := 0;
    OPT_LOWPOWER          : natural range 0 to 1 := 0;
    OPT_CLKGATE           : natural range 0 to 1 := 0;
    -- 1: FIFO memory read combinationally (distributed RAM), 0: with a clock (block RAM)
    OPT_ASYNCMEM          : natural range 0 to 1 := 1
  );
  port (
    S_AXI_ACLK     : in  std_logic;
    S_AXI_ARESETN  : in  std_logic;
    -- The stream interface. TUSER is C_AXIS_TUSER_WIDTH bits, or one bit when that is 0
    S_AXIS_TVALID  : in  std_logic;
    S_AXIS_TREADY  : out std_logic;
    S_AXIS_TDATA   : in  std_logic_vector(C_AXI_DATA_WIDTH-1 downto 0);
    S_AXIS_TLAST   : in  std_logic;
    S_AXIS_TUSER   : in  std_logic_vector(C_AXIS_TUSER_WIDTH-1 + 1/(C_AXIS_TUSER_WIDTH+1) downto 0);
    -- The control interface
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
    -- The AXI4 write interface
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
    M_AXI_WSTRB    : out std_logic_vector(C_AXI_DATA_WIDTH/8-1 downto 0);
    M_AXI_WLAST    : out std_logic;
    M_AXI_WUSER    : out std_logic_vector(C_AXIS_TUSER_WIDTH-1 + 1/(C_AXIS_TUSER_WIDTH+1) downto 0);
    M_AXI_BVALID   : in  std_logic;
    M_AXI_BREADY   : out std_logic;
    M_AXI_BID      : in  std_logic_vector(C_AXI_ID_WIDTH-1 downto 0);
    M_AXI_BRESP    : in  std_logic_vector(1 downto 0);
    -- High for one cycle when a transfer has finished
    o_int          : out std_logic
  );
end entity axis2mm_1_0;

architecture rtl of axis2mm_1_0 is

  function f_clog2(n : positive) return natural is
    variable r : natural := 0;
  begin
    while 2**r < n loop
      r := r + 1;
    end loop;
    return r;
  end function;

  function f_min(a, b : integer) return integer is
  begin
    if a < b then
      return a;
    end if;
    return b;
  end function;

  function f_sl(b : boolean) return std_logic is
  begin
    if b then
      return '1';
    end if;
    return '0';
  end function;

  -- '1' when any bit is '1'; '0' for an empty vector
  function f_or(v : unsigned) return std_logic is
    variable r : std_logic := '0';
  begin
    for i in v'range loop
      r := r or v(i);
    end loop;
    return r;
  end function;

  -- Largest burst: 256 words or half the FIFO, whichever is smaller, and never more than
  -- 4 kB
  function f_lgmaxburst return natural is
    variable tmp : natural;
  begin
    if LGFIFO > 8 then
      tmp := 8;
    else
      tmp := LGFIFO - 1;
    end if;
    if 4096 / (C_AXI_DATA_WIDTH / 8) > 2**tmp then
      return tmp;
    end if;
    return f_clog2(4096 * 8 / C_AXI_DATA_WIDTH);
  end function;

  constant C_AXIL_DATA_WIDTH : natural := 32;
  constant TUSERW            : natural := C_AXIS_TUSER_WIDTH + 1/(C_AXIS_TUSER_WIDTH+1);
  constant ADDRLSB           : natural := f_clog2(C_AXI_DATA_WIDTH) - 3;
  constant LGMAXBURST        : natural := f_lgmaxburst;
  constant LGMAX_FIXED_BURST : natural := f_min(4, LGMAXBURST);
  constant MAX_FIXED_BURST   : natural := 2**LGMAX_FIXED_BURST;
  constant LGLENW            : integer := LGLEN - ADDRLSB;
  constant FIFOW             : natural := C_AXIS_TUSER_WIDTH + C_AXI_DATA_WIDTH;

  constant CMD_CONTROL : std_logic_vector(2 downto 0) := "000";
  constant CMD_ADDRLO  : std_logic_vector(2 downto 0) := "100";
  constant CMD_ADDRHI  : std_logic_vector(2 downto 0) := "101";
  constant CMD_LENLO   : std_logic_vector(2 downto 0) := "110";
  constant CMD_LENHI   : std_logic_vector(2 downto 0) := "111";

  -- Bits of r_errcode
  constant ERRCODE_OVERFLOW : natural := 0;
  constant ERRCODE_SLVERR   : natural := 1;
  constant ERRCODE_DECERR   : natural := 2;

  constant c_abort_key : std_logic_vector(7 downto 0) := std_logic_vector(to_unsigned(ABORT_KEY, 8));

  -- AXI_ID cut to the width of the ID
  function f_axi_id return std_logic_vector is
    constant c_id : unsigned(30 downto 0) := to_unsigned(AXI_ID, 31);
  begin
    return std_logic_vector(resize(c_id, C_AXI_ID_WIDTH));
  end function;

  -- Takes the bytes of new_data for which the strobe is set
  function apply_wstrb(
    prior_data : std_logic_vector(31 downto 0);
    new_data   : std_logic_vector(31 downto 0);
    wstrb      : std_logic_vector(3 downto 0)
  ) return std_logic_vector is
    variable r : std_logic_vector(31 downto 0);
  begin
    for k in 0 to 3 loop
      if wstrb(k) = '1' then
        r(k*8+7 downto k*8) := new_data(k*8+7 downto k*8);
      else
        r(k*8+7 downto k*8) := prior_data(k*8+7 downto k*8);
      end if;
    end loop;
    return r;
  end function;

  signal i_reset : std_logic;

  -- Incoming stream buffer
  signal sskd_in    : std_logic_vector(C_AXI_DATA_WIDTH + TUSERW downto 0);
  signal sskd_out   : std_logic_vector(C_AXI_DATA_WIDTH + TUSERW downto 0);
  signal sskd_valid : std_logic;
  signal sskd_ready : std_logic;
  signal sskd_last  : std_logic;
  signal sskd_data  : std_logic_vector(C_AXI_DATA_WIDTH-1 downto 0);
  signal sskd_user  : std_logic_vector(TUSERW-1 downto 0);
  signal axis_tready : std_logic;

  signal r_busy            : std_logic := '0';
  signal r_err             : std_logic := '0';
  signal r_complete        : std_logic := '0';
  signal r_continuous      : std_logic := '0';
  signal r_increment       : std_logic := '1';
  signal cmd_abort         : std_logic := '0';
  signal zero_length       : std_logic := '1';
  signal r_pre_start       : std_logic := '1';
  signal w_cmd_start       : std_logic;
  signal w_complete        : std_logic;
  signal w_cmd_abort       : std_logic;
  signal r_errcode         : std_logic_vector(2 downto 0) := "000";
  signal axi_abort_pending : std_logic := '0';

  signal aw_requests_remaining : unsigned(LGLENW-1 downto 0) := (others => '0');
  signal aw_bursts_outstanding : unsigned(LGLENW-1 downto 0) := (others => '0');
  signal aw_next_remaining     : unsigned(LGLENW-1 downto 0);
  signal wr_writes_pending     : unsigned(LGMAXBURST downto 0) := (others => '0');
  signal r_max_burst           : unsigned(LGMAXBURST downto 0) := (others => '0');
  signal axi_addr              : unsigned(C_AXI_ADDR_WIDTH-1 downto 0) := (others => '0');

  signal cmd_addr     : unsigned(C_AXI_ADDR_WIDTH-1 downto 0) := (others => '0');
  signal cmd_length_w : unsigned(LGLENW-1 downto 0) := (others => '0');

  signal wide_address         : unsigned(63 downto 0);
  signal wide_length          : unsigned(63 downto 0);
  signal new_wideaddr         : unsigned(63 downto 0);
  signal new_widelen          : unsigned(63 downto 0);
  signal wide_len_remaining   : unsigned(63 downto 0);
  signal wide_current_address : unsigned(63 downto 0);
  signal new_cmdaddrlo        : std_logic_vector(31 downto 0);
  signal new_cmdaddrhi        : std_logic_vector(31 downto 0);
  signal new_lengthlo         : std_logic_vector(31 downto 0);
  signal new_lengthhi         : std_logic_vector(31 downto 0);

  -- FIFO signals
  signal reset_fifo     : std_logic;
  signal write_to_fifo  : std_logic;
  signal read_from_fifo : std_logic;
  signal fifo_data      : std_logic_vector(FIFOW-1 downto 0);
  signal fifo_fill      : std_logic_vector(LGFIFO downto 0);
  signal fifo_full      : std_logic;

  signal awskd_valid      : std_logic;
  signal axil_write_ready : std_logic;
  signal awskd_addr       : std_logic_vector(2 downto 0);
  signal wskd_valid       : std_logic;
  signal wskd_in          : std_logic_vector(35 downto 0);
  signal wskd_out         : std_logic_vector(35 downto 0);
  signal wskd_data        : std_logic_vector(31 downto 0);
  signal wskd_strb        : std_logic_vector(3 downto 0);
  signal axil_bvalid      : std_logic := '0';
  signal arskd_valid      : std_logic;
  signal axil_read_ready  : std_logic;
  signal arskd_addr       : std_logic_vector(2 downto 0);
  signal axil_read_data   : std_logic_vector(31 downto 0);
  signal axil_read_valid  : std_logic := '0';
  signal last_stalled     : std_logic := '0';
  signal overflow         : std_logic := '0';
  signal last_tlast       : std_logic;
  signal last_tdata       : std_logic_vector(C_AXI_DATA_WIDTH-1 downto 0);
  signal w_status_word    : std_logic_vector(31 downto 0);
  signal int_r            : std_logic := '0';
  -- A write to the control register is being accepted
  signal control_write    : std_logic;

  signal r_remaining_w : unsigned(LGLENW-1 downto 0) := (others => '0');

  signal axi_awvalid : std_logic := '0';
  signal axi_awaddr  : unsigned(C_AXI_ADDR_WIDTH-1 downto 0);
  signal axi_awlen   : unsigned(7 downto 0);
  signal axi_wvalid  : std_logic := '0';
  signal axi_wlast   : std_logic;
  signal axi_wstrb   : std_logic_vector(C_AXI_DATA_WIDTH/8-1 downto 0);

  -- Registered "is zero" flags of the counters
  signal aw_none_remaining   : std_logic := '1';
  signal aw_none_outstanding : std_logic := '1';
  signal aw_last_outstanding : std_logic := '0';
  signal wr_none_pending     : std_logic := '1';

  signal w_phantom_start  : std_logic;
  signal phantom_start    : std_logic := '0';
  signal initial_burstlen : unsigned(LGMAXBURST downto 0);
  signal addralign        : unsigned(LGMAXBURST-1 downto 0);

  signal tlast_syncd : std_logic;

  signal aw_multiple_full_bursts      : std_logic := '0';
  signal aw_multiple_fixed_bursts     : std_logic := '0';
  signal aw_multiple_bursts_remaining : std_logic;
  signal aw_needs_alignment           : std_logic;
  signal data_available               : unsigned(LGFIFO downto 0) := (others => '0');
  signal sufficiently_filled          : std_logic;

  -- The memory side's B handshake (M_AXI_BREADY is always high)
  signal m_axi_b_beat : std_logic;
  -- The memory side's W handshake
  signal m_axi_w_beat : std_logic;

begin

  assert OPT_CLKGATE = 0
    report "axis2mm_1_0: OPT_CLKGATE = 1 (clock gating) is not supported"
    severity failure;
  assert C_AXI_DATA_WIDTH >= 16 and C_AXI_DATA_WIDTH <= 1024 and 2**f_clog2(C_AXI_DATA_WIDTH) = C_AXI_DATA_WIDTH
    report "axis2mm_1_0: C_AXI_DATA_WIDTH must be a power of two from 16 to 1024"
    severity failure;
  assert C_AXI_ADDR_WIDTH < 64 and C_AXI_ADDR_WIDTH >= 12
    report "axis2mm_1_0: C_AXI_ADDR_WIDTH must be from 12 to 63"
    severity failure;
  assert LGFIFO >= 2 and LGFIFO <= 31
    report "axis2mm_1_0: LGFIFO must be from 2 to 31"
    severity failure;
  assert LGLEN < 64 and LGLENW >= 8 and LGLENW >= LGMAXBURST + 2
    report "axis2mm_1_0: LGLEN must be below 64, and at least 8 and LGMAXBURST+2 above log2 of the bytes in a data word"
    severity failure;
  assert C_AXI_ID_WIDTH >= 1
    report "axis2mm_1_0: C_AXI_ID_WIDTH must be at least 1"
    severity failure;

  i_reset <= not S_AXI_ARESETN;

  ------------------------------------------------------------------------------
  -- AXI stream skid buffer
  ------------------------------------------------------------------------------
  -- Only the reset clears it. Stream words that arrive while the core is idle go through it
  -- and so reach the TLAST synchronisation below.
  sskd_in <= S_AXIS_TUSER & S_AXIS_TDATA & S_AXIS_TLAST;

  skd_stream : entity siriushdl.skidbuffer_1_0
    generic map (
      OPT_OUTREG      => OPT_AXIS_SKIDREGISTER,
      DW              => C_AXI_DATA_WIDTH + 1 + TUSERW,
      OPT_LOWPOWER    => OPT_LOWPOWER,
      OPT_PASSTHROUGH => 1 - OPT_AXIS_SKIDBUFFER
    )
    port map (
      i_clk   => S_AXI_ACLK,
      i_reset => i_reset,
      i_valid => S_AXIS_TVALID,
      o_ready => axis_tready,
      i_data  => sskd_in,
      o_valid => sskd_valid,
      i_ready => sskd_ready,
      o_data  => sskd_out
    );

  S_AXIS_TREADY <= axis_tready;
  sskd_user     <= sskd_out(C_AXI_DATA_WIDTH + TUSERW downto C_AXI_DATA_WIDTH + 1);
  sskd_data     <= sskd_out(C_AXI_DATA_WIDTH downto 1);
  sskd_last     <= sskd_out(0);

  ------------------------------------------------------------------------------
  -- AXI-lite signaling
  ------------------------------------------------------------------------------

  -- Write signaling
  axilawskid : entity siriushdl.skidbuffer_1_0
    generic map (
      OPT_OUTREG   => 0,
      DW           => 3,
      OPT_LOWPOWER => OPT_LOWPOWER
    )
    port map (
      i_clk   => S_AXI_ACLK,
      i_reset => i_reset,
      i_valid => S_AXIL_AWVALID,
      o_ready => S_AXIL_AWREADY,
      i_data  => S_AXIL_AWADDR(4 downto 2),
      o_valid => awskd_valid,
      i_ready => axil_write_ready,
      o_data  => awskd_addr
    );

  wskd_in <= S_AXIL_WDATA & S_AXIL_WSTRB;

  axilwskid : entity siriushdl.skidbuffer_1_0
    generic map (
      OPT_OUTREG   => 0,
      DW           => 36,
      OPT_LOWPOWER => OPT_LOWPOWER
    )
    port map (
      i_clk   => S_AXI_ACLK,
      i_reset => i_reset,
      i_valid => S_AXIL_WVALID,
      o_ready => S_AXIL_WREADY,
      i_data  => wskd_in,
      o_valid => wskd_valid,
      i_ready => axil_write_ready,
      o_data  => wskd_out
    );

  wskd_data <= wskd_out(35 downto 4);
  wskd_strb <= wskd_out(3 downto 0);

  axil_write_ready <= awskd_valid and wskd_valid and (not axil_bvalid or S_AXIL_BREADY);

  axil_bvalid_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        axil_bvalid <= '0';
      elsif axil_write_ready = '1' then
        axil_bvalid <= '1';
      elsif S_AXIL_BREADY = '1' then
        axil_bvalid <= '0';
      end if;
    end if;
  end process axil_bvalid_proc;

  S_AXIL_BVALID <= axil_bvalid;
  S_AXIL_BRESP  <= "00";

  -- Read signaling
  axilarskid : entity siriushdl.skidbuffer_1_0
    generic map (
      OPT_OUTREG   => 0,
      DW           => 3,
      OPT_LOWPOWER => OPT_LOWPOWER
    )
    port map (
      i_clk   => S_AXI_ACLK,
      i_reset => i_reset,
      i_valid => S_AXIL_ARVALID,
      o_ready => S_AXIL_ARREADY,
      i_data  => S_AXIL_ARADDR(4 downto 2),
      o_valid => arskd_valid,
      i_ready => axil_read_ready,
      o_data  => arskd_addr
    );

  axil_read_ready <= arskd_valid and (not axil_read_valid or S_AXIL_RREADY);

  axil_read_valid_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        axil_read_valid <= '0';
      elsif axil_read_ready = '1' then
        axil_read_valid <= '1';
      elsif S_AXIL_RREADY = '1' then
        axil_read_valid <= '0';
      end if;
    end if;
  end process axil_read_valid_proc;

  S_AXIL_RVALID <= axil_read_valid;
  S_AXIL_RDATA  <= axil_read_data;
  S_AXIL_RRESP  <= "00";

  ------------------------------------------------------------------------------
  -- AXI-lite controlled logic
  ------------------------------------------------------------------------------

  -- The stream as it was in the last cycle, to see whether it changed while stalled
  last_stalled_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      last_stalled <= (not i_reset) and (S_AXIS_TVALID and not axis_tready);
    end if;
  end process last_stalled_proc;

  last_tlast_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if OPT_TLAST_SYNC = 0 then
        last_tlast <= '0';
      else
        last_tlast <= S_AXIS_TLAST;
      end if;
    end if;
  end process last_tlast_proc;

  last_tdata_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      last_tdata <= S_AXIS_TDATA;
    end if;
  end process last_tdata_proc;

  -- overflow: set when the stream source did not hold its word while it was stalled. A
  -- source that cannot wait (an ADC) has then lost data. As in the Verilog, the flag is
  -- only updated in the cycle after a stalled one, so it stays set until the stream is
  -- stalled again and holds its word, or until a reset.
  overflow_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        overflow <= '0';
      elsif last_stalled = '1' then
        overflow <= '0';
        if sskd_valid = '0' then
          overflow <= '1';
        end if;
        if S_AXIS_TDATA /= last_tdata then
          overflow <= '1';
        end if;
        if OPT_TLAST_SYNC = 1 and S_AXIS_TLAST /= last_tlast then
          overflow <= '1';
        end if;
      end if;
    end if;
  end process overflow_proc;

  control_write <= axil_write_ready when awskd_addr = CMD_CONTROL else '0';

  -- w_cmd_abort: the abort key is being written while busy
  w_cmd_abort <= '0' when r_busy = '0' else
                 control_write and wskd_strb(3) when wskd_data(31 downto 24) = c_abort_key else
                 '0';

  -- cmd_abort holds the request until the transfer has ended
  cmd_abort_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        cmd_abort <= '0';
      elsif r_busy = '0' then
        cmd_abort <= '0';
      else
        cmd_abort <= cmd_abort or w_cmd_abort;
      end if;
    end if;
  end process cmd_abort_proc;

  -- Start command: bit 31 written while idle, unless there is an error that is not being
  -- cleared, or the length is zero
  w_cmd_start_proc : process(all)
  begin
    w_cmd_start <= '0';
    if r_busy /= '1' then
      if control_write = '1' and wskd_strb(3) = '1' and wskd_data(31) = '1' then
        w_cmd_start <= '1';
      end if;
      if r_err = '1' and wskd_data(30) = '0' then
        w_cmd_start <= '0';
      end if;
      if zero_length = '1' then
        w_cmd_start <= '0';
      end if;
    end if;
  end process w_cmd_start_proc;

  -- r_busy, r_complete
  r_busy_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        r_busy     <= '0';
        r_complete <= '0';
      elsif r_busy = '0' then
        -- Idle, waiting for a command to start
        if w_cmd_start = '1' then
          r_busy <= '1';
        end if;
        -- Any write to the control register clears the completion flag
        if control_write = '1' then
          r_complete <= '0';
        end if;
      elsif w_complete = '1' then
        -- The transfer has ended, also when that is because of an error
        r_complete <= '1';
        r_busy     <= '0';
      end if;
    end if;
  end process r_busy_proc;

  -- o_int: interrupt
  o_int_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        int_r <= '0';
      else
        int_r <= (r_busy and w_complete) or (r_continuous and overflow);
      end if;
    end if;
  end process o_int_proc;

  o_int <= int_r;

  -- r_err, r_errcode
  r_err_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        r_err     <= '0';
        r_errcode <= "000";
      elsif r_busy = '0' then
        if r_continuous = '1' and overflow = '1' then
          r_err <= '1';
          r_errcode(ERRCODE_OVERFLOW) <= '1';
        end if;
        if control_write = '1' and wskd_strb(3) = '1' and wskd_data(30) = '1' then
          r_err     <= '0';
          r_errcode <= "000";
        end if;
      elsif r_busy = '1' then
        if m_axi_b_beat = '1' and M_AXI_BRESP(1) = '1' then
          r_err <= '1';
          if M_AXI_BRESP(0) = '1' then
            r_errcode(ERRCODE_DECERR) <= '1';
          else
            r_errcode(ERRCODE_SLVERR) <= '1';
          end if;
        end if;
        if overflow = '1' then
          r_err <= '1';
          r_errcode(ERRCODE_OVERFLOW) <= '1';
        end if;
      end if;
    end if;
  end process r_err_proc;

  -- r_continuous
  r_continuous_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        r_continuous <= '0';
      else
        if r_continuous = '1' and overflow = '1' then
          r_continuous <= '0';
        end if;
        if r_busy = '0' and control_write = '1' then
          r_continuous <= wskd_strb(3) and wskd_data(28);
        end if;
      end if;
    end if;
  end process r_continuous_proc;

  -- The address and length registers as 64 bit words
  wide_address         <= resize(cmd_addr, 64);
  wide_current_address <= resize(axi_addr, 64);
  wide_length          <= shift_left(resize(cmd_length_w, 64), ADDRLSB);
  wide_len_remaining   <= shift_left(resize(r_remaining_w, 64), ADDRLSB);

  new_cmdaddrlo <= apply_wstrb(std_logic_vector(wide_address(31 downto 0)), wskd_data, wskd_strb);
  new_cmdaddrhi <= apply_wstrb(std_logic_vector(wide_address(63 downto 32)), wskd_data, wskd_strb);
  new_lengthlo  <= apply_wstrb(std_logic_vector(wide_length(31 downto 0)), wskd_data, wskd_strb);
  new_lengthhi  <= apply_wstrb(std_logic_vector(wide_length(63 downto 32)), wskd_data, wskd_strb);

  -- new_wideaddr, new_widelen: the registers with the write on the bus applied, cut to the
  -- bits that exist
  new_wide_proc : process(all)
    variable v_addr : unsigned(63 downto 0);
    variable v_len  : unsigned(63 downto 0);
  begin
    v_addr := wide_address;
    if awskd_addr = CMD_ADDRLO then
      v_addr(31 downto 0) := unsigned(new_cmdaddrlo);
    end if;
    if awskd_addr = CMD_ADDRHI then
      v_addr(63 downto 32) := unsigned(new_cmdaddrhi);
    end if;
    -- Whole data words only
    v_addr(ADDRLSB-1 downto 0) := (others => '0');
    v_addr(63 downto C_AXI_ADDR_WIDTH) := (others => '0');
    new_wideaddr <= v_addr;

    v_len := wide_length;
    if awskd_addr = CMD_LENLO then
      v_len(31 downto 0) := unsigned(new_lengthlo);
    end if;
    if awskd_addr = CMD_LENHI then
      v_len(63 downto 32) := unsigned(new_lengthhi);
    end if;
    v_len(ADDRLSB-1 downto 0) := (others => '0');
    v_len(63 downto LGLEN) := (others => '0');
    new_widelen <= v_len;
  end process new_wide_proc;

  -- cmd_addr, cmd_length_w, r_increment, zero_length, aw_multiple_*
  cmd_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        r_increment              <= '1';
        cmd_addr                 <= (others => '0');
        cmd_length_w             <= (others => '0');
        zero_length              <= '1';
        aw_multiple_full_bursts  <= '0';
        aw_multiple_fixed_bursts <= '0';
      elsif axil_write_ready = '1' and r_busy = '0' then
        -- Idle: a register is written
        case awskd_addr is
          when CMD_CONTROL =>
            r_increment <= not wskd_data(27);
          when CMD_ADDRLO =>
            cmd_addr <= new_wideaddr(C_AXI_ADDR_WIDTH-1 downto 0);
          when CMD_ADDRHI =>
            if C_AXI_ADDR_WIDTH > C_AXIL_DATA_WIDTH then
              cmd_addr <= new_wideaddr(C_AXI_ADDR_WIDTH-1 downto 0);
            end if;
          when CMD_LENLO =>
            cmd_length_w             <= new_widelen(LGLEN-1 downto ADDRLSB);
            zero_length              <= f_sl(new_widelen(LGLEN-1 downto ADDRLSB) = 0);
            aw_multiple_full_bursts  <= f_or(new_widelen(LGLEN-1 downto ADDRLSB+LGMAXBURST));
            aw_multiple_fixed_bursts <= f_or(new_widelen(LGLEN-1 downto ADDRLSB+LGMAX_FIXED_BURST));
          when CMD_LENHI =>
            if LGLEN > C_AXIL_DATA_WIDTH then
              cmd_length_w             <= new_widelen(LGLEN-1 downto ADDRLSB);
              zero_length              <= f_sl(new_widelen(LGLEN-1 downto ADDRLSB) = 0);
              aw_multiple_full_bursts  <= f_or(new_widelen(LGLEN-1 downto ADDRLSB+LGMAXBURST));
              aw_multiple_fixed_bursts <= f_or(new_widelen(LGLEN-1 downto ADDRLSB+LGMAX_FIXED_BURST));
            end if;
          when others =>
            null;
        end case;
      elsif r_busy = '1' then
        -- Busy: keep the address reached, for the next transfer in continuous mode and to
        -- show how far an aborted or failed transfer got
        if r_continuous = '1' or axi_abort_pending = '1' then
          cmd_addr <= axi_addr;
        end if;

        -- On an abort or an error, keep what had not been requested yet. This is taken
        -- once, in the cycles before axi_abort_pending sets (after that the count is zero).
        -- After a bus error it is only near the truth: bursts requested before the error
        -- came back are not counted.
        if axi_abort_pending = '0' and
           (cmd_abort = '1' or r_err = '1' or (M_AXI_BVALID = '1' and M_AXI_BRESP(1) = '1')) then
          cmd_length_w             <= aw_requests_remaining;
          zero_length              <= f_sl(aw_requests_remaining = 0);
          aw_multiple_full_bursts  <= f_or(aw_requests_remaining(LGLENW-1 downto LGMAXBURST));
          aw_multiple_fixed_bursts <= f_or(aw_requests_remaining(LGLENW-1 downto LGMAX_FIXED_BURST));
        end if;
      end if;
    end if;
  end process cmd_proc;

  -- w_status_word. ABORT_KEY must not look like a status that software could read and write
  -- back.
  w_status_word_proc : process(all)
  begin
    w_status_word               <= (others => '0');
    w_status_word(31)           <= r_busy;
    w_status_word(30)           <= r_err;
    w_status_word(29)           <= r_complete;
    w_status_word(28)           <= r_continuous;
    w_status_word(27)           <= not r_increment;
    w_status_word(26)           <= not tlast_syncd;
    w_status_word(25 downto 23) <= r_errcode;
    w_status_word(22)           <= cmd_abort;
    w_status_word(20 downto 16) <= std_logic_vector(to_unsigned(LGFIFO mod 32, 5));
  end process w_status_word_proc;

  -- axil_read_data
  axil_read_data_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if axil_read_valid = '0' or S_AXIL_RREADY = '1' then
        case arskd_addr is
          when CMD_CONTROL =>
            axil_read_data <= w_status_word;
          when CMD_ADDRLO =>
            if r_busy = '0' then
              axil_read_data <= std_logic_vector(wide_address(31 downto 0));
            else
              axil_read_data <= std_logic_vector(wide_current_address(31 downto 0));
            end if;
          when CMD_ADDRHI =>
            if r_busy = '0' then
              axil_read_data <= std_logic_vector(wide_address(63 downto 32));
            else
              axil_read_data <= std_logic_vector(wide_current_address(63 downto 32));
            end if;
          when CMD_LENLO =>
            if r_busy = '0' then
              axil_read_data <= std_logic_vector(wide_length(31 downto 0));
            else
              axil_read_data <= std_logic_vector(wide_len_remaining(31 downto 0));
            end if;
          when CMD_LENHI =>
            if r_busy = '0' then
              axil_read_data <= std_logic_vector(wide_length(63 downto 32));
            else
              axil_read_data <= std_logic_vector(wide_len_remaining(63 downto 32));
            end if;
          when others =>
            axil_read_data <= (others => '0');
        end case;
      end if;
    end if;
  end process axil_read_data_proc;

  ------------------------------------------------------------------------------
  -- The data FIFO section
  ------------------------------------------------------------------------------

  -- The FIFO is cleared between transfers, unless in continuous mode without an error
  reset_fifo     <= i_reset or (not r_busy and (not r_continuous or r_err));
  write_to_fifo  <= sskd_valid and sskd_ready and tlast_syncd;
  read_from_fifo <= m_axi_w_beat and not axi_abort_pending;

  -- Stream words are taken when the FIFO has room and either they go into the FIFO, or they
  -- are dropped: while idle with OPT_TREADY_WHILE_IDLE, or while waiting for a TLAST
  sskd_ready <= not fifo_full when OPT_TREADY_WHILE_IDLE = 1 else
                not fifo_full and (not reset_fifo or not tlast_syncd);

  -- With OPT_TLAST_SYNC nothing is written until the first word after a TLAST.
  -- r_tlast_syncd is high when the last word taken from the stream had TLAST, and goes low
  -- when a word without TLAST is taken but not put into the FIFO.
  tlast_sync_gen : if OPT_TLAST_SYNC = 1 generate
    signal r_tlast_syncd : std_logic := '1';
  begin
    r_tlast_syncd_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if S_AXI_ARESETN = '0' then
          r_tlast_syncd <= '1';
        elsif sskd_valid = '1' and sskd_ready = '1' then
          if sskd_last = '1' then
            r_tlast_syncd <= '1';
          elsif reset_fifo = '1' then
            r_tlast_syncd <= '0';
          end if;
        end if;
      end if;
    end process r_tlast_syncd_proc;

    tlast_syncd <= r_tlast_syncd;
  end generate tlast_sync_gen;

  no_tlast_sync_gen : if OPT_TLAST_SYNC = 0 generate
    tlast_syncd <= '1';
  end generate no_tlast_sync_gen;

  -- Incoming FIFO
  fifo_with_user_data_gen : if C_AXIS_TUSER_WIDTH > 0 generate
    signal fifo_in : std_logic_vector(FIFOW-1 downto 0);
  begin
    fifo_in <= sskd_user & sskd_data;

    u_sfifo : entity siriushdl.wb2axip_sfifo_1_0
      generic map (
        BW             => FIFOW,
        LGFLEN         => LGFIFO,
        OPT_ASYNC_READ => OPT_ASYNCMEM
      )
      port map (
        i_clk   => S_AXI_ACLK,
        i_reset => reset_fifo,
        i_wr    => write_to_fifo,
        i_data  => fifo_in,
        o_full  => fifo_full,
        o_fill  => fifo_fill,
        i_rd    => read_from_fifo,
        o_data  => fifo_data,
        o_empty => open
      );

    M_AXI_WUSER <= fifo_data(FIFOW-1 downto C_AXI_DATA_WIDTH);
    M_AXI_WDATA <= fifo_data(C_AXI_DATA_WIDTH-1 downto 0);
  end generate fifo_with_user_data_gen;

  no_user_data_gen : if C_AXIS_TUSER_WIDTH = 0 generate
    u_sfifo : entity siriushdl.wb2axip_sfifo_1_0
      generic map (
        BW             => C_AXI_DATA_WIDTH,
        LGFLEN         => LGFIFO,
        OPT_ASYNC_READ => OPT_ASYNCMEM
      )
      port map (
        i_clk   => S_AXI_ACLK,
        i_reset => reset_fifo,
        i_wr    => write_to_fifo,
        i_data  => sskd_data,
        o_full  => fifo_full,
        o_fill  => fifo_fill,
        i_rd    => read_from_fifo,
        o_data  => fifo_data,
        o_empty => open
      );

    M_AXI_WDATA <= fifo_data;
    M_AXI_WUSER <= (others => '0');
  end generate no_user_data_gen;

  ------------------------------------------------------------------------------
  -- The outgoing AXI4 section
  ------------------------------------------------------------------------------

  m_axi_b_beat <= M_AXI_BVALID;   -- M_AXI_BREADY is always high
  m_axi_w_beat <= axi_wvalid and M_AXI_WREADY;

  -- Words still to be requested, after the burst that starts now is taken off (the burst
  -- length AWLEN+1 is subtracted by adding the inverse of AWLEN, extended with ones)
  aw_next_remaining_proc : process(all)
    variable v_add : unsigned(LGLENW-1 downto 0);
  begin
    v_add := (others => phantom_start);
    if phantom_start = '1' then
      v_add(7 downto 0) := not axi_awlen;
    else
      v_add(7 downto 0) := (others => '0');
    end if;
    aw_next_remaining <= aw_requests_remaining + v_add;
  end process aw_next_remaining_proc;

  r_pre_start_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if r_busy = '0' then
        r_pre_start <= '1';
      else
        r_pre_start <= '0';
      end if;
    end if;
  end process r_pre_start_proc;

  -- The first burst is a short one, up to the next multiple of the burst size, when the
  -- address does not start on such a multiple and the transfer goes past it
  aw_needs_alignment_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if r_busy = '0' then
        aw_needs_alignment <= '0';
        if f_or(new_wideaddr(ADDRLSB+LGMAXBURST-1 downto ADDRLSB)) = '1' then
          if f_or(new_widelen(LGLEN-1 downto LGMAXBURST+ADDRLSB)) = '1' then
            aw_needs_alignment <= '1';
          end if;
          if (not new_wideaddr(ADDRLSB+LGMAXBURST-1 downto ADDRLSB))
             < new_widelen(ADDRLSB+LGMAXBURST-1 downto ADDRLSB) then
            aw_needs_alignment <= '1';
          end if;
        end if;
      end if;
    end if;
  end process aw_needs_alignment_proc;

  -- Words for which a burst still has to be requested
  aw_requests_remaining_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if r_busy = '0' then
        aw_requests_remaining        <= cmd_length_w;
        aw_none_remaining            <= zero_length;
        aw_multiple_bursts_remaining <= f_or(cmd_length_w(LGLENW-1 downto LGMAXBURST+1));
      elsif cmd_abort = '1' or axi_abort_pending = '1' then
        aw_requests_remaining        <= (others => '0');
        aw_none_remaining            <= '1';
        aw_multiple_bursts_remaining <= '0';
      elsif phantom_start = '1' then
        aw_requests_remaining        <= aw_next_remaining;
        aw_none_remaining            <= not aw_multiple_bursts_remaining
                                        and f_sl(aw_next_remaining(LGMAXBURST downto 0) = 0);
        aw_multiple_bursts_remaining <= f_or(aw_next_remaining(LGLENW-1 downto LGMAXBURST+1));
      end if;
    end if;
  end process aw_requests_remaining_proc;

  -- Words from the start address to the next multiple of the burst size
  addralign <= 1 + (not cmd_addr(ADDRLSB+LGMAXBURST-1 downto ADDRLSB));

  -- Length of the first burst
  initial_burstlen_proc : process(all)
  begin
    initial_burstlen <= to_unsigned(2**LGMAXBURST, LGMAXBURST+1);
    if r_increment = '0' then
      initial_burstlen <= to_unsigned(MAX_FIXED_BURST, LGMAXBURST+1);
      if aw_multiple_fixed_bursts = '0' then
        initial_burstlen <= '0' & cmd_length_w(LGMAXBURST-1 downto 0);
      end if;
    elsif aw_needs_alignment = '1' then
      initial_burstlen <= '0' & addralign;
    elsif aw_multiple_full_bursts = '0' then
      initial_burstlen <= '0' & cmd_length_w(LGMAXBURST-1 downto 0);
    end if;
  end process initial_burstlen_proc;

  -- Length of the next burst. After the first (aligning) one, bursts are full ones until
  -- the last.
  r_max_burst_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if r_busy = '0' or r_pre_start = '1' then
        r_max_burst <= initial_burstlen;
      elsif phantom_start = '1' then
        if r_increment = '1' or LGMAXBURST <= LGMAX_FIXED_BURST then
          if aw_multiple_bursts_remaining = '0'
             and aw_next_remaining(LGMAXBURST downto 0) < 2**LGMAXBURST then
            r_max_burst <= resize(aw_next_remaining(7 downto 0), LGMAXBURST+1);
          else
            r_max_burst <= to_unsigned(2**LGMAXBURST, LGMAXBURST+1);
          end if;
        else
          if aw_multiple_bursts_remaining = '0'
             and aw_next_remaining(LGMAXBURST downto 0) < MAX_FIXED_BURST then
            r_max_burst <= resize(aw_next_remaining(7 downto 0), LGMAXBURST+1);
          else
            r_max_burst <= to_unsigned(MAX_FIXED_BURST, LGMAXBURST+1);
          end if;
        end if;
      end if;
    end if;
  end process r_max_burst_proc;

  -- Bursts that were requested and for which the response has not come back yet
  aw_bursts_outstanding_proc : process(S_AXI_ACLK)
    variable v_sel : std_logic_vector(1 downto 0);
  begin
    if rising_edge(S_AXI_ACLK) then
      v_sel := phantom_start & m_axi_b_beat;
      if i_reset = '1' then
        aw_bursts_outstanding <= (others => '0');
        aw_none_outstanding   <= '1';
        aw_last_outstanding   <= '0';
      else
        case v_sel is
          when "01" =>
            aw_bursts_outstanding <= aw_bursts_outstanding - 1;
            aw_none_outstanding   <= f_sl(aw_bursts_outstanding = 1);
            aw_last_outstanding   <= f_sl(aw_bursts_outstanding = 2);
          when "10" =>
            aw_none_outstanding   <= '0';
            aw_bursts_outstanding <= aw_bursts_outstanding + 1;
            aw_last_outstanding   <= f_sl(aw_bursts_outstanding = 0);
          when others =>
            null;
        end case;
      end if;
    end if;
  end process aw_bursts_outstanding_proc;

  -- The transfer is complete when nothing is left to request and the last response is
  -- coming in (or, after an abort before the first burst, nothing was ever requested)
  w_complete <= '0' when r_busy = '0' else
                not axi_awvalid and aw_none_remaining
                and ((aw_last_outstanding and M_AXI_BVALID) or aw_none_outstanding);

  -- Stopping early: after a bus error, an abort or a stream error
  axi_abort_pending_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' or r_busy = '0' then
        axi_abort_pending <= '0';
      else
        if m_axi_b_beat = '1' and M_AXI_BRESP(1) = '1' then
          axi_abort_pending <= '1';
        end if;
        if cmd_abort = '1' then
          axi_abort_pending <= '1';
        end if;
        if r_err = '1' then
          axi_abort_pending <= '1';
        end if;
      end if;
    end if;
  end process axi_abort_pending_proc;

  -- Words of the requested bursts that still have to go out on the W channel
  wr_writes_pending_proc : process(S_AXI_ACLK)
    variable v_sel : std_logic_vector(1 downto 0);
  begin
    if rising_edge(S_AXI_ACLK) then
      v_sel := phantom_start & m_axi_w_beat;
      if i_reset = '1' then
        wr_writes_pending <= (others => '0');
        wr_none_pending   <= '1';
      else
        case v_sel is
          when "01" =>
            wr_writes_pending <= wr_writes_pending - 1;
            wr_none_pending   <= f_sl(wr_writes_pending = 1);
          when "10" =>
            wr_writes_pending <= wr_writes_pending + resize(axi_awlen(LGMAXBURST-1 downto 0), LGMAXBURST+1) + 1;
            wr_none_pending   <= '0';
          when "11" =>
            wr_writes_pending <= wr_writes_pending + resize(axi_awlen(LGMAXBURST-1 downto 0), LGMAXBURST+1);
            wr_none_pending   <= axi_wlast;
          when others =>
            null;
        end case;
      end if;
    end if;
  end process wr_writes_pending_proc;

  -- The address the W channel has reached, to show progress and to continue from later
  axi_addr_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if r_busy = '0' then
        axi_addr <= cmd_addr;
      elsif axi_abort_pending = '1' or r_increment = '0' then
        -- Stops after an abort, and does not move with a fixed address
        null;
      elsif m_axi_w_beat = '1' then
        axi_addr <= axi_addr + 2**ADDRLSB;
      end if;
      axi_addr(ADDRLSB-1 downto 0) <= (others => '0');
    end if;
  end process axi_addr_proc;

  -- Words still to go out on the W channel
  r_remaining_w_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        r_remaining_w <= (others => '0');
      elsif r_busy = '0' then
        r_remaining_w <= cmd_length_w;
      elsif m_axi_w_beat = '1' then
        r_remaining_w <= r_remaining_w - 1;
      end if;
    end if;
  end process r_remaining_w_proc;

  -- Phantom starts. AWVALID and WVALID have to rise in the same cycle and AWVALID then
  -- waits for AWREADY, so AWVALID cannot mark the start of a burst. phantom_start does: it
  -- is high for one cycle per burst, the cycle in which AWVALID and WVALID rise, and the
  -- counters move on it as if the address had been accepted at once.
  w_phantom_start_proc : process(all)
  begin
    -- Start when there is more to transfer
    w_phantom_start <= not aw_none_remaining;

    -- but not before the FIFO holds the whole burst
    if sufficiently_filled = '0' then
      w_phantom_start <= '0';
    end if;

    -- at least one cycle between starts: the burst length takes a cycle to work out
    if phantom_start = '1' or r_pre_start = '1' then
      w_phantom_start <= '0';
    end if;

    if axi_awvalid = '1' and M_AXI_AWREADY = '0' then
      w_phantom_start <= '0';
    end if;

    -- not while the last burst is still being written
    if axi_wvalid = '1' and (axi_wlast = '0' or M_AXI_WREADY = '0') then
      w_phantom_start <= '0';
    end if;

    -- and not when idle or aborting
    if r_busy = '0' or cmd_abort = '1' or axi_abort_pending = '1' then
      w_phantom_start <= '0';
    end if;
  end process w_phantom_start_proc;

  phantom_start_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        phantom_start <= '0';
      else
        phantom_start <= w_phantom_start;
      end if;
    end if;
  end process phantom_start_proc;

  -- WLAST
  axi_wlast_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if r_busy = '0' then
        axi_wlast <= f_sl(cmd_length_w = 1);
      elsif axi_wvalid = '0' or M_AXI_WREADY = '1' then
        if w_phantom_start = '1' then
          axi_wlast <= f_sl(r_max_burst = 1);
        elsif phantom_start = '1' then
          axi_wlast <= f_sl(axi_awlen = 1);
        elsif axi_wvalid = '1' then
          axi_wlast <= f_sl(wr_writes_pending = 2);
        else
          axi_wlast <= f_sl(wr_writes_pending = 1);
        end if;
      end if;
    end if;
  end process axi_wlast_proc;

  -- Words in the FIFO that are not yet part of a requested burst
  data_available_proc : process(S_AXI_ACLK)
    variable v_sel : std_logic_vector(1 downto 0);
  begin
    if rising_edge(S_AXI_ACLK) then
      v_sel := write_to_fifo & phantom_start;
      if reset_fifo = '1' then
        data_available <= (others => '0');
      elsif axi_abort_pending = '1' then
        if write_to_fifo = '1' then
          data_available <= unsigned(fifo_fill) + 1;
        else
          data_available <= unsigned(fifo_fill);
        end if;
      else
        case v_sel is
          when "10"   => data_available <= data_available + 1;
          when "01"   => data_available <= data_available - resize(axi_awlen, LGFIFO+1) - 1;
          when "11"   => data_available <= data_available - resize(axi_awlen, LGFIFO+1);
          when others => null;
        end case;
      end if;
    end if;
  end process data_available_proc;

  -- The FIFO holds the whole of the next burst. For the last, short burst only the low bits
  -- of the count are compared (as in the Verilog): with exactly a multiple of the largest
  -- burst in the FIFO, a full FIFO included, this is false until more words arrive.
  sufficiently_filled <=
    f_or(data_available(LGFIFO downto LGMAXBURST))
      when f_or(aw_requests_remaining(LGLENW-1 downto LGMAXBURST)) = '1' else
    f_sl(data_available(LGMAXBURST-1 downto 0) >= aw_requests_remaining(LGMAXBURST-1 downto 0));

  -- AWLEN for the next burst
  axi_awlen_proc : process(S_AXI_ACLK)
    variable v_len : unsigned(7 downto 0);
  begin
    if rising_edge(S_AXI_ACLK) then
      if axi_awvalid = '0' or M_AXI_AWREADY = '1' then
        v_len := resize(r_max_burst, 8) - 1;
        if LGMAXBURST < 8 then
          v_len(7 downto LGMAXBURST) := (others => '0');
        end if;
        axi_awlen <= v_len;
      end if;
    end if;
  end process axi_awlen_proc;

  -- AWADDR for the next burst
  axi_awaddr_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if axi_awvalid = '1' and M_AXI_AWREADY = '1' then
        if r_increment = '1' then
          axi_awaddr(C_AXI_ADDR_WIDTH-1 downto ADDRLSB)
            <= axi_awaddr(C_AXI_ADDR_WIDTH-1 downto ADDRLSB)
               + resize(axi_awlen, C_AXI_ADDR_WIDTH-ADDRLSB) + 1;
        end if;
      end if;

      if r_busy = '0' then
        axi_awaddr <= cmd_addr;
      end if;

      axi_awaddr(ADDRLSB-1 downto 0) <= (others => '0');
    end if;
  end process axi_awaddr_proc;

  -- AWVALID
  axi_awvalid_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        axi_awvalid <= '0';
      elsif axi_awvalid = '0' or M_AXI_AWREADY = '1' then
        axi_awvalid <= w_phantom_start;
      end if;
    end if;
  end process axi_awvalid_proc;

  -- WVALID
  axi_wvalid_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if i_reset = '1' then
        axi_wvalid <= '0';
      elsif axi_wvalid = '0' or M_AXI_WREADY = '1' then
        if axi_wvalid = '1' and axi_wlast = '0' then
          axi_wvalid <= '1';
        else
          axi_wvalid <= w_phantom_start;
        end if;
      end if;
    end if;
  end process axi_wvalid_proc;

  -- WSTRB: all ones, or all zeros for the words that still have to go out after an abort
  axi_wstrb_proc : process(S_AXI_ACLK)
  begin
    if rising_edge(S_AXI_ACLK) then
      if axi_wvalid = '0' or M_AXI_WREADY = '1' then
        if axi_abort_pending = '1' then
          axi_wstrb <= (others => '0');
        else
          axi_wstrb <= (others => '1');
        end if;
      end if;
    end if;
  end process axi_wstrb_proc;

  -- Fixed bus values
  M_AXI_AWVALID <= axi_awvalid;
  M_AXI_AWID    <= f_axi_id;
  M_AXI_AWADDR  <= std_logic_vector(axi_awaddr);
  M_AXI_AWLEN   <= std_logic_vector(axi_awlen);
  M_AXI_AWSIZE  <= std_logic_vector(to_unsigned(ADDRLSB, 3));
  M_AXI_AWBURST <= '0' & r_increment;
  M_AXI_AWLOCK  <= '0';
  M_AXI_AWCACHE <= "0011";
  M_AXI_AWPROT  <= "000";
  M_AXI_AWQOS   <= "0000";

  M_AXI_WVALID <= axi_wvalid;
  M_AXI_WSTRB  <= axi_wstrb;
  M_AXI_WLAST  <= axi_wlast;

  M_AXI_BREADY <= '1';

end architecture rtl;
