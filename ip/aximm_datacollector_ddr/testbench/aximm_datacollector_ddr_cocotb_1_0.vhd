--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  aximm_datacollector_ddr_cocotb_1_0
-- Created by: Matthew Schiller
-- Created on: June 25, 2024
-- Description: Wraps the Aximm_datacollector, generates clocks, and provides
-- axi interfaces to allow cocotb testbenches
--------------------------------------------------------------------------------
-- Copyright NRAO 6/25/2024
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.aximm_datacollector_ddr_cheby_1_0_consts_pkg.all;

entity aximm_datacollector_ddr_cocotb_1_0 is
  generic(
      g_iq_split_buffsize           : integer := 1024;
      g_iq_split_max_packet_size    : integer := 8192;
      g_ddr_address_width           : integer := 33
  );
  port(


      --aximml_clk domain
      -- Axi LITE Interface
      i_aximm_reset                 : in    std_logic; -- positive asserted reset!
      aximml_awvalid                : in    std_logic;
      aximml_awready                : out   std_logic;
      aximml_awaddr                 : in    std_logic_vector(31 downto 0);
      aximml_awprot                 : in    std_logic_vector(2 downto 0);
      aximml_wvalid                 : in    std_logic;
      aximml_wready                 : out   std_logic;
      aximml_wdata                  : in    std_logic_vector(31 downto 0);
      aximml_wstrb                  : in    std_logic_vector(3 downto 0);
      aximml_bvalid                 : out   std_logic;
      aximml_bready                 : in    std_logic;
      aximml_bresp                  : out   std_logic_vector(1 downto 0);
      aximml_arvalid                : in    std_logic;
      aximml_arready                : out   std_logic;
      aximml_araddr                 : in    std_logic_vector(31 downto 0);
      aximml_arprot                 : in    std_logic_vector(2 downto 0);
      aximml_rvalid                 : out   std_logic;
      aximml_rready                 : in    std_logic;
      aximml_rdata                  : out   std_logic_vector(31 downto 0);
      aximml_rresp                  : out   std_logic_vector(1 downto 0);



      --dspclk domain
      input_message_tvalid          : in std_logic;
      input_message_tdata           : in std_logic_vector(383 downto 0);
      input_message_tstrb           : in std_logic_vector(47 downto 0);
      input_message_tkeep           : in std_logic_vector(47 downto 0);
      --input_message_tstart          : in std_logic; created internally!
      input_message_tlast           : in std_logic;
      input_message_tid             : in std_logic_vector(3 downto 0);
      input_message_tdest           : in std_logic_vector(3 downto 0);
      input_message_tuser           : in std_logic_vector(7 downto 0);
      input_message_tready          : out std_logic;


      -- Host access port over AXIMM full to ARM processor (on aximml clock!)
      
      aximmf_awready                : out std_logic;
      aximmf_awvalid                : in std_logic;
      aximmf_awaddr                 : in std_logic_vector(31 downto 0);
      aximmf_awid                   : in std_logic_vector(3 downto 0);
      aximmf_awprot                 : in std_logic_vector(2 downto 0);
      aximmf_awlen                  : in std_logic_vector(7 downto 0);
      aximmf_awsize                 : in std_logic_vector(2 downto 0);
      aximmf_awburst                : in std_logic_vector(1 downto 0);
      aximmf_awlock                 : in std_logic;
      aximmf_awcache                : in std_logic_vector(3 downto 0);
      aximmf_awqos                  : in std_logic_vector(3 downto 0);

      aximmf_wready                 : out std_logic;
      aximmf_wvalid                 : in std_logic;
      aximmf_wdata                  : in std_logic_vector(127 downto 0);
      aximmf_wstrb                  : in std_logic_vector(15 downto 0);
      aximmf_wlast                  : in std_logic;

      aximmf_bready                 : in  std_logic;
      aximmf_bvalid                 : out std_logic;
      aximmf_bresp                  : out std_logic_vector(1 downto 0);
      aximmf_bid                    : out std_logic_vector(3 downto 0);

      aximmf_arready                : out std_logic;    
      aximmf_arvalid                : in std_logic;
      aximmf_araddr                 : in std_logic_vector(31 downto 0);
      aximmf_arid                   : in std_logic_vector(3 downto 0);
      aximmf_arlen                  : in std_logic_vector(7 downto 0);
      aximmf_arsize                 : in std_logic_vector(2 downto 0);
      aximmf_arburst                : in std_logic_vector(1 downto 0);
      aximmf_arlock                 : in std_logic;
      aximmf_arcache                : in std_logic_vector(3 downto 0);
      aximmf_arprot                 : in std_logic_vector(2 downto 0);
      aximmf_arqos                  : in std_logic_vector(3 downto 0);

      aximmf_rready                 : in std_logic;
      aximmf_rvalid                 : out std_logic;
      aximmf_rdata                  : out std_logic_vector(127 downto 0);
      aximmf_rid                    : out std_logic_vector(3 downto 0);
      aximmf_rresp                  : out std_logic_vector(1 downto 0);
      aximmf_rlast                  : out std_logic;      


      -- Controller Ports (to/from downstream Workers)
      --DDRA Memery Controller ports
      ddra_awready                  : in std_logic;
      ddra_awvalid                  : out std_logic;
      ddra_awaddr                   : out std_logic_vector(g_ddr_address_width-1 downto 0);
      ddra_awid                     : out std_logic_vector(3 downto 0);
      ddra_awprot                   : out std_logic_vector(2 downto 0);
      ddra_awlen                    : out std_logic_vector(7 downto 0);
      ddra_awsize                   : out std_logic_vector(2 downto 0);
      ddra_awburst                  : out std_logic_vector(1 downto 0);
      ddra_awlock                   : out std_logic;
      ddra_awcache                  : out std_logic_vector(3 downto 0);
      ddra_awqos                    : out std_logic_vector(3 downto 0);

      ddra_wready                   : in std_logic;
      ddra_wvalid                   : out std_logic;
      ddra_wdata                    : out std_logic_vector(511 downto 0);
      ddra_wstrb                    : out std_logic_vector(63 downto 0);
      ddra_wlast                    : out std_logic;

      ddra_bready                   : out  std_logic;
      ddra_bvalid                   : in std_logic;
      ddra_bresp                    : in std_logic_vector(1 downto 0);
      ddra_bid                      : in std_logic_vector(3 downto 0);

      ddra_arready                  : in std_logic;    
      ddra_arvalid                  : out std_logic;
      ddra_araddr                   : out std_logic_vector(g_ddr_address_width-1 downto 0);
      ddra_arid                     : out std_logic_vector(3 downto 0);
      ddra_arlen                    : out std_logic_vector(7 downto 0);
      ddra_arsize                   : out std_logic_vector(2 downto 0);
      ddra_arburst                  : out std_logic_vector(1 downto 0);
      ddra_arlock                   : out std_logic;
      ddra_arcache                  : out std_logic_vector(3 downto 0);
      ddra_arprot                   : out std_logic_vector(2 downto 0);
      ddra_arqos                    : out std_logic_vector(3 downto 0);

      ddra_rready                   : out std_logic;
      ddra_rvalid                   : in std_logic;
      ddra_rdata                    : in std_logic_vector(511 downto 0);
      ddra_rid                      : in std_logic_vector(3 downto 0);
      ddra_rresp                    : in std_logic_vector(1 downto 0);
      ddra_rlast                    : in std_logic;  
  
      -- Controller Ports (to/from downstream Workers)
      --DDRB Memery Controller ports
      ddrb_awready                  : in std_logic;
      ddrb_awvalid                  : out std_logic;
      ddrb_awaddr                   : out std_logic_vector(g_ddr_address_width-1 downto 0);
      ddrb_awid                     : out std_logic_vector(3 downto 0);
      ddrb_awprot                   : out std_logic_vector(2 downto 0);
      ddrb_awlen                    : out std_logic_vector(7 downto 0);
      ddrb_awsize                   : out std_logic_vector(2 downto 0);
      ddrb_awburst                  : out std_logic_vector(1 downto 0);
      ddrb_awlock                   : out std_logic;
      ddrb_awcache                  : out std_logic_vector(3 downto 0);
      ddrb_awqos                    : out std_logic_vector(3 downto 0);

      ddrb_wready                   : in std_logic;
      ddrb_wvalid                   : out std_logic;
      ddrb_wdata                    : out std_logic_vector(511 downto 0);
      ddrb_wstrb                    : out std_logic_vector(63 downto 0);
      ddrb_wlast                    : out std_logic;

      ddrb_bready                   : out  std_logic;
      ddrb_bvalid                   : in std_logic;
      ddrb_bresp                    : in std_logic_vector(1 downto 0);
      ddrb_bid                      : in std_logic_vector(3 downto 0);

      ddrb_arready                  : in std_logic;    
      ddrb_arvalid                  : out std_logic;
      ddrb_araddr                   : out std_logic_vector(g_ddr_address_width-1 downto 0);
      ddrb_arid                     : out std_logic_vector(3 downto 0);
      ddrb_arlen                    : out std_logic_vector(7 downto 0);
      ddrb_arsize                   : out std_logic_vector(2 downto 0);
      ddrb_arburst                  : out std_logic_vector(1 downto 0);
      ddrb_arlock                   : out std_logic;
      ddrb_arcache                  : out std_logic_vector(3 downto 0);
      ddrb_arprot                   : out std_logic_vector(2 downto 0);
      ddrb_arqos                    : out std_logic_vector(3 downto 0);

      ddrb_rready                   : out std_logic;
      ddrb_rvalid                   : in std_logic;
      ddrb_rdata                    : in std_logic_vector(511 downto 0);
      ddrb_rid                      : in std_logic_vector(3 downto 0);
      ddrb_rresp                    : in std_logic_vector(1 downto 0);
      ddrb_rlast                    : in std_logic

  );
end entity aximm_datacollector_ddr_cocotb_1_0;

architecture aximm_datacollector_ddr_cocotb_1_0_arch of aximm_datacollector_ddr_cocotb_1_0 is

signal aximml_clk : std_logic;
signal dsp_clk    : std_logic;
signal ddr_clkA   : std_logic;
signal ddr_clkB   : std_logic;
signal test_done  : std_logic := '0'; -- @suppress "signal test_done is never written"

signal input_message_tstart     : std_logic := '1';
signal input_message_tready_int : std_logic;

signal ctb_dc_reset_reg_addr       : Natural := c_AXIMM_DATACOLLECTOR_DDR_DATACOLLECTOR_RESET_ADDR; -- @suppress "Unused declaration"
signal ctb_dc_HOSTBUSADDRESSI_addr : Natural := c_AXIMM_DATACOLLECTOR_DDR_HOSTBUSADDRESSI_ADDR; -- @suppress "Unused declaration"
signal ctb_dc_HOSTBUSADDRESSQ_addr : Natural := c_AXIMM_DATACOLLECTOR_DDR_HOSTBUSADDRESSQ_ADDR; -- @suppress "Unused declaration"

begin
  axi_clk_gen : process
  begin
    aximml_clk <= '0';
    wait for 5 nS; -- really this should be 100Mhz which is 5nS here, but because we multiplied phy clock by 33 we do the same here.
    aximml_clk <= '1';
    wait for 5 nS;
    if test_done='1' then
      wait;
    end if;
  end process axi_clk_gen;
  dsp_clk_gen : process
  begin
    dsp_clk <= '0';
    wait for 0.8 nS; -- really this should be 100Mhz which is 5nS here, but because we multiplied phy clock by 33 we do the same here.
    dsp_clk <= '1';
    wait for 0.8 nS;
    if test_done='1' then
      wait;
    end if;
  end process dsp_clk_gen;

  ddr_clk_gen : process
  begin
    ddr_clkA <= '1';
    ddr_clkB <= '0';
    wait for 1.5 nS; -- really this should be 100Mhz which is 5nS here, but because we multiplied phy clock by 33 we do the same here.
    ddr_clkA <= '0';
    ddr_clkB <= '1';
    wait for 1.5 nS;
    if test_done='1' then
      wait;
    end if;
  end process ddr_clk_gen;

  input_message_tready <= input_message_tready_int;
  inp_message_start_gen : process (dsp_clk)
  begin
    if rising_edge(dsp_clk) then
      if input_message_tvalid='1' and input_message_tready_int='1' then
        input_message_tstart <= '0';
        if input_message_tlast='1' then
          input_message_tstart <= '1';
        end if;
      end if;
    end if;
  end process inp_message_start_gen;

uut : entity siriushdl.aximm_datacollector_ddr_1_0
  generic map(
    g_iq_split_buffsize                 => g_iq_split_buffsize,
    g_iq_split_max_packet_size          => g_iq_split_max_packet_size,
    g_ddr_address_width                 => g_ddr_address_width
  )
  port map(
    i_dsp_clk                           => dsp_clk,
    i_inputmessage_axis.tvalid          => input_message_tvalid,
    i_inputmessage_axis.tdata           => input_message_tdata,
    i_inputmessage_axis.tdest           => input_message_tdest,
    i_inputmessage_axis.tid             => input_message_tid,
    i_inputmessage_axis.tkeep           => input_message_tkeep,
    i_inputmessage_axis.tlast           => input_message_tlast,
    i_inputmessage_axis.tstart          => input_message_tstart,
    i_inputmessage_axis.tstrb           => input_message_tstrb,
    i_inputmessage_axis.tuser           => input_message_tuser,
    o_inputmessage_axis_tready.tready   => input_message_tready_int,

    i_aximml_clk                => aximml_clk,
    i_aximml_reset              => i_aximm_reset,
    i_aximml_c_to_w.awvalid     => aximml_awvalid,
    i_aximml_c_to_w.awaddr      => unsigned(aximml_awaddr),
    i_aximml_c_to_w.awprot      => aximml_awprot,
    i_aximml_c_to_w.wvalid      => aximml_wvalid,
    i_aximml_c_to_w.wdata       => aximml_wdata,
    i_aximml_c_to_w.wstrb       => aximml_wstrb,
    i_aximml_c_to_w.bready      => aximml_bready,
    i_aximml_c_to_w.arvalid     => aximml_arvalid,
    i_aximml_c_to_w.araddr      => unsigned(aximml_araddr),
    i_aximml_c_to_w.arprot      => aximml_arprot,
    i_aximml_c_to_w.rready      => aximml_rready,
    o_aximml_w_to_c.awready     => aximml_awready,
    o_aximml_w_to_c.wready      => aximml_wready,
    o_aximml_w_to_c.bvalid      => aximml_bvalid,
    o_aximml_w_to_c.bresp       => aximml_bresp,
    o_aximml_w_to_c.arready     => aximml_arready,
    o_aximml_w_to_c.rvalid      => aximml_rvalid,
    o_aximml_w_to_c.rdata       => aximml_rdata,
    o_aximml_w_to_c.rresp       => aximml_rresp,

    i_aximmf_c_to_w.awvalid     => aximmf_awvalid,
    i_aximmf_c_to_w.awaddr      => unsigned(aximmf_awaddr),
    i_aximmf_c_to_w.awid        => unsigned(aximmf_awid),
    i_aximmf_c_to_w.awlen       => unsigned(aximmf_awlen),
    i_aximmf_c_to_w.awsize      => unsigned(aximmf_awsize),
    i_aximmf_c_to_w.awburst     => aximmf_awburst,
    i_aximmf_c_to_w.awlock      => aximmf_awlock,
    i_aximmf_c_to_w.awcache     => aximmf_awcache,
    i_aximmf_c_to_w.awprot      => aximmf_awprot,
    i_aximmf_c_to_w.awqos       => aximmf_awqos,

    i_aximmf_c_to_w.wvalid      => aximmf_wvalid,
    i_aximmf_c_to_w.wdata       => aximmf_wdata,
    i_aximmf_c_to_w.wstrb       => aximmf_wstrb,
    i_aximmf_c_to_w.wlast       => aximmf_wlast,

    i_aximmf_c_to_w.bready      => aximmf_bready,

    i_aximmf_c_to_w.arvalid     => aximmf_arvalid,
    i_aximmf_c_to_w.araddr      => unsigned(aximmf_araddr),
    i_aximmf_c_to_w.arid        => unsigned(aximmf_arid),
    i_aximmf_c_to_w.arlen       => unsigned(aximmf_arlen),
    i_aximmf_c_to_w.arsize      => unsigned(aximmf_arsize),
    i_aximmf_c_to_w.arburst     => aximmf_arburst,
    i_aximmf_c_to_w.arlock      => aximmf_arlock,
    i_aximmf_c_to_w.arcache     => aximmf_arcache,
    i_aximmf_c_to_w.arprot      => aximmf_arprot,
    i_aximmf_c_to_w.arqos       => aximmf_arqos,

    i_aximmf_c_to_w.rready      => aximmf_rready,

    o_aximmf_w_to_c.awready     => aximmf_awready,
    o_aximmf_w_to_c.wready      => aximmf_wready,
    o_aximmf_w_to_c.bvalid      => aximmf_bvalid,
    o_aximmf_w_to_c.bresp       => aximmf_bresp,
    std_logic_vector(o_aximmf_w_to_c.bid) => aximmf_bid,
    o_aximmf_w_to_c.arready     => aximmf_arready,
    o_aximmf_w_to_c.rvalid      => aximmf_rvalid,
    o_aximmf_w_to_c.rdata       => aximmf_rdata,
    std_logic_vector(o_aximmf_w_to_c.rid) => aximmf_rid,
    o_aximmf_w_to_c.rresp       => aximmf_rresp,
    o_aximmf_w_to_c.rlast       => aximmf_rlast,

    i_ddra_clock                => ddr_clkA,


    o_ddra_c_to_w.awvalid     => ddra_awvalid,
    std_logic_vector(o_ddra_c_to_w.awaddr)      => ddra_awaddr,
    std_logic_vector(o_ddra_c_to_w.awid)        => ddra_awid,
    std_logic_vector(o_ddra_c_to_w.awlen)       => ddra_awlen,
    std_logic_vector(o_ddra_c_to_w.awsize)      => ddra_awsize,
    o_ddra_c_to_w.awburst     => ddra_awburst,
    o_ddra_c_to_w.awlock      => ddra_awlock,
    o_ddra_c_to_w.awcache     => ddra_awcache,
    o_ddra_c_to_w.awprot      => ddra_awprot,
    o_ddra_c_to_w.awqos       => ddra_awqos,

    o_ddra_c_to_w.wvalid      => ddra_wvalid,
    o_ddra_c_to_w.wdata       => ddra_wdata,
    o_ddra_c_to_w.wstrb       => ddra_wstrb,
    o_ddra_c_to_w.wlast       => ddra_wlast,

    o_ddra_c_to_w.bready      => ddra_bready,

    o_ddra_c_to_w.arvalid     => ddra_arvalid,
    std_logic_vector(o_ddra_c_to_w.araddr)      => ddra_araddr,
    std_logic_vector(o_ddra_c_to_w.arid)        => ddra_arid,
    std_logic_vector(o_ddra_c_to_w.arlen)       => ddra_arlen,
    std_logic_vector(o_ddra_c_to_w.arsize)      => ddra_arsize,
    o_ddra_c_to_w.arburst     => ddra_arburst,
    o_ddra_c_to_w.arlock      => ddra_arlock,
    o_ddra_c_to_w.arcache     => ddra_arcache,
    o_ddra_c_to_w.arprot      => ddra_arprot,
    o_ddra_c_to_w.arqos       => ddra_arqos,

    o_ddra_c_to_w.rready      => ddra_rready,

    i_ddra_w_to_c.awready     => ddra_awready,
    i_ddra_w_to_c.wready      => ddra_wready,
    i_ddra_w_to_c.bvalid      => ddra_bvalid,
    i_ddra_w_to_c.bresp       => ddra_bresp,
    i_ddra_w_to_c.bid         => unsigned(ddra_bid),
    i_ddra_w_to_c.arready     => ddra_arready,
    i_ddra_w_to_c.rvalid      => ddra_rvalid,
    i_ddra_w_to_c.rdata       => ddra_rdata,
    i_ddra_w_to_c.rid         => unsigned(ddra_rid),
    i_ddra_w_to_c.rresp       => ddra_rresp,
    i_ddra_w_to_c.rlast       => ddra_rlast,

    i_ddrb_clock                => ddr_clkB,
    o_ddrb_c_to_w.awvalid     => ddrb_awvalid,
    std_logic_vector(o_ddrb_c_to_w.awaddr)      => ddrb_awaddr,
    std_logic_vector(o_ddrb_c_to_w.awid)        => ddrb_awid,
    std_logic_vector(o_ddrb_c_to_w.awlen)       => ddrb_awlen,
    std_logic_vector(o_ddrb_c_to_w.awsize)      => ddrb_awsize,
    o_ddrb_c_to_w.awburst     => ddrb_awburst,
    o_ddrb_c_to_w.awlock      => ddrb_awlock,
    o_ddrb_c_to_w.awcache     => ddrb_awcache,
    o_ddrb_c_to_w.awprot      => ddrb_awprot,
    o_ddrb_c_to_w.awqos       => ddrb_awqos,

    o_ddrb_c_to_w.wvalid      => ddrb_wvalid,
    o_ddrb_c_to_w.wdata       => ddrb_wdata,
    o_ddrb_c_to_w.wstrb       => ddrb_wstrb,
    o_ddrb_c_to_w.wlast       => ddrb_wlast,

    o_ddrb_c_to_w.bready      => ddrb_bready,

    o_ddrb_c_to_w.arvalid     => ddrb_arvalid,
    std_logic_vector(o_ddrb_c_to_w.araddr)      => ddrb_araddr,
    std_logic_vector(o_ddrb_c_to_w.arid)        => ddrb_arid,
    std_logic_vector(o_ddrb_c_to_w.arlen)       => ddrb_arlen,
    std_logic_vector(o_ddrb_c_to_w.arsize)      => ddrb_arsize,
    o_ddrb_c_to_w.arburst     => ddrb_arburst,
    o_ddrb_c_to_w.arlock      => ddrb_arlock,
    o_ddrb_c_to_w.arcache     => ddrb_arcache,
    o_ddrb_c_to_w.arprot      => ddrb_arprot,
    o_ddrb_c_to_w.arqos       => ddrb_arqos,

    o_ddrb_c_to_w.rready      => ddrb_rready,

    i_ddrb_w_to_c.awready     => ddrb_awready,
    i_ddrb_w_to_c.wready      => ddrb_wready,
    i_ddrb_w_to_c.bvalid      => ddrb_bvalid,
    i_ddrb_w_to_c.bresp       => ddrb_bresp,
    i_ddrb_w_to_c.bid         => unsigned(ddrb_bid),
    i_ddrb_w_to_c.arready     => ddrb_arready,
    i_ddrb_w_to_c.rvalid      => ddrb_rvalid,
    i_ddrb_w_to_c.rdata       => ddrb_rdata,
    i_ddrb_w_to_c.rid         => unsigned(ddrb_rid),
    i_ddrb_w_to_c.rresp       => ddrb_rresp,
    i_ddrb_w_to_c.rlast       => ddrb_rlast
  );








end architecture aximm_datacollector_ddr_cocotb_1_0_arch;

