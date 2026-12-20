--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  axi_adapter_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: AXI4 data width adapter
--
-- A VHDL translation of rtl/axi_adapter.v from the verilog-axi project (Alex Forencich,
-- MIT licence, https://github.com/alexforencich/verilog-axi). It behaves the same as the
-- Verilog on every clock cycle. Generics and ports keep the names of the Verilog.
--
-- Connects an AXI4 master with one data width (the s_axi side) to an AXI4 slave with
-- another (the m_axi side). It holds no logic of its own: axi_adapter_wr_1_0 handles the
-- write channels and axi_adapter_rd_1_0 the read channels, and the two work independently.
-- See those two units for what happens to a burst.
--
--   S_STRB_WIDTH, M_STRB_WIDTH   bytes per data word; give them explicitly (the Verilog
--                                default is the data width / 8, here the default is 4)
--   *USER_ENABLE                 0: that user output is zero
--   CONVERT_BURST                1: when the master side is wider, a full-width burst with
--                                bit 1 of its cache field set is re-packed into wider beats
--   CONVERT_NARROW_BURST         1: the same for bursts of any size
--   FORWARD_ID                   0: m_axi_awid and m_axi_arid are zero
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

library siriushdl;

entity axi_adapter_1_0 is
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
end entity axi_adapter_1_0;

architecture rtl of axi_adapter_1_0 is
begin

  axi_adapter_wr_inst : entity siriushdl.axi_adapter_wr_1_0
    generic map (
      ADDR_WIDTH           => ADDR_WIDTH,
      S_DATA_WIDTH         => S_DATA_WIDTH,
      S_STRB_WIDTH         => S_STRB_WIDTH,
      M_DATA_WIDTH         => M_DATA_WIDTH,
      M_STRB_WIDTH         => M_STRB_WIDTH,
      ID_WIDTH             => ID_WIDTH,
      AWUSER_ENABLE        => AWUSER_ENABLE,
      AWUSER_WIDTH         => AWUSER_WIDTH,
      WUSER_ENABLE         => WUSER_ENABLE,
      WUSER_WIDTH          => WUSER_WIDTH,
      BUSER_ENABLE         => BUSER_ENABLE,
      BUSER_WIDTH          => BUSER_WIDTH,
      CONVERT_BURST        => CONVERT_BURST,
      CONVERT_NARROW_BURST => CONVERT_NARROW_BURST,
      FORWARD_ID           => FORWARD_ID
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
      s_axi_awready  => s_axi_awready,
      s_axi_wdata    => s_axi_wdata,
      s_axi_wstrb    => s_axi_wstrb,
      s_axi_wlast    => s_axi_wlast,
      s_axi_wuser    => s_axi_wuser,
      s_axi_wvalid   => s_axi_wvalid,
      s_axi_wready   => s_axi_wready,
      s_axi_bid      => s_axi_bid,
      s_axi_bresp    => s_axi_bresp,
      s_axi_buser    => s_axi_buser,
      s_axi_bvalid   => s_axi_bvalid,
      s_axi_bready   => s_axi_bready,
      m_axi_awid     => m_axi_awid,
      m_axi_awaddr   => m_axi_awaddr,
      m_axi_awlen    => m_axi_awlen,
      m_axi_awsize   => m_axi_awsize,
      m_axi_awburst  => m_axi_awburst,
      m_axi_awlock   => m_axi_awlock,
      m_axi_awcache  => m_axi_awcache,
      m_axi_awprot   => m_axi_awprot,
      m_axi_awqos    => m_axi_awqos,
      m_axi_awregion => m_axi_awregion,
      m_axi_awuser   => m_axi_awuser,
      m_axi_awvalid  => m_axi_awvalid,
      m_axi_awready  => m_axi_awready,
      m_axi_wdata    => m_axi_wdata,
      m_axi_wstrb    => m_axi_wstrb,
      m_axi_wlast    => m_axi_wlast,
      m_axi_wuser    => m_axi_wuser,
      m_axi_wvalid   => m_axi_wvalid,
      m_axi_wready   => m_axi_wready,
      m_axi_bid      => m_axi_bid,
      m_axi_bresp    => m_axi_bresp,
      m_axi_buser    => m_axi_buser,
      m_axi_bvalid   => m_axi_bvalid,
      m_axi_bready   => m_axi_bready
    );

  axi_adapter_rd_inst : entity siriushdl.axi_adapter_rd_1_0
    generic map (
      ADDR_WIDTH           => ADDR_WIDTH,
      S_DATA_WIDTH         => S_DATA_WIDTH,
      S_STRB_WIDTH         => S_STRB_WIDTH,
      M_DATA_WIDTH         => M_DATA_WIDTH,
      M_STRB_WIDTH         => M_STRB_WIDTH,
      ID_WIDTH             => ID_WIDTH,
      ARUSER_ENABLE        => ARUSER_ENABLE,
      ARUSER_WIDTH         => ARUSER_WIDTH,
      RUSER_ENABLE         => RUSER_ENABLE,
      RUSER_WIDTH          => RUSER_WIDTH,
      CONVERT_BURST        => CONVERT_BURST,
      CONVERT_NARROW_BURST => CONVERT_NARROW_BURST,
      FORWARD_ID           => FORWARD_ID
    )
    port map (
      clk            => clk,
      rst            => rst,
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
      s_axi_arready  => s_axi_arready,
      s_axi_rid      => s_axi_rid,
      s_axi_rdata    => s_axi_rdata,
      s_axi_rresp    => s_axi_rresp,
      s_axi_rlast    => s_axi_rlast,
      s_axi_ruser    => s_axi_ruser,
      s_axi_rvalid   => s_axi_rvalid,
      s_axi_rready   => s_axi_rready,
      m_axi_arid     => m_axi_arid,
      m_axi_araddr   => m_axi_araddr,
      m_axi_arlen    => m_axi_arlen,
      m_axi_arsize   => m_axi_arsize,
      m_axi_arburst  => m_axi_arburst,
      m_axi_arlock   => m_axi_arlock,
      m_axi_arcache  => m_axi_arcache,
      m_axi_arprot   => m_axi_arprot,
      m_axi_arqos    => m_axi_arqos,
      m_axi_arregion => m_axi_arregion,
      m_axi_aruser   => m_axi_aruser,
      m_axi_arvalid  => m_axi_arvalid,
      m_axi_arready  => m_axi_arready,
      m_axi_rid      => m_axi_rid,
      m_axi_rdata    => m_axi_rdata,
      m_axi_rresp    => m_axi_rresp,
      m_axi_rlast    => m_axi_rlast,
      m_axi_ruser    => m_axi_ruser,
      m_axi_rvalid   => m_axi_rvalid,
      m_axi_rready   => m_axi_rready
    );

end architecture rtl;
