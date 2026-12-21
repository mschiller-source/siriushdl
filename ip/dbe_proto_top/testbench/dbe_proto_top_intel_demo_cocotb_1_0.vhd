-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   dbe_proto_top_intel_demo_cocotb_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: July 18, 2024
-- Description: Preps ProtoTop for Top level CocoTB simulation
--
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.dbe_proto_top_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_datacollector_ddr_cheby_1_0_consts_pkg.all;
use siriushdl.dsp_nci_spec_analyzer_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_fifo_fpga_to_sw_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_reset_cheby_1_0_consts_pkg.all;
use siriushdl.math_casper_wb_fft_dbe_axi_cheby_1_0_consts_pkg.all;
use siriushdl.jesd_input_processor_with_aximm_cheby_1_0_consts_pkg.all;
use siriushdl.dbe_input_processor_cheby_1_0_consts_pkg.all;
use work.aximm_fpga_version_cheby_1_0_consts_pkg.all;
use std.textio.all;
use siriushdl.math_fft_pkg_1_0.all;
use siriushdl.pkg_testbench_def.all;


entity dbe_proto_top_intel_demo_cocotb_1_0 is
  generic (     
      g_pps_clock_hz                : positive := 200000000; --199999999;
      g_build_year                  : positive := 2024;
      g_build_month                 : positive := 07;
      g_build_day                   : positive := 25;
      g_build_hour                  : natural  := 08;
      g_build_minute                : natural  := 59;
      g_build_second                : natural  := 45;
      g_build_flags                 : std_logic_vector(7 downto 0) := x"7E";
      g_build_major_version         : natural := 0;
      g_build_minor_version         : natural := 1;
      g_build_patch_version         : natural := 2;
      g_build_git_hash              : std_logic_vector(31 downto 0) := x"DEADBEEF";  
      g_build_rom_filename          : string  := "../../ip/aximm_fpga_version/testbench/dpram_init.txt";
      g_modules_to_include          : std_logic_vector(15 downto 0) := x"001F"; --disable the subgenerator by default
      g_twiddle_file_dir            : string  := "." -- where the twiddle tables for the Python FFT model are written
  );
  port(
      -- '1' makes the AXI4-Lite clock 16 times faster. The test sets it when all that is left to do
      -- is reading results, which otherwise takes an hour of run time.
      i_fast_aximm_clk              : in std_logic := '0';
      -- no defined clock for pps
      --i_pps_no_clock                : in std_logic;
      i_sys_ref                     : in std_logic;

      -- i_j204_rx_clk clock domain!
      --i_j204_phy_clk                : in  std_logic;             -- J204 Receiver clock from GTX
      i_data_from_phyA              : in  std_logic_vector(255 downto 0); -- This assumes that the higher level parses the 80 bit inteferace to the actual Intel PHY into the 32 bit interface we plan to require
      i_data_from_phyA_valid        : in  std_logic;
      i_data_from_phyB              : in  std_logic_vector(255 downto 0); -- This assumes that the higher level parses the 80 bit inteferace to the actual Intel PHY into the 32 bit interface we plan to require
      i_data_from_phyB_valid        : in  std_logic;
      i_j204_phy_data_ready         : in std_logic;
      i_lane_lock_to_ref            : in std_logic_vector(15 downto 0);
      i_lane_lock_to_data           : in std_logic_vector(15 downto 0);                 
      o_j204_phy_reset              : out std_logic;

      --i_j204_frame_clk              : in std_logic;              -- From local PLL, but should be same frequency as i_j204_rx_clk
      

      --i_aximm_clk                   : in    std_logic;
      i_aximm_reset                 : in    std_logic; -- positive asserted reset!
      o_jesd_pllreset               : out std_logic;
      


      aximml_awvalid                : in    std_logic;
      aximml_awready                : out   std_logic;
      aximml_awaddr                 : in    std_logic_vector(19 downto 0);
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
      aximml_araddr                 : in    std_logic_vector(19 downto 0);
      aximml_arprot                 : in    std_logic_vector(2 downto 0);
      aximml_rvalid                 : out   std_logic;
      aximml_rready                 : in    std_logic;
      aximml_rdata                  : out   std_logic_vector(31 downto 0);
      aximml_rresp                  : out   std_logic_vector(1 downto 0);

  


      -- Controller Ports (to/from downstream Workers)
      --DDRA Memery Controller ports
      ddra_awready                  : in std_logic;
      ddra_awvalid                  : out std_logic;
      ddra_awaddr                   : out std_logic_vector(63 downto 0);
      ddra_awid                     : out std_logic_vector(7 downto 0);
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
      ddra_bid                      : in std_logic_vector(7 downto 0);

      ddra_arready                  : in std_logic;    
      ddra_arvalid                  : out std_logic;
      ddra_araddr                   : out std_logic_vector(63 downto 0);
      ddra_arid                     : out std_logic_vector(7 downto 0);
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
      ddra_rid                      : in std_logic_vector(7 downto 0);
      ddra_rresp                    : in std_logic_vector(1 downto 0);
      ddra_rlast                    : in std_logic;  


      
      --i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 625MHz
      --i_dsp_clk_div2                : in std_logic;
      --i_dsp_clk_div3                : in std_logic;
      --i_dsp_reset                   : in std_logic

      -- Controller Ports (to/from downstream Workers)
      --i_ddra_clock                  : in  std_logic;
      i_ddra_reset                  : in std_logic



  );
end entity dbe_proto_top_intel_demo_cocotb_1_0;

architecture dbe_proto_top_intel_demo_cocotb_1_0_arch of dbe_proto_top_intel_demo_cocotb_1_0 is
  signal j204_phy_clk : std_logic;
  signal j204_frame_clk : std_logic;
  signal aximm_clk : std_logic;
  signal aximm_clk_delay : std_logic; -- @suppress "Signal aximm_clk_delay is never read"

  signal dsp_clk : std_logic;
  signal dsp_clk_div2 : std_logic;
  signal dsp_clk_div3 : std_logic;
  signal dsp_clk625   : std_logic;
  signal ddra_clock : std_logic;
  signal test_done  : std_logic := '0'; -- @suppress "Signal test_done is never written"

  signal ctb_DBE_PROTO_TOP_JESD_MODE30A_ADDR            : Natural := c_DBE_PROTO_TOP_JESD_MODE30A_ADDR; -- @suppress "Unused declaration"
  signal ctb_DBE_PROTO_TOP_JESD_MODE30B_ADDR            : Natural := c_DBE_PROTO_TOP_JESD_MODE30B_ADDR; -- @suppress "Unused declaration"
  signal ctb_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR     : Natural := c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR; -- @suppress "Unused declaration"
  signal ctb_DBE_PROTO_TOP_FFT_PROCESSOR_ADDR           : Natural := c_DBE_PROTO_TOP_FFT_PROCESSOR_ADDR; -- @suppress "Unused declaration"
  signal ctb_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR           : Natural := c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR; -- @suppress "Unused declaration"
  signal ctb_DBE_PROTO_TOP_FPGA_VER_ADDR                : Natural := c_DBE_PROTO_TOP_FPGA_VER_ADDR; -- @suppress "Unused declaration"
  signal ctb_DBE_PROTO_TOP_DATACOLLECTOR_ADDR           : Natural := c_DBE_PROTO_TOP_DATACOLLECTOR_ADDR; -- @suppress "Unused declaration"

  -- dc_constants
  signal ctb_dc_reset_reg_addr              : Natural := c_DBE_PROTO_TOP_DATACOLLECTOR_ADDR+c_AXIMM_DATACOLLECTOR_DDR_DATACOLLECTOR_RESET_ADDR+c_AXIMM_RESET_RESETCONTROL_ADDR; -- @suppress "Unused declaration"
  --signal ctb_dc_HOSTBUSADDRESSI_addr        : Natural := c_DBE_PROTO_TOP_DATACOLLECTOR_ADDR+c_AXIMM_DATACOLLECTOR_DDR_HOSTBUSADDRESSI_ADDR; -- @suppress "Unused declaration"
  --signal ctb_dc_HOSTBUSADDRESSQ_addr        : Natural := c_DBE_PROTO_TOP_DATACOLLECTOR_ADDR+c_AXIMM_DATACOLLECTOR_DDR_HOSTBUSADDRESSQ_ADDR; -- @suppress "Unused declaration"

  -- nci Block
  signal ctb_nci_reset_reg_addr             : natural := c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR+c_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO_ADDR+c_AXIMM_FIFO_FPGA_TO_SW_INPUTRESET_ADDR+c_AXIMM_RESET_RESETCONTROL_ADDR; -- @suppress "Unused declaration"
  signal ctb_nci_fifo_flags_addr            : natural := c_DBE_PROTO_TOP_NCI_PROCESSOR_ADDR+c_DSP_NCI_SPEC_ANALYZER_NCI_DATA_FIFO_ADDR+c_AXIMM_FIFO_FPGA_TO_SW_FIFO_FLAGS_ADDR; -- @suppress "Unused declaration"

  -- fft block
  signal ctb_fft_reset_reg_addr             : natural := c_DBE_PROTO_TOP_FFT_PROCESSOR_ADDR+c_MATH_CASPER_WB_FFT_DBE_AXI_FFTRESET_ADDR+c_AXIMM_RESET_RESETCONTROL_ADDR; -- @suppress "Unused declaration"

  -- Input Processor
  signal ctb_inputproc_reset_reg_addr       : natural := c_DBE_PROTO_TOP_DBE_INPUT_PROCESSOR_ADDR+c_DBE_INPUT_PROCESSOR_DBEINPUTRESETGEN_ADDR+c_AXIMM_RESET_RESETCONTROL_ADDR; -- @suppress "Unused declaration"


  -- FPGAversion block
  signal ctb_fpgaver_day_month_year_addr    : natural := c_DBE_PROTO_TOP_FPGA_VER_ADDR+c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_ADDR; -- @suppress "Unused declaration"
  signal ctb_fpgaver_hh_mm_ss_addr          : natural := c_DBE_PROTO_TOP_FPGA_VER_ADDR+c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_ADDR; -- @suppress "Unused declaration"
  signal ctb_fpgaver_semanticv_addr         : natural := c_DBE_PROTO_TOP_FPGA_VER_ADDR+c_AXIMM_FPGA_VERSION_SEMANTIC_VERSION_ADDR; -- @suppress "Unused declaration"
  signal ctb_fpgaver_githash_addr           : natural := c_DBE_PROTO_TOP_FPGA_VER_ADDR+c_AXIMM_FPGA_VERSION_GIT_HASH_ADDR; -- @suppress "Unused declaration"
  signal ctb_fpgaver_gitdesc_rom_addr       : natural := c_DBE_PROTO_TOP_FPGA_VER_ADDR+c_AXIMM_FPGA_VERSION_GITDESCRIBESTRING_ADDR; -- @suppress "Unused declaration"

constant c_fft_size_log2 : integer := 13;
constant c_twiddle_width : integer := 18;
signal nc_phy_reset : std_logic; -- @suppress "Signal nc_phy_reset is never read"

begin
phy_gen : process
begin
    j204_phy_clk <= '0';
    wait for 40 nS; -- really this should be 412.5MHZ which is 1.2121212121ns , but if we multiply by 33 we get something more represetable in simulation
    j204_phy_clk <= '1';
    wait for 40 nS;
    if test_done='1' then
        wait;
    end if;
end process phy_gen;

j204_clk_gen : process
begin
    j204_frame_clk <= '0';
    wait for 82.5 nS; -- really this should be 200Mhz which is 2.5nS here, but because we multiplied phy clock by 33 we do the same here.
    j204_frame_clk <= '1';
    wait for 82.5 nS;
    if test_done='1' then
        wait;
    end if;
end process j204_clk_gen;

axi_clk_gen : process
begin
    aximm_clk <= '0';
    wait for sel_a_b(i_fast_aximm_clk='1',10,165) * 1 nS; -- really this should be 100Mhz which is 5nS here, but because we multiplied phy clock by 33 we do the same here.
    aximm_clk <= '1';
    wait for sel_a_b(i_fast_aximm_clk='1',10,165) * 1 nS;
    if test_done='1' then
        wait;
    end if;
end process axi_clk_gen;
aximm_clk_delay <= aximm_clk after 10 ps;

-- In hardware the DSP clk is set to 550MHz but it's not super critical
-- That would be 5.5 times faster than aximm which suggests 30ns high/low time would be approriate
dsp_clk_gen : process
begin
    dsp_clk <= '0';
    wait for 30.938 nS; -- really this should be 533.33333Mhz but we multiplied by 33 above so we do the same here.
    dsp_clk <= '1';
    wait for 30.937 nS;
    if test_done='1' then
        wait;
    end if;
end process dsp_clk_gen;

-- In hardware the DSP clk is set to 550MHz but it's not super critical
-- That would be 5.5 times faster than aximm which suggests 30ns high/low time would be approriate
dsp_clk_div2_gen : process
begin
    dsp_clk_div2 <= '0';
    wait for 61.875 nS; 
    dsp_clk_div2 <= '1';
    wait for 61.875 nS;
    if test_done='1' then
        wait;
    end if;
end process dsp_clk_div2_gen;

dsp_clk_div3_gen : process
begin
    dsp_clk_div3 <= '0';
    wait for 92.812 nS; 
    dsp_clk_div3 <= '1';
    wait for 92.813 nS;
    if test_done='1' then
        wait;
    end if;
end process dsp_clk_div3_gen;

dsp_clk_625_gen : process
begin
    dsp_clk625 <= '0';
    wait for 26.4 ns; -- really this is 625MHz, but we multiplied by 33 above so we do the same here.
    dsp_clk625 <= '1';
    wait for 26.4 ns;
    if test_done='1' then
        wait;
    end if;
end process dsp_clk_625_gen;


-- DDR clock is nominally 300MHz, which would be 3.333nS period and at 33x, that would be 110nS period 
-- but let's generate something faster so we can operate in I/Q mode like a real DBE.
-- Note simulation has proven this design with only 1 memory is not good enough for 8GSPS I/Q, hence the reason we are operating the memory at a synthetically higher clock rate (~475MHz)
ddra_clock_gen : process
begin
    ddra_clock <= '0';
    wait for 35 nS; 
    ddra_clock <= '1';
    wait for 35 nS;
    if test_done='1' then
        wait;
    end if;
end process ddra_clock_gen;

timecheck_proc : process
begin
    wait for 100 us;
    report "Time Check" severity note;
    if test_done='1' then
        wait;
    end if;
end process timecheck_proc;
dumptwidroms : PROCESS
    variable twidI              : signed (c_twiddle_width-1 downto 0);
    variable twidQ              : signed (c_twiddle_width-1 downto 0);
    --variable twidIR             : REAL;
    --variable twidQR             : REAL;
    variable line_var           : line;
    file text_file              : text;
    --file textR_file             : text;
    variable temp_number        : integer;
    variable fftsize            : integer;
  BEGIN
    wait for 1 ns;
    for stageidx in 0 to c_fft_size_log2 loop
      fftsize := 2**stageidx;
      -- The tables are shared by all FFT testbenches of a run: only write the ones that are missing
      if not(file_exists(g_twiddle_file_dir & "/" & "twiddlepkg_twidth" & integer'image(c_twiddle_width) & "_fftsize" & integer'image(fftsize) & ".txt")) then
        file_open(text_file,g_twiddle_file_dir & "/" & "twiddlepkg_twidth" & integer'image(c_twiddle_width) & "_fftsize" & integer'image(fftsize) & ".txt",WRITE_MODE);
        --file_open(textR_file,output_path & "/" & "twiddlepkgR_twidth" & integer'image(g_twiddle_width) & "_fftsize" & integer'image(fftsize) & ".txt",WRITE_MODE);

        report "FFTsize = " & integer'image(fftsize) & " Twiddle Width = " & integer'image(c_twiddle_width) severity note;
        for k in 0 to fftsize-1 loop
            twidI           := gen_twiddle_factor(k,fftsize,c_twiddle_width,false,true);
            --twidIR          := gen_twiddle_factor_real(k,0,stageidx,1,g_twiddle_width,false,true);
            temp_number     := to_integer(twidI);
            write(line_var,temp_number);
            writeline(text_file,line_var);
            --write(line_var,twidIR);
            --writeline(textR_file,line_var);
            twidQ           := gen_twiddle_factor(k,fftsize,c_twiddle_width,false,false);
            --twidQR          := gen_twiddle_factor_real(k,0,stageidx,1,g_twiddle_width,false,false);
            temp_number     := to_integer(twidQ);
            write(line_var,temp_number);
            writeline(text_file,line_var);
            --write(line_var,twidQR);
            --writeline(textR_file,line_var);
        end loop;  
        file_close(text_file);
      end if;
      --file_close(textR_file);
    end loop;
    wait;
end process;

uut : entity siriushdl.dbe_proto_top_intel_demo_1_0
    generic map(
        g_pps_clock_hz                          => g_pps_clock_hz,
        g_build_year                            => g_build_year,
        g_build_month                           => g_build_month,
        g_build_day                             => g_build_day,
        g_build_hour                            => g_build_hour,
        g_build_minute                          => g_build_minute,
        g_build_second                          => g_build_second,
        g_build_flags                           => g_build_flags,
        g_build_major_version                   => g_build_major_version,
        g_build_minor_version                   => g_build_minor_version,
        g_build_patch_version                   => g_build_patch_version,
        g_build_git_hash                        => g_build_git_hash,
        g_build_rom_filename                    => g_build_rom_filename,
        g_modules_to_include                    => g_modules_to_include,
        g_use_patented                          => false
    )
    port map(
        i_sys_ref                               => i_sys_ref,
        i_dsp_pll_lock                          => '1',
        i_jesd_fpga_pll_lock                    => '1',
        i_sys_pll_lock                          => '1',
        i_jesd_locked_to_ref                    => x"FFFF",
        i_jesd_locked_to_data                   => x"FFFF",
        i_j204_phy_clk(0)                       => j204_phy_clk,
        i_j204_phy_clk(1)                       => j204_phy_clk,
        i_j204_datalane0                        => i_data_from_phyA(31 downto 0),
        i_j204_datalane0_valid                  => i_data_from_phyA_valid,
        i_j204_datalane1                        => i_data_from_phyA(63 downto 32),
        i_j204_datalane1_valid                  => i_data_from_phyA_valid,
        i_j204_datalane2                        => i_data_from_phyA(95 downto 64),
        i_j204_datalane2_valid                  => i_data_from_phyA_valid,
        i_j204_datalane3                        => i_data_from_phyA(127 downto 96),
        i_j204_datalane3_valid                  => i_data_from_phyA_valid,
        i_j204_datalane4                        => i_data_from_phyA(159 downto 128),
        i_j204_datalane4_valid                  => i_data_from_phyA_valid,
        i_j204_datalane5                        => i_data_from_phyA(191 downto 160),
        i_j204_datalane5_valid                  => i_data_from_phyA_valid,
        i_j204_datalane6                        => i_data_from_phyA(223 downto 192),
        i_j204_datalane6_valid                  => i_data_from_phyA_valid,
        i_j204_datalane7                        => i_data_from_phyA(255 downto 224),
        i_j204_datalane7_valid                  => i_data_from_phyA_valid,
        i_j204_datalane8                        => i_data_from_phyB(31 downto 0),
        i_j204_datalane8_valid                  => i_data_from_phyB_valid,
        i_j204_datalane9                        => i_data_from_phyB(63 downto 32),
        i_j204_datalane9_valid                  => i_data_from_phyB_valid,
        i_j204_datalane10                       => i_data_from_phyB(95 downto 64),
        i_j204_datalane10_valid                 => i_data_from_phyB_valid,
        i_j204_datalane11                       => i_data_from_phyB(127 downto 96),
        i_j204_datalane11_valid                 => i_data_from_phyB_valid,
        i_j204_datalane12                       => i_data_from_phyB(159 downto 128),
        i_j204_datalane12_valid                 => i_data_from_phyB_valid,
        i_j204_datalane13                       => i_data_from_phyB(191 downto 160),
        i_j204_datalane13_valid                 => i_data_from_phyB_valid,
        i_j204_datalane14                       => i_data_from_phyB(223 downto 192),
        i_j204_datalane14_valid                 => i_data_from_phyB_valid,
        i_j204_datalane15                       => i_data_from_phyB(255 downto 224),
        i_j204_datalane15_valid                 => i_data_from_phyB_valid,
        i_j204_phy_data_ready                   => i_j204_phy_data_ready,
        i_lane_lock_to_ref                      => i_lane_lock_to_ref,
        i_lane_lock_to_data                     => i_lane_lock_to_data,
        o_j204_phy_reset(0)                     => o_j204_phy_reset,
        o_j204_phy_reset(1)                     => nc_phy_reset,
        i_j204_frame_clk                        => j204_frame_clk,
        i_aximm_clk                             => aximm_clk,
        i_aximm_reset                           => i_aximm_reset,
        o_jesd_pllreset                         => o_jesd_pllreset,
        aximml_awvalid                          => aximml_awvalid,
        aximml_awready                          => aximml_awready,
        aximml_awaddr                           => aximml_awaddr,
        aximml_awprot                           => aximml_awprot,
        aximml_wvalid                           => aximml_wvalid,
        aximml_wready                           => aximml_wready,
        aximml_wdata                            => aximml_wdata,
        aximml_wstrb                            => aximml_wstrb,
        aximml_bvalid                           => aximml_bvalid,
        aximml_bready                           => aximml_bready,
        aximml_bresp                            => aximml_bresp,
        aximml_arvalid                          => aximml_arvalid,
        aximml_arready                          => aximml_arready,
        aximml_araddr                           => aximml_araddr,
        aximml_arprot                           => aximml_arprot,
        aximml_rvalid                           => aximml_rvalid,
        aximml_rready                           => aximml_rready,
        aximml_rdata                            => aximml_rdata,
        aximml_rresp                            => aximml_rresp,
        i_eth_mac_400g_0_if_clk                 => '0',
        o_eth_mac_400g_0_reconfig_reset         => open,
        o_eth_mac_400g_0_arst_n                 => open,
        o_eth_mac_400g_0_tx_arst_n              => open,
        o_eth_mac_400g_0_rx_arst_n              => open,
        o_eth_mac_400g_0_regs_address           => open,
        o_eth_mac_400g_0_regs_writedata         => open,
        o_eth_mac_400g_0_regs_byteenable        => open,
        o_eth_mac_400g_0_regs_read              => open,
        o_eth_mac_400g_0_regs_write             => open,
        i_eth_mac_400g_0_regs_readdata          => (others=>'0'),
        i_eth_mac_400g_0_regs_readdatavalid     => '0',
        i_eth_mac_400g_0_regs_waitrequest       => '0',
        i_eth_mac_400g_0_rst_ack_n              => '0',
        i_eth_mac_400g_0_tx_rst_ack_n           => '0',
        i_eth_mac_400g_0_rx_rst_ack_n           => '0',
        i_eth_mac_400g_0_sys_pll_locked         => '0',
        i_eth_mac_400g_0_cdr_lock               => '0',
        i_eth_mac_400g_0_tx_pll_locked          => '0',
        i_eth_mac_400g_0_tx_lanes_stable        => '0',
        i_eth_mac_400g_0_rx_pcs_ready           => '0',
        i_eth_mac_400g_0_rx_block_lock          => '0',
        i_eth_mac_400g_0_rx_am_lock             => '0',
        i_eth_mac_400g_0_rx_pcs_fully_aligned   => '0',
        o_eth_mac_400g_0_tx_mac_data            => open,
        o_eth_mac_400g_0_tx_mac_valid           => open,
        o_eth_mac_400g_0_tx_mac_inframe         => open,
        o_eth_mac_400g_0_tx_mac_eop_empty       => open,
        i_eth_mac_400g_0_tx_mac_ready           => '0',
        o_eth_mac_400g_0_tx_mac_error           => open,
        o_eth_mac_400g_0_tx_mac_skip_crc        => open,
        i_eth_mac_400g_0_rx_mac_data            => (others => '0'),
        i_eth_mac_400g_0_rx_mac_valid           => '0',
        i_eth_mac_400g_0_rx_mac_inframe         => (others => '0'),
        i_eth_mac_400g_0_rx_mac_eop_empty       => (others => '0'),
        i_eth_mac_400g_0_rx_mac_fcs_error       => (others => '0'),
        i_eth_mac_400g_0_rx_mac_error           => (others => '0'),
        i_eth_mac_400g_0_rx_mac_status          => (others => '0'),
        i_eth_mac_400g_1_if_clk                 => '0',
        o_eth_mac_400g_1_reconfig_reset         => open,
        o_eth_mac_400g_1_arst_n                 => open,
        o_eth_mac_400g_1_tx_arst_n              => open,
        o_eth_mac_400g_1_rx_arst_n              => open,
        o_eth_mac_400g_1_regs_address           => open,
        o_eth_mac_400g_1_regs_writedata         => open,
        o_eth_mac_400g_1_regs_byteenable        => open,
        o_eth_mac_400g_1_regs_read              => open,
        o_eth_mac_400g_1_regs_write             => open,
        i_eth_mac_400g_1_regs_readdata          => (others=>'0'),
        i_eth_mac_400g_1_regs_readdatavalid     => '0',
        i_eth_mac_400g_1_regs_waitrequest       => '0',
        i_eth_mac_400g_1_rst_ack_n              => '0',
        i_eth_mac_400g_1_tx_rst_ack_n           => '0',
        i_eth_mac_400g_1_rx_rst_ack_n           => '0',
        i_eth_mac_400g_1_sys_pll_locked         => '0',
        i_eth_mac_400g_1_cdr_lock               => '0',
        i_eth_mac_400g_1_tx_pll_locked          => '0',
        i_eth_mac_400g_1_tx_lanes_stable        => '0',
        i_eth_mac_400g_1_rx_pcs_ready           => '0',
        i_eth_mac_400g_1_rx_block_lock          => '0',
        i_eth_mac_400g_1_rx_am_lock             => '0',
        i_eth_mac_400g_1_rx_pcs_fully_aligned   => '0',
        o_eth_mac_400g_1_tx_mac_data            => open,
        o_eth_mac_400g_1_tx_mac_valid           => open,
        o_eth_mac_400g_1_tx_mac_inframe         => open,
        o_eth_mac_400g_1_tx_mac_eop_empty       => open,
        i_eth_mac_400g_1_tx_mac_ready           => '0',
        o_eth_mac_400g_1_tx_mac_error           => open,
        o_eth_mac_400g_1_tx_mac_skip_crc        => open,
        i_eth_mac_400g_1_rx_mac_data            => (others => '0'),
        i_eth_mac_400g_1_rx_mac_valid           => '0',
        i_eth_mac_400g_1_rx_mac_inframe         => (others => '0'),
        i_eth_mac_400g_1_rx_mac_eop_empty       => (others => '0'),
        i_eth_mac_400g_1_rx_mac_fcs_error       => (others => '0'),
        i_eth_mac_400g_1_rx_mac_error           => (others => '0'),
        i_eth_mac_400g_1_rx_mac_status          => (others => '0'),
        o_eth_xcvr_0_regs_address               => open,
        o_eth_xcvr_0_regs_writedata             => open,
        o_eth_xcvr_0_regs_byteenable            => open,
        o_eth_xcvr_0_regs_read                  => open,
        o_eth_xcvr_0_regs_write                 => open,
        i_eth_xcvr_0_regs_readdata              => (others=>'0'),
        i_eth_xcvr_0_regs_readdatavalid         => '0',
        i_eth_xcvr_0_regs_waitrequest           => '0',
        o_eth_xcvr_1_regs_address               => open,
        o_eth_xcvr_1_regs_writedata             => open,
        o_eth_xcvr_1_regs_byteenable            => open,
        o_eth_xcvr_1_regs_read                  => open,
        o_eth_xcvr_1_regs_write                 => open,
        i_eth_xcvr_1_regs_readdata              => (others=>'0'),
        i_eth_xcvr_1_regs_readdatavalid         => '0',
        i_eth_xcvr_1_regs_waitrequest           => '0',
        o_eth_xcvr_2_regs_address               => open,
        o_eth_xcvr_2_regs_writedata             => open,
        o_eth_xcvr_2_regs_byteenable            => open,
        o_eth_xcvr_2_regs_read                  => open,
        o_eth_xcvr_2_regs_write                 => open,
        i_eth_xcvr_2_regs_readdata              => (others=>'0'),
        i_eth_xcvr_2_regs_readdatavalid         => '0',
        i_eth_xcvr_2_regs_waitrequest           => '0',
        o_eth_xcvr_3_regs_address               => open,
        o_eth_xcvr_3_regs_writedata             => open,
        o_eth_xcvr_3_regs_byteenable            => open,
        o_eth_xcvr_3_regs_read                  => open,
        o_eth_xcvr_3_regs_write                 => open,
        i_eth_xcvr_3_regs_readdata              => (others=>'0'),
        i_eth_xcvr_3_regs_readdatavalid         => '0',
        i_eth_xcvr_3_regs_waitrequest           => '0',
        o_eth_xcvr_4_regs_address               => open,
        o_eth_xcvr_4_regs_writedata             => open,
        o_eth_xcvr_4_regs_byteenable            => open,
        o_eth_xcvr_4_regs_read                  => open,
        o_eth_xcvr_4_regs_write                 => open,
        i_eth_xcvr_4_regs_readdata              => (others=>'0'),
        i_eth_xcvr_4_regs_readdatavalid         => '0',
        i_eth_xcvr_4_regs_waitrequest           => '0',
        o_eth_xcvr_5_regs_address               => open,
        o_eth_xcvr_5_regs_writedata             => open,
        o_eth_xcvr_5_regs_byteenable            => open,
        o_eth_xcvr_5_regs_read                  => open,
        o_eth_xcvr_5_regs_write                 => open,
        i_eth_xcvr_5_regs_readdata              => (others=>'0'),
        i_eth_xcvr_5_regs_readdatavalid         => '0',
        i_eth_xcvr_5_regs_waitrequest           => '0',
        o_eth_xcvr_6_regs_address               => open,
        o_eth_xcvr_6_regs_writedata             => open,
        o_eth_xcvr_6_regs_byteenable            => open,
        o_eth_xcvr_6_regs_read                  => open,
        o_eth_xcvr_6_regs_write                 => open,
        i_eth_xcvr_6_regs_readdata              => (others=>'0'),
        i_eth_xcvr_6_regs_readdatavalid         => '0',
        i_eth_xcvr_6_regs_waitrequest           => '0',
        o_eth_xcvr_7_regs_address               => open,
        o_eth_xcvr_7_regs_writedata             => open,
        o_eth_xcvr_7_regs_byteenable            => open,
        o_eth_xcvr_7_regs_read                  => open,
        o_eth_xcvr_7_regs_write                 => open,
        i_eth_xcvr_7_regs_readdata              => (others=>'0'),
        i_eth_xcvr_7_regs_readdatavalid         => '0',
        i_eth_xcvr_7_regs_waitrequest           => '0',
        ddra_awready                            => ddra_awready,
        ddra_awvalid                            => ddra_awvalid,
        ddra_awaddr                             => ddra_awaddr,
        ddra_awid                               => ddra_awid,
        ddra_awprot                             => ddra_awprot,
        ddra_awlen                              => ddra_awlen,
        ddra_awsize                             => ddra_awsize,
        ddra_awburst                            => ddra_awburst,
        ddra_awlock                             => ddra_awlock,
        ddra_awcache                            => ddra_awcache,
        ddra_awqos                              => ddra_awqos,
        ddra_wready                             => ddra_wready,
        ddra_wvalid                             => ddra_wvalid,
        ddra_wdata                              => ddra_wdata,
        ddra_wstrb                              => ddra_wstrb,
        ddra_wlast                              => ddra_wlast,
        ddra_bready                             => ddra_bready,
        ddra_bvalid                             => ddra_bvalid,
        ddra_bresp                              => ddra_bresp,
        ddra_bid                                => ddra_bid,
        ddra_arready                            => ddra_arready,
        ddra_arvalid                            => ddra_arvalid,
        ddra_araddr                             => ddra_araddr,
        ddra_arid                               => ddra_arid,
        ddra_arlen                              => ddra_arlen,
        ddra_arsize                             => ddra_arsize,
        ddra_arburst                            => ddra_arburst,
        ddra_arlock                             => ddra_arlock,
        ddra_arcache                            => ddra_arcache,
        ddra_arprot                             => ddra_arprot,
        ddra_arqos                              => ddra_arqos,
        ddra_rready                             => ddra_rready,
        ddra_rvalid                             => ddra_rvalid,
        ddra_rdata                              => ddra_rdata,
        ddra_rid                                => ddra_rid,
        ddra_rresp                              => ddra_rresp,
        ddra_rlast                              => ddra_rlast,
        i_dsp_clk                               => dsp_clk,
        i_dsp_clk_div2                          => dsp_clk_div2,
        i_dsp_clk_div3                          => dsp_clk_div3,
        i_dsp_clk625                            => dsp_clk625,
        i_ddra_clock                            => ddra_clock,
        i_ddra_reset                            => i_ddra_reset
    );


end architecture dbe_proto_top_intel_demo_cocotb_1_0_arch;
