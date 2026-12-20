--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  axixclk_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Carries an AXI4 bus from one clock domain to another
--
-- A VHDL translation of axixclk.v from the WB2AXIP project (Gisselquist Technology, LLC,
-- Apache License 2.0, https://github.com/ZipCPU/wb2axip). It behaves the same as the Verilog
-- on every clock cycle. Generics and ports keep the names of the Verilog; the one-bit
-- parameters are 0 or 1.
--
-- Each of the five AXI channels goes through its own asynchronous FIFO (wb2axip_afifo_1_0).
-- The S_AXI side is the upstream side and brings the reset. M_AXI_ARESETN is an output: it
-- goes low as soon as S_AXI_ARESETN goes low and comes back three M_AXI_ACLK edges after
-- S_AXI_ARESETN is released.
--
--   C_S_AXI_ID_WIDTH    width of the ID signals, 1 or more
--   C_S_AXI_DATA_WIDTH  width of the data, 8 or more
--   C_S_AXI_ADDR_WIDTH  width of the addresses, 1 or more
--   OPT_WRITE_ONLY      1: no read channels. Their outputs are constant, with valid and ready
--                       low, so a read request is never answered.
--   OPT_READ_ONLY       1: no write channels, in the same way
--   XCLOCK_FFS          number of registers in each clock crossing, 2 or more
--   LGFIFO              log2 of the number of entries in each FIFO, 2 or more
--------------------------------------------------------------------------------
-- Copyright (C) 2019-2024 Gisselquist Technology, LLC (original Verilog)
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA. (VHDL translation)
-- Licensed under the Apache License, Version 2.0: http://www.apache.org/licenses/LICENSE-2.0
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;

library siriushdl;

entity axixclk_1_0 is
  generic (
    C_S_AXI_ID_WIDTH   : integer              := 2;
    C_S_AXI_DATA_WIDTH : integer              := 32;
    C_S_AXI_ADDR_WIDTH : integer              := 6;
    OPT_WRITE_ONLY     : natural range 0 to 1 := 0;
    OPT_READ_ONLY      : natural range 0 to 1 := 0;
    XCLOCK_FFS         : integer              := 2;
    LGFIFO             : integer              := 5
  );
  port (
    -- Upstream port
    S_AXI_ACLK    : in  std_logic;
    S_AXI_ARESETN : in  std_logic;
    --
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
    --
    S_AXI_WDATA   : in  std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
    S_AXI_WSTRB   : in  std_logic_vector(C_S_AXI_DATA_WIDTH/8-1 downto 0);
    S_AXI_WLAST   : in  std_logic;
    S_AXI_WVALID  : in  std_logic;
    S_AXI_WREADY  : out std_logic;
    --
    S_AXI_BID     : out std_logic_vector(C_S_AXI_ID_WIDTH-1 downto 0);
    S_AXI_BRESP   : out std_logic_vector(1 downto 0);
    S_AXI_BVALID  : out std_logic;
    S_AXI_BREADY  : in  std_logic;
    --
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
    --
    S_AXI_RID     : out std_logic_vector(C_S_AXI_ID_WIDTH-1 downto 0);
    S_AXI_RDATA   : out std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
    S_AXI_RRESP   : out std_logic_vector(1 downto 0);
    S_AXI_RLAST   : out std_logic;
    S_AXI_RVALID  : out std_logic;
    S_AXI_RREADY  : in  std_logic;

    -- Downstream port
    M_AXI_ACLK    : in  std_logic;
    M_AXI_ARESETN : out std_logic;
    --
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
    --
    M_AXI_WDATA   : out std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
    M_AXI_WSTRB   : out std_logic_vector(C_S_AXI_DATA_WIDTH/8-1 downto 0);
    M_AXI_WLAST   : out std_logic;
    M_AXI_WVALID  : out std_logic;
    M_AXI_WREADY  : in  std_logic;
    --
    M_AXI_BID     : in  std_logic_vector(C_S_AXI_ID_WIDTH-1 downto 0);
    M_AXI_BRESP   : in  std_logic_vector(1 downto 0);
    M_AXI_BVALID  : in  std_logic;
    M_AXI_BREADY  : out std_logic;
    --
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
    --
    M_AXI_RID     : in  std_logic_vector(C_S_AXI_ID_WIDTH-1 downto 0);
    M_AXI_RDATA   : in  std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
    M_AXI_RRESP   : in  std_logic_vector(1 downto 0);
    M_AXI_RLAST   : in  std_logic;
    M_AXI_RVALID  : in  std_logic;
    M_AXI_RREADY  : out std_logic
  );
end entity axixclk_1_0;

architecture rtl of axixclk_1_0 is

  constant IW : integer := C_S_AXI_ID_WIDTH;
  constant DW : integer := C_S_AXI_DATA_WIDTH;
  constant AW : integer := C_S_AXI_ADDR_WIDTH;

  -- Widths of the words that go through the FIFOs
  -- Address channels: id, addr, len(8), size(3), burst(2), lock(1), cache(4), prot(3), qos(4)
  constant c_axw : integer := IW + AW + 8 + 3 + 2 + 1 + 4 + 3 + 4;
  -- Write data: data, strb, last
  constant c_ww  : integer := DW + DW/8 + 1;
  -- Write response: id, resp(2)
  constant c_bw  : integer := IW + 2;
  -- Read data: id, data, last, resp(2)
  constant c_rw  : integer := IW + DW + 3;

  -- The downstream reset: a shift register that fills with ones once the upstream reset is
  -- released
  signal mreset : std_logic_vector(2 downto 0) := "000";

begin

  assert IW >= 1
    report "axixclk_1_0: C_S_AXI_ID_WIDTH = " & integer'image(IW) & " is not supported, it has to be 1 or more"
    severity failure;
  assert DW >= 8
    report "axixclk_1_0: C_S_AXI_DATA_WIDTH = " & integer'image(DW) & " is not supported, it has to be 8 or more"
    severity failure;
  assert AW >= 1
    report "axixclk_1_0: C_S_AXI_ADDR_WIDTH = " & integer'image(AW) & " is not supported, it has to be 1 or more"
    severity failure;

  mreset_proc : process(M_AXI_ACLK, S_AXI_ARESETN)
  begin
    if S_AXI_ARESETN = '0' then
      mreset <= "000";
    elsif rising_edge(M_AXI_ACLK) then
      mreset <= mreset(1 downto 0) & '1';
    end if;
  end process mreset_proc;

  M_AXI_ARESETN <= mreset(2);

  ------------------------------------------------------------------------------
  -- Write channels
  ------------------------------------------------------------------------------
  read_only_gen : if OPT_READ_ONLY = 1 generate

    M_AXI_AWID    <= (others => '0');
    M_AXI_AWADDR  <= (others => '0');
    M_AXI_AWLEN   <= (others => '0');
    M_AXI_AWSIZE  <= (others => '0');
    M_AXI_AWBURST <= (others => '0');
    M_AXI_AWLOCK  <= '0';
    M_AXI_AWCACHE <= (others => '0');
    M_AXI_AWPROT  <= (others => '0');
    M_AXI_AWQOS   <= (others => '0');

    -- A write request is never accepted: do not use the write side of the bus with
    -- OPT_READ_ONLY set, it would hang
    M_AXI_AWVALID <= '0';
    S_AXI_AWREADY <= '0';

    M_AXI_WDATA   <= (others => '0');
    M_AXI_WSTRB   <= (others => '0');
    M_AXI_WLAST   <= '0';

    M_AXI_WVALID  <= '0';
    S_AXI_WREADY  <= '0';

    S_AXI_BID     <= (others => '0');
    S_AXI_BRESP   <= "11";

    M_AXI_BREADY  <= '0';
    S_AXI_BVALID  <= '0';

  end generate read_only_gen;

  write_fifo_gen : if OPT_READ_ONLY = 0 generate
    signal awfull, awempty, wfull, wempty, bfull, bempty : std_logic;
    signal aw_wr, w_wr, b_wr                             : std_logic;
    signal s_aw, m_aw                                    : std_logic_vector(c_axw-1 downto 0);
    signal s_w, m_w                                      : std_logic_vector(c_ww-1 downto 0);
    signal m_b, s_b                                      : std_logic_vector(c_bw-1 downto 0);
  begin

    -- Write address, upstream to downstream
    s_aw <= S_AXI_AWID & S_AXI_AWADDR & S_AXI_AWLEN & S_AXI_AWSIZE & S_AXI_AWBURST
            & S_AXI_AWLOCK & S_AXI_AWCACHE & S_AXI_AWPROT & S_AXI_AWQOS;
    aw_wr <= S_AXI_AWVALID and not awfull;

    awfifo : entity siriushdl.wb2axip_afifo_1_0
      generic map (LGFIFO => LGFIFO, NFF => XCLOCK_FFS, WIDTH => c_axw)
      port map (
        i_wclk => S_AXI_ACLK, i_wr_reset_n => S_AXI_ARESETN, i_wr => aw_wr,
        i_wr_data => s_aw, o_wr_full => awfull,
        i_rclk => M_AXI_ACLK, i_rd_reset_n => mreset(2), i_rd => M_AXI_AWREADY,
        o_rd_data => m_aw, o_rd_empty => awempty);

    M_AXI_AWID    <= m_aw(c_axw-1 downto AW+25);
    M_AXI_AWADDR  <= m_aw(AW+24 downto 25);
    M_AXI_AWLEN   <= m_aw(24 downto 17);
    M_AXI_AWSIZE  <= m_aw(16 downto 14);
    M_AXI_AWBURST <= m_aw(13 downto 12);
    M_AXI_AWLOCK  <= m_aw(11);
    M_AXI_AWCACHE <= m_aw(10 downto 7);
    M_AXI_AWPROT  <= m_aw(6 downto 4);
    M_AXI_AWQOS   <= m_aw(3 downto 0);

    M_AXI_AWVALID <= not awempty;
    S_AXI_AWREADY <= not awfull;

    -- Write data, upstream to downstream
    s_w  <= S_AXI_WDATA & S_AXI_WSTRB & S_AXI_WLAST;
    w_wr <= S_AXI_WVALID and not wfull;

    wfifo : entity siriushdl.wb2axip_afifo_1_0
      generic map (LGFIFO => LGFIFO, NFF => XCLOCK_FFS, WIDTH => c_ww)
      port map (
        i_wclk => S_AXI_ACLK, i_wr_reset_n => S_AXI_ARESETN, i_wr => w_wr,
        i_wr_data => s_w, o_wr_full => wfull,
        i_rclk => M_AXI_ACLK, i_rd_reset_n => mreset(2), i_rd => M_AXI_WREADY,
        o_rd_data => m_w, o_rd_empty => wempty);

    M_AXI_WDATA <= m_w(c_ww-1 downto DW/8+1);
    M_AXI_WSTRB <= m_w(DW/8 downto 1);
    M_AXI_WLAST <= m_w(0);

    M_AXI_WVALID <= not wempty;
    S_AXI_WREADY <= not wfull;

    -- Write response, downstream to upstream
    m_b  <= M_AXI_BID & M_AXI_BRESP;
    b_wr <= M_AXI_BVALID and not bfull;

    bfifo : entity siriushdl.wb2axip_afifo_1_0
      generic map (LGFIFO => LGFIFO, NFF => XCLOCK_FFS, WIDTH => c_bw)
      port map (
        i_wclk => M_AXI_ACLK, i_wr_reset_n => mreset(2), i_wr => b_wr,
        i_wr_data => m_b, o_wr_full => bfull,
        i_rclk => S_AXI_ACLK, i_rd_reset_n => S_AXI_ARESETN, i_rd => S_AXI_BREADY,
        o_rd_data => s_b, o_rd_empty => bempty);

    S_AXI_BID   <= s_b(c_bw-1 downto 2);
    S_AXI_BRESP <= s_b(1 downto 0);

    S_AXI_BVALID <= not bempty;
    M_AXI_BREADY <= not bfull;

  end generate write_fifo_gen;

  ------------------------------------------------------------------------------
  -- Read channels
  ------------------------------------------------------------------------------
  no_reads_gen : if OPT_WRITE_ONLY = 1 generate

    M_AXI_ARID    <= (others => '0');
    M_AXI_ARADDR  <= (others => '0');
    M_AXI_ARLEN   <= (others => '0');
    M_AXI_ARSIZE  <= (others => '0');
    M_AXI_ARBURST <= (others => '0');
    M_AXI_ARLOCK  <= '0';
    M_AXI_ARCACHE <= (others => '0');
    M_AXI_ARPROT  <= (others => '0');
    M_AXI_ARQOS   <= (others => '0');

    -- A read request is never accepted: do not use the read side of the bus with
    -- OPT_WRITE_ONLY set, it would hang
    M_AXI_ARVALID <= '0';
    S_AXI_ARREADY <= '0';

    S_AXI_RID <= (others => '0');
    -- The Verilog assigns the two-bit value 2'b11 to the whole of RDATA: the value 3
    S_AXI_RDATA(DW-1 downto 2) <= (others => '0');
    S_AXI_RDATA(1 downto 0)    <= "11";
    S_AXI_RLAST <= '1';
    S_AXI_RRESP <= "11";

    M_AXI_RREADY <= '0';
    S_AXI_RVALID <= '0';

  end generate no_reads_gen;

  read_fifo_gen : if OPT_WRITE_ONLY = 0 generate
    signal arfull, arempty, rfull, rempty : std_logic;
    signal ar_wr, r_wr                    : std_logic;
    signal s_ar, m_ar                     : std_logic_vector(c_axw-1 downto 0);
    signal m_r, s_r                       : std_logic_vector(c_rw-1 downto 0);
  begin

    -- Read address, upstream to downstream
    s_ar <= S_AXI_ARID & S_AXI_ARADDR & S_AXI_ARLEN & S_AXI_ARSIZE & S_AXI_ARBURST
            & S_AXI_ARLOCK & S_AXI_ARCACHE & S_AXI_ARPROT & S_AXI_ARQOS;
    ar_wr <= S_AXI_ARVALID and not arfull;

    arfifo : entity siriushdl.wb2axip_afifo_1_0
      generic map (LGFIFO => LGFIFO, NFF => XCLOCK_FFS, WIDTH => c_axw)
      port map (
        i_wclk => S_AXI_ACLK, i_wr_reset_n => S_AXI_ARESETN, i_wr => ar_wr,
        i_wr_data => s_ar, o_wr_full => arfull,
        i_rclk => M_AXI_ACLK, i_rd_reset_n => mreset(2), i_rd => M_AXI_ARREADY,
        o_rd_data => m_ar, o_rd_empty => arempty);

    M_AXI_ARID    <= m_ar(c_axw-1 downto AW+25);
    M_AXI_ARADDR  <= m_ar(AW+24 downto 25);
    M_AXI_ARLEN   <= m_ar(24 downto 17);
    M_AXI_ARSIZE  <= m_ar(16 downto 14);
    M_AXI_ARBURST <= m_ar(13 downto 12);
    M_AXI_ARLOCK  <= m_ar(11);
    M_AXI_ARCACHE <= m_ar(10 downto 7);
    M_AXI_ARPROT  <= m_ar(6 downto 4);
    M_AXI_ARQOS   <= m_ar(3 downto 0);

    M_AXI_ARVALID <= not arempty;
    S_AXI_ARREADY <= not arfull;

    -- Read data, downstream to upstream
    m_r  <= M_AXI_RID & M_AXI_RDATA & M_AXI_RLAST & M_AXI_RRESP;
    r_wr <= M_AXI_RVALID and not rfull;

    rfifo : entity siriushdl.wb2axip_afifo_1_0
      generic map (LGFIFO => LGFIFO, NFF => XCLOCK_FFS, WIDTH => c_rw)
      port map (
        i_wclk => M_AXI_ACLK, i_wr_reset_n => mreset(2), i_wr => r_wr,
        i_wr_data => m_r, o_wr_full => rfull,
        i_rclk => S_AXI_ACLK, i_rd_reset_n => S_AXI_ARESETN, i_rd => S_AXI_RREADY,
        o_rd_data => s_r, o_rd_empty => rempty);

    S_AXI_RID   <= s_r(c_rw-1 downto DW+3);
    S_AXI_RDATA <= s_r(DW+2 downto 3);
    S_AXI_RLAST <= s_r(2);
    S_AXI_RRESP <= s_r(1 downto 0);

    S_AXI_RVALID <= not rempty;
    M_AXI_RREADY <= not rfull;

  end generate read_fifo_gen;

end architecture rtl;
