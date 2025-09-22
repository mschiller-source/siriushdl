--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   pkg_aximm_fpga_version_def
-- Created by: Matthew Schiller
-- Created on: March 4, 2024
-- Description: Reusable Testbench procedures for aximm_fpga_Version
--

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use work.aximm_fpga_version_cheby_1_0_consts_pkg.all;
use std.textio.all;

library vunit_lib; 
context vunit_lib.vunit_context;
context vunit_lib.vc_context;

package pkg_aximm_fpga_version_def is



  procedure verify_fpga_version(
    constant c_build_year           : integer; 
    constant c_build_month          : integer;
    constant c_build_day            : integer;
    constant c_build_hour           : integer;
    constant c_build_minute         : integer;
    constant c_build_second         : integer;
    constant c_build_flags          : std_logic_vector(7 downto 0);
    constant c_build_major_version  : integer;
    constant c_build_minor_version  : integer;
    constant c_build_patch_version  : integer;
    constant c_build_option         : std_logic_vector(15 downto 0);
    constant c_git_hash             : std_logic_vector(31 downto 0);
    constant baseaddr               : natural;
    signal net                      : inout network_t;
    constant axil_bus               : bus_master_t);



end package pkg_aximm_fpga_version_def;
package body pkg_aximm_fpga_version_def Is


  procedure verify_fpga_version(
    constant c_build_year           : integer; 
    constant c_build_month          : integer;
    constant c_build_day            : integer;
    constant c_build_hour           : integer;
    constant c_build_minute         : integer;
    constant c_build_second         : integer;
    constant c_build_flags          : std_logic_vector(7 downto 0);
    constant c_build_major_version  : integer;
    constant c_build_minor_version  : integer;
    constant c_build_patch_version  : integer;
    constant c_build_option         : std_logic_vector(15 downto 0);
    constant c_git_hash             : std_logic_vector(31 downto 0);
    constant baseaddr               : natural;
    signal net                      : inout network_t;
    constant axil_bus               : bus_master_t) Is
    
    variable check_var              : std_logic_vector(31 downto 0);
    variable uppercnt               : unsigned(7 downto 0);
    variable lowercnt               : unsigned(7 downto 0);
    variable romaddr                : natural;
  begin
    check_var := x"00000000";
    check_var(15+c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_BUILD_YEAR_OFFSET downto c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_BUILD_YEAR_OFFSET)    := std_logic_vector(to_unsigned(c_build_year,16));
    check_var(7+c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_BUILD_MONTH_OFFSET downto c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_BUILD_MONTH_OFFSET)   := std_logic_vector(to_unsigned(c_build_month,8));
    check_var(7+c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_BUILD_DAY_OFFSET downto c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_BUILD_DAY_OFFSET)       := std_logic_vector(to_unsigned(c_build_day,8));
    check_bus(net,axil_bus,baseaddr+c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_ADDR,check_var,"YEAR_MONTH_DAY Not as Expected");
    
    check_var := x"00000000";
    check_var(7+c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_BUILD_HOUR_OFFSET downto c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_BUILD_HOUR_OFFSET)                 := std_logic_vector(to_unsigned(c_build_hour,8));
    check_var(7+c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_BUILD_MINUTE_OFFSET downto c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_BUILD_MINUTE_OFFSET)             := std_logic_vector(to_unsigned(c_build_minute,8));
    check_var(7+c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_BUILD_SECOND_OFFSET downto c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_BUILD_SECOND_OFFSET)             := std_logic_vector(to_unsigned(c_build_second,8));
    
    check_var(31 downto c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_AUTOBUILD_OFFSET) := c_build_flags;
    --check_var(c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_AUTOBUILD_OFFSET)         := '0';
    --check_var(c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_RELEASE_BUILD_OFFSET)     := '0';
    --check_var(c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_DEV_BRANCH_OFFSET)        := '1';
    --check_var(c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_MAIN_BRANCH_OFFSET)       := '1';

    check_bus(net,axil_bus,baseaddr+c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_ADDR,check_var,"HH_MM_SS_FLAGS Not as expected"); 

    check_var(31 downto c_AXIMM_FPGA_VERSION_SEMANTIC_VERSION_MAJOR_VERSION_OFFSET) := std_logic_vector(to_unsigned(c_build_major_version,16));
    check_var(c_AXIMM_FPGA_VERSION_SEMANTIC_VERSION_MAJOR_VERSION_OFFSET-1 downto c_AXIMM_FPGA_VERSION_SEMANTIC_VERSION_MINOR_VERSION_OFFSET) := std_logic_vector(to_unsigned(c_build_minor_version,8));
    check_var(c_AXIMM_FPGA_VERSION_SEMANTIC_VERSION_MINOR_VERSION_OFFSET-1 downto c_AXIMM_FPGA_VERSION_SEMANTIC_VERSION_PATCH_VERSION_OFFSET) := std_logic_vector(to_unsigned(c_build_patch_version,8));
    check_bus(net,axil_bus,baseaddr+c_AXIMM_FPGA_VERSION_SEMANTIC_VERSION_ADDR,check_var,"Semantic Versioning Not as expected"); 

    check_var := x"0000" & c_build_option;
    check_bus(net,axil_bus,baseaddr+c_AXIMM_FPGA_VERSION_BUILD_OPTIONS_ADDR,check_var,"Build Options not as expected");
    check_var := c_git_hash;
    check_bus(net,axil_bus,baseaddr+c_AXIMM_FPGA_VERSION_GIT_HASH_ADDR,check_var,"Git Hash not as expected"); 



    uppercnt := to_unsigned(0,8);
    lowercnt := to_unsigned(192,8);
    for idx in 0 to 255 loop
        -- this assumes the rom is programmed with a specific rom file
        romaddr := baseaddr+c_AXIMM_FPGA_VERSION_GITDESCRIBESTRING_ADDR+idx*4;
        report "Checking address 0x" & to_hstring(to_unsigned(romaddr,32)) severity note;
        check_var := std_logic_vector(uppercnt) & std_logic_vector(lowercnt) & std_logic_vector(uppercnt) & std_logic_vector(lowercnt);
        check_bus(net,axil_bus,romaddr,check_var,"ROM not as expected");
        uppercnt := uppercnt + 1;
        lowercnt := lowercnt + 1;
    end loop;
  end procedure verify_fpga_version;


end package body pkg_aximm_fpga_version_def;