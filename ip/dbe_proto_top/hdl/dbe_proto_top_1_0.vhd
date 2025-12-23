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
      g_nci_fft_size                : integer := 8192;
      g_use_patented                : boolean := false;
      g_modules_to_include          : std_logic_vector(15 downto 0);
      -- Bit0 = JESD Enable 0
      -- Bit1 = JESD Enable 1
      -- Bit2 = DBE Input Enable
      -- Bit3 = FFT/NCI Spec Analyzer Enable
      -- Bit4 = Jesd Datacollector Enable 
      -- Bit5 = Subband Generator Enable
      -- Bit6 = DBE Switch
      -- Bit7 = Output Packetizer 0 Enable
      -- Bit8 = Output Packetizer 1 Enable

      --g_output_samples_wide         : integer := 16;
      g_ddr_address_width           : integer := 33

  );
  port(
      -- no defined clock
      i_pps_no_clock                : in std_logic;

      i_dsp_pll_lock                : in std_logic;
      i_jesd_fpga_pll_lock          : in std_logic;
      i_sys_pll_lock                : in std_logic_vector(3 downto 0);
      i_jesd_locked_to_ref          : in std_logic_vector(1 downto 0);
      i_jesd_locked_to_data         : in std_logic_vector(1 downto 0);
      -- i_j204_rx_clk clock domain!
			i_j204_phy_clk                : in std_logic_vector(1 downto 0);             -- 425Mhz From PHY
      i_j204_phy_data               : in slv_array(1 downto 0)(255 downto 0); -- needs to be parsed from Intel's phy interface!
      i_j204_phy_data_ready         : in slv_array(1 downto 0)(7 downto 0);
      i_j204_status                 : in std_logic_vector(31 downto 0); -- bits 15 downto 8 and 31 downto 24 are on phyclk 1, bits 23 downto 16 and bit 7 downto 0 are on phy clk 0
      o_j204_phy_reset              : out std_logic_vector(1 downto 0); 

      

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
      i_dsp_clk625_lock             : in std_logic;
      i_clk525                      : in std_logic; -- slower clock for data collector, and a bit more timing margin.
      --i_dsp_reset                   : in std_logic

      --------------------
      -- All Eth MAC IP Regs
      --------------------
      o_eth_ip_if_aximm_c_to_w         : out t_axi_mm_lite32_c_to_w;
      i_eth_ip_if_aximm_w_to_c         : in  t_axi_mm_lite32_w_to_c;

      --------------------
      -- 400G Eth MAC 0
      --------------------
      -- Clock/Reset
      i_eth_mac_400g_0_if_clk_pll_lock  : in  std_logic;
      i_eth_mac_400g_0_if_clk           : in  std_logic;
      i_eth_mac_400g_0_if_clk_srst      : in  std_logic;

      -- Seg Bus Interfaces
      i_eth_mac_400g_0_tx_mac_ready     : in  std_logic;
      o_eth_mac_400g_0_seg_bus_tx_if    : out seg_bus_if_record(data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                                                    inframe(num_segs-1 downto 0),
                                                    eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0));
      i_eth_mac_400g_0_seg_bus_rx_if    : in  seg_bus_if_record(data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                                                    inframe(num_segs-1 downto 0),
                                                    eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0));
      i_eth_mac_400g_0_seg_bus_rx_abort : in  std_logic_vector;

      --------------------
      -- 400G Eth MAC 1
      --------------------
      -- Clock/Reset
      i_eth_mac_400g_1_if_clk_pll_lock  : in  std_logic;
      i_eth_mac_400g_1_if_clk           : in  std_logic;
      i_eth_mac_400g_1_if_clk_srst      : in  std_logic;

      -- Seg Bus Interfaces
      i_eth_mac_400g_1_tx_mac_ready     : in  std_logic;
      o_eth_mac_400g_1_seg_bus_tx_if    : out seg_bus_if_record(data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                                                    inframe(num_segs-1 downto 0),
                                                    eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0));
      i_eth_mac_400g_1_seg_bus_rx_if    : in  seg_bus_if_record(data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                                                    inframe(num_segs-1 downto 0),
                                                    eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0));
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
constant c_sample_width                 : integer := 12;
constant c_output_samples_wide          : integer := 16;
constant c_jesd_input_mux_cnt           : integer := 1;
constant c_input_processor_cnt          : integer := 2;
constant c_jesd_count                   : integer := c_input_processor_cnt/2;
constant c_jesd_out_dlen                : integer := c_output_samples_wide*(2*c_sample_width);
constant c_jesd_out_tstrb_len           : integer := c_jesd_out_dlen/8; --integer(ceil(real(c_jesd_out_dlen)/8.0));


signal jesd_axis                        : t_array_axi_s_c_to_w(c_jesd_count-1 downto 0)(tdata((c_jesd_out_dlen)-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal jesd_axis_tready                 : t_array_axi_s_w_to_c(c_jesd_count-1 downto 0);
signal jesd_axis_to_fft                 : t_array_axi_s_c_to_w(c_jesd_count-1 downto 0)(tdata((c_jesd_out_dlen)-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal jesd_axis_to_fft_tready          : t_array_axi_s_w_to_c(c_jesd_count-1 downto 0);
signal jesd_axis_to_dc                  : t_array_axi_s_c_to_w(c_jesd_count-1 downto 0)(tdata((c_jesd_out_dlen)-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal jesd_axis_to_dc_tready           : t_array_axi_s_w_to_c(c_jesd_count-1 downto 0);
signal jesd_axis_to_subg                : t_array_axi_s_c_to_w(c_jesd_count-1 downto 0)(tdata((c_jesd_out_dlen)-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal jesd_axis_to_subg_tready         : t_array_axi_s_w_to_c(c_jesd_count-1 downto 0);


constant c_fftout_sample_width          : integer := 18;
constant c_fftout_data_width            : integer := c_fftout_sample_width*2*c_output_samples_wide;
constant c_fftout_tstrb_tkeep_length    : integer := integer(ceil(real(c_fftout_data_width)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
constant c_fftout_tuser_width           : integer := 1;

signal fft_out_axis                     : t_axi_s_c_to_w(tdata(c_fftout_data_width-1 downto 0),tstrb(c_fftout_tstrb_tkeep_length-1 downto 0),tkeep(c_fftout_tstrb_tkeep_length-1 downto 0),tid(0 downto 0),tuser(c_fftout_tuser_width-1 downto 0),tdest(0 downto 0));
signal fft_out_axis_tr                  : t_axi_s_w_to_c;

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

signal output_packetizer0_aximm_c_to_w  : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal output_packetizer0_aximm_w_to_c  : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

signal output_packetizer1_aximm_c_to_w  : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal output_packetizer1_aximm_w_to_c  : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

constant c_nci_accum_width              : integer := 52;
signal speca_out                        : t_axi_s_c_to_w(tdata(31 downto 0),tstrb(3 downto 0),tkeep(3 downto 0),tid(0 downto 0),tuser(c_fftout_tuser_width-1 downto 0),tdest(0 downto 0)); -- @suppress "Signal speca_out is never read"

signal dsp_reset                        : std_logic;
signal clk525_reset                     : std_logic;

signal j204_phy_reset                   : std_logic_vector(1 downto 0);

signal j204_frame_reset                 : std_logic;
signal j204c_rx_avst_data               : slv_array(1 downto 0)(479 downto 0);
signal j204c_rx_avst_valid              : std_logic_vector(1 downto 0);
signal j204c_link_ready                 : std_logic_vector(1 downto 0);
signal j204c_rx_cmd_valid               : std_logic_vector(1 downto 0);

signal validated_pps                    : std_logic_vector(1 downto 0); -- @suppress "Signal validated_pps is never read"


constant c_num_switch_ports             : natural := 4;

-- Port 0 - Eth MAC 0
  constant c_port0_ing_allowed            : std_logic := '1';
  constant c_port0_hairpin_allowed        : std_logic := '0';
  constant c_port0_egr_allowed            : std_logic := '1';

  -- Port 1 - Eth MAC 1
  constant c_port1_ing_allowed            : std_logic := '1';
  constant c_port1_hairpin_allowed        : std_logic := '0';
  constant c_port1_egr_allowed            : std_logic := '1';

  -- Port 2 - Output Packetizer 0 (Ingress Only)
  constant c_port2_ing_allowed            : std_logic := '1';
  constant c_port2_hairpin_allowed        : std_logic := '0';
  constant c_port2_egr_allowed            : std_logic := '0';

  -- Port 3 - Output Packetizer 1 (Ingress Only)
  constant c_port3_ing_allowed            : std_logic := '1';
  constant c_port3_hairpin_allowed        : std_logic := '0';
  constant c_port3_egr_allowed            : std_logic := '0';

  constant c_switch_ports_ing_allowed     : std_logic_vector(c_num_switch_ports - 1 downto 0) := c_port3_ing_allowed     & c_port2_ing_allowed     & c_port1_ing_allowed     & c_port0_ing_allowed;
  constant c_switch_ports_hairpin_allowed : std_logic_vector(c_num_switch_ports - 1 downto 0) := c_port3_hairpin_allowed & c_port2_hairpin_allowed & c_port1_hairpin_allowed & c_port0_hairpin_allowed;
  constant c_switch_ports_egr_allowed     : std_logic_vector(c_num_switch_ports - 1 downto 0) := c_port3_egr_allowed     & c_port2_egr_allowed     & c_port1_egr_allowed     & c_port0_egr_allowed;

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
signal output_packetizer0_dest_ready    : std_logic;
signal output_packetizer0_seg_bus_if    : seg_bus_if_record(
                                            data(i_eth_mac_400g_0_seg_bus_rx_if.data'range)(i_eth_mac_400g_0_seg_bus_rx_if.data(0)'range),
                                            inframe(i_eth_mac_400g_0_seg_bus_rx_if.inframe'range),
                                            eop_empty(i_eth_mac_400g_0_seg_bus_rx_if.eop_empty'range)(i_eth_mac_400g_0_seg_bus_rx_if.eop_empty(0)'range)
                                          );
signal output_packetizer0_meta_valid    : std_logic;
signal output_packetizer0_meta_stream_id: std_logic_vector(c_stream_config_null.stream_id'range);

signal output_packetizer1_dest_ready    : std_logic;
signal output_packetizer1_seg_bus_if    : seg_bus_if_record(
                                            data(i_eth_mac_400g_0_seg_bus_rx_if.data'range)(i_eth_mac_400g_0_seg_bus_rx_if.data(0)'range),
                                            inframe(i_eth_mac_400g_0_seg_bus_rx_if.inframe'range),
                                            eop_empty(i_eth_mac_400g_0_seg_bus_rx_if.eop_empty'range)(i_eth_mac_400g_0_seg_bus_rx_if.eop_empty(0)'range)
                                          );
signal output_packetizer1_meta_valid    : std_logic;
signal output_packetizer1_meta_stream_id: std_logic_vector(c_stream_config_null.stream_id'range);

signal fft_in_data                      : std_logic_vector(c_jesd_out_dlen-1 downto 0); -- @suppress "Signal fft_in_data is never read"
signal fft_in_tvalid                    : std_logic; -- @suppress "Signal fft_in_tvalid is never read"
signal fft_in_tready                    : std_logic; -- @suppress "Signal fft_in_tready is never read"
signal fft_in_tstart                    : std_logic; -- @suppress "Signal fft_in_tstart is never read"

signal fft_out_data                     : std_logic_vector(c_fftout_data_width-1 downto 0); -- @suppress "Signal fft_out_data is never read"
signal fft_out_tvalid                   : std_logic; -- @suppress "Signal fft_out_tvalid is never read"
signal fft_out_tready                   : std_logic; -- @suppress "Signal fft_out_tready is never read"
signal fft_out_tstart                    : std_logic; -- @suppress "Signal fft_out_tstart is never read"

constant c_subg_output_sample_width     : integer := 18;
constant c_subg_out_dlen                : integer := c_output_samples_wide*(2*c_subg_output_sample_width);
constant c_subg_out_tstrb_len           : integer := c_subg_out_dlen/8; --integer(ceil(real(c_jesd_out_dlen)/8.0));

signal subg_message_axis                : t_axi_s_c_to_w(tdata(c_subg_out_dlen-1 downto 0),tstrb(c_subg_out_tstrb_len-1 downto 0),tkeep(c_subg_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal subg_message_axis_tready         : t_axi_s_w_to_c;

-- This component is for the siriushdl_private subband generator which is not opensource due to patented content.
component dbe_subband_generator_1_0 -- @suppress "Component declaration 'dbe_subband_generator_1_0' has none or multiple matching entity declarations"
  generic(
    g_fft_size                       : integer := 8192;
    g_ifft_size                      : integer := 512;
    g_samples_wide                   : integer := 16;
    g_input_bits_per_sample          : integer := 12;
    g_fft_output_bits                : integer := 18;
    g_num_ifft_blocks                : integer := 4;
    g_overlap_buff_check_headers     : boolean := true;
    g_overlap_buff_obuf_size         : integer := 32;
    g_overlap_buff_cb_depth_log2     : integer := 11;
    g_arbmux_async_fifo              : boolean := true;
    g_arbmux_data_buffsize           : natural := 1024;
    g_arbmux_meta_buffsize           : natural := 32;
    g_arbmux_data_almost_full_thresh : natural := 128;
    g_arbmux_meta_almost_full_thresh : natural := 8
  );
  port(
    i_aximm_clock                       : in  std_logic;
    i_aximm_reset                       : in  std_logic;
    i_aximm_c_to_w                      : in  t_axi_mm_lite32_c_to_w;
    o_aximm_w_to_c                      : out t_axi_mm_lite32_w_to_c;
    i_dsp550_clk                        : in  std_logic;
    i_inputmessage_axis_from_input_proc : in  t_axi_s_c_to_w(tdata((2*g_samples_wide*g_input_bits_per_sample)-1 downto 0),tstrb(((2*g_samples_wide*g_input_bits_per_sample)/8)-1 downto 0),tkeep(((2*g_samples_wide*g_input_bits_per_sample)/8)-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
    o_inputmessage_axis_tready          : out t_axi_s_w_to_c;
    i_dsp625_clk                        : in  std_logic;
    o_fftin_debug                       : out t_axi_s_c_to_w(tdata((2*g_samples_wide*g_input_bits_per_sample)-1 downto 0),tstrb(((2*g_samples_wide*g_input_bits_per_sample)/8)-1 downto 0),tkeep(((2*g_samples_wide*g_input_bits_per_sample)/8)-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
    o_dbg_fftout_tdata                  : out std_logic_vector((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_fftout_tvalid                 : out std_logic;
    o_dbg_fftout_tlast                  : out std_logic;
    o_dbg_iq_axis_tdata                 : out std_logic_vector((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_iq_axis_tvalid                : out std_logic;
    o_dbg_iq_axis_tlast                 : out std_logic;
    o_dbg_ifftproc_in_tdata             : out slv_array(g_num_ifft_blocks-1 downto 0)((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_ifftproc_in_tvalid            : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_ifftproc_in_tlast             : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_ifftin_axis_tdata             : out slv_array(g_num_ifft_blocks-1 downto 0)((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_ifftin_axis_tvalid            : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_ifftin_axis_tlast             : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_ifft_axis_tdata               : out slv_array(g_num_ifft_blocks-1 downto 0)((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_ifft_axis_tvalid              : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_ifft_axis_tlast               : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_dec_tdata                     : out slv_array(g_num_ifft_blocks-1 downto 0)((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_dec_tvalid                    : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_dec_tlast                     : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_nco_tdata                     : out slv_array(g_num_ifft_blocks-1 downto 0)((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_nco_tvalid                    : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_nco_tlast                     : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_ifftproc_tdata                : out slv_array(g_num_ifft_blocks-1 downto 0)((g_fft_output_bits*2*g_samples_wide)-1 downto 0);
    o_dbg_ifftproc_tvalid               : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    o_dbg_ifftproc_tlast                : out std_logic_vector(g_num_ifft_blocks-1 downto 0);
    i_eth_clk                           : in  std_logic;
    o_output_axis                       : out t_axi_s_c_to_w(tdata((2*g_samples_wide*g_fft_output_bits)-1 downto 0),tstrb(((2*g_samples_wide*g_fft_output_bits)/8)-1 downto 0),tkeep(((2*g_samples_wide*g_fft_output_bits)/8)-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
    i_output_axis_tready                : in  t_axi_s_w_to_c
  );
end component dbe_subband_generator_1_0;
begin
assert c_jesd_count=1 report "Only 2 JESD channels are supported in this version of dbe_proto_top!" severity failure;

o_j204_phy_reset <= j204_phy_reset;

jmode_gen : for idx in 0 to 1 generate

begin
  ti_jmode_gen : if g_modules_to_include(idx)='1' generate
    jesd_input_inst : entity siriushdl.jesd_ti_jmode30_1_0
      generic map(
        g_lane_fifo_size      => 1024,
        g_lane_fifo_start_margin => 16,
        g_lane_fifo_error_margin => 4,
        g_sh_lock_threshold   => 64,
        g_sh_unlock_threshold => 16
      )
      port map(
        i_phy_clk             => i_j204_phy_clk(idx),
        i_phy_clk_reset       => j204_phy_reset(idx),
        i_data_from_phy       => i_j204_phy_data(idx),
        i_data_from_phy_valid => i_j204_phy_data_ready(idx),
        i_sys_ref             => i_sys_ref,
        i_j204_rx_clk         => i_j204_frame_clk,
        o_jesd_status         => open,   -- this is tied off in the other block.
        i_jesd_reset          => j204_frame_reset,
        o_j204c_rx_avst_data  => j204c_rx_avst_data(idx),
        o_j204c_rx_avst_valid => j204c_rx_avst_valid(idx),
        o_j204c_link_ready    => j204c_link_ready(idx),
        o_j204c_rx_cmd_valid  => j204c_rx_cmd_valid(idx),
        i_aximm_clk           => i_aximm_clk,
        i_aximm_reset         => i_aximm_reset,
        i_aximm_c_to_w        => jesd_mode30_aximm_c_to_w(idx),
        o_aximm_w_to_c        => jesd_mode30_aximm_w_to_c(idx)
      );
    else generate
      bypass_jmode : entity siriushdl.aximm_bypass_1_0
        port map(
          i_axi_mm_clk          => i_aximm_clk,
          i_axi_mm_reset        => i_aximm_reset,
          i_axi_mm_c_to_w       => jesd_mode30_aximm_c_to_w(idx),
          o_axi_mm_w_to_c       => jesd_mode30_aximm_w_to_c(idx),
          i_axi_mm_fake_rd_data => x"DEAD0001"
        );
      j204c_rx_cmd_valid(idx)   <= '0';
      j204c_link_ready(idx)     <= '0';
      j204c_rx_avst_valid(idx)  <= '0';
      j204c_rx_avst_data(idx)   <= (others => '0');
    end generate;
end generate jmode_gen; 
 
use_dbe_input_proc : if g_modules_to_include(2 downto 0)="111" generate
  dbe_input_inst : entity siriushdl.dbe_input_processor_1_0
    generic map(
      g_jesd_input_mux_cnt      => c_jesd_input_mux_cnt,
      g_input_processor_cnt     => c_input_processor_cnt,
      g_out_buff_size           => 2048,
      g_output_packet_size      => 7,
      g_1pps_error_threshold    => 4,
      g_sample_cnt_width        => 48,
      g_input_samples_wide      => 40,
      g_sample_width            => 12,
      g_output_samples_wide     => c_output_samples_wide
    )
    port map(
      i_phy_clk                 => i_j204_phy_clk,
      o_phy_reset               => j204_phy_reset,

      i_pps_no_clock            => i_pps_no_clock,
      i_j204_rx_clk             => i_j204_frame_clk,
      --i_j204_rx_rst             => i_j204_rx_rst,
      i_jesd_status             => i_j204_status,
      o_jesd_reset              => j204_frame_reset,
      o_jesd_pllreset           => o_jesd_pllreset,
      i_j204c_rx_avst_data      => j204c_rx_avst_data,
      i_j204c_rx_avst_valid     => j204c_rx_avst_valid,
      o_j204c_rx_avst_ready     => open,
      i_j204c_link_ready        => j204c_link_ready,
      i_j204c_rx_cmd_data       => (others => (others => '0')),
      i_j204c_rx_cmd_valid      => j204c_rx_cmd_valid,
      o_j204c_rx_cmd_ready      => open,
      o_validated_pps           => validated_pps,
      i_aximm_clk               => i_aximm_clk,
      i_aximm_reset             => i_aximm_reset,
      i_aximm_c_to_w            => dbe_input_processor_aximm_c_to_w,
      o_aximm_w_to_c            => dbe_input_processor_aximm_w_to_c,
      i_dsp_clk                 => i_dsp_clk,
      i_dsp_clk_div3            => i_dsp_clk_div3,
      o_dsp_reset               => dsp_reset,
      o_dsp_axis                => jesd_axis,
      i_dsp_axis_tready         => jesd_axis_tready
    );
else generate
  j204_frame_reset              <= '1';
  j204_phy_reset                <= "11";
  validated_pps                 <= "00";
  jesd_axis(0).tdata            <= (others => '0');
  jesd_axis(0).tstart           <= '0';
  jesd_axis(0).tvalid           <= '0';
  jesd_axis(0).tstart           <= '0';
  jesd_axis(0).tid              <= (others => '0');
  jesd_axis(0).tkeep            <= (others => '0');
  jesd_axis(0).tlast            <= '0';
  jesd_axis(0).tstrb            <= (others => '0');
  jesd_axis(0).tuser            <= (others => '0');
  dsp_reset                     <= '1';

  bypass_dbe_input : entity siriushdl.aximm_bypass_1_0
    port map(
      i_axi_mm_clk          => i_aximm_clk,
      i_axi_mm_reset        => i_aximm_reset,
      i_axi_mm_c_to_w       => dbe_input_processor_aximm_c_to_w,
      o_axi_mm_w_to_c       => dbe_input_processor_aximm_w_to_c,
      i_axi_mm_fake_rd_data => x"DEAD0002"
    );
  
end generate use_dbe_input_proc;

 clk525_rst_gen : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => True,
    g_width     => 1
  )
  port map(
    clk_i     => i_clk525,
    rst_n_a_i => '1',
    d_i(0)    => dsp_reset,
    q_o(0)    => clk525_reset
  );
 
jesd_broadcast_gen : for idx in 0 to (c_jesd_count-1) generate
  gen_broadcastalldestinations: if g_modules_to_include(5 downto 0)="111111" generate 
    jesd_axi_broadcast_inst : entity siriushdl.axis_broadcast_1_0
      generic map(
        g_data_buffersize         => (0=>64,1=>64,2=>64),
        g_meta_buffersize         => (0=>32,1=>32,2=>32),
        g_num_ctrl_ports          => 3,
        g_change_encont_on_tstart => True,
        g_max_packet_size         => 8192,
        g_use_tid                 => false,
        g_use_tuser               => false,
        g_use_tdest               => false
      )
      port map(
        i_clk                     => i_dsp_clk,
        i_reset                   => dsp_reset,
        i_worker_axis_c_to_w      => jesd_axis(idx),
        o_worker_axis_w_to_c      => jesd_axis_tready(idx),
        i_enable_controller       => (others => '1'),
        i_ctrl_clk(0)             => i_dsp_clk,
        i_ctrl_clk(1)             => i_clk525,
        i_ctrl_clk(2)             => i_dsp_clk,
        i_ctrl_reset(0)           => dsp_reset,
        i_ctrl_reset(1)           => clk525_reset,
        i_ctrl_reset(2)           => dsp_reset,   
        o_ctrl_axis_c_to_w(0)     => jesd_axis_to_fft(idx),
        o_ctrl_axis_c_to_w(1)     => jesd_axis_to_dc(idx),
        o_ctrl_axis_c_to_w(2)     => jesd_axis_to_subg(idx),
        i_ctrl_axis_w_to_c(0)     => jesd_axis_to_fft_tready(idx),
        i_ctrl_axis_w_to_c(1)     => jesd_axis_to_dc_tready(idx),
        i_ctrl_axis_w_to_c(2)     => jesd_axis_to_subg_tready(idx),
        o_meta_fifo_ovf           => open, -- these probably should be connected, but I want to see if this fixes the timing problem
        o_data_fifo_ovf           => open,
        o_out_fifo_ovf            => open,
        o_data_fifo_uf            => open,
        o_meta_fifo_uf            => open
      );
  end generate gen_broadcastalldestinations;
  gen_only_subg: if g_modules_to_include(5 downto 0)="100111" generate
    jesd_axis_tready(idx)         <= jesd_axis_to_subg_tready(idx);
    jesd_axis_to_subg(idx)        <= jesd_axis(idx);
    jesd_axis_to_dc(idx).tdata    <= (others => '0');
    jesd_axis_to_dc(idx).tvalid   <= '0';
    jesd_axis_to_dc(idx).tlast    <= '0';
    jesd_axis_to_dc(idx).tstart   <= '0';
    jesd_axis_to_dc(idx).tdest    <= (others => '0');
    jesd_axis_to_dc(idx).tid      <= (others => '0');
    jesd_axis_to_dc(idx).tkeep    <= (others => '0');
    jesd_axis_to_dc(idx).tstrb    <= (others => '0');
    jesd_axis_to_dc(idx).tuser    <= (others => '0');

    jesd_axis_to_fft(idx).tdata   <= (others => '0');
    jesd_axis_to_fft(idx).tvalid  <= '0';
    jesd_axis_to_fft(idx).tlast   <= '0';
    jesd_axis_to_fft(idx).tstart  <= '0';
    jesd_axis_to_fft(idx).tdest   <= (others => '0');
    jesd_axis_to_fft(idx).tid     <= (others => '0');
    jesd_axis_to_fft(idx).tkeep   <= (others => '0');
    jesd_axis_to_fft(idx).tstrb   <= (others => '0');
    jesd_axis_to_fft(idx).tuser   <= (others => '0');
  end generate gen_only_subg;
  gen_only_fft: if g_modules_to_include(5 downto 0)="001111" generate
    jesd_axis_tready(idx)         <= jesd_axis_to_fft_tready(idx);
    jesd_axis_to_fft(idx)         <= jesd_axis(idx);
    jesd_axis_to_dc(idx).tdata    <= (others => '0');
    jesd_axis_to_dc(idx).tvalid   <= '0';
    jesd_axis_to_dc(idx).tlast    <= '0';
    jesd_axis_to_dc(idx).tstart   <= '0';
    jesd_axis_to_dc(idx).tdest    <= (others => '0');
    jesd_axis_to_dc(idx).tid      <= (others => '0');
    jesd_axis_to_dc(idx).tkeep    <= (others => '0');
    jesd_axis_to_dc(idx).tstrb    <= (others => '0');
    jesd_axis_to_dc(idx).tuser    <= (others => '0');

    jesd_axis_to_subg(idx).tdata  <= (others => '0');
    jesd_axis_to_subg(idx).tvalid <= '0';
    jesd_axis_to_subg(idx).tlast  <= '0';
    jesd_axis_to_subg(idx).tstart <= '0';
    jesd_axis_to_subg(idx).tdest  <= (others => '0');
    jesd_axis_to_subg(idx).tid    <= (others => '0');
    jesd_axis_to_subg(idx).tkeep  <= (others => '0');
    jesd_axis_to_subg(idx).tstrb  <= (others => '0');
    jesd_axis_to_subg(idx).tuser  <= (others => '0');
  end generate gen_only_fft;
  gen_only_dc: if g_modules_to_include(5 downto 0)="010111" generate
    -- THe DC requires a clock change, we'll use the degnerate case of the axi broadcase block
    jesd_axi_broadcast_inst : entity siriushdl.axis_broadcast_1_0
      generic map(
        g_data_buffersize         => (0=>64),
        g_meta_buffersize         => (0=>32),
        g_num_ctrl_ports          => 1,
        g_change_encont_on_tstart => True,
        g_max_packet_size         => 8192,
        g_use_tid                 => false,
        g_use_tuser               => false,
        g_use_tdest               => false
      )
      port map(
        i_clk                     => i_dsp_clk,
        i_reset                   => dsp_reset,
        i_worker_axis_c_to_w      => jesd_axis(idx),
        o_worker_axis_w_to_c      => jesd_axis_tready(idx),
        i_enable_controller       => (others => '1'),
        i_ctrl_clk(0)             => i_clk525,
        i_ctrl_reset(0)           => clk525_reset,
        o_ctrl_axis_c_to_w(0)     => jesd_axis_to_dc(idx),
        i_ctrl_axis_w_to_c(0)     => jesd_axis_to_dc_tready(idx),
        o_meta_fifo_ovf           => open, -- these probably should be connected, but I want to see if this fixes the timing problem
        o_data_fifo_ovf           => open,
        o_out_fifo_ovf            => open,
        o_data_fifo_uf            => open,
        o_meta_fifo_uf            => open
      );
    jesd_axis_to_subg(idx).tdata  <= (others => '0');
    jesd_axis_to_subg(idx).tvalid <= '0';
    jesd_axis_to_subg(idx).tlast  <= '0';
    jesd_axis_to_subg(idx).tstart <= '0';
    jesd_axis_to_subg(idx).tdest  <= (others => '0');
    jesd_axis_to_subg(idx).tid    <= (others => '0');
    jesd_axis_to_subg(idx).tkeep  <= (others => '0');
    jesd_axis_to_subg(idx).tstrb  <= (others => '0');
    jesd_axis_to_subg(idx).tuser  <= (others => '0');

    jesd_axis_to_fft(idx).tdata   <= (others => '0');
    jesd_axis_to_fft(idx).tvalid  <= '0';
    jesd_axis_to_fft(idx).tlast   <= '0';
    jesd_axis_to_fft(idx).tstart  <= '0';
    jesd_axis_to_fft(idx).tdest   <= (others => '0');
    jesd_axis_to_fft(idx).tid     <= (others => '0');
    jesd_axis_to_fft(idx).tkeep   <= (others => '0');
    jesd_axis_to_fft(idx).tstrb   <= (others => '0');
    jesd_axis_to_fft(idx).tuser   <= (others => '0');


  end generate gen_only_dc;
  gen_dc_fft: if g_modules_to_include(5 downto 0)="011111" generate
    jesd_axi_broadcast_inst : entity siriushdl.axis_broadcast_1_0
      generic map(
        g_data_buffersize         => (0=>64,1=>64),
        g_meta_buffersize         => (0=>32,1=>32),
        g_num_ctrl_ports          => 2,
        g_change_encont_on_tstart => True,
        g_max_packet_size         => 8192,
        g_use_tid                 => false,
        g_use_tuser               => false,
        g_use_tdest               => false
      )
      port map(
        i_clk                     => i_dsp_clk,
        i_reset                   => dsp_reset,
        i_worker_axis_c_to_w      => jesd_axis(idx),
        o_worker_axis_w_to_c      => jesd_axis_tready(idx),
        i_enable_controller       => (others => '1'),
        i_ctrl_clk(0)             => i_dsp_clk,
        i_ctrl_clk(1)             => i_clk525,
        i_ctrl_reset(0)           => dsp_reset,
        i_ctrl_reset(1)           => clk525_reset,
        o_ctrl_axis_c_to_w(0)     => jesd_axis_to_fft(idx),
        o_ctrl_axis_c_to_w(1)     => jesd_axis_to_dc(idx),
        i_ctrl_axis_w_to_c(0)     => jesd_axis_to_fft_tready(idx),
        i_ctrl_axis_w_to_c(1)     => jesd_axis_to_dc_tready(idx),
        o_meta_fifo_ovf           => open, -- these probably should be connected, but I want to see if this fixes the timing problem
        o_data_fifo_ovf           => open,
        o_out_fifo_ovf            => open,
        o_data_fifo_uf            => open,
        o_meta_fifo_uf            => open
      );
    jesd_axis_to_subg(idx).tdata  <= (others => '0');
    jesd_axis_to_subg(idx).tvalid <= '0';
    jesd_axis_to_subg(idx).tlast  <= '0';
    jesd_axis_to_subg(idx).tstart <= '0';
    jesd_axis_to_subg(idx).tdest  <= (others => '0');
    jesd_axis_to_subg(idx).tid    <= (others => '0');
    jesd_axis_to_subg(idx).tkeep  <= (others => '0');
    jesd_axis_to_subg(idx).tstrb  <= (others => '0');
    jesd_axis_to_subg(idx).tuser  <= (others => '0');
  end generate gen_dc_fft;
  gen_sub_fft: if g_modules_to_include(5 downto 0)="101111" generate
    jesd_axi_broadcast_inst : entity siriushdl.axis_broadcast_1_0
      generic map(
        g_data_buffersize         => (0=>64,1=>64),
        g_meta_buffersize         => (0=>32,1=>32),
        g_num_ctrl_ports          => 2,
        g_change_encont_on_tstart => True,
        g_max_packet_size         => 8192,
        g_use_tid                 => false,
        g_use_tuser               => false,
        g_use_tdest               => false
      )
      port map(
        i_clk                     => i_dsp_clk,
        i_reset                   => dsp_reset,
        i_worker_axis_c_to_w      => jesd_axis(idx),
        o_worker_axis_w_to_c      => jesd_axis_tready(idx),
        i_enable_controller       => (others => '1'),
        i_ctrl_clk(0)             => i_dsp_clk,
        i_ctrl_clk(1)             => i_dsp_clk,
        i_ctrl_reset(0)           => dsp_reset,
        i_ctrl_reset(1)           => dsp_reset,   
        o_ctrl_axis_c_to_w(0)     => jesd_axis_to_fft(idx),
        o_ctrl_axis_c_to_w(1)     => jesd_axis_to_subg(idx),
        i_ctrl_axis_w_to_c(0)     => jesd_axis_to_fft_tready(idx),
        i_ctrl_axis_w_to_c(1)     => jesd_axis_to_subg_tready(idx),
        o_meta_fifo_ovf           => open, -- these probably should be connected, but I want to see if this fixes the timing problem
        o_data_fifo_ovf           => open,
        o_out_fifo_ovf            => open,
        o_data_fifo_uf            => open,
        o_meta_fifo_uf            => open
      );
    jesd_axis_to_dc(idx).tdata    <= (others => '0');
    jesd_axis_to_dc(idx).tvalid   <= '0';
    jesd_axis_to_dc(idx).tlast    <= '0';
    jesd_axis_to_dc(idx).tstart   <= '0';
    jesd_axis_to_dc(idx).tdest    <= (others => '0');
    jesd_axis_to_dc(idx).tid      <= (others => '0');
    jesd_axis_to_dc(idx).tkeep    <= (others => '0');
    jesd_axis_to_dc(idx).tstrb    <= (others => '0');
    jesd_axis_to_dc(idx).tuser    <= (others => '0');
  end generate gen_sub_fft;
  gen_dc_subg: if g_modules_to_include(5 downto 0)="110111" generate
    jesd_axi_broadcast_inst : entity siriushdl.axis_broadcast_1_0
      generic map(
        g_data_buffersize         => (0=>64,1=>64),
        g_meta_buffersize         => (0=>32,1=>32),
        g_num_ctrl_ports          => 2,
        g_change_encont_on_tstart => True,
        g_max_packet_size         => 8192,
        g_use_tid                 => false,
        g_use_tuser               => false,
        g_use_tdest               => false
      )
      port map(
        i_clk                     => i_dsp_clk,
        i_reset                   => dsp_reset,
        i_worker_axis_c_to_w      => jesd_axis(idx),
        o_worker_axis_w_to_c      => jesd_axis_tready(idx),
        i_enable_controller       => (others => '1'),
        i_ctrl_clk(0)             => i_clk525,
        i_ctrl_clk(1)             => i_dsp_clk,
        i_ctrl_reset(0)           => clk525_reset,
        i_ctrl_reset(1)           => dsp_reset,   
        o_ctrl_axis_c_to_w(0)     => jesd_axis_to_dc(idx),
        o_ctrl_axis_c_to_w(1)     => jesd_axis_to_subg(idx),
        i_ctrl_axis_w_to_c(0)     => jesd_axis_to_dc_tready(idx),
        i_ctrl_axis_w_to_c(1)     => jesd_axis_to_subg_tready(idx),
        o_meta_fifo_ovf           => open, -- these probably should be connected, but I want to see if this fixes the timing problem
        o_data_fifo_ovf           => open,
        o_out_fifo_ovf            => open,
        o_data_fifo_uf            => open,
        o_meta_fifo_uf            => open
      );
    jesd_axis_to_fft(idx).tdata   <= (others => '0');
    jesd_axis_to_fft(idx).tvalid  <= '0';
    jesd_axis_to_fft(idx).tlast   <= '0';
    jesd_axis_to_fft(idx).tstart  <= '0';
    jesd_axis_to_fft(idx).tdest   <= (others => '0');
    jesd_axis_to_fft(idx).tid     <= (others => '0');
    jesd_axis_to_fft(idx).tkeep   <= (others => '0');
    jesd_axis_to_fft(idx).tstrb   <= (others => '0');
    jesd_axis_to_fft(idx).tuser   <= (others => '0');
  end generate gen_dc_subg;
  
end generate jesd_broadcast_gen;


-- the Subband generator has two implemented versions
-- dbe_subband_Generator_demo which is patent free
-- and dbe_subband_generator, stored in siriushdl_private which includes the patented
-- portion of the DBE algorithm.  At this time the patented algorithm is not released as open source
-- By using a component for the patented version, this should still simulate and synthesize when
-- g_use_patented = false
patent_free_subg_gen : if g_use_patented=false and g_modules_to_include(5)='1' and g_modules_to_include(2 downto 0)="111" generate
  subg_inst : entity siriushdl.dbe_subband_generator_demo_1_0
    generic map(
      g_fft_size                                        => 16384,
      g_ifft_size                                       => 1024,
      g_samples_wide                                    => c_output_samples_wide,
      g_input_bits_per_sample                           => c_sample_width,
      g_fft_output_bits                                 => c_subg_output_sample_width,
      g_num_ifft_blocks                                 => 4,
      g_overlap_buff_check_headers                      => true,
      g_overlap_buff_obuf_size                          => 32,
      g_overlap_buff_cb_depth_log2                      => 12,
      g_arbmux_async_fifo                               => true,
      g_arbmux_data_buffsize                            => 1024,
      g_arbmux_meta_buffsize                            => 32,
      g_arbmux_data_almost_full_thresh                  => 128,
      g_arbmux_meta_almost_full_thresh                  => 8
    )
    port map(
      i_aximm_clock                                     => i_aximm_clk,
      i_aximm_reset                                     => i_aximm_reset,
      i_aximm_c_to_w                                    => subg0_aximm_c_to_w,
      o_aximm_w_to_c                                    => subg0_aximm_w_to_c,
      i_dsp550_clk                                      => i_dsp_clk,
      i_inputmessage_axis_from_input_proc               => jesd_axis_to_subg(0),
      o_inputmessage_axis_tready                        => jesd_axis_to_subg_tready(0),
      i_dsp625_clk                                      => i_dsp_clk625,
      o_fftin_debug                                     => open,
      o_dbg_fftout_tdata                                => open,
      o_dbg_fftout_tvalid                               => open,
      o_dbg_fftout_tlast                                => open,
      o_dbg_ifftproc_in_tdata                           => open,
      o_dbg_ifftproc_in_tvalid                          => open,
      o_dbg_ifftproc_in_tlast                           => open,
      o_dbg_ifftin_axis_tdata                           => open,
      o_dbg_ifftin_axis_tvalid                          => open,
      o_dbg_ifftin_axis_tlast                           => open,
      o_dbg_ifft_axis_tdata                             => open,
      o_dbg_ifft_axis_tvalid                            => open,
      o_dbg_ifft_axis_tlast                             => open,
      o_dbg_dec_tdata                                   => open,
      o_dbg_dec_tvalid                                  => open,
      o_dbg_dec_tlast                                   => open,
      o_dbg_nco_tdata                                   => open,
      o_dbg_nco_tvalid                                  => open,
      o_dbg_nco_tlast                                   => open,
      o_dbg_ifftproc_tdata                              => open,
      o_dbg_ifftproc_tvalid                             => open,
      o_dbg_ifftproc_tlast                              => open,
      i_eth_clk                                         => i_clk525,
      o_output_axis                                     => subg_message_axis,
      i_output_axis_tready                              => subg_message_axis_tready
    );
end generate patent_free_subg_gen;
patented_subg_gen : if g_use_patented and g_modules_to_include(5)='1' and g_modules_to_include(2 downto 0)="111" generate
  -- we use a component so this should always be "black box" if the patented code isn't compiled.
  subg_inst : component dbe_subband_generator_1_0
    generic map(
      g_fft_size                                        => 16384,
      g_ifft_size                                       => 1024,
      g_samples_wide                                    => c_output_samples_wide,
      g_input_bits_per_sample                           => c_sample_width,
      g_fft_output_bits                                 => c_subg_output_sample_width,
      g_num_ifft_blocks                                 => 4,
      g_overlap_buff_check_headers                      => true,
      g_overlap_buff_obuf_size                          => 32,
      g_overlap_buff_cb_depth_log2                      => 12,
      g_arbmux_async_fifo                               => true,
      g_arbmux_data_buffsize                            => 1024,
      g_arbmux_meta_buffsize                            => 32,
      g_arbmux_data_almost_full_thresh                  => 128,
      g_arbmux_meta_almost_full_thresh                  => 8
    )
    port map(
      i_aximm_clock                                     => i_aximm_clk,
      i_aximm_reset                                     => i_aximm_reset,
      i_aximm_c_to_w                                    => subg0_aximm_c_to_w,
      o_aximm_w_to_c                                    => subg0_aximm_w_to_c,
      i_dsp550_clk                                      => i_dsp_clk,
      i_inputmessage_axis_from_input_proc               => jesd_axis_to_subg(0),
      o_inputmessage_axis_tready                        => jesd_axis_to_subg_tready(0),
      i_dsp625_clk                                      => i_dsp_clk625,
      o_fftin_debug                                     => open,
      o_dbg_fftout_tdata                                => open,
      o_dbg_fftout_tvalid                               => open,
      o_dbg_fftout_tlast                                => open,
      o_dbg_iq_axis_tdata                               => open,
      o_dbg_iq_axis_tvalid                              => open,
      o_dbg_iq_axis_tlast                               => open,
      o_dbg_ifftproc_in_tdata                           => open,
      o_dbg_ifftproc_in_tvalid                          => open,
      o_dbg_ifftproc_in_tlast                           => open,
      o_dbg_ifftin_axis_tdata                           => open,
      o_dbg_ifftin_axis_tvalid                          => open,
      o_dbg_ifftin_axis_tlast                           => open,
      o_dbg_ifft_axis_tdata                             => open,
      o_dbg_ifft_axis_tvalid                            => open,
      o_dbg_ifft_axis_tlast                             => open,
      o_dbg_dec_tdata                                   => open,
      o_dbg_dec_tvalid                                  => open,
      o_dbg_dec_tlast                                   => open,
      o_dbg_nco_tdata                                   => open,
      o_dbg_nco_tvalid                                  => open,
      o_dbg_nco_tlast                                   => open,
      o_dbg_ifftproc_tdata                              => open,
      o_dbg_ifftproc_tvalid                             => open,
      o_dbg_ifftproc_tlast                              => open,
      i_eth_clk                                         => i_clk525,
      o_output_axis                                     => subg_message_axis,
      i_output_axis_tready                              => subg_message_axis_tready
    ); 
end generate patented_subg_gen;

no_subg_gen : if g_modules_to_include(5)='0' or g_modules_to_include(2 downto 0)/="111" generate
signal subg_fake_data_dsp_clk_cc  : std_logic_vector(3 downto 0);
signal subg_fake_data_dsp625_cc   : std_logic_vector(3 downto 0);
signal subg_fake_data_clk525_cc   : std_logic_vector(3 downto 0);


signal subg_fake_data_dsp625      : unsigned(3 downto 0) := (others => '0');
signal subg_fake_data_dsp_clk     : unsigned(3 downto 0) := (others => '0');
signal subg_fake_data_clk525      : unsigned(3 downto 0) := (others => '0');
signal clk625_reset               : std_logic;
signal fake_dspclk_ready          : std_logic;
signal fake_dspclk625_ready       : std_logic;
signal fake_dspclk525_ready       : std_logic;

begin
  nosubg_axi : entity siriushdl.aximm_bypass_1_0
    port map(
      i_axi_mm_clk          => i_aximm_clk,
      i_axi_mm_reset        => i_aximm_reset,
      i_axi_mm_c_to_w       => subg0_aximm_c_to_w,
      o_axi_mm_w_to_c       => subg0_aximm_w_to_c,
      i_axi_mm_fake_rd_data(3 downto 0)   => subg_fake_data_dsp_clk_cc,
      i_axi_mm_fake_rd_data(7 downto 4)   => subg_fake_data_dsp625_cc,
      i_axi_mm_fake_rd_data(11 downto 8)  => subg_fake_data_clk525_cc,
      i_axi_mm_fake_rd_data(31 downto 12) => x"dead1"
    );
  subg_dsp_clk : entity siriushdl.cc_bus_ack_sync_1_0
    generic map(
      g_delay_valid_clkb_cycles => 2,
      g_extra_pipe_regs         => 1,
      g_data_width              => 4
    )
    port map(
      i_clkA            => i_dsp_clk,
      i_reset_clkA      => dsp_reset,
      i_data_clkA       => std_logic_vector(subg_fake_data_dsp_clk),
      i_data_valid_clkA => fake_dspclk_ready,
      o_data_ready_clkA => fake_dspclk_ready,
      o_data_ack_clkA   => open,
      i_clkB            => i_aximm_clk,
      i_reset_clkB      => i_aximm_reset,
      o_data            => subg_fake_data_dsp_clk_cc,
      o_data_valid      => open
    );
 clk625_rst_gen : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => True,
    g_width     => 1
  )
  port map(
    clk_i     => i_dsp_clk625,
    rst_n_a_i => '1',
    d_i(0)    => dsp_reset,
    q_o(0)    => clk625_reset
  );
  subg_dsp625_clk : entity siriushdl.cc_bus_ack_sync_1_0
    generic map(
      g_delay_valid_clkb_cycles => 2,
      g_extra_pipe_regs         => 1,
      g_data_width              => 4
    )
    port map(
      i_clkA            => i_dsp_clk625,
      i_reset_clkA      => clk625_reset,
      i_data_clkA       => std_logic_vector(subg_fake_data_dsp625),
      i_data_valid_clkA => fake_dspclk625_ready,
      o_data_ready_clkA => fake_dspclk625_ready,
      o_data_ack_clkA   => open,
      i_clkB            => i_aximm_clk,
      i_reset_clkB      => i_aximm_reset,
      o_data            => subg_fake_data_dsp625_cc,
      o_data_valid      => open
    );
  subg_dsp525_clk : entity siriushdl.cc_bus_ack_sync_1_0
    generic map(
      g_delay_valid_clkb_cycles => 2,
      g_extra_pipe_regs         => 1,
      g_data_width              => 4
    )
    port map(
      i_clkA            => i_clk525,
      i_reset_clkA      => clk525_reset,
      i_data_clkA       => std_logic_vector(subg_fake_data_clk525),
      i_data_valid_clkA => fake_dspclk525_ready,
      o_data_ready_clkA => fake_dspclk525_ready,
      o_data_ack_clkA   => open,
      i_clkB            => i_aximm_clk,
      i_reset_clkB      => i_aximm_reset,
      o_data            => subg_fake_data_clk525_cc,
      o_data_valid      => open
    );   
  cnt_525_proc : process (i_clk525)
  begin
    if rising_edge(i_clk525) then
      subg_fake_data_clk525 <= subg_fake_data_clk525 + 1;
    end if;
  end process cnt_525_proc;
  cnt_dsp_proc : process (i_dsp_clk)
  begin
    if rising_edge(i_dsp_clk) then
      subg_fake_data_dsp_clk <= subg_fake_data_dsp_clk + 1;
    end if;
  end process cnt_dsp_proc; 
  cnt_dsp625_proc : process (i_dsp_clk625)
  begin
    if rising_edge(i_dsp_clk625) then
      subg_fake_data_dsp625 <= subg_fake_data_dsp625 + 1;
    end if;
  end process cnt_dsp625_proc;
end generate no_subg_gen;

     

gen_datacollector : if (g_modules_to_include(5)='1' or g_modules_to_include(4)='1') and g_modules_to_include(2 downto 0)="111" generate
  -- We generate this if the datacollector is on OR if the subg is on because without this we can't see subg data
  -- If the subg is off or the dc jesd is off, the relevant bus should be zero'ed out
  dc_inst : entity siriushdl.aximm_datacollector_ddr_2_0
    generic map(
      g_iq_split_buffsize        => 1024,
      g_iq_split_max_packet_size => 8192,
      g_ddr_address_width        => g_ddr_address_width
    )
    port map(
      i_dsp_clk                  => i_clk525,
      i_jesd_message_axis        => jesd_axis_to_dc(0),
      o_jesd_message_axis_tready => jesd_axis_to_dc_tready(0),
      i_subg_message_axis        => subg_message_axis,
      o_subg_message_axis_tready => subg_message_axis_tready,
      --i_inputmessage_axis        => jesd_axis_to_dc(0),
      --o_inputmessage_axis_tready => jesd_axis_to_dc_tready(0),
      i_aximml_clk               => i_aximm_clk,
      i_aximml_reset             => i_aximm_reset,
      i_aximml_c_to_w            => datacollector_aximm_c_to_w,
      o_aximml_w_to_c            => datacollector_aximm_w_to_c,
      --i_aximmf_c_to_w            => i_aximmf_c_to_w,
      --o_aximmf_w_to_c            => o_aximmf_w_to_c,
      i_ddra_clock               => i_ddra_clock,
      o_ddra_c_to_w              => o_ddra_c_to_w,
      i_ddra_w_to_c              => i_ddra_w_to_c,
      i_ddrb_clock               => i_ddrb_clock,
      o_ddrb_c_to_w              => o_ddrb_c_to_w,
      i_ddrb_w_to_c              => i_ddrb_w_to_c
    );
else generate
  jesd_axis_to_dc_tready(0).tready  <= '1';
  subg_message_axis_tready.tready   <= '1';
  no_dc_inst : entity work.aximm_bypass_1_0
    port map(
      i_axi_mm_clk          => i_aximm_clk,
      i_axi_mm_reset        => i_aximm_reset,
      i_axi_mm_c_to_w       => datacollector_aximm_c_to_w,
      o_axi_mm_w_to_c       => datacollector_aximm_w_to_c,
      i_axi_mm_fake_rd_data => x"dead0003"
    );
  o_ddra_c_to_w.araddr          <= (others => '0');
  o_ddra_c_to_w.arburst         <= "00";
  o_ddra_c_to_w.arcache         <= "0000";
  o_ddra_c_to_w.arid            <= to_unsigned(0,o_ddra_c_to_w.arid'length);
  o_ddra_c_to_w.arlen           <= x"00";
  o_ddra_c_to_w.arlock          <= '0';
  o_ddra_c_to_w.arprot          <= "000";
  o_ddra_c_to_w.arqos           <= "0000";
  o_ddra_c_to_w.arsize          <= "000";
  o_ddra_c_to_w.arvalid         <= '0';

  o_ddra_c_to_w.awaddr          <= (others => '0');
  o_ddra_c_to_w.awburst         <= "00";
  o_ddra_c_to_w.awcache         <= "0000";
  o_ddra_c_to_w.awid            <= to_unsigned(0,o_ddra_c_to_w.awid'length);
  o_ddra_c_to_w.awlen           <= x"00";
  o_ddra_c_to_w.awlock          <= '0';
  o_ddra_c_to_w.awprot          <= "000";
  o_ddra_c_to_w.awqos           <= "0000";
  o_ddra_c_to_w.awsize          <= "000";
  o_ddra_c_to_w.awvalid         <= '0';

  o_ddra_c_to_w.bready          <= '1';
  o_ddra_c_to_w.rready          <= '1';
  o_ddra_c_to_w.wdata           <= (others => '0');
  o_ddra_c_to_w.wlast           <= '0';
  o_ddra_c_to_w.wstrb           <= (others => '0');
  o_ddra_c_to_w.wvalid          <= '0';

  o_ddrb_c_to_w.araddr          <= (others => '0');
  o_ddrb_c_to_w.arburst         <= "00";
  o_ddrb_c_to_w.arcache         <= "0000";
  o_ddrb_c_to_w.arid            <= to_unsigned(0,o_ddra_c_to_w.arid'length);
  o_ddrb_c_to_w.arlen           <= x"00";
  o_ddrb_c_to_w.arlock          <= '0';
  o_ddrb_c_to_w.arprot          <= "000";
  o_ddrb_c_to_w.arqos           <= "0000";
  o_ddrb_c_to_w.arsize          <= "000";
  o_ddrb_c_to_w.arvalid         <= '0';
  o_ddrb_c_to_w.awaddr          <= (others => '0');
  o_ddrb_c_to_w.awburst         <= "00";
  o_ddrb_c_to_w.awcache         <= "0000";
  o_ddrb_c_to_w.awid            <= to_unsigned(0,o_ddra_c_to_w.awid'length);
  o_ddrb_c_to_w.awlen           <= x"00";
  o_ddrb_c_to_w.awlock          <= '0';
  o_ddrb_c_to_w.awprot          <= "000";
  o_ddrb_c_to_w.awqos           <= "0000";
  o_ddrb_c_to_w.awsize          <= "000";
  o_ddrb_c_to_w.awvalid         <= '0';
  o_ddrb_c_to_w.bready          <= '1';
  o_ddrb_c_to_w.rready          <= '1';
  o_ddrb_c_to_w.wdata           <= (others => '0');
  o_ddrb_c_to_w.wlast           <= '0';
  o_ddrb_c_to_w.wstrb           <= (others => '0');
  o_ddrb_c_to_w.wvalid          <= '0';


end generate gen_datacollector;


gen_fft : if (g_modules_to_include(3)='1') and g_modules_to_include(2 downto 0)="111" generate
  fft_processor_inst : entity siriushdl.math_casper_wb_fft_dbe_axi_1_0
    generic map(
      g_do_fft                  => true,
      g_do_dif                  => true,
      g_input_has_tstart        => true,
      g_bitrevoutput            => false,
      g_use_fftshift            => false,
      g_wb_factor               => c_output_samples_wide,
      g_fft_size                => g_nci_fft_size,
      g_input_width             => c_sample_width,
      g_output_width            => c_fftout_sample_width,
      g_twiddle_width           => 18,
      g_stage_dat_w             => 18,

      g_do_rounding             => true,
      g_do_saturation           => true,
      g_meta_fifo_depth         => 16,
      g_data_buffsize           => 1024,
      g_data_almost_full_thresh => 768,
      g_async_fifo              => false
    )
    port map(
      i_aximm_clk               => i_aximm_clk,
      i_aximm_reset             => i_aximm_reset,
      i_aximm_c_to_w            => fft_processor_aximm_c_to_w,
      o_aximm_w_to_c            => fft_processor_aximm_w_to_c,
      i_in_clk                  => i_dsp_clk,
      i_in_reset                => dsp_reset,
      i_fft_axis_in             => jesd_axis_to_fft(0),
      o_fft_axis_in             => jesd_axis_to_fft_tready(0),
      i_out_clk                 => i_dsp_clk,
      --i_out_reset               => i_dsp_reset,
      o_fft_axis_out            => fft_out_axis,
      i_fft_axis_out            => fft_out_axis_tr
    );

  -- Test signals for Testbench, not used

  fft_in_data     <= jesd_axis_to_fft(0).tdata;
  fft_in_tready   <= jesd_axis_to_fft_tready(0).tready;
  fft_in_tvalid   <= jesd_axis_to_fft(0).tvalid;
  fft_in_tstart   <= jesd_axis_to_fft(0).tstart;
  fft_out_data    <= fft_out_axis.tdata;
  fft_out_tready  <= fft_out_axis_tr.tready;
  fft_out_tvalid  <= fft_out_axis.tvalid;
  fft_out_tstart  <= fft_out_axis.tstart; 


  nci_proc_inst : entity siriushdl.dsp_nci_spec_analyzer_1_0
    generic map(
      g_is_xilinx               => g_is_xilinx,
      g_wb_factor               => c_output_samples_wide,
      g_accum_width             => c_nci_accum_width,
      g_max_cells               => g_nci_fft_size,
      g_engine_buffer_depth     => 2*g_nci_fft_size/c_output_samples_wide,
      g_use_tid                 => false,
      g_use_tuser               => true,
      g_use_tdest               => false
    )
    port map(
      i_clk                     => i_dsp_clk,
      i_clk_div3                => i_dsp_clk_div3,
      i_datain_axis             => fft_out_axis,
      o_datain_tready           => fft_out_axis_tr,
      o_speca_out               => speca_out, -- this output is intended to go to the non-existent data recording block
      i_speca_tready.tready     => '1',
      i_aximm_clk               => i_aximm_clk,
      i_aximm_reset             => i_aximm_reset,
      i_aximm_c_to_w            => nci_processor_aximm_c_to_w,
      o_aximm_w_to_c            => nci_processor_aximm_w_to_c
    );
else generate
  speca_out.tdata               <= (others => '0');
  speca_out.tdest               <= (others => '0');
  speca_out.tid                 <= (others => '0');
  speca_out.tkeep               <= (others => '0');
  speca_out.tlast               <= '0';
  speca_out.tstart              <= '0';
  speca_out.tstrb               <= (others => '0');
  speca_out.tuser               <= (others => '0');
  speca_out.tvalid              <= '0';
  jesd_axis_to_fft_tready(0).tready <= '1';
  nofft_gen : entity work.aximm_bypass_1_0
    port map(
      i_axi_mm_clk          => i_aximm_clk,
      i_axi_mm_reset        => i_aximm_reset,
      i_axi_mm_c_to_w       => fft_processor_aximm_c_to_w,
      o_axi_mm_w_to_c       => fft_processor_aximm_w_to_c,
      i_axi_mm_fake_rd_data => x"dead0004"
    );
  
  nonci_gen : entity work.aximm_bypass_1_0
    port map(
      i_axi_mm_clk          => i_aximm_clk,
      i_axi_mm_reset        => i_aximm_reset,
      i_axi_mm_c_to_w       => nci_processor_aximm_c_to_w,
      o_axi_mm_w_to_c       => nci_processor_aximm_w_to_c,
      i_axi_mm_fake_rd_data => x"dead0005"
    );
  
end generate gen_fft;



fpga_ver_inst : entity siriushdl.aximm_fpga_version_1_0
  generic map(
    g_build_year              => g_build_year,
    g_build_month             => g_build_month,
    g_build_day               => g_build_day,
    g_build_hour              => g_build_hour,
    g_build_minute            => g_build_minute,
    g_build_second            => g_build_second,
    g_build_flags             => g_build_flags,
    g_build_options           => g_modules_to_include,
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
    i_dsp625_pll_lock       => i_dsp_clk625_lock,
    i_jesd_fpga_pll_lock    => i_jesd_fpga_pll_lock,
    i_sys_pll_lock          => i_sys_pll_lock,
    i_jesd_locked_to_ref    => i_jesd_locked_to_ref,
    i_jesd_locked_to_data   => i_jesd_locked_to_data,
    i_dsp_clk               => i_dsp_clk_div2,
    i_jesd_xcvr_clk         => i_j204_phy_clk, -- we should add a clock checker for the other clock
    i_jesd_frame_clk        => i_j204_frame_clk,
    i_ddra_clk              => i_ddra_clock,
    i_ddrb_clk              => i_ddrb_clock,
    i_dsp625_clk            => i_dsp_clk625,
    i_eth_mac_0_tx_pll_lock => i_eth_mac_400g_0_if_clk_pll_lock,
    i_eth_mac_0_tx_clk      => i_eth_mac_400g_0_if_clk,
    i_eth_mac_1_tx_pll_lock => i_eth_mac_400g_1_if_clk_pll_lock,
    i_eth_mac_1_tx_clk      => i_eth_mac_400g_1_if_clk
  );

  gen_packetizer0 : if(g_modules_to_include(7)='1') generate
  begin
    output_packetizer0 : entity siriushdl.dbe_output_packetizer_1_0
      generic map(
        g_use_internal_client  => true,
        g_num_clients          => 2,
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
        i_axi_c_to_w              => output_packetizer0_aximm_c_to_w,
        o_axi_w_to_c              => output_packetizer0_aximm_w_to_c,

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
        i_dest_port_ready         => output_packetizer0_dest_ready,
        o_gen_seg_bus_if          => output_packetizer0_seg_bus_if,
        o_gen_pkt_meta_valid      => output_packetizer0_meta_valid,
        o_gen_pkt_meta_stream_id  => output_packetizer0_meta_stream_id
      );
  else generate
  begin
    output_packetizer0_aximm_bypass : entity siriushdl.aximm_bypass_1_0
      port map(
        -------------------------
        -- AXI Clock/Reset
        -------------------------
        i_axi_mm_clk          => i_aximm_clk,
        i_axi_mm_reset        => i_aximm_reset,

        -------------------------
        -- AXI IF (AXI clock domain)
        -------------------------
        i_axi_mm_c_to_w       => output_packetizer0_aximm_c_to_w,
        o_axi_mm_w_to_c       => output_packetizer0_aximm_w_to_c,
        i_axi_mm_fake_rd_data => x"DEADC0DE"
      );

      output_packetizer0_seg_bus_if.valid     <= '0';
      output_packetizer0_seg_bus_if.inframe   <= (others=>'0');
      output_packetizer0_seg_bus_if.data      <= (others=>(others=>'0'));
      output_packetizer0_seg_bus_if.eop_empty <= (others=>(others=>'0'));
      output_packetizer0_meta_valid           <= '0';
      output_packetizer0_meta_stream_id       <= (others=>'0');
  end generate;

  gen_packetizer1 : if(g_modules_to_include(8)='1') generate
  begin
    output_packetizer1 : entity siriushdl.dbe_output_packetizer_1_0
      generic map(
        g_use_internal_client  => true,
        g_num_clients          => 2,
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
        i_dest_port_ready         => output_packetizer1_dest_ready,
        o_gen_seg_bus_if          => output_packetizer1_seg_bus_if,
        o_gen_pkt_meta_valid      => output_packetizer1_meta_valid,
        o_gen_pkt_meta_stream_id  => output_packetizer1_meta_stream_id
      );
  else generate
  begin
    output_packetizer1_aximm_bypass : entity siriushdl.aximm_bypass_1_0
      port map(
        -------------------------
        -- AXI Clock/Reset
        -------------------------
        i_axi_mm_clk          => i_aximm_clk,
        i_axi_mm_reset        => i_aximm_reset,

        -------------------------
        -- AXI IF (AXI clock domain)
        -------------------------
        i_axi_mm_c_to_w       => output_packetizer1_aximm_c_to_w,
        o_axi_mm_w_to_c       => output_packetizer1_aximm_w_to_c,
        i_axi_mm_fake_rd_data => x"DEADC0DE"
      );

      output_packetizer1_seg_bus_if.valid     <= '0';
      output_packetizer1_seg_bus_if.inframe   <= (others=>'0');
      output_packetizer1_seg_bus_if.data      <= (others=>(others=>'0'));
      output_packetizer1_seg_bus_if.eop_empty <= (others=>(others=>'0'));
      output_packetizer1_meta_valid           <= '0';
      output_packetizer1_meta_stream_id       <= (others=>'0');
  end generate;


  gen_switch : if(g_modules_to_include(6)='1') generate
  begin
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
    -- Output Packetizer 0
    ---------------------
    ing_port_clk(2)                <= i_eth_mac_400g_0_if_clk;
    ing_port_srst(2)               <= i_eth_mac_400g_0_if_clk_srst;
    ing_port_src_seg_bus_if(2)     <= output_packetizer0_seg_bus_if;
    ing_port_meta_valid(2)         <= output_packetizer0_meta_valid;
    ing_port_meta_stream_id(2)     <= output_packetizer0_meta_stream_id;
    output_packetizer0_dest_ready  <= '1'; -- Switch Ingress is always ready

    egr_port_clk(2)                <= i_eth_mac_400g_0_if_clk;
    egr_port_srst(2)               <= i_eth_mac_400g_0_if_clk_srst;
    egr_port_rdy(2)                <= '1';

    ---------------------
    -- Output Packetizer 1
    ---------------------
    ing_port_clk(3)                <= i_eth_mac_400g_0_if_clk;
    ing_port_srst(3)               <= i_eth_mac_400g_0_if_clk_srst;
    ing_port_src_seg_bus_if(3)     <= output_packetizer1_seg_bus_if;
    ing_port_meta_valid(3)         <= output_packetizer1_meta_valid;
    ing_port_meta_stream_id(3)     <= output_packetizer1_meta_stream_id;
    output_packetizer1_dest_ready  <= '1'; -- Switch Ingress is always ready

    egr_port_clk(3)                <= i_eth_mac_400g_0_if_clk;
    egr_port_srst(3)               <= i_eth_mac_400g_0_if_clk_srst;
    egr_port_rdy(3)                <= '1';


    switch : entity siriushdl.dbe_switch_1_0
      generic map(
        g_num_ports            => c_num_switch_ports,
        g_dist_pipe_len        => 6,
        g_allow_ing            => c_switch_ports_ing_allowed,
        g_allow_hairpin        => c_switch_ports_hairpin_allowed,
        g_allow_egr            => c_switch_ports_egr_allowed,
        g_num_streams_log      => 6,
        g_buffer_depth_bytes   => 64*1024, -- This is the largest byte depth for 32xM20Ks required by the width alone (M20Ks are 40 x 512)
        g_max_frame_size_bytes => 16384,
        g_min_frame_size_bytes => 129,
        g_stats_bits           => 54, -- 54 bits of stats --> ~100 hours until byte counters roll-over at full 400G
        g_tod_bits             => 47, -- 47 bits of tods --> ~94 hours until a TOD roll-over
        g_async                => true
      )
      port map(
        -------------------------
        -- AXI Clock/Reset
        -------------------------
        i_aximm_clk              => i_aximm_clk,
        i_aximm_reset            => i_aximm_reset,
        -------------------------
        -- AXI IF (AXI clock domain)
        -------------------------
        i_aximm_c_to_w           => switch_aximm_c_to_w,
        o_aximm_w_to_c           => switch_aximm_w_to_c,
        -------------------------
        -- Source Ethernet Clock/Reset
        -------------------------
        i_src_clk                => ing_port_clk,
        i_src_rst                => ing_port_srst,
        i_src_seg_bus_if         => ing_port_src_seg_bus_if,
        i_src_pkt_abort          => ing_port_src_seg_bus_abort,
        i_src_pkt_meta_valid     => ing_port_meta_valid,
        i_src_pkt_meta_stream_id => ing_port_meta_stream_id,
        -------------------------
        -- Dest Ethernet Clock/Reset
        -------------------------
        i_dest_clk               => egr_port_clk,
        i_dest_rst               => egr_port_srst,
        i_dest_port_ready        => egr_port_rdy,
        o_dest_seg_bus_if        => egr_port_dst_seg_bus_if

      );
  else generate
  begin
    switch_aximm_bypass : entity siriushdl.aximm_bypass_1_0
      port map(
        -------------------------
        -- AXI Clock/Reset
        -------------------------
        i_axi_mm_clk          => i_aximm_clk,
        i_axi_mm_reset        => i_aximm_reset,

        -------------------------
        -- AXI IF (AXI clock domain)
        -------------------------
        i_axi_mm_c_to_w       => switch_aximm_c_to_w,
        o_axi_mm_w_to_c       => switch_aximm_w_to_c,
        i_axi_mm_fake_rd_data => x"DEADC0DE"
      );

    gen_eth_mac0_connections : if(g_modules_to_include(7)='1') generate
    begin
      -- No switch but including Output Packetizer 0
      -- Directly connect Output Packetizer 0 --> Eth MAC 0
      -- No RX path Eth Mac 0 --> X
      o_eth_mac_400g_0_seg_bus_tx_if.valid     <= output_packetizer0_seg_bus_if.valid;
      o_eth_mac_400g_0_seg_bus_tx_if.inframe   <= output_packetizer0_seg_bus_if.inframe;
      o_eth_mac_400g_0_seg_bus_tx_if.data      <= output_packetizer0_seg_bus_if.data;
      o_eth_mac_400g_0_seg_bus_tx_if.eop_empty <= output_packetizer0_seg_bus_if.eop_empty;
      output_packetizer0_dest_ready            <= i_eth_mac_400g_0_tx_mac_ready;
    else generate
    begin
      -- No switch and no output packetizer 0
      -- No-connect Eth MAC 0
      o_eth_mac_400g_0_seg_bus_tx_if.valid     <= '0';
      o_eth_mac_400g_0_seg_bus_tx_if.inframe   <= (others=>'0');
      o_eth_mac_400g_0_seg_bus_tx_if.data      <= (others=>(others=>'0'));
      o_eth_mac_400g_0_seg_bus_tx_if.eop_empty <= (others=>(others=>'0'));
    end generate;

    gen_eth_mac1_connections : if(g_modules_to_include(8)='1') generate
    begin
      -- No switch but including Output Packetizer 1
      -- Directly connect Output Packetizer 1 --> Eth MAC 1
      -- No RX path Eth Mac 1 --> X
      o_eth_mac_400g_1_seg_bus_tx_if.valid     <= output_packetizer1_seg_bus_if.valid;
      o_eth_mac_400g_1_seg_bus_tx_if.inframe   <= output_packetizer1_seg_bus_if.inframe;
      o_eth_mac_400g_1_seg_bus_tx_if.data      <= output_packetizer1_seg_bus_if.data;
      o_eth_mac_400g_1_seg_bus_tx_if.eop_empty <= output_packetizer1_seg_bus_if.eop_empty;
      output_packetizer1_dest_ready            <= i_eth_mac_400g_1_tx_mac_ready;
    else generate
    begin
      -- No switch and no output packetizer 1
      -- No-connect Eth MAC 1
      o_eth_mac_400g_1_seg_bus_tx_if.valid     <= '0';
      o_eth_mac_400g_1_seg_bus_tx_if.inframe   <= (others=>'0');
      o_eth_mac_400g_1_seg_bus_tx_if.data      <= (others=>(others=>'0'));
      o_eth_mac_400g_1_seg_bus_tx_if.eop_empty <= (others=>(others=>'0'));
    end generate;
  end generate;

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
    unsigned(SubG0_awaddr_o)                => subg0_aximm_c_to_w.awaddr(13 downto 2),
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
    unsigned(SubG0_araddr_o)                => subg0_aximm_c_to_w.araddr(13 downto 2),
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

    eth_ip_if_awvalid_o                    => o_eth_ip_if_aximm_c_to_w.awvalid,
    eth_ip_if_awready_i                    => i_eth_ip_if_aximm_w_to_c.awready,
    unsigned(eth_ip_if_awaddr_o)           => o_eth_ip_if_aximm_c_to_w.awaddr(17 downto 2),
    eth_ip_if_awprot_o                     => o_eth_ip_if_aximm_c_to_w.awprot,
    eth_ip_if_wvalid_o                     => o_eth_ip_if_aximm_c_to_w.wvalid,
    eth_ip_if_wready_i                     => i_eth_ip_if_aximm_w_to_c.wready,
    eth_ip_if_wdata_o                      => o_eth_ip_if_aximm_c_to_w.wdata,
    eth_ip_if_wstrb_o                      => o_eth_ip_if_aximm_c_to_w.wstrb,
    eth_ip_if_bvalid_i                     => i_eth_ip_if_aximm_w_to_c.bvalid,
    eth_ip_if_bready_o                     => o_eth_ip_if_aximm_c_to_w.bready,
    eth_ip_if_bresp_i                      => i_eth_ip_if_aximm_w_to_c.bresp,
    eth_ip_if_arvalid_o                    => o_eth_ip_if_aximm_c_to_w.arvalid,
    eth_ip_if_arready_i                    => i_eth_ip_if_aximm_w_to_c.arready,
    unsigned(eth_ip_if_araddr_o)           => o_eth_ip_if_aximm_c_to_w.araddr(17 downto 2),
    eth_ip_if_arprot_o                     => o_eth_ip_if_aximm_c_to_w.arprot,
    eth_ip_if_rvalid_i                     => i_eth_ip_if_aximm_w_to_c.rvalid,
    eth_ip_if_rready_o                     => o_eth_ip_if_aximm_c_to_w.rready,
    eth_ip_if_rdata_i                      => i_eth_ip_if_aximm_w_to_c.rdata,
    eth_ip_if_rresp_i                      => i_eth_ip_if_aximm_w_to_c.rresp,

    -- AXI-4 lite bus dbe_switch
    dbe_switch_awvalid_o                    => switch_aximm_c_to_w.awvalid,
    dbe_switch_awready_i                    => switch_aximm_w_to_c.awready,
    unsigned(dbe_switch_awaddr_o)           => switch_aximm_c_to_w.awaddr(12 downto 2),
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
    unsigned(dbe_switch_araddr_o)           => switch_aximm_c_to_w.araddr(12 downto 2),
    dbe_switch_arprot_o                     => switch_aximm_c_to_w.arprot,
    dbe_switch_rvalid_i                     => switch_aximm_w_to_c.rvalid,
    dbe_switch_rready_o                     => switch_aximm_c_to_w.rready,
    dbe_switch_rdata_i                      => switch_aximm_w_to_c.rdata,
    dbe_switch_rresp_i                      => switch_aximm_w_to_c.rresp,

    -- AXI-4 lite bus output_packetizer0
    output_packetizer0_awvalid_o            => output_packetizer0_aximm_c_to_w.awvalid,
    output_packetizer0_awready_i            => output_packetizer0_aximm_w_to_c.awready,
    unsigned(output_packetizer0_awaddr_o)   => output_packetizer0_aximm_c_to_w.awaddr(12 downto 2),
    output_packetizer0_awprot_o             => output_packetizer0_aximm_c_to_w.awprot,
    output_packetizer0_wvalid_o             => output_packetizer0_aximm_c_to_w.wvalid,
    output_packetizer0_wready_i             => output_packetizer0_aximm_w_to_c.wready,
    output_packetizer0_wdata_o              => output_packetizer0_aximm_c_to_w.wdata,
    output_packetizer0_wstrb_o              => output_packetizer0_aximm_c_to_w.wstrb,
    output_packetizer0_bvalid_i             => output_packetizer0_aximm_w_to_c.bvalid,
    output_packetizer0_bready_o             => output_packetizer0_aximm_c_to_w.bready,
    output_packetizer0_bresp_i              => output_packetizer0_aximm_w_to_c.bresp,
    output_packetizer0_arvalid_o            => output_packetizer0_aximm_c_to_w.arvalid,
    output_packetizer0_arready_i            => output_packetizer0_aximm_w_to_c.arready,
    unsigned(output_packetizer0_araddr_o)   => output_packetizer0_aximm_c_to_w.araddr(12 downto 2),
    output_packetizer0_arprot_o             => output_packetizer0_aximm_c_to_w.arprot,
    output_packetizer0_rvalid_i             => output_packetizer0_aximm_w_to_c.rvalid,
    output_packetizer0_rready_o             => output_packetizer0_aximm_c_to_w.rready,
    output_packetizer0_rdata_i              => output_packetizer0_aximm_w_to_c.rdata,
    output_packetizer0_rresp_i              => output_packetizer0_aximm_w_to_c.rresp,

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
