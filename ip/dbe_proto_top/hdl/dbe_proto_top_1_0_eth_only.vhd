--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_proto_top_1_0
-- Created by: Matthew Schiller
-- Created on: Feb 28, 2024
-- Description: Implements a simple spectrum analzer
-- 1) dbe_input_processor (which in the quartus project will connect to JESD204 IP)
-- 2) math_casper_wb_fft_dbe_axi (implementing an FFT
-- 3) dsp_nci_spec_analyzer to create a software accessible Spectrum to read
-- 4) AXI address generation to present a single Memory space
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.seg_bus_package_common.all;
use siriushdl.seg_bus_package.all;
use siriushdl.dbe_output_packetizer_package.c_stream_config_null;

entity dbe_proto_top_1_0 is
  generic (     
      g_build_year                  : positive;
      g_build_month                 : positive;
      g_build_day                   : positive;
      g_build_hour                  : natural;
      g_build_minute                : natural;
      g_build_second                : natural;
      g_build_flags                 : std_logic_vector(7 downto 0);
      g_build_major_version         : natural;
      g_build_minor_version         : natural;
      g_build_patch_version         : natural;
      g_build_git_hash              : std_logic_vector(31 downto 0);  
      g_build_rom_filename          : string;
      g_is_xilinx                   : boolean := false;
      g_fft_size                    : integer := 8192;
      --g_output_samples_wide         : integer := 16;
      g_ddr_address_width           : integer := 33

  );
  port(
      -- no defined clock
      i_pps_no_clock                : in std_logic;

      i_dsp_pll_lock                : in std_logic;
      i_jesd_fpga_pll_lock          : in std_logic;
      i_sys_pll_lock                : in std_logic;
      i_jesd_locked_to_ref          : in std_logic;
      i_jesd_locked_to_data         : in std_logic;
      -- i_j204_rx_clk clock domain!
			i_j204_phy_clk                : in std_logic;             -- 425Mhz From PHY
      i_j204_phy_data               : in slv_array(1 downto 0)(255 downto 0); -- needs to be parsed from Intel's phy interface!
      i_j204_phy_data_ready         : in slv_array(1 downto 0)(7 downto 0);
      i_j204_status                 : in std_logic_vector(31 downto 0);
      o_j204_phy_reset              : out std_logic;

      

      o_jesd_pllreset               : out std_logic;
      i_sys_ref                     : in std_logic;

      i_j204_frame_clk              : in  std_logic;             -- 200MHz Frame clock from local clocking.


      i_aximm_clk                   : in    std_logic;
      i_aximm_reset                 : in    std_logic; -- positive asserted reset!
      i_aximm_c_to_w                : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
      o_aximm_w_to_c                : out   t_axi_mm_lite32_w_to_c;
          -- Host access port over AXIMM full to ARM processor (on aximml clock!)
      --i_aximmf_c_to_w               : in  t_axi_mm_full_c_to_w(awaddr(31 downto 0), awid(3 downto 0), wdata(127 downto 0), wstrb(15 downto 0), araddr(31 downto 0), arid(3 downto 0));
      --o_aximmf_w_to_c               : out t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(127 downto 0), rid(3 downto 0));

      i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 625MHz
      i_dsp_clk_div2                : in std_logic; -- @suppress "Unused port: i_dsp_clk_div2 is not used in siriushdl.dbe_proto_top_1_0(dbe_proto_top_1_0_arch)"
      i_dsp_clk_div3                : in std_logic;
      i_dsp_clk625                  : in std_logic;
      --i_dsp_reset                   : in std_logic

      --------------------
      -- All Eth MAC IP Regs
      --------------------
      o_eth_mac_ip_aximm_c_to_w         : out t_axi_mm_lite32_c_to_w;
      i_eth_mac_ip_aximm_w_to_c         : in  t_axi_mm_lite32_w_to_c;

      --------------------
      -- 400G Eth MAC 0
      --------------------
      -- Clock/Reset
      i_eth_mac_400g_0_if_clk_pll_lock  : in  std_logic;
      i_eth_mac_400g_0_if_clk           : in  std_logic;
      i_eth_mac_400g_0_if_clk_arst      : in  std_logic;
      i_eth_mac_400g_0_if_clk_srst      : in  std_logic;
      i_eth_mac_400g_0_sys_clk          : in  std_logic;
      i_eth_mac_400g_0_sys_clk_arst     : in  std_logic;
      i_eth_mac_400g_0_sys_clk_srst     : in  std_logic;

      -- Seg Bus Interfaces
      i_eth_mac_400g_0_tx_mac_ready     : in  std_logic;
      o_eth_mac_400g_0_seg_bus_tx_if    : out seg_bus_if_record;
      i_eth_mac_400g_0_seg_bus_rx_if    : in  seg_bus_if_record;
      i_eth_mac_400g_0_seg_bus_rx_abort : in  std_logic_vector;

      --------------------
      -- 400G Eth MAC 1
      --------------------
      -- Clock/Reset
      i_eth_mac_400g_1_if_clk_pll_lock  : in  std_logic;
      i_eth_mac_400g_1_if_clk           : in  std_logic;
      i_eth_mac_400g_1_if_clk_arst      : in  std_logic;
      i_eth_mac_400g_1_if_clk_srst      : in  std_logic;
      i_eth_mac_400g_1_sys_clk          : in  std_logic;
      i_eth_mac_400g_1_sys_clk_arst     : in  std_logic;
      i_eth_mac_400g_1_sys_clk_srst     : in  std_logic;

      -- Seg Bus Interfaces
      i_eth_mac_400g_1_tx_mac_ready     : in  std_logic;
      o_eth_mac_400g_1_seg_bus_tx_if    : out seg_bus_if_record;
      i_eth_mac_400g_1_seg_bus_rx_if    : in  seg_bus_if_record;
      i_eth_mac_400g_1_seg_bus_rx_abort : in  std_logic_vector;


      -- Controller Ports (to/from downstream Workers)
      i_ddra_clock                  : in  std_logic;
      --DDR Memery Controller ports
      o_ddra_c_to_w                 : out  t_axi_mm_full_c_to_w(awaddr(g_ddr_address_width-1 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(g_ddr_address_width-1 downto 0), arid(3 downto 0));
      i_ddra_w_to_c                 : in t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0));
      
      -- Controller Ports (to/from downstream Workers)
      i_ddrb_clock                  : in  std_logic;
      --DDR Memery Controller ports
      o_ddrb_c_to_w                 : out  t_axi_mm_full_c_to_w(awaddr(g_ddr_address_width-1 downto 0), awid(3 downto 0), wdata(511 downto 0), wstrb(63 downto 0), araddr(g_ddr_address_width-1 downto 0), arid(3 downto 0));
      i_ddrb_w_to_c                 : in t_axi_mm_full_w_to_c(bid(3 downto 0), rdata(511 downto 0), rid(3 downto 0))



  );
end entity dbe_proto_top_1_0;

architecture dbe_proto_top_1_0_arch of dbe_proto_top_1_0 is

-- Keep All the AXIMM signals to drive back to top-level cheby file
signal jesd_mode30_aximm_c_to_w         : t_array_axi_mm_lite32_c_to_w(1 downto 0) := (others => c_t_axi_mm_lite32_c_to_w_init);
signal jesd_mode30_aximm_w_to_c         : t_array_axi_mm_lite32_w_to_c(1 downto 0) := (others => c_t_axi_mm_lite32_w_to_c_init);

signal dbe_input_processor_aximm_c_to_w : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal dbe_input_processor_aximm_w_to_c : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

signal fft_processor_aximm_c_to_w       : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal fft_processor_aximm_w_to_c       : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

signal nci_processor_aximm_c_to_w       : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal nci_processor_aximm_w_to_c       : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

signal fpga_ver_aximm_c_to_w            : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal fpga_ver_aximm_w_to_c            : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

signal ClockCheck_aximm_c_to_w          : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal ClockCheck_aximm_w_to_c          : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

signal subg0_aximm_c_to_w               : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal subg0_aximm_w_to_c               : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

signal datacollector_aximm_c_to_w       : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal datacollector_aximm_w_to_c       : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

signal switch_aximm_c_to_w              : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal switch_aximm_w_to_c              : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

signal output_packetizer1_aximm_c_to_w  : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal output_packetizer1_aximm_w_to_c  : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

constant c_num_switch_ports             : natural := 4;
signal ing_port_clk                     : std_logic_vector(c_num_switch_ports-1 downto 0);
signal ing_port_srst                    : std_logic_vector(c_num_switch_ports-1 downto 0);
signal ing_port_src_seg_bus_if          : seg_bus_if_record_array(c_num_switch_ports-1 downto 0)(
                                            data(i_eth_mac_400g_0_seg_bus_rx_if.data'range)(i_eth_mac_400g_0_seg_bus_rx_if.data(0)'range),
                                            inframe(i_eth_mac_400g_0_seg_bus_rx_if.inframe'range),
                                            eop_empty(i_eth_mac_400g_0_seg_bus_rx_if.eop_empty'range)(i_eth_mac_400g_0_seg_bus_rx_if.eop_empty(0)'range)
                                          );
signal ing_port_src_seg_bus_abort       : slv_array(c_num_switch_ports-1 downto 0)(i_eth_mac_400g_0_seg_bus_rx_if.inframe'range);
signal ing_port_meta_valid              : std_logic_vector(c_num_switch_ports-1 downto 0);
signal ing_port_meta_stream_id          : slv_array(c_num_switch_ports-1 downto 0)(7 downto 0);

signal egr_port_clk                     : std_logic_vector(c_num_switch_ports-1 downto 0);
signal egr_port_srst                    : std_logic_vector(c_num_switch_ports-1 downto 0);
signal egr_port_rdy                     : std_logic_vector(c_num_switch_ports-1 downto 0);
signal egr_port_dst_seg_bus_if          : seg_bus_if_record_array(c_num_switch_ports-1 downto 0)(
                                            data(i_eth_mac_400g_0_seg_bus_rx_if.data'range)(i_eth_mac_400g_0_seg_bus_rx_if.data(0)'range),
                                            inframe(i_eth_mac_400g_0_seg_bus_rx_if.inframe'range),
                                            eop_empty(i_eth_mac_400g_0_seg_bus_rx_if.eop_empty'range)(i_eth_mac_400g_0_seg_bus_rx_if.eop_empty(0)'range)
                                          );

constant c_num_streams                  : natural := 64;
constant c_num_streams_log              : natural := f_log2_ceil(c_num_streams);
signal output_packetizer1_seg_bus_if    : seg_bus_if_record(
                                            data(i_eth_mac_400g_0_seg_bus_rx_if.data'range)(i_eth_mac_400g_0_seg_bus_rx_if.data(0)'range),
                                            inframe(i_eth_mac_400g_0_seg_bus_rx_if.inframe'range),
                                            eop_empty(i_eth_mac_400g_0_seg_bus_rx_if.eop_empty'range)(i_eth_mac_400g_0_seg_bus_rx_if.eop_empty(0)'range)
                                          );
signal output_packetizer1_meta_valid    : std_logic;
signal output_packetizer1_meta_stream_id: std_logic_vector(c_stream_config_null.stream_id'range);
signal internal_loopback_seg_bus_if     : seg_bus_if_record(
                                            data(i_eth_mac_400g_0_seg_bus_rx_if.data'range)(i_eth_mac_400g_0_seg_bus_rx_if.data(0)'range),
                                            inframe(i_eth_mac_400g_0_seg_bus_rx_if.inframe'range),
                                            eop_empty(i_eth_mac_400g_0_seg_bus_rx_if.eop_empty'range)(i_eth_mac_400g_0_seg_bus_rx_if.eop_empty(0)'range)
                                          );

signal dsp_cntr                         : unsigned(3 downto 0) := (others=>'0');
signal axi_cntr1                        : std_logic_vector(31 downto 0) := (others=>'0');
signal dsp_div2_cntr                    : unsigned(3 downto 0) := (others=>'0');
signal axi_cntr2                        : std_logic_vector(31 downto 0) := (others=>'0');
signal dsp_div3_cntr                    : unsigned(3 downto 0) := (others=>'0');
signal axi_cntr3                        : std_logic_vector(31 downto 0) := (others=>'0');
signal dsp_625_cntr                     : unsigned(3 downto 0) := (others=>'0');
signal axi_cntr4                        : std_logic_vector(31 downto 0) := (others=>'0');

begin

--------------------------------------------------------
--------------------------------------------------------
-- Drive DSP-related signals to keep build/software happy
--------------------------------------------------------
--------------------------------------------------------
o_j204_phy_reset <= '1';
o_jesd_pllreset <= '1';

gen_jesd_axi_mm : for jesd_port in 1 downto 0 generate
  jesd_axi_mm : entity siriushdl.aximm_fake_1_0
    port map(
      -------------------------
      -- AXI Clock/Reset
      -------------------------
      i_axi_mm_clk              => i_aximm_clk,
      i_axi_mm_reset            => i_aximm_reset,

      -------------------------
      -- AXI IF (AXI clock domain)
      -------------------------
      i_axi_mm_c_to_w           => jesd_mode30_aximm_c_to_w(jesd_port),
      o_axi_mm_w_to_c           => jesd_mode30_aximm_w_to_c(jesd_port),
      
      i_axi_mm_fake_rd_data     => (others=>'0')
    );
end generate;

dbe_input_processor_axi_mm : entity siriushdl.aximm_fake_1_0
  port map(
    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_axi_mm_clk              => i_aximm_clk,
    i_axi_mm_reset            => i_aximm_reset,

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    i_axi_mm_c_to_w           => dbe_input_processor_aximm_c_to_w,
    o_axi_mm_w_to_c           => dbe_input_processor_aximm_w_to_c,
      
    i_axi_mm_fake_rd_data     => axi_cntr1
  );

fft_processor_axi_mm : entity siriushdl.aximm_fake_1_0
  port map(
    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_axi_mm_clk              => i_aximm_clk,
    i_axi_mm_reset            => i_aximm_reset,

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    i_axi_mm_c_to_w           => fft_processor_aximm_c_to_w,
    o_axi_mm_w_to_c           => fft_processor_aximm_w_to_c,
      
    i_axi_mm_fake_rd_data     => axi_cntr2
  );

nci_processor_axi_mm : entity siriushdl.aximm_fake_1_0
  port map(
    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_axi_mm_clk              => i_aximm_clk,
    i_axi_mm_reset            => i_aximm_reset,

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    i_axi_mm_c_to_w           => nci_processor_aximm_c_to_w,
    o_axi_mm_w_to_c           => nci_processor_aximm_w_to_c,
      
    i_axi_mm_fake_rd_data     => axi_cntr3
  );

subg0_axi_mm : entity siriushdl.aximm_fake_1_0
  port map(
    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_axi_mm_clk              => i_aximm_clk,
    i_axi_mm_reset            => i_aximm_reset,

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    i_axi_mm_c_to_w           => subg0_aximm_c_to_w,
    o_axi_mm_w_to_c           => subg0_aximm_w_to_c,
      
    i_axi_mm_fake_rd_data     => axi_cntr4
  );

datacollector_axi_mm : entity siriushdl.aximm_fake_1_0
  port map(
    -------------------------
    -- AXI Clock/Reset
    -------------------------
    i_axi_mm_clk              => i_aximm_clk,
    i_axi_mm_reset            => i_aximm_reset,

    -------------------------
    -- AXI IF (AXI clock domain)
    -------------------------
    i_axi_mm_c_to_w           => datacollector_aximm_c_to_w,
    o_axi_mm_w_to_c           => datacollector_aximm_w_to_c,
      
    i_axi_mm_fake_rd_data     => (others=>'0')
  );

  -- Quartus wants at least one clock from the DSP clk PLL connected
  -- i_dsp_clk_div2 already was connected but create fake logic for each input clock
  -- from the DSP PLL and connect it as fake AXI rd data to various aximm_fake blocks
  process(i_dsp_clk)
  begin
    if(i_dsp_clk'event and i_dsp_clk='1') then
      dsp_cntr <= dsp_cntr + 1;
    end if;
  end process;

  dsp_to_axi_mm : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width     => 4
    )
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1',
      d_i       => std_logic_vector(dsp_cntr),
      q_o       => axi_cntr1(3 downto 0)
    );
  axi_cntr1(31 downto 4) <= (others=>'0');

  process(i_dsp_clk_div2)
  begin
    if(i_dsp_clk_div2'event and i_dsp_clk_div2='1') then
      dsp_div2_cntr <= dsp_div2_cntr + 1;
    end if;
  end process;

  dsp_div2_to_axi_mm : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width     => 4
    )
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1',
      d_i       => std_logic_vector(dsp_div2_cntr),
      q_o       => axi_cntr2(3 downto 0)
    );
  axi_cntr2(31 downto 4) <= (others=>'0');

  process(i_dsp_clk_div3)
  begin
    if(i_dsp_clk_div3'event and i_dsp_clk_div3='1') then
      dsp_div3_cntr <= dsp_div3_cntr + 1;
    end if;
  end process;

  dsp_div3_to_axi_mm : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width     => 4
    )
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1',
      d_i       => std_logic_vector(dsp_div3_cntr),
      q_o       => axi_cntr3(3 downto 0)
    );
  axi_cntr3(31 downto 4) <= (others=>'0');

  process(i_dsp_clk625)
  begin
    if(i_dsp_clk625'event and i_dsp_clk625='1') then
      dsp_625_cntr <= dsp_625_cntr + 1;
    end if;
  end process;

  dsp_625_to_axi_mm : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width     => 4
    )
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1',
      d_i       => std_logic_vector(dsp_625_cntr),
      q_o       => axi_cntr4(3 downto 0)
    );
  axi_cntr4(31 downto 4) <= (others=>'0');

o_ddra_c_to_w.awvalid                                <= '0';
o_ddra_c_to_w.awaddr(g_ddr_address_width-1 downto 0) <= (others=>'0');
o_ddra_c_to_w.awid(3 downto 0)                       <= (others=>'0');
o_ddra_c_to_w.awprot                                 <= (others=>'0');
o_ddra_c_to_w.awlen                                  <= (others=>'0');
o_ddra_c_to_w.awsize                                 <= (others=>'0');
o_ddra_c_to_w.awburst                                <= (others=>'0');
o_ddra_c_to_w.awlock                                 <= '0';
o_ddra_c_to_w.awcache                                <= (others=>'0');
o_ddra_c_to_w.awqos                                  <= (others=>'0');
o_ddra_c_to_w.wvalid                                 <= '0';
o_ddra_c_to_w.wdata(511 downto 0)                    <= (others=>'0');
o_ddra_c_to_w.wstrb(63 downto 0)                     <= (others=>'0');
o_ddra_c_to_w.wstrb                                  <= (others=>'0');
o_ddra_c_to_w.wlast                                  <= '0';
o_ddra_c_to_w.bready                                 <= '0';
o_ddra_c_to_w.arvalid                                <= '0';
o_ddra_c_to_w.araddr(g_ddr_address_width-1 downto 0) <= (others=>'0');
o_ddra_c_to_w.arid(3 downto 0)                       <= (others=>'0');
o_ddra_c_to_w.arlen                                  <= (others=>'0');
o_ddra_c_to_w.arsize                                 <= (others=>'0');
o_ddra_c_to_w.arburst                                <= (others=>'0');
o_ddra_c_to_w.arlock                                 <= '0';
o_ddra_c_to_w.arcache                                <= (others=>'0');
o_ddra_c_to_w.arprot                                 <= (others=>'0');
o_ddra_c_to_w.arqos                                  <= (others=>'0');
o_ddra_c_to_w.rready                                 <= '0';

o_ddrb_c_to_w.awvalid                                <= '0';
o_ddrb_c_to_w.awaddr(g_ddr_address_width-1 downto 0) <= (others=>'0');
o_ddrb_c_to_w.awid(3 downto 0)                       <= (others=>'0');
o_ddrb_c_to_w.awprot                                 <= (others=>'0');
o_ddrb_c_to_w.awlen                                  <= (others=>'0');
o_ddrb_c_to_w.awsize                                 <= (others=>'0');
o_ddrb_c_to_w.awburst                                <= (others=>'0');
o_ddrb_c_to_w.awlock                                 <= '0';
o_ddrb_c_to_w.awcache                                <= (others=>'0');
o_ddrb_c_to_w.awqos                                  <= (others=>'0');
o_ddrb_c_to_w.wvalid                                 <= '0';
o_ddrb_c_to_w.wdata(511 downto 0)                    <= (others=>'0');
o_ddrb_c_to_w.wstrb(63 downto 0)                     <= (others=>'0');
o_ddrb_c_to_w.wstrb                                  <= (others=>'0');
o_ddrb_c_to_w.wlast                                  <= '0';
o_ddrb_c_to_w.bready                                 <= '0';
o_ddrb_c_to_w.arvalid                                <= '0';
o_ddrb_c_to_w.araddr(g_ddr_address_width-1 downto 0) <= (others=>'0');
o_ddrb_c_to_w.arid(3 downto 0)                       <= (others=>'0');
o_ddrb_c_to_w.arlen                                  <= (others=>'0');
o_ddrb_c_to_w.arsize                                 <= (others=>'0');
o_ddrb_c_to_w.arburst                                <= (others=>'0');
o_ddrb_c_to_w.arlock                                 <= '0';
o_ddrb_c_to_w.arcache                                <= (others=>'0');
o_ddrb_c_to_w.arprot                                 <= (others=>'0');
o_ddrb_c_to_w.arqos                                  <= (others=>'0');
o_ddrb_c_to_w.rready                                 <= '0';
--------------------------------------------------------
--------------------------------------------------------

fpga_ver_inst : entity siriushdl.aximm_fpga_version_1_0
  generic map(
    g_build_year              => g_build_year,
    g_build_month             => g_build_month,
    g_build_day               => g_build_day,
    g_build_hour              => g_build_hour,
    g_build_minute            => g_build_minute,
    g_build_second            => g_build_second,
    g_build_flags             => g_build_flags,
    g_build_major_version     => g_build_major_version,
    g_build_minor_version     => g_build_minor_version,
    g_build_patch_version     => g_build_patch_version,
    g_git_hash                => g_build_git_hash,
    g_rom_filename            => g_build_rom_filename
  )
  port map(
    i_aximm_clk               => i_aximm_clk,
    i_aximm_reset             => i_aximm_reset,
    i_aximm_c_to_w            => fpga_ver_aximm_c_to_w,
    o_aximm_w_to_c            => fpga_ver_aximm_w_to_c
  );

ClockCheck_inst : entity siriushdl.clock_checker_1_0
  port map(
    i_aximm_clk             => i_aximm_clk,
    i_aximm_reset           => i_aximm_reset,
    i_aximm_c_to_w          => ClockCheck_aximm_c_to_w,
    o_aximm_w_to_c          => ClockCheck_aximm_w_to_c,
    i_dsp_pll_lock          => i_dsp_pll_lock,
    i_jesd_fpga_pll_lock    => i_jesd_fpga_pll_lock,
    i_sys_pll_lock          => i_sys_pll_lock,
    i_jesd_locked_to_ref    => i_jesd_locked_to_ref,
    i_jesd_locked_to_data   => i_jesd_locked_to_data,
    i_dsp_clk               => i_dsp_clk_div2,
    i_jesd_xcvr_clk         => i_j204_phy_clk,
    i_jesd_frame_clk        => i_j204_frame_clk,
    i_ddra_clk              => i_ddra_clock,
    i_ddrb_clk              => i_ddrb_clock,
    i_eth_mac_0_tx_pll_lock => i_eth_mac_400g_0_if_clk_pll_lock,
    i_eth_mac_0_tx_clk      => i_eth_mac_400g_0_if_clk,
    i_eth_mac_1_tx_pll_lock => i_eth_mac_400g_1_if_clk_pll_lock,
    i_eth_mac_1_tx_clk      => i_eth_mac_400g_1_if_clk
  );

  output_packetizer1 : entity siriushdl.dbe_output_packetizer_1_0
    generic map(
      g_use_internal_client  => true,
      g_num_clients          => 2,
      g_num_clients_log      => 1,
      g_num_streams_log      => c_num_streams_log
    )
    port map(

      -------------------------
      -- AXI Clock/Reset
      -------------------------
      i_axi_clk                 => i_aximm_clk,
      i_axi_reset               => i_aximm_reset,

      -------------------------
      -- AXI IF (AXI clock domain)
      -------------------------
      i_axi_c_to_w              => output_packetizer1_aximm_c_to_w,
      o_axi_w_to_c              => output_packetizer1_aximm_w_to_c,

      -------------------------
      -- Ethernet Clock/Reset
      -------------------------
      i_eth_clk                 => i_eth_mac_400g_0_if_clk,
      i_eth_rst                 => i_eth_mac_400g_0_if_clk_srst,

      -------------------------
      -- Stream Queue Status Interface
      -------------------------
      i_client_req              => (1 downto 0=>'0'), -- Using the internal client for now
      i_client_stream_id        => (1 downto 0=>(5 downto 0 => '0')),
      i_client_bytes_avail      => (1 downto 0=>(15 downto 0 => '0')),

      -------------------------
      -- Output (Eth clock domain)
      -------------------------
      i_dest_port_ready         => '1',
      o_gen_seg_bus_if          => output_packetizer1_seg_bus_if,
      o_gen_pkt_meta_valid      => output_packetizer1_meta_valid,
      o_gen_pkt_meta_stream_id  => output_packetizer1_meta_stream_id
    );

  -- Collect clocks/resets/IFs for the different ingress/egress ports
  ---------------------
  -- Eth MAC 0
  ---------------------
  ing_port_clk(0)                <= i_eth_mac_400g_0_if_clk;
  ing_port_srst(0)               <= i_eth_mac_400g_0_if_clk_srst;
  ing_port_src_seg_bus_if(0)     <= i_eth_mac_400g_0_seg_bus_rx_if;
  ing_port_src_seg_bus_abort(0)  <= i_eth_mac_400g_0_seg_bus_rx_abort;
  ing_port_meta_valid(0)         <= '0'; -- Eth MAC 0 uses port-based lookups instead of providing stread ID
  ing_port_meta_stream_id(0)     <= (others=>'0'); -- Eth MAC 0 uses port-based lookups instead of providing stread ID

  egr_port_clk(0)                <= i_eth_mac_400g_0_if_clk;
  egr_port_srst(0)               <= i_eth_mac_400g_0_if_clk_srst;
  egr_port_rdy(0)                <= i_eth_mac_400g_0_tx_mac_ready;
  o_eth_mac_400g_0_seg_bus_tx_if <= egr_port_dst_seg_bus_if(0);

  ---------------------
  -- Eth MAC 1
  ---------------------
  ing_port_clk(1)                <= i_eth_mac_400g_1_if_clk;
  ing_port_srst(1)               <= i_eth_mac_400g_1_if_clk_srst;
  ing_port_src_seg_bus_if(1)     <= i_eth_mac_400g_1_seg_bus_rx_if;
  ing_port_src_seg_bus_abort(1)  <= i_eth_mac_400g_1_seg_bus_rx_abort;
  ing_port_meta_valid(1)         <= '0'; -- Eth MAC 1 uses port-based lookups instead of providing stread ID
  ing_port_meta_stream_id(1)     <= (others=>'0'); -- Eth MAC 1 uses port-based lookups instead of providing stread ID

  egr_port_clk(1)                <= i_eth_mac_400g_1_if_clk;
  egr_port_srst(1)               <= i_eth_mac_400g_1_if_clk_srst;
  egr_port_rdy(1)                <= i_eth_mac_400g_1_tx_mac_ready;
  o_eth_mac_400g_1_seg_bus_tx_if <= egr_port_dst_seg_bus_if(1);

  ---------------------
  -- Output Packetizer 1
  ---------------------
  ing_port_clk(2)                <= i_eth_mac_400g_0_if_clk;
  ing_port_srst(2)               <= i_eth_mac_400g_0_if_clk_srst;
  ing_port_src_seg_bus_if(2)     <= output_packetizer1_seg_bus_if;

  egr_port_clk(2)                <= i_eth_mac_400g_0_if_clk;
  egr_port_srst(2)               <= i_eth_mac_400g_0_if_clk_srst;
  egr_port_rdy(2)                <= '1';

  ---------------------
  -- Internal Loopback
  ---------------------
  ing_port_clk(3)                <= i_eth_mac_400g_0_if_clk;
  ing_port_srst(3)               <= i_eth_mac_400g_0_if_clk_srst;
  ing_port_src_seg_bus_if(3)     <= internal_loopback_seg_bus_if;

  egr_port_clk(3)                <= i_eth_mac_400g_0_if_clk;
  egr_port_srst(3)               <= i_eth_mac_400g_0_if_clk_srst;
  egr_port_rdy(3)                <= '1';
  internal_loopback_seg_bus_if   <= egr_port_dst_seg_bus_if(3);


  switch : entity siriushdl.dbe_switch_1_0
    generic map(
      g_num_ing_ports        => c_num_switch_ports,
      g_dist_pipe_len        => 6,
      g_num_egr_ports        => c_num_switch_ports,
      g_num_streams_log      => 6,
      g_buffer_depth_bytes   => 64*1024, -- This is the largest byte depth for 32xM20Ks required by the width alone (M20Ks are 40 x 512)
      g_max_frame_size_bytes => 16384,
      g_min_frame_size_bytes => 128,
      g_stats_bits           => 54, -- 54 bits of stats --> ~100 hours until byte counters roll-over at full 400G
      g_tod_bits             => 48, -- 48 bits of tod needed to match other stats
      g_async                => true
    )
    port map(
      -------------------------
      -- AXI Clock/Reset
      -------------------------
      i_aximm_clk                 => i_aximm_clk,
      i_aximm_reset               => i_aximm_reset,

      -------------------------
      -- AXI IF (AXI clock domain)
      -------------------------
      i_aximm_c_to_w              => switch_aximm_c_to_w,
      o_aximm_w_to_c              => switch_aximm_w_to_c,

      -------------------------
      -- Source Ethernet Clock/Reset
      -------------------------
      i_src_clk                   => ing_port_clk,
      i_src_rst                   => ing_port_srst,

      i_src_seg_bus_if            => ing_port_src_seg_bus_if,
      i_src_pkt_abort             => ing_port_src_seg_bus_abort,
      i_src_pkt_meta_valid        => ing_port_meta_valid,
      i_src_pkt_meta_stream_id    => ing_port_meta_stream_id,

      -------------------------
      -- Dest Ethernet Clock/Reset
      -------------------------
      i_dest_clk                  => egr_port_clk,
      i_dest_rst                  => egr_port_srst,

      i_dest_port_ready           => egr_port_rdy,
      o_dest_seg_bus_if           => egr_port_dst_seg_bus_if

    );

dbe_proto_aximm_inst : entity work.dbe_proto_top_cheby_1_0
  port map(
    aclk                                    => i_aximm_clk,
    areset_n                                => not(i_aximm_reset),
    awvalid                                 => i_aximm_c_to_w.awvalid,
    awready                                 => o_aximm_w_to_c.awready,
    awaddr                                  => std_logic_vector(i_aximm_c_to_w.awaddr(19 downto 2)),
    awprot                                  => i_aximm_c_to_w.awprot,
    wvalid                                  => i_aximm_c_to_w.wvalid,
    wready                                  => o_aximm_w_to_c.wready,
    wdata                                   => i_aximm_c_to_w.wdata,
    wstrb                                   => i_aximm_c_to_w.wstrb,
    bvalid                                  => o_aximm_w_to_c.bvalid,
    bready                                  => i_aximm_c_to_w.bready,
    bresp                                   => o_aximm_w_to_c.bresp,
    arvalid                                 => i_aximm_c_to_w.arvalid,
    arready                                 => o_aximm_w_to_c.arready,
    araddr                                  => std_logic_vector(i_aximm_c_to_w.araddr(19 downto 2)),
    arprot                                  => i_aximm_c_to_w.arprot,
    rvalid                                  => o_aximm_w_to_c.rvalid,
    rready                                  => i_aximm_c_to_w.rready,
    rdata                                   => o_aximm_w_to_c.rdata,
    rresp                                   => o_aximm_w_to_c.rresp,

    jesd_mode30A_awvalid_o                  => jesd_mode30_aximm_c_to_w(0).awvalid,
    jesd_mode30A_awready_i                  => jesd_mode30_aximm_w_to_c(0).awready,
    unsigned(jesd_mode30A_awaddr_o)         => jesd_mode30_aximm_c_to_w(0).awaddr(5 downto 2),
    jesd_mode30A_awprot_o                   => jesd_mode30_aximm_c_to_w(0).awprot,
    jesd_mode30A_wvalid_o                   => jesd_mode30_aximm_c_to_w(0).wvalid,
    jesd_mode30A_wready_i                   => jesd_mode30_aximm_w_to_c(0).wready,
    jesd_mode30A_wdata_o                    => jesd_mode30_aximm_c_to_w(0).wdata,
    jesd_mode30A_wstrb_o                    => jesd_mode30_aximm_c_to_w(0).wstrb,
    jesd_mode30A_bvalid_i                   => jesd_mode30_aximm_w_to_c(0).bvalid,
    jesd_mode30A_bready_o                   => jesd_mode30_aximm_c_to_w(0).bready,
    jesd_mode30A_bresp_i                    => jesd_mode30_aximm_w_to_c(0).bresp,
    jesd_mode30A_arvalid_o                  => jesd_mode30_aximm_c_to_w(0).arvalid,
    jesd_mode30A_arready_i                  => jesd_mode30_aximm_w_to_c(0).arready,
    unsigned(jesd_mode30A_araddr_o)         => jesd_mode30_aximm_c_to_w(0).araddr(5 downto 2),
    jesd_mode30A_arprot_o                   => jesd_mode30_aximm_c_to_w(0).arprot,
    jesd_mode30A_rvalid_i                   => jesd_mode30_aximm_w_to_c(0).rvalid,
    jesd_mode30A_rready_o                   => jesd_mode30_aximm_c_to_w(0).rready,
    jesd_mode30A_rdata_i                    => jesd_mode30_aximm_w_to_c(0).rdata,
    jesd_mode30A_rresp_i                    => jesd_mode30_aximm_w_to_c(0).rresp,

    jesd_mode30B_awvalid_o                  => jesd_mode30_aximm_c_to_w(1).awvalid,
    jesd_mode30B_awready_i                  => jesd_mode30_aximm_w_to_c(1).awready,
    unsigned(jesd_mode30B_awaddr_o)         => jesd_mode30_aximm_c_to_w(1).awaddr(5 downto 2),
    jesd_mode30B_awprot_o                   => jesd_mode30_aximm_c_to_w(1).awprot,
    jesd_mode30B_wvalid_o                   => jesd_mode30_aximm_c_to_w(1).wvalid,
    jesd_mode30B_wready_i                   => jesd_mode30_aximm_w_to_c(1).wready,
    jesd_mode30B_wdata_o                    => jesd_mode30_aximm_c_to_w(1).wdata,
    jesd_mode30B_wstrb_o                    => open,
    jesd_mode30B_bvalid_i                   => jesd_mode30_aximm_w_to_c(1).bvalid,
    jesd_mode30B_bready_o                   => jesd_mode30_aximm_c_to_w(1).bready,
    jesd_mode30B_bresp_i                    => jesd_mode30_aximm_w_to_c(1).bresp,
    jesd_mode30B_arvalid_o                  => jesd_mode30_aximm_c_to_w(1).arvalid,
    jesd_mode30B_arready_i                  => jesd_mode30_aximm_w_to_c(1).arready,
    unsigned(jesd_mode30B_araddr_o)         => jesd_mode30_aximm_c_to_w(1).araddr(5 downto 2),
    jesd_mode30B_arprot_o                   => jesd_mode30_aximm_c_to_w(1).arprot,
    jesd_mode30B_rvalid_i                   => jesd_mode30_aximm_w_to_c(1).rvalid,
    jesd_mode30B_rready_o                   => jesd_mode30_aximm_c_to_w(1).rready,
    jesd_mode30B_rdata_i                    => jesd_mode30_aximm_w_to_c(1).rdata,
    jesd_mode30B_rresp_i                    => jesd_mode30_aximm_w_to_c(1).rresp,

    dbe_input_processor_awvalid_o           => dbe_input_processor_aximm_c_to_w.awvalid,
    dbe_input_processor_awready_i           => dbe_input_processor_aximm_w_to_c.awready,
    unsigned(dbe_input_processor_awaddr_o)  => dbe_input_processor_aximm_c_to_w.awaddr(10 downto 2),
    dbe_input_processor_awprot_o            => dbe_input_processor_aximm_c_to_w.awprot,
    dbe_input_processor_wvalid_o            => dbe_input_processor_aximm_c_to_w.wvalid,
    dbe_input_processor_wready_i            => dbe_input_processor_aximm_w_to_c.wready,
    dbe_input_processor_wdata_o             => dbe_input_processor_aximm_c_to_w.wdata,
    dbe_input_processor_wstrb_o             => dbe_input_processor_aximm_c_to_w.wstrb,
    dbe_input_processor_bvalid_i            => dbe_input_processor_aximm_w_to_c.bvalid,
    dbe_input_processor_bready_o            => dbe_input_processor_aximm_c_to_w.bready,
    dbe_input_processor_bresp_i             => dbe_input_processor_aximm_w_to_c.bresp,
    dbe_input_processor_arvalid_o           => dbe_input_processor_aximm_c_to_w.arvalid,
    dbe_input_processor_arready_i           => dbe_input_processor_aximm_w_to_c.arready,
    unsigned(dbe_input_processor_araddr_o)  => dbe_input_processor_aximm_c_to_w.araddr(10 downto 2),
    dbe_input_processor_arprot_o            => dbe_input_processor_aximm_c_to_w.arprot,
    dbe_input_processor_rvalid_i            => dbe_input_processor_aximm_w_to_c.rvalid,
    dbe_input_processor_rready_o            => dbe_input_processor_aximm_c_to_w.rready,
    dbe_input_processor_rdata_i             => dbe_input_processor_aximm_w_to_c.rdata,
    dbe_input_processor_rresp_i             => dbe_input_processor_aximm_w_to_c.rresp,

    fft_processor_awvalid_o                 => fft_processor_aximm_c_to_w.awvalid,
    fft_processor_awready_i                 => fft_processor_aximm_w_to_c.awready,
    unsigned(fft_processor_awaddr_o)        => fft_processor_aximm_c_to_w.awaddr(4 downto 2),
    fft_processor_awprot_o                  => fft_processor_aximm_c_to_w.awprot,
    fft_processor_wvalid_o                  => fft_processor_aximm_c_to_w.wvalid,
    fft_processor_wready_i                  => fft_processor_aximm_w_to_c.wready,
    fft_processor_wdata_o                   => fft_processor_aximm_c_to_w.wdata,
    fft_processor_wstrb_o                   => fft_processor_aximm_c_to_w.wstrb,
    fft_processor_bvalid_i                  => fft_processor_aximm_w_to_c.bvalid,
    fft_processor_bready_o                  => fft_processor_aximm_c_to_w.bready,
    fft_processor_bresp_i                   => fft_processor_aximm_w_to_c.bresp,
    fft_processor_arvalid_o                 => fft_processor_aximm_c_to_w.arvalid,
    fft_processor_arready_i                 => fft_processor_aximm_w_to_c.arready,
    unsigned(fft_processor_araddr_o)        => fft_processor_aximm_c_to_w.araddr(4 downto 2),
    fft_processor_arprot_o                  => fft_processor_aximm_c_to_w.arprot,
    fft_processor_rvalid_i                  => fft_processor_aximm_w_to_c.rvalid,
    fft_processor_rready_o                  => fft_processor_aximm_c_to_w.rready,
    fft_processor_rdata_i                   => fft_processor_aximm_w_to_c.rdata,
    fft_processor_rresp_i                   => fft_processor_aximm_w_to_c.rresp,
      
    nci_processor_awvalid_o                 => nci_processor_aximm_c_to_w.awvalid,
    nci_processor_awready_i                 => nci_processor_aximm_w_to_c.awready,
    unsigned(nci_processor_awaddr_o)        => nci_processor_aximm_c_to_w.awaddr(5 downto 2),
    nci_processor_awprot_o                  => nci_processor_aximm_c_to_w.awprot,
    nci_processor_wvalid_o                  => nci_processor_aximm_c_to_w.wvalid,
    nci_processor_wready_i                  => nci_processor_aximm_w_to_c.wready,
    nci_processor_wdata_o                   => nci_processor_aximm_c_to_w.wdata,
    nci_processor_wstrb_o                   => nci_processor_aximm_c_to_w.wstrb,
    nci_processor_bvalid_i                  => nci_processor_aximm_w_to_c.bvalid,
    nci_processor_bready_o                  => nci_processor_aximm_c_to_w.bready,
    nci_processor_bresp_i                   => nci_processor_aximm_w_to_c.bresp,
    nci_processor_arvalid_o                 => nci_processor_aximm_c_to_w.arvalid,
    nci_processor_arready_i                 => nci_processor_aximm_w_to_c.arready,
    unsigned(nci_processor_araddr_o)        => nci_processor_aximm_c_to_w.araddr(5 downto 2),
    nci_processor_arprot_o                  => nci_processor_aximm_c_to_w.arprot,
    nci_processor_rvalid_i                  => nci_processor_aximm_w_to_c.rvalid,
    nci_processor_rready_o                  => nci_processor_aximm_c_to_w.rready,
    nci_processor_rdata_i                   => nci_processor_aximm_w_to_c.rdata,
    nci_processor_rresp_i                   => nci_processor_aximm_w_to_c.rresp,

    fpga_ver_awvalid_o                      => fpga_ver_aximm_c_to_w.awvalid,
    fpga_ver_awready_i                      => fpga_ver_aximm_w_to_c.awready,
    unsigned(fpga_ver_awaddr_o)             => fpga_ver_aximm_c_to_w.awaddr(10 downto 2),
    fpga_ver_awprot_o                       => fpga_ver_aximm_c_to_w.awprot,
    fpga_ver_wvalid_o                       => fpga_ver_aximm_c_to_w.wvalid,
    fpga_ver_wready_i                       => fpga_ver_aximm_w_to_c.wready,
    fpga_ver_wdata_o                        => fpga_ver_aximm_c_to_w.wdata,
    fpga_ver_wstrb_o                        => fpga_ver_aximm_c_to_w.wstrb,
    fpga_ver_bvalid_i                       => fpga_ver_aximm_w_to_c.bvalid,
    fpga_ver_bready_o                       => fpga_ver_aximm_c_to_w.bready,
    fpga_ver_bresp_i                        => fpga_ver_aximm_w_to_c.bresp,
    fpga_ver_arvalid_o                      => fpga_ver_aximm_c_to_w.arvalid,
    fpga_ver_arready_i                      => fpga_ver_aximm_w_to_c.arready,
    unsigned(fpga_ver_araddr_o)             => fpga_ver_aximm_c_to_w.araddr(10 downto 2),
    fpga_ver_arprot_o                       => fpga_ver_aximm_c_to_w.arprot,
    fpga_ver_rvalid_i                       => fpga_ver_aximm_w_to_c.rvalid,
    fpga_ver_rready_o                       => fpga_ver_aximm_c_to_w.rready,
    fpga_ver_rdata_i                        => fpga_ver_aximm_w_to_c.rdata,
    fpga_ver_rresp_i                        => fpga_ver_aximm_w_to_c.rresp,

    datacollector_awvalid_o                 => datacollector_aximm_c_to_w.awvalid,
    datacollector_awready_i                 => datacollector_aximm_w_to_c.awready,
    unsigned(datacollector_awaddr_o)        => datacollector_aximm_c_to_w.awaddr(7 downto 2),
    datacollector_awprot_o                  => datacollector_aximm_c_to_w.awprot,
    datacollector_wvalid_o                  => datacollector_aximm_c_to_w.wvalid,
    datacollector_wready_i                  => datacollector_aximm_w_to_c.wready,
    datacollector_wdata_o                   => datacollector_aximm_c_to_w.wdata,
    datacollector_wstrb_o                   => datacollector_aximm_c_to_w.wstrb,
    datacollector_bvalid_i                  => datacollector_aximm_w_to_c.bvalid,
    datacollector_bready_o                  => datacollector_aximm_c_to_w.bready,
    datacollector_bresp_i                   => datacollector_aximm_w_to_c.bresp,
    datacollector_arvalid_o                 => datacollector_aximm_c_to_w.arvalid,
    datacollector_arready_i                 => datacollector_aximm_w_to_c.arready,
    unsigned(datacollector_araddr_o)        => datacollector_aximm_c_to_w.araddr(7 downto 2),
    datacollector_arprot_o                  => datacollector_aximm_c_to_w.arprot,
    datacollector_rvalid_i                  => datacollector_aximm_w_to_c.rvalid,
    datacollector_rready_o                  => datacollector_aximm_c_to_w.rready,
    datacollector_rdata_i                   => datacollector_aximm_w_to_c.rdata,
    datacollector_rresp_i                   => datacollector_aximm_w_to_c.rresp,

    SubG0_awvalid_o                         => subg0_aximm_c_to_w.awvalid,
    SubG0_awready_i                         => subg0_aximm_w_to_c.awready,
    unsigned(SubG0_awaddr_o)                => subg0_aximm_c_to_w.awaddr(15 downto 2),
    SubG0_awprot_o                          => subg0_aximm_c_to_w.awprot,
    SubG0_wvalid_o                          => subg0_aximm_c_to_w.wvalid,
    SubG0_wready_i                          => subg0_aximm_w_to_c.wready,
    SubG0_wdata_o                           => subg0_aximm_c_to_w.wdata,
    SubG0_wstrb_o                           => subg0_aximm_c_to_w.wstrb,
    SubG0_bvalid_i                          => subg0_aximm_w_to_c.bvalid,
    SubG0_bready_o                          => subg0_aximm_c_to_w.bready,
    SubG0_bresp_i                           => subg0_aximm_w_to_c.bresp,
    SubG0_arvalid_o                         => subg0_aximm_c_to_w.arvalid,
    SubG0_arready_i                         => subg0_aximm_w_to_c.arready,
    unsigned(SubG0_araddr_o)                => subg0_aximm_c_to_w.araddr(15 downto 2),
    SubG0_arprot_o                          => subg0_aximm_c_to_w.arprot,
    SubG0_rvalid_i                          => subg0_aximm_w_to_c.rvalid,
    SubG0_rready_o                          => subg0_aximm_c_to_w.rready,
    SubG0_rdata_i                           => subg0_aximm_w_to_c.rdata,
    SubG0_rresp_i                           => subg0_aximm_w_to_c.rresp,

    ClockCheck_awvalid_o                    => ClockCheck_aximm_c_to_w.awvalid,
    ClockCheck_awready_i                    => ClockCheck_aximm_w_to_c.awready,
    unsigned(ClockCheck_awaddr_o)           => ClockCheck_aximm_c_to_w.awaddr(5 downto 2),
    ClockCheck_awprot_o                     => ClockCheck_aximm_c_to_w.awprot,
    ClockCheck_wvalid_o                     => ClockCheck_aximm_c_to_w.wvalid,
    ClockCheck_wready_i                     => ClockCheck_aximm_w_to_c.wready,
    ClockCheck_wdata_o                      => ClockCheck_aximm_c_to_w.wdata,
    ClockCheck_wstrb_o                      => ClockCheck_aximm_c_to_w.wstrb,
    ClockCheck_bvalid_i                     => ClockCheck_aximm_w_to_c.bvalid,
    ClockCheck_bready_o                     => ClockCheck_aximm_c_to_w.bready,
    ClockCheck_bresp_i                      => ClockCheck_aximm_w_to_c.bresp,
    ClockCheck_arvalid_o                    => ClockCheck_aximm_c_to_w.arvalid,
    ClockCheck_arready_i                    => ClockCheck_aximm_w_to_c.arready,
    unsigned(ClockCheck_araddr_o)           => ClockCheck_aximm_c_to_w.araddr(5 downto 2),
    ClockCheck_arprot_o                     => ClockCheck_aximm_c_to_w.arprot,
    ClockCheck_rvalid_i                     => ClockCheck_aximm_w_to_c.rvalid,
    ClockCheck_rready_o                     => ClockCheck_aximm_c_to_w.rready,
    ClockCheck_rdata_i                      => ClockCheck_aximm_w_to_c.rdata,
    ClockCheck_rresp_i                      => ClockCheck_aximm_w_to_c.rresp,

    eth_mac_ip_awvalid_o                    => o_eth_mac_ip_aximm_c_to_w.awvalid,
    eth_mac_ip_awready_i                    => i_eth_mac_ip_aximm_w_to_c.awready,
    unsigned(eth_mac_ip_awaddr_o)           => o_eth_mac_ip_aximm_c_to_w.awaddr(17 downto 2),
    eth_mac_ip_awprot_o                     => o_eth_mac_ip_aximm_c_to_w.awprot,
    eth_mac_ip_wvalid_o                     => o_eth_mac_ip_aximm_c_to_w.wvalid,
    eth_mac_ip_wready_i                     => i_eth_mac_ip_aximm_w_to_c.wready,
    eth_mac_ip_wdata_o                      => o_eth_mac_ip_aximm_c_to_w.wdata,
    eth_mac_ip_wstrb_o                      => o_eth_mac_ip_aximm_c_to_w.wstrb,
    eth_mac_ip_bvalid_i                     => i_eth_mac_ip_aximm_w_to_c.bvalid,
    eth_mac_ip_bready_o                     => o_eth_mac_ip_aximm_c_to_w.bready,
    eth_mac_ip_bresp_i                      => i_eth_mac_ip_aximm_w_to_c.bresp,
    eth_mac_ip_arvalid_o                    => o_eth_mac_ip_aximm_c_to_w.arvalid,
    eth_mac_ip_arready_i                    => i_eth_mac_ip_aximm_w_to_c.arready,
    unsigned(eth_mac_ip_araddr_o)           => o_eth_mac_ip_aximm_c_to_w.araddr(17 downto 2),
    eth_mac_ip_arprot_o                     => o_eth_mac_ip_aximm_c_to_w.arprot,
    eth_mac_ip_rvalid_i                     => i_eth_mac_ip_aximm_w_to_c.rvalid,
    eth_mac_ip_rready_o                     => o_eth_mac_ip_aximm_c_to_w.rready,
    eth_mac_ip_rdata_i                      => i_eth_mac_ip_aximm_w_to_c.rdata,
    eth_mac_ip_rresp_i                      => i_eth_mac_ip_aximm_w_to_c.rresp,

    -- AXI-4 lite bus dbe_switch
    dbe_switch_awvalid_o                    => switch_aximm_c_to_w.awvalid,
    dbe_switch_awready_i                    => switch_aximm_w_to_c.awready,
    unsigned(dbe_switch_awaddr_o)           => switch_aximm_c_to_w.awaddr(11 downto 2),
    dbe_switch_awprot_o                     => switch_aximm_c_to_w.awprot,
    dbe_switch_wvalid_o                     => switch_aximm_c_to_w.wvalid,
    dbe_switch_wready_i                     => switch_aximm_w_to_c.wready,
    dbe_switch_wdata_o                      => switch_aximm_c_to_w.wdata,
    dbe_switch_wstrb_o                      => switch_aximm_c_to_w.wstrb,
    dbe_switch_bvalid_i                     => switch_aximm_w_to_c.bvalid,
    dbe_switch_bready_o                     => switch_aximm_c_to_w.bready,
    dbe_switch_bresp_i                      => switch_aximm_w_to_c.bresp,
    dbe_switch_arvalid_o                    => switch_aximm_c_to_w.arvalid,
    dbe_switch_arready_i                    => switch_aximm_w_to_c.arready,
    unsigned(dbe_switch_araddr_o)           => switch_aximm_c_to_w.araddr(11 downto 2),
    dbe_switch_arprot_o                     => switch_aximm_c_to_w.arprot,
    dbe_switch_rvalid_i                     => switch_aximm_w_to_c.rvalid,
    dbe_switch_rready_o                     => switch_aximm_c_to_w.rready,
    dbe_switch_rdata_i                      => switch_aximm_w_to_c.rdata,
    dbe_switch_rresp_i                      => switch_aximm_w_to_c.rresp,

    -- AXI-4 lite bus output_packetizer1
    output_packetizer1_awvalid_o            => output_packetizer1_aximm_c_to_w.awvalid,
    output_packetizer1_awready_i            => output_packetizer1_aximm_w_to_c.awready,
    unsigned(output_packetizer1_awaddr_o)   => output_packetizer1_aximm_c_to_w.awaddr(12 downto 2),
    output_packetizer1_awprot_o             => output_packetizer1_aximm_c_to_w.awprot,
    output_packetizer1_wvalid_o             => output_packetizer1_aximm_c_to_w.wvalid,
    output_packetizer1_wready_i             => output_packetizer1_aximm_w_to_c.wready,
    output_packetizer1_wdata_o              => output_packetizer1_aximm_c_to_w.wdata,
    output_packetizer1_wstrb_o              => output_packetizer1_aximm_c_to_w.wstrb,
    output_packetizer1_bvalid_i             => output_packetizer1_aximm_w_to_c.bvalid,
    output_packetizer1_bready_o             => output_packetizer1_aximm_c_to_w.bready,
    output_packetizer1_bresp_i              => output_packetizer1_aximm_w_to_c.bresp,
    output_packetizer1_arvalid_o            => output_packetizer1_aximm_c_to_w.arvalid,
    output_packetizer1_arready_i            => output_packetizer1_aximm_w_to_c.arready,
    unsigned(output_packetizer1_araddr_o)   => output_packetizer1_aximm_c_to_w.araddr(12 downto 2),
    output_packetizer1_arprot_o             => output_packetizer1_aximm_c_to_w.arprot,
    output_packetizer1_rvalid_i             => output_packetizer1_aximm_w_to_c.rvalid,
    output_packetizer1_rready_o             => output_packetizer1_aximm_c_to_w.rready,
    output_packetizer1_rdata_i              => output_packetizer1_aximm_w_to_c.rdata,
    output_packetizer1_rresp_i              => output_packetizer1_aximm_w_to_c.rresp
  );


end architecture dbe_proto_top_1_0_arch;
