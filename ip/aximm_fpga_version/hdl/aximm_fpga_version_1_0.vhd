--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  aximm_fpga_version
-- Created by: Matthew Schiller
-- Created on: Jan 6, 2023
-- Description: Implements a reusable FPGA Version block accessiable over AXI Memory Map Lite
-- Uses Generics from a python or TCL build system for regsiters and a ram initialization file
-- a GIT "Describe" block that contains additional information.
--------------------------------------------------------------------------------
-- Copyright NRAO 9/26/2023
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity aximm_fpga_version_1_0 is
  generic (
    g_build_year            : positive;
    g_build_month           : positive;
    g_build_day             : positive;
    g_build_hour            : positive;
    g_build_minute          : positive;
    g_build_second          : positive;
    g_build_flags           : std_logic_vector(7 downto 0);
    g_build_major_version   : positive;
    g_build_minor_version   : positive;
    g_build_patch_version   : positive;
    g_git_hash              : std_logic_vector(159 downto 0);  
    g_rom_filename          : string

  );
  port (
    i_aximm_clk             : in    std_logic;
    i_aximm_reset           : in    std_logic; -- positive asserted reset!
    i_aximm_c_to_w          : in    axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
    o_aximm_w_to_c          : out   axi_mm_lite32_w_to_c
  );
end aximm_fpga_version_1_0;

architecture aximm_fpga_version_1_0_arch of aximm_fpga_version_1_0 is
signal rom_rd         : std_logic;
signal rom_rd_d1      : std_logic;
signal rom_rd_d2      : std_logic;

signal rom_rd_valid   : std_logic;
signal rom_addr       : std_logic_vector(7 downto 0);
signal rom_data       : std_logic_vector(31 downto 0);
begin

cheby_mm_inst : entity siriushdl.aximm_fpga_version_cheby_1_0
    port map(
        aclk                               => i_aximm_clk,
        areset_n                           => not(i_aximm_reset),
        awvalid                            => i_aximm_c_to_w.awvalid,
        awready                            => o_aximm_w_to_c.awready,
        awaddr                             => std_logic_vector(i_aximm_c_to_w.awaddr(10 downto 2)),
        awprot                             => i_aximm_c_to_w.awprot,
        wvalid                             => i_aximm_c_to_w.wvalid,
        wready                             => o_aximm_w_to_c.wready,
        wdata                              => i_aximm_c_to_w.wdata,
        wstrb                              => i_aximm_c_to_w.wstrb,
        bvalid                             => o_aximm_w_to_c.bvalid,
        bready                             => i_aximm_c_to_w.bready,
        bresp                              => o_aximm_w_to_c.bresp,
        arvalid                            => i_aximm_c_to_w.arvalid,
        arready                            => o_aximm_w_to_c.arready,
        araddr                             => std_logic_vector(i_aximm_c_to_w.araddr(10 downto 2)),
        arprot                             => i_aximm_c_to_w.arprot,
        rvalid                             => o_aximm_w_to_c.rvalid,
        rready                             => i_aximm_c_to_w.rready,
        rdata                              => o_aximm_w_to_c.rdata,
        rresp                              => o_aximm_w_to_c.rresp,
        build_day_month_year_build_month_i => std_logic_vector(to_unsigned(g_build_month,4)),
        build_day_month_year_build_day_i   => std_logic_vector(to_unsigned(g_build_day,5)),
        build_day_month_year_build_year_i  => std_logic_vector(to_unsigned(g_build_year,16)),
        build_hh_mm_ss_build_second_i      => std_logic_vector(to_unsigned(g_build_second,6)),
        build_hh_mm_ss_build_minute_i      => std_logic_vector(to_unsigned(g_build_minute,6)),
        build_hh_mm_ss_build_hour_i        => std_logic_vector(to_unsigned(g_build_hour,5)),
        build_hh_mm_ss_AutoBuild_i         => g_build_flags(0),
        build_hh_mm_ss_Release_Build_i     => g_build_flags(1),
        build_hh_mm_ss_Dev_Branch_i        => g_build_flags(2),
        build_hh_mm_ss_Main_Branch_i       => g_build_flags(3),
        semantic_version_major_version_i   => std_logic_vector(to_unsigned(g_build_major_version,8)),
        semantic_version_minor_version_i   => std_logic_vector(to_unsigned(g_build_minor_version,8)),
        semantic_version_patch_version_i   => std_logic_vector(to_unsigned(g_build_patch_version,8)),
        Git_Hash_159_128_i                 => g_git_hash(159 downto 128),
        Git_Hash_127_96_i                  => g_git_hash(127 downto 96),
        Git_Hash_95_64_i                   => g_git_hash(95 downto 64),
        Git_Hash_63_32_i                   => g_git_hash(63 downto 32),
        Git_Hash_31_00_i                   => g_git_hash(31 downto 00),
        GitDescribeString_address_o        => rom_addr,
        GitDescribeString_readdata_i       => rom_data,
        GitDescribeString_writedata_o      => open,
        GitDescribeString_byteenable_o     => open,
        GitDescribeString_read_o           => rom_rd,
        GitDescribeString_write_o          => open,
        GitDescribeString_readdatavalid_i  => rom_rd_valid,
        GitDescribeString_waitrequest_i    => '0'
    );
clk_read_to_valid_proc : process (i_aximm_clk)
begin
  if rising_edge(i_aximm_clk) then
    rom_rd_d1     <= rom_rd;
    rom_rd_d2     <= rom_rd_d1;
    rom_rd_valid  <= rom_rd_d2;
  end if;
end process clk_read_to_valid_proc;

rom_inst : entity siriushdl.dual_port_memory_1_0
  generic map(
    g_data_width               => 32,
    g_size                     => 256,
    g_reg_inputs_clka          => true,
    g_reg_outputs_clka         => true,
    g_reg_inputs_clkb          => false,
    g_reg_outputs_clkb         => false,
    g_with_byte_enable         => false,
    g_addr_conflict_resolution => "read_first",
    g_init_file                => g_rom_filename,
    g_dual_clock               => false,
    g_fail_if_file_not_found   => true
  )
  port map(
    i_clkA                      => i_aximm_clk,
    i_resetA                    => i_aximm_reset,
    i_byte_write_enable_clkA    => "0000",
    i_write_enable_clkA         => '0',
    i_address_clkA              => unsigned(rom_addr),
    i_wr_data_clkA              => x"00000000",
    o_rd_data_clkA              => rom_data,
    i_clkB                      => '0',
    i_resetB                    => '0',
    i_byte_write_enable_clkB    => "0000",
    i_write_enable_clkB         => '0',
    i_address_clkB              => x"00",
    i_wr_data_clkB              => x"00000000",
    o_rd_data_clkB              => open
  );






end architecture aximm_fpga_version_1_0_arch;

