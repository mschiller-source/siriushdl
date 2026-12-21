--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  axixbar_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: AXI4 crossbar between NM masters and NS slaves
--
-- A VHDL translation of axixbar.v from the WB2AXIP project (Gisselquist Technology, LLC,
-- Apache License 2.0, https://github.com/ZipCPU/wb2axip), without its formal properties.
-- It behaves the same as the Verilog on every clock cycle, with one exception: a write to an
-- address of no slave waits until all data of such a write before it has come in. The Verilog
-- answers the first of the two with the ID of the second. Generics and ports keep the names
-- of the Verilog; the one-bit parameters are 0 or 1. The S_AXI ports face the NM masters and
-- the M_AXI ports face the NS slaves. Each port carries the signals of all masters (or all
-- slaves) side by side: master k has bits k*W+W-1 downto k*W of a signal that is W bits wide.
--
-- Every master can reach every slave. Reads and writes are arbitrated separately. A slave
-- serves one master at a time: a master is granted a slave when it asks for it, nobody else
-- holds it, and no master with a lower number asks for it in the same cycle. A master keeps
-- its grant until all its responses have come back. After that it gives the grant up when
-- it asks for another slave, when another master asks for this slave, or after OPT_LINGER
-- idle clocks. Only the ID is passed through, it plays no part in routing.
--
-- A request to an address that belongs to no slave is answered by the crossbar itself, with
-- the response "11" (DECERR). Write data is never passed to a slave before the write address.
-- Getting a grant costs one clock, each direction through the crossbar costs more:
-- the shortest path from request to response is four clocks.
--
--   C_AXI_DATA_WIDTH  width of the data, a multiple of 8
--   C_AXI_ADDR_WIDTH  width of the address
--   C_AXI_ID_WIDTH    width of the ID
--   NM                number of masters
--   NS                number of slaves
--   SLAVE_ADDR        address of each slave, NS*C_AXI_ADDR_WIDTH bits, slave k in bits
--                     k*AW+AW-1 downto k*AW (counted from the right end of the vector)
--   SLAVE_MASK        the address bits that have to match for each slave, same layout
--   OPT_LOWPOWER      1: signals to the slaves and the responses to the masters are zero
--                     when they are not valid
--   OPT_LINGER        number of idle clocks after which a master gives up its grant
--   OPT_QOS           1: a master whose write request has a lower AWQOS than a competing
--                     request for the same slave steps back. The read side has no such logic
--                     in effect (as in the Verilog).
--   LGMAXBURST        a master may have at most 2**LGMAXBURST-1 bursts without a response,
--                     for writes and for reads each. At least 2.
--
-- Unlike the Verilog, SLAVE_ADDR and SLAVE_MASK have no default value.
--------------------------------------------------------------------------------
-- Copyright (C) 2019-2024 Gisselquist Technology, LLC (original Verilog)
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA. (VHDL translation)
-- Licensed under the Apache License, Version 2.0: http://www.apache.org/licenses/LICENSE-2.0
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;

entity axixbar_1_0 is
  generic (
    C_AXI_DATA_WIDTH : integer := 32;
    C_AXI_ADDR_WIDTH : integer := 32;
    C_AXI_ID_WIDTH   : integer := 2;
    NM               : integer := 4;
    NS               : integer := 8;
    SLAVE_ADDR       : std_logic_vector;
    SLAVE_MASK       : std_logic_vector;
    OPT_LOWPOWER     : natural range 0 to 1 := 0;
    OPT_LINGER       : integer := 4;
    OPT_QOS          : natural range 0 to 1 := 0;
    LGMAXBURST       : integer := 3
  );
  port (
    S_AXI_ACLK    : in  std_logic;
    S_AXI_ARESETN : in  std_logic;
    -- Write channels from the masters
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
    -- Read channels from the masters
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
    -- Write channels to the slaves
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
    -- Read channels to the slaves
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
end entity axixbar_1_0;

architecture rtl of axixbar_1_0 is

  ------------------------------------------------------------------------------
  -- Helper functions
  ------------------------------------------------------------------------------
  -- Number of bits needed to count to n-1 ($clog2 in Verilog)
  function f_clog2(n : natural) return natural is
    variable r : natural := 0;
  begin
    while 2**r < n loop
      r := r + 1;
    end loop;
    return r;
  end function;

  function f_max(a, b : integer) return integer is
  begin
    if a > b then
      return a;
    end if;
    return b;
  end function;

  -- a when sel, otherwise b
  function f_pick(sel : boolean; a, b : integer) return integer is
  begin
    if sel then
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

  -- '1' when some bit is 1
  function f_or(v : std_logic_vector) return std_logic is
    variable r : std_logic := '0';
  begin
    for i in v'range loop
      r := r or v(i);
    end loop;
    return r;
  end function;

  -- '1' when all bits are 1
  function f_and(v : unsigned) return std_logic is
    variable r : std_logic := '1';
  begin
    for i in v'range loop
      r := r and v(i);
    end loop;
    return r;
  end function;

  type t_slv_array is array (natural range <>) of std_logic_vector;

  -- Bit idx of v. Undefined when idx is undefined or points outside v, as in Verilog.
  function f_bit(v : std_logic_vector; idx : std_logic_vector) return std_logic is
    alias    a : std_logic_vector(v'length-1 downto 0) is v;
    variable i : natural;
  begin
    if is_x(idx) then
      return 'X';
    end if;
    i := to_integer(unsigned(idx));
    if i > a'high then
      return 'X';
    end if;
    return a(i);
  end function;

  -- Element idx of a. Undefined when idx is undefined or points outside a, as in Verilog.
  function f_sel(a : t_slv_array; idx : std_logic_vector) return std_logic_vector is
    constant c_len : natural := a(a'low)'length;
    variable r     : std_logic_vector(c_len-1 downto 0) := (others => 'X');
    variable i     : natural;
  begin
    if is_x(idx) then
      return r;
    end if;
    i := to_integer(unsigned(idx));
    if i > a'high then
      return r;
    end if;
    r := a(i);
    return r;
  end function;

  ------------------------------------------------------------------------------
  -- Constants derived from the generics
  ------------------------------------------------------------------------------
  constant IW : integer := C_AXI_ID_WIDTH;
  constant AW : integer := C_AXI_ADDR_WIDTH;
  constant DW : integer := C_AXI_DATA_WIDTH;

  -- Width of the counter of idle clocks
  constant LGLINGER : integer := f_pick(OPT_LINGER > 1, f_clog2(f_max(OPT_LINGER, 0)+1), 1);
  -- Width of an index to a master, and of an index to a slave. A slave index can also be
  -- NS: that is the slave inside the crossbar that answers requests to no slave.
  constant LGNM : integer := f_pick(NM > 1, f_clog2(NM), 1);
  constant LGNS : integer := f_pick(NS > 1, f_clog2(NS+1), 1);
  -- The tables that an index looks into have a power of two entries, the extra ones unused
  constant NMFULL : integer := f_pick(NM > 1, 2**LGNM, 1);
  constant NSFULL : integer := f_pick(NS > 1, 2**LGNS, 2);

  constant INTERCONNECT_ERROR : std_logic_vector(1 downto 0) := "11";

  -- 1: the skid buffers at the inputs register their outputs, at the cost of a clock
  constant OPT_SKID_INPUT : natural range 0 to 1 := 0;
  -- 1: the output of the address decoders is registered, at the cost of a clock
  constant OPT_BUFFER_DECODER : natural range 0 to 1 := 1;
  -- true: the first write data beat may go to the slave together with the write address
  constant OPT_AWW : boolean := true;
  -- The write data skid buffer registers its output when either of the two above is set
  constant c_wskid_outreg : natural range 0 to 1 := f_pick(OPT_SKID_INPUT = 1 or OPT_BUFFER_DECODER = 1, 1, 0);

  -- An address channel without the address: ID, LEN, SIZE, BURST, LOCK, CACHE, PROT, QOS
  constant c_axw : integer := IW+8+3+2+1+4+3+4;

  ------------------------------------------------------------------------------
  -- Signals
  ------------------------------------------------------------------------------
  signal reset : std_logic;

  -- Per master: the slave it asks for (one bit per slave, bit NS for no slave)
  signal wrequest   : t_slv_array(0 to NM-1)(NSFULL-1 downto 0);
  signal rrequest   : t_slv_array(0 to NM-1)(NSFULL-1 downto 0);
  -- wrequested(n): the slaves that a master with a number lower than n asks for
  signal wrequested : t_slv_array(0 to NM)(NSFULL-1 downto 0);
  signal rrequested : t_slv_array(0 to NM)(NSFULL-1 downto 0);
  -- Per master: the slave it has been granted
  signal wgrant     : t_slv_array(0 to NM-1)(NS downto 0) := (others => (others => '0'));
  signal rgrant     : t_slv_array(0 to NM-1)(NS downto 0) := (others => (others => '0'));
  -- Per master: it has a grant. Per slave: it is granted to a master.
  signal mwgrant    : std_logic_vector(NM-1 downto 0) := (others => '0');
  signal mrgrant    : std_logic_vector(NM-1 downto 0) := (others => '0');
  signal swgrant    : std_logic_vector(NS-1 downto 0);
  signal srgrant    : std_logic_vector(NS-1 downto 0);

  -- Per master: the count of bursts without a response is at its maximum, or is zero
  signal mwfull  : std_logic_vector(NM-1 downto 0) := (others => '0');
  signal mrfull  : std_logic_vector(NM-1 downto 0) := (others => '0');
  signal mwempty : std_logic_vector(NM-1 downto 0) := (others => '1');
  signal mrempty : std_logic_vector(NM-1 downto 0) := (others => '1');

  -- Per master the index of its slave, per slave the index of its master
  signal mwindex : t_slv_array(0 to NMFULL-1)(LGNS-1 downto 0);
  signal mrindex : t_slv_array(0 to NMFULL-1)(LGNS-1 downto 0);
  signal swindex : t_slv_array(0 to NSFULL-1)(LGNM-1 downto 0);
  signal srindex : t_slv_array(0 to NSFULL-1)(LGNM-1 downto 0);

  signal wdata_expected : std_logic_vector(NM-1 downto 0);

  -- The requests of the masters after the skid buffers and the address decoders
  signal m_awvalid, m_arvalid : std_logic_vector(NMFULL-1 downto 0);
  signal m_wvalid             : std_logic_vector(NMFULL-1 downto 0);
  signal dcd_awvalid          : std_logic_vector(NM-1 downto 0);
  signal dcd_arvalid          : std_logic_vector(NM-1 downto 0);

  signal m_awid    : t_slv_array(0 to NMFULL-1)(IW-1 downto 0);
  signal m_awaddr  : t_slv_array(0 to NMFULL-1)(AW-1 downto 0);
  signal m_awlen   : t_slv_array(0 to NMFULL-1)(7 downto 0);
  signal m_awsize  : t_slv_array(0 to NMFULL-1)(2 downto 0);
  signal m_awburst : t_slv_array(0 to NMFULL-1)(1 downto 0);
  signal m_awlock  : std_logic_vector(NMFULL-1 downto 0);
  signal m_awcache : t_slv_array(0 to NMFULL-1)(3 downto 0);
  signal m_awprot  : t_slv_array(0 to NMFULL-1)(2 downto 0);
  signal m_awqos   : t_slv_array(0 to NMFULL-1)(3 downto 0);

  signal m_wdata : t_slv_array(0 to NMFULL-1)(DW-1 downto 0);
  signal m_wstrb : t_slv_array(0 to NMFULL-1)(DW/8-1 downto 0);
  signal m_wlast : std_logic_vector(NMFULL-1 downto 0);

  signal m_arid    : t_slv_array(0 to NMFULL-1)(IW-1 downto 0);
  signal m_araddr  : t_slv_array(0 to NMFULL-1)(AW-1 downto 0);
  signal m_arlen   : t_slv_array(0 to NMFULL-1)(7 downto 0);
  signal m_arsize  : t_slv_array(0 to NMFULL-1)(2 downto 0);
  signal m_arburst : t_slv_array(0 to NMFULL-1)(1 downto 0);
  signal m_arlock  : std_logic_vector(NMFULL-1 downto 0);
  signal m_arcache : t_slv_array(0 to NMFULL-1)(3 downto 0);
  signal m_arprot  : t_slv_array(0 to NMFULL-1)(2 downto 0);
  signal m_arqos   : t_slv_array(0 to NMFULL-1)(3 downto 0);

  -- The answer to a write to no slave
  signal berr_valid : std_logic_vector(NM-1 downto 0) := (others => '0');
  signal berr_id    : t_slv_array(0 to NM-1)(IW-1 downto 0);
  -- The answer to a read from no slave
  signal rerr_none : std_logic_vector(NM-1 downto 0) := (others => '1');
  signal rerr_last : std_logic_vector(NM-1 downto 0) := (others => '0');
  signal rerr_id   : t_slv_array(0 to NM-1)(IW-1 downto 0) := (others => (others => '0'));

  signal skd_awvalid, skd_awstall : std_logic_vector(NM-1 downto 0);
  signal skd_arvalid, skd_arstall : std_logic_vector(NM-1 downto 0);

  -- The responses of the slaves, with entries for the slave indexes from NS up
  signal slv_bvalid : std_logic_vector(NSFULL-1 downto 0);
  signal slv_bresp  : t_slv_array(0 to NSFULL-1)(1 downto 0);
  signal slv_bid    : t_slv_array(0 to NSFULL-1)(IW-1 downto 0);
  signal slv_rvalid : std_logic_vector(NSFULL-1 downto 0);
  signal slv_rid    : t_slv_array(0 to NSFULL-1)(IW-1 downto 0);
  signal slv_rdata  : t_slv_array(0 to NSFULL-1)(DW-1 downto 0);
  signal slv_rlast  : std_logic_vector(NSFULL-1 downto 0);
  signal slv_rresp  : t_slv_array(0 to NSFULL-1)(1 downto 0);

  -- Per master: its request can be passed on to its slave in this cycle
  signal slave_awaccepts : std_logic_vector(NM-1 downto 0);
  signal slave_waccepts  : std_logic_vector(NM-1 downto 0);
  signal slave_raccepts  : std_logic_vector(NM-1 downto 0);

  -- The responses on their way into the skid buffers to the masters
  signal bskd_valid : std_logic_vector(NM-1 downto 0);
  signal rskd_valid : std_logic_vector(NM-1 downto 0);
  signal rskd_rlast : std_logic_vector(NM-1 downto 0);
  signal bskd_ready : std_logic_vector(NM-1 downto 0);
  signal rskd_ready : std_logic_vector(NM-1 downto 0);

  signal write_qos_lockout : std_logic_vector(NMFULL-1 downto 0);
  signal read_qos_lockout  : std_logic_vector(NMFULL-1 downto 0);

  -- Per slave: the channel can take a new word (it is not valid, or it is ready)
  signal slave_awready : std_logic_vector(NSFULL-1 downto 0);
  signal slave_wready  : std_logic_vector(NSFULL-1 downto 0);
  signal slave_arready : std_logic_vector(NSFULL-1 downto 0);

  -- The valid outputs to the slaves, which are also used inside
  signal axi_awvalid : std_logic_vector(NS-1 downto 0) := (others => '0');
  signal axi_wvalid  : std_logic_vector(NS-1 downto 0) := (others => '0');
  signal axi_arvalid : std_logic_vector(NS-1 downto 0) := (others => '0');

begin

  assert NM >= 1
    report "axixbar_1_0: at least one master must be defined" severity failure;
  assert NS >= 1
    report "axixbar_1_0: at least one slave must be defined" severity failure;
  assert LGMAXBURST >= 2
    report "axixbar_1_0: LGMAXBURST below 2 is not supported" severity failure;
  assert OPT_LINGER >= 0
    report "axixbar_1_0: OPT_LINGER must not be negative" severity failure;
  assert DW >= 8 and DW mod 8 = 0
    report "axixbar_1_0: C_AXI_DATA_WIDTH must be a multiple of 8" severity failure;
  assert SLAVE_ADDR'length = NS*AW and SLAVE_MASK'length = NS*AW
    report "axixbar_1_0: SLAVE_ADDR and SLAVE_MASK must have NS*C_AXI_ADDR_WIDTH bits" severity failure;
  assert IW >= 1 and AW >= 1
    report "axixbar_1_0: C_AXI_ID_WIDTH and C_AXI_ADDR_WIDTH must be at least 1" severity failure;

  reset <= not S_AXI_ARESETN;

  M_AXI_AWVALID <= axi_awvalid;
  M_AXI_WVALID  <= axi_wvalid;
  M_AXI_ARVALID <= axi_arvalid;

  ------------------------------------------------------------------------------
  -- The responses of the slaves, as tables that a slave index can look into
  ------------------------------------------------------------------------------
  slave_response_proc : process(all)
  begin
    slv_bvalid <= (others => '0');
    slv_rvalid <= (others => '0');
    slv_bvalid(NS-1 downto 0) <= M_AXI_BVALID;
    slv_rvalid(NS-1 downto 0) <= M_AXI_RVALID;

    for i_m in 0 to NS-1 loop
      slv_bid(i_m)   <= M_AXI_BID(i_m*IW+IW-1 downto i_m*IW);
      slv_bresp(i_m) <= M_AXI_BRESP(i_m*2+1 downto i_m*2);

      slv_rid(i_m)   <= M_AXI_RID(i_m*IW+IW-1 downto i_m*IW);
      slv_rdata(i_m) <= M_AXI_RDATA(i_m*DW+DW-1 downto i_m*DW);
      slv_rresp(i_m) <= M_AXI_RRESP(i_m*2+1 downto i_m*2);
      slv_rlast(i_m) <= M_AXI_RLAST(i_m);
    end loop;
    for i_m in NS to NSFULL-1 loop
      slv_bresp(i_m) <= INTERCONNECT_ERROR;
      slv_bid(i_m)   <= (others => '0');

      slv_rid(i_m)   <= (others => '0');
      slv_rdata(i_m) <= (others => '0');
      slv_rresp(i_m) <= INTERCONNECT_ERROR;
      slv_rlast(i_m) <= '1';
    end loop;
  end process slave_response_proc;

  -- A slave channel can take a new word when it holds none, or its word is being taken.
  -- The entries from NS up are always ready.
  slave_ready_proc : process(all)
  begin
    slave_awready <= (others => '1');
    slave_wready  <= (others => '1');
    slave_arready <= (others => '1');

    slave_awready(NS-1 downto 0) <= (not axi_awvalid) or M_AXI_AWREADY;
    slave_wready(NS-1 downto 0)  <= (not axi_wvalid) or M_AXI_WREADY;
    slave_arready(NS-1 downto 0) <= (not axi_arvalid) or M_AXI_ARREADY;
  end process slave_ready_proc;

  ------------------------------------------------------------------------------
  -- The incoming AW, W and AR channels: skid buffers and address decoders
  ------------------------------------------------------------------------------
  w1_decode_write_request : for N in 0 to NM-1 generate
    signal wdecode     : std_logic_vector(NS downto 0);
    signal awskid_in   : std_logic_vector(IW+AW+25-1 downto 0);
    signal awskid_out  : std_logic_vector(IW+AW+25-1 downto 0);
    signal awskid_rdy  : std_logic;
    signal skd_awaddr  : std_logic_vector(AW-1 downto 0);
    signal skd_awdata  : std_logic_vector(c_axw-1 downto 0);
    signal dcd_awstall : std_logic;
    signal dcd_awdata  : std_logic_vector(c_axw-1 downto 0);
    signal wskid_in    : std_logic_vector(DW+DW/8+1-1 downto 0);
    signal wskid_out   : std_logic_vector(DW+DW/8+1-1 downto 0);
  begin

    -- awskid, the skid buffer for the incoming AW channel
    awskid_in <= S_AXI_AWID(N*IW+IW-1 downto N*IW) & S_AXI_AWADDR(N*AW+AW-1 downto N*AW)
                 & S_AXI_AWLEN(N*8+7 downto N*8) & S_AXI_AWSIZE(N*3+2 downto N*3)
                 & S_AXI_AWBURST(N*2+1 downto N*2) & S_AXI_AWLOCK(N)
                 & S_AXI_AWCACHE(N*4+3 downto N*4) & S_AXI_AWPROT(N*3+2 downto N*3)
                 & S_AXI_AWQOS(N*4+3 downto N*4);
    awskid_rdy <= not skd_awstall(N);

    awskid : entity siriushdl.skidbuffer_1_0
      generic map (
        DW         => IW+AW+25,
        OPT_OUTREG => OPT_SKID_INPUT
      )
      port map (
        i_clk   => S_AXI_ACLK,
        i_reset => reset,
        i_valid => S_AXI_AWVALID(N),
        o_ready => S_AXI_AWREADY(N),
        i_data  => awskid_in,
        o_valid => skd_awvalid(N),
        i_ready => awskid_rdy,
        o_data  => awskid_out
      );

    -- The address, and everything else: ID, LEN, SIZE, BURST, LOCK, CACHE, PROT, QOS
    skd_awaddr <= awskid_out(AW+24 downto 25);
    skd_awdata <= awskid_out(IW+AW+24 downto AW+25) & awskid_out(24 downto 0);

    -- wraddr, finds the slave that the write address belongs to
    dcd_awstall <= (not dcd_awvalid(N)) or (not slave_awaccepts(N));

    wraddr : entity siriushdl.addrdecode_1_0
      generic map (
        AW             => AW,
        DW             => c_axw,
        NS             => NS,
        SLAVE_ADDR     => SLAVE_ADDR,
        SLAVE_MASK     => SLAVE_MASK,
        OPT_REGISTERED => OPT_BUFFER_DECODER
      )
      port map (
        i_clk    => S_AXI_ACLK,
        i_reset  => reset,
        i_valid  => skd_awvalid(N),
        o_stall  => skd_awstall(N),
        i_addr   => skd_awaddr,
        i_data   => skd_awdata,
        o_valid  => dcd_awvalid(N),
        i_stall  => dcd_awstall,
        o_decode => wdecode,
        o_addr   => m_awaddr(N),
        o_data   => dcd_awdata
      );

    m_awid(N)    <= dcd_awdata(IW+24 downto 25);
    m_awlen(N)   <= dcd_awdata(24 downto 17);
    m_awsize(N)  <= dcd_awdata(16 downto 14);
    m_awburst(N) <= dcd_awdata(13 downto 12);
    m_awlock(N)  <= dcd_awdata(11);
    m_awcache(N) <= dcd_awdata(10 downto 7);
    m_awprot(N)  <= dcd_awdata(6 downto 4);
    m_awqos(N)   <= dcd_awdata(3 downto 0);

    -- wskid, the skid buffer for the incoming W channel
    wskid_in <= S_AXI_WDATA(N*DW+DW-1 downto N*DW) & S_AXI_WSTRB(N*(DW/8)+DW/8-1 downto N*(DW/8))
                & S_AXI_WLAST(N);

    wskid : entity siriushdl.skidbuffer_1_0
      generic map (
        DW         => DW+DW/8+1,
        OPT_OUTREG => c_wskid_outreg
      )
      port map (
        i_clk   => S_AXI_ACLK,
        i_reset => reset,
        i_valid => S_AXI_WVALID(N),
        o_ready => S_AXI_WREADY(N),
        i_data  => wskid_in,
        o_valid => m_wvalid(N),
        i_ready => slave_waccepts(N),
        o_data  => wskid_out
      );

    m_wdata(N) <= wskid_out(DW+DW/8 downto DW/8+1);
    m_wstrb(N) <= wskid_out(DW/8 downto 1);
    m_wlast(N) <= wskid_out(0);

    -- slave_awaccepts: the write address of this master can go to its slave now
    slave_awaccepts_proc : process(all)
      variable v : std_logic;
    begin
      v := '1';

      -- Nothing is passed on without a grant
      if mwgrant(N) = '0' then
        v := '0';
      end if;
      if write_qos_lockout(N) = '1' then
        v := '0';
      end if;
      if mwfull(N) = '1' then
        v := '0';
      end if;
      -- The request has to be for the slave that the grant is for
      if f_bit(wrequest(N), mwindex(N)) = '0' then
        v := '0';
      end if;
      if wgrant(N)(NS) = '0' then
        if f_bit(slave_awready, mwindex(N)) = '0' then
          v := '0';
        end if;
      elsif wdata_expected(N) = '1' or (berr_valid(N) = '1' and bskd_ready(N) = '0') then
        -- A write to no slave cannot start while data of the one before is still to come,
        -- or while its response is stalled: berr_id holds one ID only, and the one before
        -- would be answered with the ID of this one. (The Verilog does not wait for the data.)
        v := '0';
      end if;

      slave_awaccepts(N) <= v;
    end process slave_awaccepts_proc;

    -- slave_waccepts: the write data of this master can go to its slave now
    slave_waccepts_proc : process(all)
      variable v : std_logic;
    begin
      v := '1';
      if mwgrant(N) = '0' then
        v := '0';
      end if;
      if wdata_expected(N) = '0' and ((not OPT_AWW) or slave_awaccepts(N) = '0') then
        v := '0';
      end if;
      if wgrant(N)(NS) = '0' then
        if f_bit(slave_wready, mwindex(N)) = '0' then
          v := '0';
        end if;
      elsif berr_valid(N) = '1' and bskd_ready(N) = '0' then
        v := '0';
      end if;

      slave_waccepts(N) <= v;
    end process slave_waccepts_proc;

    -- A master that has reached its maximum of bursts requests nothing
    wrequest_proc : process(all)
    begin
      m_awvalid(N) <= dcd_awvalid(N) and not mwfull(N);
      wrequest(N)  <= (others => '0');
      if mwfull(N) = '0' then
        wrequest(N)(NS downto 0) <= wdecode;
      end if;
    end process wrequest_proc;

    -- write_qos_lockout
    write_no_qos : if OPT_QOS = 0 or NM = 1 generate
      write_qos_lockout(N) <= '0';
    end generate write_no_qos;

    write_qos : if not (OPT_QOS = 0 or NM = 1) generate
      signal r_write_qos_lockout : std_logic := '0';
    begin
      -- Lock this master out while another master requests the same slave with a higher QOS
      write_qos_proc : process(S_AXI_ACLK)
      begin
        if rising_edge(S_AXI_ACLK) then
          if S_AXI_ARESETN = '0' then
            r_write_qos_lockout <= '0';
          else
            r_write_qos_lockout <= '0';

            for i_n in 0 to NM-1 loop
              if i_n /= N then
                if m_awvalid(N) = '1'
                   and f_or(wrequest(i_n)(NS-1 downto 0) and wdecode(NS-1 downto 0)) = '1'
                   and unsigned(m_awqos(N)) < unsigned(m_awqos(i_n)) then
                  r_write_qos_lockout <= '1';
                end if;
              end if;
            end loop;
          end if;
        end if;
      end process write_qos_proc;

      write_qos_lockout(N) <= r_write_qos_lockout;
    end generate write_qos;

  end generate w1_decode_write_request;

  -- The table entries from NM up are never used by an index
  unused_wskid_buffers : for N in NM to NMFULL-1 generate
    m_awid(N)    <= (others => '0');
    m_awaddr(N)  <= (others => '0');
    m_awlen(N)   <= (others => '0');
    m_awsize(N)  <= (others => '0');
    m_awburst(N) <= (others => '0');
    m_awlock(N)  <= '0';
    m_awcache(N) <= (others => '0');
    m_awprot(N)  <= (others => '0');
    m_awqos(N)   <= (others => '0');

    m_awvalid(N) <= '0';

    m_wvalid(N) <= '0';

    m_wdata(N) <= (others => '0');
    m_wstrb(N) <= (others => '0');
    m_wlast(N) <= '0';

    write_qos_lockout(N) <= '0';
  end generate unused_wskid_buffers;

  -- Read skid buffers and address decoding, slave_raccepts logic
  r1_decode_read_request : for N in 0 to NM-1 generate
    signal rdecode     : std_logic_vector(NS downto 0);
    signal arskid_in   : std_logic_vector(IW+AW+25-1 downto 0);
    signal arskid_out  : std_logic_vector(IW+AW+25-1 downto 0);
    signal arskid_rdy  : std_logic;
    signal skd_araddr  : std_logic_vector(AW-1 downto 0);
    signal skd_ardata  : std_logic_vector(c_axw-1 downto 0);
    signal dcd_arstall : std_logic;
    signal dcd_ardata  : std_logic_vector(c_axw-1 downto 0);
  begin

    -- arskid, the skid buffer for the incoming AR channel
    arskid_in <= S_AXI_ARID(N*IW+IW-1 downto N*IW) & S_AXI_ARADDR(N*AW+AW-1 downto N*AW)
                 & S_AXI_ARLEN(N*8+7 downto N*8) & S_AXI_ARSIZE(N*3+2 downto N*3)
                 & S_AXI_ARBURST(N*2+1 downto N*2) & S_AXI_ARLOCK(N)
                 & S_AXI_ARCACHE(N*4+3 downto N*4) & S_AXI_ARPROT(N*3+2 downto N*3)
                 & S_AXI_ARQOS(N*4+3 downto N*4);
    arskid_rdy <= not skd_arstall(N);

    arskid : entity siriushdl.skidbuffer_1_0
      generic map (
        DW         => IW+AW+25,
        OPT_OUTREG => OPT_SKID_INPUT
      )
      port map (
        i_clk   => S_AXI_ACLK,
        i_reset => reset,
        i_valid => S_AXI_ARVALID(N),
        o_ready => S_AXI_ARREADY(N),
        i_data  => arskid_in,
        o_valid => skd_arvalid(N),
        i_ready => arskid_rdy,
        o_data  => arskid_out
      );

    skd_araddr <= arskid_out(AW+24 downto 25);
    skd_ardata <= arskid_out(IW+AW+24 downto AW+25) & arskid_out(24 downto 0);

    -- rdaddr, finds the slave that the read address belongs to
    dcd_arstall <= (not m_arvalid(N)) or (not slave_raccepts(N));

    rdaddr : entity siriushdl.addrdecode_1_0
      generic map (
        AW             => AW,
        DW             => c_axw,
        NS             => NS,
        SLAVE_ADDR     => SLAVE_ADDR,
        SLAVE_MASK     => SLAVE_MASK,
        OPT_REGISTERED => OPT_BUFFER_DECODER
      )
      port map (
        i_clk    => S_AXI_ACLK,
        i_reset  => reset,
        i_valid  => skd_arvalid(N),
        o_stall  => skd_arstall(N),
        i_addr   => skd_araddr,
        i_data   => skd_ardata,
        o_valid  => dcd_arvalid(N),
        i_stall  => dcd_arstall,
        o_decode => rdecode,
        o_addr   => m_araddr(N),
        o_data   => dcd_ardata
      );

    m_arid(N)    <= dcd_ardata(IW+24 downto 25);
    m_arlen(N)   <= dcd_ardata(24 downto 17);
    m_arsize(N)  <= dcd_ardata(16 downto 14);
    m_arburst(N) <= dcd_ardata(13 downto 12);
    m_arlock(N)  <= dcd_ardata(11);
    m_arcache(N) <= dcd_ardata(10 downto 7);
    m_arprot(N)  <= dcd_ardata(6 downto 4);
    m_arqos(N)   <= dcd_ardata(3 downto 0);

    -- A master that has reached its maximum of bursts requests nothing
    rrequest_proc : process(all)
    begin
      m_arvalid(N) <= dcd_arvalid(N) and not mrfull(N);
      rrequest(N)  <= (others => '0');
      if mrfull(N) = '0' then
        rrequest(N)(NS downto 0) <= rdecode;
      end if;
    end process rrequest_proc;

    -- slave_raccepts: the read address of this master can go to its slave now
    slave_raccepts_proc : process(all)
      variable v : std_logic;
    begin
      v := '1';
      if mrgrant(N) = '0' then
        v := '0';
      end if;
      if read_qos_lockout(N) = '1' then
        v := '0';
      end if;
      if mrfull(N) = '1' then
        v := '0';
      end if;
      -- The request has to be for the slave that the grant is for
      if f_bit(rrequest(N), mrindex(N)) = '0' then
        v := '0';
      end if;
      if rgrant(N)(NS) = '0' then
        if f_bit(slave_arready, mrindex(N)) = '0' then
          v := '0';
        end if;
      elsif mrempty(N) = '0' or rerr_none(N) = '0' or rskd_valid(N) = '1' then
        v := '0';
      end if;

      slave_raccepts(N) <= v;
    end process slave_raccepts_proc;

    -- The Verilog computes a read lockout from ARQOS in a register but does not use it:
    -- the read lockout is always zero, with or without OPT_QOS.
    read_qos_lockout(N) <= '0';

  end generate r1_decode_read_request;

  unused_rskid_buffers : for N in NM to NMFULL-1 generate
    m_arvalid(N) <= '0';
    m_arid(N)    <= (others => '0');
    m_araddr(N)  <= (others => '0');
    m_arlen(N)   <= (others => '0');
    m_arsize(N)  <= (others => '0');
    m_arburst(N) <= (others => '0');
    m_arlock(N)  <= '0';
    m_arcache(N) <= (others => '0');
    m_arprot(N)  <= (others => '0');
    m_arqos(N)   <= (others => '0');

    read_qos_lockout(N) <= '0';
  end generate unused_rskid_buffers;

  ------------------------------------------------------------------------------
  -- Arbitration
  ------------------------------------------------------------------------------
  -- wrequested(n)(m): a master with a number lower than n has a claim on slave m, so
  -- master n cannot get it. A master has a claim when it requests the slave and either
  -- holds its grant or is free to take a new grant.
  w2_deconflict_write_requests : process(all)
    variable v : t_slv_array(0 to NM)(NSFULL-1 downto 0);
  begin
    for i_n in 0 to NM loop
      v(i_n) := (others => '0');
    end loop;

    for i_m in 0 to NS-1 loop
      v(0)(i_m) := '0';
      for i_n in 1 to NM-1 loop
        if wrequest(i_n-1)(i_m) = '1' and wgrant(i_n-1)(i_m) = '1' then
          v(i_n)(i_m) := '1';
        end if;
        if wrequest(i_n-1)(i_m) = '1' and (mwgrant(i_n-1) = '0' or mwempty(i_n-1) = '1') then
          v(i_n)(i_m) := '1';
        end if;
        if v(i_n-1)(i_m) = '1' then
          v(i_n)(i_m) := '1';
        end if;
      end loop;
      v(NM)(i_m) := wrequest(NM-1)(i_m) or v(NM-1)(i_m);
    end loop;

    wrequested <= v;
  end process w2_deconflict_write_requests;

  r2_deconflict_read_requests : process(all)
    variable v : t_slv_array(0 to NM)(NSFULL-1 downto 0);
  begin
    for i_n in 0 to NM loop
      v(i_n) := (others => '0');
    end loop;

    for i_m in 0 to NS-1 loop
      v(0)(i_m) := '0';
      for i_n in 1 to NM-1 loop
        if rrequest(i_n-1)(i_m) = '1' and rgrant(i_n-1)(i_m) = '1' then
          v(i_n)(i_m) := '1';
        end if;
        if rrequest(i_n-1)(i_m) = '1' and (mrgrant(i_n-1) = '0' or mrempty(i_n-1) = '1') then
          v(i_n)(i_m) := '1';
        end if;
        if v(i_n-1)(i_m) = '1' then
          v(i_n)(i_m) := '1';
        end if;
      end loop;
      v(NM)(i_m) := rrequest(NM-1)(i_m) or v(NM-1)(i_m);
    end loop;

    rrequested <= v;
  end process r2_deconflict_read_requests;

  -- Per master, the write grant:
  --   1. while it has to stay on its slave, nothing changes
  --   2. otherwise, when the slave it asks for is available, it gets that slave
  --   3. otherwise, when it has to leave its slave, it loses its grant
  w3_arbitrate_write_requests : for N in 0 to NM-1 generate
    signal stay_on_channel                : std_logic;
    signal requested_channel_is_available : std_logic;
    signal leave_channel                  : std_logic;
    signal requested_index                : std_logic_vector(LGNS-1 downto 0);
    signal linger                         : std_logic;
    signal r_mwindex                      : std_logic_vector(LGNS-1 downto 0) := (others => '0');
  begin

    -- stay_on_channel: more requests for the same slave, or responses still to come
    stay_on_channel_proc : process(all)
      variable v : std_logic;
    begin
      v := f_or(wrequest(N)(NS downto 0) and wgrant(N));
      if write_qos_lockout(N) = '1' then
        v := '0';
      end if;

      -- The grant cannot change before the last response has come back
      if mwgrant(N) = '1' and mwempty(N) = '0' then
        v := '1';
      end if;

      -- nor while the response to a write to no slave is waiting
      if berr_valid(N) = '1' then
        v := '1';
      end if;

      stay_on_channel <= v;
    end process stay_on_channel_proc;

    -- requested_channel_is_available: we ask for it, no master holds it, and no master
    -- with a lower number has a claim on it
    requested_channel_is_available_proc : process(all)
      variable v : std_logic;
    begin
      v := f_or(wrequest(N)(NS-1 downto 0) and (not swgrant) and (not wrequested(N)(NS-1 downto 0)));

      -- The slave that answers requests to no slave is always available
      if wrequest(N)(NS) = '1' then
        v := '1';
      end if;

      -- A single master gets any slave it asks for
      if NM < 2 then
        v := m_awvalid(N);
      end if;

      requested_channel_is_available <= v;
    end process requested_channel_is_available_proc;

    -- linger: the grant is kept for OPT_LINGER clocks after the slave became idle, so that
    -- the next request to the same slave does not have to wait for a new grant
    no_linger : if OPT_LINGER = 0 generate
      linger <= '0';
    end generate no_linger;

    write_linger : if OPT_LINGER /= 0 generate
      signal linger_counter : unsigned(LGLINGER-1 downto 0) := (others => '0');
      signal r_linger       : std_logic := '0';
    begin
      linger_proc : process(S_AXI_ACLK)
      begin
        if rising_edge(S_AXI_ACLK) then
          if S_AXI_ARESETN = '0' or wgrant(N)(NS) = '1' then
            r_linger       <= '0';
            linger_counter <= (others => '0');
          elsif mwempty(N) = '0' or bskd_valid(N) = '1' then
            -- In use: the counter is set to its start value
            linger_counter <= to_unsigned(OPT_LINGER, LGLINGER);
            r_linger       <= '1';
          elsif linger_counter > 0 then
            -- Idle: count down to zero
            r_linger       <= f_sl(linger_counter > 1);
            linger_counter <= linger_counter - 1;
          else
            r_linger <= '0';
          end if;
        end if;
      end process linger_proc;

      linger <= r_linger;
    end generate write_linger;

    -- leave_channel: nothing to send and either the linger time is over or another master
    -- asks for our slave; or we ask for another slave; or we are locked out by QOS
    leave_channel_proc : process(all)
      variable v : std_logic;
    begin
      v := '0';
      if m_awvalid(N) = '0' and (linger = '0' or f_bit(wrequested(NM), mwindex(N)) = '1') then
        v := '1';
      end if;
      if m_awvalid(N) = '1' and f_bit(wrequest(N), mwindex(N)) = '0' then
        v := '1';
      end if;
      if write_qos_lockout(N) = '1' then
        v := '1';
      end if;

      leave_channel <= v;
    end process leave_channel_proc;

    -- The write grant
    wgrant_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if S_AXI_ARESETN = '0' then
          wgrant(N)  <= (others => '0');
          mwgrant(N) <= '0';
        elsif stay_on_channel = '0' then
          if requested_channel_is_available = '1' then
            -- Switch to a new slave
            mwgrant(N) <= '1';
            wgrant(N)  <= wrequest(N)(NS downto 0);
          elsif leave_channel = '1' then
            -- Give the grant up
            mwgrant(N) <= '0';
            wgrant(N)  <= (others => '0');
          end if;
        end if;
      end if;
    end process wgrant_proc;

    -- mwindex: the index of the granted slave
    requested_index_proc : process(all)
      variable v : unsigned(LGNS-1 downto 0);
    begin
      v := (others => '0');
      for i_m in 0 to NS loop
        if wrequest(N)(i_m) = '1' then
          v := v or to_unsigned(i_m, LGNS);
        end if;
      end loop;
      requested_index <= std_logic_vector(v);
    end process requested_index_proc;

    r_mwindex_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if stay_on_channel = '0' and requested_channel_is_available = '1' then
          r_mwindex <= requested_index;
        end if;
      end if;
    end process r_mwindex_proc;

    mwindex(N) <= r_mwindex;

  end generate w3_arbitrate_write_requests;

  empty_write_request : for N in NM to NMFULL-1 generate
    mwindex(N) <= (others => '0');
  end generate empty_write_request;

  -- Per master, the read grant: the same rules as for the write grant
  r3_arbitrate_read_requests : for N in 0 to NM-1 generate
    signal stay_on_channel                : std_logic;
    signal requested_channel_is_available : std_logic;
    signal leave_channel                  : std_logic;
    signal requested_index                : std_logic_vector(LGNS-1 downto 0);
    signal linger                         : std_logic;
    signal r_mrindex                      : std_logic_vector(LGNS-1 downto 0) := (others => '0');
  begin

    stay_on_channel_proc : process(all)
      variable v : std_logic;
    begin
      v := f_or(rrequest(N)(NS downto 0) and rgrant(N));
      if read_qos_lockout(N) = '1' then
        v := '0';
      end if;

      -- The grant cannot change before the last response has come back
      if mrgrant(N) = '1' and mrempty(N) = '0' then
        v := '1';
      end if;

      -- nor while the response to a read from no slave is being sent
      if rgrant(N)(NS) = '1' and (rerr_none(N) = '0' or rskd_valid(N) = '1') then
        v := '1';
      end if;

      stay_on_channel <= v;
    end process stay_on_channel_proc;

    requested_channel_is_available_proc : process(all)
      variable v : std_logic;
    begin
      v := f_or(rrequest(N)(NS-1 downto 0) and (not srgrant) and (not rrequested(N)(NS-1 downto 0)));

      -- The slave that answers requests to no slave is always available
      if rrequest(N)(NS) = '1' then
        v := '1';
      end if;

      -- A single master gets any slave it asks for
      if NM < 2 then
        v := m_arvalid(N);
      end if;

      requested_channel_is_available <= v;
    end process requested_channel_is_available_proc;

    no_linger : if OPT_LINGER = 0 generate
      linger <= '0';
    end generate no_linger;

    read_linger : if OPT_LINGER /= 0 generate
      signal r_linger       : std_logic := '0';
      signal linger_counter : unsigned(LGLINGER-1 downto 0) := (others => '0');
    begin
      linger_proc : process(S_AXI_ACLK)
      begin
        if rising_edge(S_AXI_ACLK) then
          if S_AXI_ARESETN = '0' or rgrant(N)(NS) = '1' then
            r_linger       <= '0';
            linger_counter <= (others => '0');
          elsif mrempty(N) = '0' or rskd_valid(N) = '1' then
            linger_counter <= to_unsigned(OPT_LINGER, LGLINGER);
            r_linger       <= '1';
          elsif linger_counter > 0 then
            r_linger       <= f_sl(linger_counter > 1);
            linger_counter <= linger_counter - 1;
          else
            r_linger <= '0';
          end if;
        end if;
      end process linger_proc;

      linger <= r_linger;
    end generate read_linger;

    leave_channel_proc : process(all)
      variable v : std_logic;
    begin
      v := '0';
      if m_arvalid(N) = '0' and (linger = '0' or f_bit(rrequested(NM), mrindex(N)) = '1') then
        v := '1';
      end if;
      if m_arvalid(N) = '1' and f_bit(rrequest(N), mrindex(N)) = '0' then
        v := '1';
      end if;
      if read_qos_lockout(N) = '1' then
        v := '1';
      end if;

      leave_channel <= v;
    end process leave_channel_proc;

    -- The read grant
    rgrant_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if S_AXI_ARESETN = '0' then
          rgrant(N)  <= (others => '0');
          mrgrant(N) <= '0';
        elsif stay_on_channel = '0' then
          if requested_channel_is_available = '1' then
            mrgrant(N) <= '1';
            rgrant(N)  <= rrequest(N)(NS downto 0);
          elsif leave_channel = '1' then
            mrgrant(N) <= '0';
            rgrant(N)  <= (others => '0');
          end if;
        end if;
      end if;
    end process rgrant_proc;

    -- mrindex: the index of the granted slave
    requested_index_proc : process(all)
      variable v : unsigned(LGNS-1 downto 0);
    begin
      v := (others => '0');
      for i_m in 0 to NS loop
        if rrequest(N)(i_m) = '1' then
          v := v or to_unsigned(i_m, LGNS);
        end if;
      end loop;
      requested_index <= std_logic_vector(v);
    end process requested_index_proc;

    r_mrindex_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if stay_on_channel = '0' and requested_channel_is_available = '1' then
          r_mrindex <= requested_index;
        end if;
      end if;
    end process r_mrindex_proc;

    mrindex(N) <= r_mrindex;

  end generate r3_arbitrate_read_requests;

  empty_read_request : for N in NM to NMFULL-1 generate
    mrindex(N) <= (others => '0');
  end generate empty_read_request;

  -- swindex: per slave, the index of the master that has (or is about to get) the write grant
  w4_slave_write_index : for M in 0 to NS-1 generate

    one_master : if NM <= 1 generate
      swindex(M) <= (others => '0');
    end generate one_master;

    multiple_masters : if NM > 1 generate
      signal reqwindex : std_logic_vector(LGNM-1 downto 0);
      signal r_swindex : std_logic_vector(LGNM-1 downto 0);
    begin
      -- The master that wins this slave in this cycle, by the rules of the arbiter
      reqwindex_proc : process(all)
        variable v : unsigned(LGNM-1 downto 0);
      begin
        v := (others => '0');
        for i_n in 0 to NM-1 loop
          if (mwgrant(i_n) = '0' or mwempty(i_n) = '1')
             and (wrequest(i_n)(M) = '1' and wrequested(i_n)(M) = '0') then
            v := v or to_unsigned(i_n, LGNM);
          end if;
        end loop;
        reqwindex <= std_logic_vector(v);
      end process reqwindex_proc;

      r_swindex_proc : process(S_AXI_ACLK)
      begin
        if rising_edge(S_AXI_ACLK) then
          if swgrant(M) = '0' then
            r_swindex <= reqwindex;
          end if;
        end if;
      end process r_swindex_proc;

      swindex(M) <= r_swindex;
    end generate multiple_masters;

  end generate w4_slave_write_index;

  empty_write_index : for M in NS to NSFULL-1 generate
    swindex(M) <= (others => '0');
  end generate empty_write_index;

  -- srindex: per slave, the index of the master that has (or is about to get) the read grant
  r4_slave_read_index : for M in 0 to NS-1 generate

    one_master : if NM <= 1 generate
      srindex(M) <= (others => '0');
    end generate one_master;

    multiple_masters : if NM > 1 generate
      signal reqrindex : std_logic_vector(LGNM-1 downto 0);
      signal r_srindex : std_logic_vector(LGNM-1 downto 0);
    begin
      reqrindex_proc : process(all)
        variable v : unsigned(LGNM-1 downto 0);
      begin
        v := (others => '0');
        for i_n in 0 to NM-1 loop
          if (mrgrant(i_n) = '0' or mrempty(i_n) = '1')
             and (rrequest(i_n)(M) = '1' and rrequested(i_n)(M) = '0') then
            v := v or to_unsigned(i_n, LGNM);
          end if;
        end loop;
        reqrindex <= std_logic_vector(v);
      end process reqrindex_proc;

      r_srindex_proc : process(S_AXI_ACLK)
      begin
        if rising_edge(S_AXI_ACLK) then
          if srgrant(M) = '0' then
            r_srindex <= reqrindex;
          end if;
        end if;
      end process r_srindex_proc;

      srindex(M) <= r_srindex;
    end generate multiple_masters;

  end generate r4_slave_read_index;

  empty_read_index : for M in NS to NSFULL-1 generate
    srindex(M) <= (others => '0');
  end generate empty_read_index;

  -- swgrant and srgrant: the slave is granted to some master
  sgrant : for M in 0 to NS-1 generate

    swgrant_proc : process(all)
      variable v : std_logic;
    begin
      v := '0';
      for i_n in 0 to NM-1 loop
        if wgrant(i_n)(M) = '1' then
          v := '1';
        end if;
      end loop;
      swgrant(M) <= v;
    end process swgrant_proc;

    srgrant_proc : process(all)
      variable v : std_logic;
    begin
      v := '0';
      for i_n in 0 to NM-1 loop
        if rgrant(i_n)(M) = '1' then
          v := '1';
        end if;
      end loop;
      srgrant(M) <= v;
    end process srgrant_proc;

  end generate sgrant;

  ------------------------------------------------------------------------------
  -- The signals to the slaves
  ------------------------------------------------------------------------------
  w5_write_slave_outputs : for M in 0 to NS-1 generate
    signal axi_awid    : std_logic_vector(IW-1 downto 0) := (others => '0');
    signal axi_awaddr  : std_logic_vector(AW-1 downto 0) := (others => '0');
    signal axi_awlen   : std_logic_vector(7 downto 0)    := (others => '0');
    signal axi_awsize  : std_logic_vector(2 downto 0)    := (others => '0');
    signal axi_awburst : std_logic_vector(1 downto 0)    := (others => '0');
    signal axi_awlock  : std_logic                       := '0';
    signal axi_awcache : std_logic_vector(3 downto 0)    := (others => '0');
    signal axi_awprot  : std_logic_vector(2 downto 0)    := (others => '0');
    signal axi_awqos   : std_logic_vector(3 downto 0)    := (others => '0');

    signal axi_wdata : std_logic_vector(DW-1 downto 0)   := (others => '0');
    signal axi_wstrb : std_logic_vector(DW/8-1 downto 0) := (others => '0');
    signal axi_wlast : std_logic                         := '0';

    signal axi_bready : std_logic;

    signal sawstall, swstall : std_logic;
    signal awaccepts         : std_logic;
    signal aw_passes         : std_logic;
    signal w_passes          : std_logic;
  begin

    -- The AW channel of the slave
    awaccepts <= f_bit(slave_awaccepts, swindex(M));
    sawstall  <= axi_awvalid(M) and not M_AXI_AWREADY(M);
    -- A write address, and a write data beat, of the granted master goes to the slave
    aw_passes <= f_bit(m_awvalid, swindex(M)) and awaccepts;
    w_passes  <= f_bit(m_wvalid, swindex(M)) and f_bit(slave_waccepts, swindex(M));

    axi_awvalid_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if S_AXI_ARESETN = '0' or swgrant(M) = '0' then
          axi_awvalid(M) <= '0';
        elsif sawstall = '0' then
          axi_awvalid(M) <= aw_passes;
        end if;
      end if;
    end process axi_awvalid_proc;

    axi_aw_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if OPT_LOWPOWER = 1 and (S_AXI_ARESETN = '0' or swgrant(M) = '0') then
          -- With OPT_LOWPOWER, signals that are not in use are zero
          axi_awid    <= (others => '0');
          axi_awaddr  <= (others => '0');
          axi_awlen   <= (others => '0');
          axi_awsize  <= (others => '0');
          axi_awburst <= (others => '0');
          axi_awlock  <= '0';
          axi_awcache <= (others => '0');
          axi_awprot  <= (others => '0');
          axi_awqos   <= (others => '0');
        elsif sawstall = '0' then
          if OPT_LOWPOWER = 0 or aw_passes = '1' then
            axi_awid    <= f_sel(m_awid, swindex(M));
            axi_awaddr  <= f_sel(m_awaddr, swindex(M));
            axi_awlen   <= f_sel(m_awlen, swindex(M));
            axi_awsize  <= f_sel(m_awsize, swindex(M));
            axi_awburst <= f_sel(m_awburst, swindex(M));
            axi_awlock  <= f_bit(m_awlock, swindex(M));
            axi_awcache <= f_sel(m_awcache, swindex(M));
            axi_awprot  <= f_sel(m_awprot, swindex(M));
            axi_awqos   <= f_sel(m_awqos, swindex(M));
          else
            axi_awid    <= (others => '0');
            axi_awaddr  <= (others => '0');
            axi_awlen   <= (others => '0');
            axi_awsize  <= (others => '0');
            axi_awburst <= (others => '0');
            axi_awlock  <= '0';
            axi_awcache <= (others => '0');
            axi_awprot  <= (others => '0');
            axi_awqos   <= (others => '0');
          end if;
        end if;
      end if;
    end process axi_aw_proc;

    -- The W channel of the slave
    swstall <= axi_wvalid(M) and not M_AXI_WREADY(M);

    axi_wvalid_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if S_AXI_ARESETN = '0' or swgrant(M) = '0' then
          axi_wvalid(M) <= '0';
        elsif swstall = '0' then
          axi_wvalid(M) <= w_passes;
        end if;
      end if;
    end process axi_wvalid_proc;

    axi_w_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if OPT_LOWPOWER = 1 and S_AXI_ARESETN = '0' then
          axi_wdata <= (others => '0');
          axi_wstrb <= (others => '0');
          axi_wlast <= '0';
        elsif OPT_LOWPOWER = 1 and swgrant(M) = '0' then
          axi_wdata <= (others => '0');
          axi_wstrb <= (others => '0');
          axi_wlast <= '0';
        elsif swstall = '0' then
          if OPT_LOWPOWER = 0 or w_passes = '1' then
            axi_wdata <= f_sel(m_wdata, swindex(M));
            axi_wstrb <= f_sel(m_wstrb, swindex(M));
            axi_wlast <= f_bit(m_wlast, swindex(M));
          else
            axi_wdata <= (others => '0');
            axi_wstrb <= (others => '0');
            axi_wlast <= '0';
          end if;
        end if;
      end if;
    end process axi_w_proc;

    -- A slave without a grant has its responses taken (there should be none)
    axi_bready <= '1' when swgrant(M) = '0' else f_bit(bskd_ready, swindex(M));

    M_AXI_AWID(M*IW+IW-1 downto M*IW)    <= axi_awid;
    M_AXI_AWADDR(M*AW+AW-1 downto M*AW)  <= axi_awaddr;
    M_AXI_AWLEN(M*8+7 downto M*8)        <= axi_awlen;
    M_AXI_AWSIZE(M*3+2 downto M*3)       <= axi_awsize;
    M_AXI_AWBURST(M*2+1 downto M*2)      <= axi_awburst;
    M_AXI_AWLOCK(M)                      <= axi_awlock;
    M_AXI_AWCACHE(M*4+3 downto M*4)      <= axi_awcache;
    M_AXI_AWPROT(M*3+2 downto M*3)       <= axi_awprot;
    M_AXI_AWQOS(M*4+3 downto M*4)        <= axi_awqos;

    M_AXI_WDATA(M*DW+DW-1 downto M*DW)                 <= axi_wdata;
    M_AXI_WSTRB(M*(DW/8)+DW/8-1 downto M*(DW/8))       <= axi_wstrb;
    M_AXI_WLAST(M)                                     <= axi_wlast;

    M_AXI_BREADY(M) <= axi_bready;

  end generate w5_write_slave_outputs;

  r5_read_slave_outputs : for M in 0 to NS-1 generate
    signal axi_arid    : std_logic_vector(IW-1 downto 0) := (others => '0');
    signal axi_araddr  : std_logic_vector(AW-1 downto 0) := (others => '0');
    signal axi_arlen   : std_logic_vector(7 downto 0)    := (others => '0');
    signal axi_arsize  : std_logic_vector(2 downto 0)    := (others => '0');
    signal axi_arburst : std_logic_vector(1 downto 0)    := (others => '0');
    signal axi_arlock  : std_logic                       := '0';
    signal axi_arcache : std_logic_vector(3 downto 0)    := (others => '0');
    signal axi_arprot  : std_logic_vector(2 downto 0)    := (others => '0');
    signal axi_arqos   : std_logic_vector(3 downto 0)    := (others => '0');

    signal axi_rready : std_logic;
    signal arstall    : std_logic;
    signal ar_passes  : std_logic;
  begin

    arstall <= axi_arvalid(M) and not M_AXI_ARREADY(M);
    -- A read address of the granted master goes to the slave
    ar_passes <= f_bit(m_arvalid, srindex(M)) and f_bit(slave_raccepts, srindex(M));

    axi_arvalid_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if S_AXI_ARESETN = '0' or srgrant(M) = '0' then
          axi_arvalid(M) <= '0';
        elsif arstall = '0' then
          axi_arvalid(M) <= ar_passes;
        elsif M_AXI_ARREADY(M) = '1' then
          axi_arvalid(M) <= '0';
        end if;
      end if;
    end process axi_arvalid_proc;

    axi_ar_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if OPT_LOWPOWER = 1 and (S_AXI_ARESETN = '0' or srgrant(M) = '0') then
          axi_arid    <= (others => '0');
          axi_araddr  <= (others => '0');
          axi_arlen   <= (others => '0');
          axi_arsize  <= (others => '0');
          axi_arburst <= (others => '0');
          axi_arlock  <= '0';
          axi_arcache <= (others => '0');
          axi_arprot  <= (others => '0');
          axi_arqos   <= (others => '0');
        elsif arstall = '0' then
          if OPT_LOWPOWER = 0 or ar_passes = '1' then
            axi_arid    <= f_sel(m_arid, srindex(M));
            axi_araddr  <= f_sel(m_araddr, srindex(M));
            axi_arlen   <= f_sel(m_arlen, srindex(M));
            axi_arsize  <= f_sel(m_arsize, srindex(M));
            axi_arburst <= f_sel(m_arburst, srindex(M));
            axi_arlock  <= f_bit(m_arlock, srindex(M));
            axi_arcache <= f_sel(m_arcache, srindex(M));
            axi_arprot  <= f_sel(m_arprot, srindex(M));
            axi_arqos   <= f_sel(m_arqos, srindex(M));
          else
            axi_arid    <= (others => '0');
            axi_araddr  <= (others => '0');
            axi_arlen   <= (others => '0');
            axi_arsize  <= (others => '0');
            axi_arburst <= (others => '0');
            axi_arlock  <= '0';
            axi_arcache <= (others => '0');
            axi_arprot  <= (others => '0');
            axi_arqos   <= (others => '0');
          end if;
        end if;
      end if;
    end process axi_ar_proc;

    -- A slave without a grant has its responses taken (there should be none)
    axi_rready <= '1' when srgrant(M) = '0' else f_bit(rskd_ready, srindex(M));

    M_AXI_ARID(M*IW+IW-1 downto M*IW)    <= axi_arid;
    M_AXI_ARADDR(M*AW+AW-1 downto M*AW)  <= axi_araddr;
    M_AXI_ARLEN(M*8+7 downto M*8)        <= axi_arlen;
    M_AXI_ARSIZE(M*3+2 downto M*3)       <= axi_arsize;
    M_AXI_ARBURST(M*2+1 downto M*2)      <= axi_arburst;
    M_AXI_ARLOCK(M)                      <= axi_arlock;
    M_AXI_ARCACHE(M*4+3 downto M*4)      <= axi_arcache;
    M_AXI_ARPROT(M*3+2 downto M*3)       <= axi_arprot;
    M_AXI_ARQOS(M*4+3 downto M*4)        <= axi_arqos;

    M_AXI_RREADY(M) <= axi_rready;

  end generate r5_read_slave_outputs;

  ------------------------------------------------------------------------------
  -- The responses to the masters
  ------------------------------------------------------------------------------
  w6_write_return_channel : for N in 0 to NM-1 generate
    signal i_axi_bresp : std_logic_vector(1 downto 0);
    signal i_axi_bid   : std_logic_vector(IW-1 downto 0);
    signal bskid_in    : std_logic_vector(IW+2-1 downto 0);
    signal bskid_out   : std_logic_vector(IW+2-1 downto 0);
  begin

    -- A write to no slave: the response becomes valid when the last data beat was taken
    berr_valid_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if S_AXI_ARESETN = '0' then
          berr_valid(N) <= '0';
        elsif wgrant(N)(NS) = '1' and m_wvalid(N) = '1' and m_wlast(N) = '1'
              and slave_waccepts(N) = '1' then
          berr_valid(N) <= '1';
        elsif bskd_ready(N) = '1' then
          berr_valid(N) <= '0';
        end if;
      end if;
    end process berr_valid_proc;

    bskd_valid(N) <= '1' when berr_valid(N) = '1' else
                     mwgrant(N) and f_bit(slv_bvalid, mwindex(N));

    berr_id_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if m_awvalid(N) = '1' and slave_awaccepts(N) = '1' then
          berr_id(N) <= m_awid(N);
        end if;
      end if;
    end process berr_id_proc;

    i_axi_bid   <= berr_id(N) when wgrant(N)(NS) = '1' else f_sel(slv_bid, mwindex(N));
    i_axi_bresp <= INTERCONNECT_ERROR when wgrant(N)(NS) = '1' else f_sel(slv_bresp, mwindex(N));

    -- bskid, the skid buffer of the B channel
    bskid_in <= i_axi_bid & i_axi_bresp;

    bskid : entity siriushdl.skidbuffer_1_0
      generic map (
        DW           => IW+2,
        OPT_LOWPOWER => OPT_LOWPOWER,
        OPT_OUTREG   => 1
      )
      port map (
        i_clk   => S_AXI_ACLK,
        i_reset => reset,
        i_valid => bskd_valid(N),
        o_ready => bskd_ready(N),
        i_data  => bskid_in,
        o_valid => S_AXI_BVALID(N),
        i_ready => S_AXI_BREADY(N),
        o_data  => bskid_out
      );

    S_AXI_BID(N*IW+IW-1 downto N*IW) <= bskid_out(IW+1 downto 2);
    S_AXI_BRESP(N*2+1 downto N*2)    <= bskid_out(1 downto 0);

  end generate w6_write_return_channel;

  r6_read_return_channel : for N in 0 to NM-1 generate
    signal i_axi_rdata : std_logic_vector(DW-1 downto 0);
    signal i_axi_rid   : std_logic_vector(IW-1 downto 0);
    signal i_axi_rresp : std_logic_vector(1 downto 0);
    signal rskid_in    : std_logic_vector(IW+DW+1+2-1 downto 0);
    signal rskid_out   : std_logic_vector(IW+DW+1+2-1 downto 0);
  begin

    -- The read response comes from the slave, or from the crossbar for a read from no slave
    rskd_valid(N) <= not rerr_none(N) when rgrant(N)(NS) = '1' else
                     mrgrant(N) and f_bit(slv_rvalid, mrindex(N));

    i_axi_rid     <= rerr_id(N) when rgrant(N)(NS) = '1' else f_sel(slv_rid, mrindex(N));
    i_axi_rdata   <= (others => '0') when rgrant(N)(NS) = '1' else f_sel(slv_rdata, mrindex(N));
    rskd_rlast(N) <= rerr_last(N) when rgrant(N)(NS) = '1' else f_bit(slv_rlast, mrindex(N));
    i_axi_rresp   <= INTERCONNECT_ERROR when rgrant(N)(NS) = '1' else f_sel(slv_rresp, mrindex(N));

    -- rskid, the skid buffer of the R channel
    rskid_in <= i_axi_rid & i_axi_rdata & rskd_rlast(N) & i_axi_rresp;

    rskid : entity siriushdl.skidbuffer_1_0
      generic map (
        DW           => IW+DW+1+2,
        OPT_LOWPOWER => OPT_LOWPOWER,
        OPT_OUTREG   => 1
      )
      port map (
        i_clk   => S_AXI_ACLK,
        i_reset => reset,
        i_valid => rskd_valid(N),
        o_ready => rskd_ready(N),
        i_data  => rskid_in,
        o_valid => S_AXI_RVALID(N),
        i_ready => S_AXI_RREADY(N),
        o_data  => rskid_out
      );

    S_AXI_RID(N*IW+IW-1 downto N*IW)   <= rskid_out(IW+DW+2 downto DW+3);
    S_AXI_RDATA(N*DW+DW-1 downto N*DW) <= rskid_out(DW+2 downto 3);
    S_AXI_RLAST(N)                     <= rskid_out(2);
    S_AXI_RRESP(N*2+1 downto N*2)      <= rskid_out(1 downto 0);

  end generate r6_read_return_channel;

  ------------------------------------------------------------------------------
  -- Counting the bursts that have no response yet
  ------------------------------------------------------------------------------
  w7_count_pending_writes : for N in 0 to NM-1 generate
    signal awpending        : unsigned(LGMAXBURST-1 downto 0) := (others => '0');
    signal wpending         : unsigned(LGMAXBURST-1 downto 0) := (others => '0');
    signal r_wdata_expected : std_logic := '0';
  begin

    -- awpending counts the write addresses passed on that have no B response yet.
    -- mwempty: the count is zero. mwfull: the count is at its maximum.
    awpending_proc : process(S_AXI_ACLK)
      variable sel : std_logic_vector(1 downto 0);
    begin
      if rising_edge(S_AXI_ACLK) then
        if S_AXI_ARESETN = '0' then
          awpending  <= (others => '0');
          mwempty(N) <= '1';
          mwfull(N)  <= '0';
        else
          sel := (m_awvalid(N) and slave_awaccepts(N)) & (bskd_valid(N) and bskd_ready(N));
          case sel is
            when "01" =>
              awpending  <= awpending - 1;
              mwempty(N) <= f_sl(awpending <= 1);
              mwfull(N)  <= '0';
            when "10" =>
              awpending  <= awpending + 1;
              mwempty(N) <= '0';
              mwfull(N)  <= f_and(awpending(LGMAXBURST-1 downto 1));
            when others =>
              null;
          end case;
        end if;
      end if;
    end process awpending_proc;

    -- wpending counts the write addresses passed on whose last data beat has not been
    -- passed on yet. While it is not zero, write data is expected: no write data is taken
    -- before its write address has been routed.
    wpending_proc : process(S_AXI_ACLK)
      variable sel : std_logic_vector(1 downto 0);
    begin
      if rising_edge(S_AXI_ACLK) then
        if S_AXI_ARESETN = '0' then
          r_wdata_expected <= '0';
          wpending         <= (others => '0');
        else
          sel := (m_awvalid(N) and slave_awaccepts(N))
                 & (m_wvalid(N) and slave_waccepts(N) and m_wlast(N));
          case sel is
            when "01" =>
              r_wdata_expected <= f_sl(wpending > 1);
              wpending         <= wpending - 1;
            when "10" =>
              wpending         <= wpending + 1;
              r_wdata_expected <= '1';
            when others =>
              null;
          end case;
        end if;
      end if;
    end process wpending_proc;

    wdata_expected(N) <= r_wdata_expected;

  end generate w7_count_pending_writes;

  r7_count_pending_reads : for N in 0 to NM-1 generate
    signal rpending         : unsigned(LGMAXBURST-1 downto 0) := (others => '0');
    signal rerr_outstanding : unsigned(8 downto 0) := (others => '0');
  begin

    -- rpending counts the read addresses passed on to a slave whose last data beat has
    -- not come back yet. Reads from no slave are not counted.
    -- mrempty: the count is zero. mrfull: the count is at its maximum.
    rpending_proc : process(S_AXI_ACLK)
      variable sel : std_logic_vector(1 downto 0);
    begin
      if rising_edge(S_AXI_ACLK) then
        if S_AXI_ARESETN = '0' then
          rpending   <= (others => '0');
          mrempty(N) <= '1';
          mrfull(N)  <= '0';
        else
          sel := (m_arvalid(N) and slave_raccepts(N) and not rgrant(N)(NS))
                 & (rskd_valid(N) and rskd_ready(N) and rskd_rlast(N) and not rgrant(N)(NS));
          case sel is
            when "01" =>
              rpending   <= rpending - 1;
              mrempty(N) <= f_sl(rpending = 1);
              mrfull(N)  <= '0';
            when "10" =>
              rpending   <= rpending + 1;
              mrfull(N)  <= f_and(rpending(LGMAXBURST-1 downto 1));
              mrempty(N) <= '0';
            when others =>
              null;
          end case;
        end if;
      end if;
    end process rpending_proc;

    -- A read from no slave: rerr_outstanding is the number of beats still to be sent,
    -- rerr_last is set for the last of them, rerr_none when there are none
    rerr_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if S_AXI_ARESETN = '0' then
          rerr_outstanding <= (others => '0');
          rerr_last(N)     <= '0';
          rerr_none(N)     <= '1';
        elsif rerr_none(N) = '0' then
          if rskd_valid(N) = '0' or rskd_ready(N) = '1' then
            rerr_none(N)     <= f_sl(rerr_outstanding = 1);
            rerr_last(N)     <= f_sl(rerr_outstanding = 2);
            rerr_outstanding <= rerr_outstanding - 1;
          end if;
        elsif m_arvalid(N) = '1' and rrequest(N)(NS) = '1' and slave_raccepts(N) = '1' then
          rerr_none(N)     <= '0';
          rerr_last(N)     <= f_sl(unsigned(m_arlen(N)) = 0);
          rerr_outstanding <= resize(unsigned(m_arlen(N)), 9) + 1;
        end if;
      end if;
    end process rerr_proc;

    -- rerr_id is the ID of the read address passed on last, used for a read from no slave
    rerr_id_proc : process(S_AXI_ACLK)
    begin
      if rising_edge(S_AXI_ACLK) then
        if S_AXI_ARESETN = '0' and OPT_LOWPOWER = 1 then
          rerr_id(N) <= (others => '0');
        elsif m_arvalid(N) = '1' and slave_raccepts(N) = '1' then
          if rrequest(N)(NS) = '1' or OPT_LOWPOWER = 0 then
            rerr_id(N) <= m_arid(N);
          else
            rerr_id(N) <= (others => '0');
          end if;
        elsif OPT_LOWPOWER = 1 and rerr_last(N) = '1'
              and (rskd_valid(N) = '0' or rskd_ready(N) = '1') then
          rerr_id(N) <= (others => '0');
        end if;
      end if;
    end process rerr_id_proc;

  end generate r7_count_pending_reads;

end architecture rtl;
