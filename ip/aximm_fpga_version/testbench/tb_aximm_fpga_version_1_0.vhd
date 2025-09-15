--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_aximm_fpga_version_1_0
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

library vunit_lib; 
context vunit_lib.vunit_context;
context vunit_lib.vc_context;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.aximm_fpga_version_cheby_1_0_consts_pkg.all;
use work.pkg_aximm_fpga_version_def.all;

entity tb_aximm_fpga_version_1_0 is
  generic (
    runner_cfg : string);
end entity tb_aximm_fpga_version_1_0;

architecture tb_aximm_fpga_version_1_0_arch of tb_aximm_fpga_version_1_0 is
constant c_init_file        : string := tb_path(runner_cfg) & "dpram_init.txt";
signal test_done            : std_logic;
signal aximm_clk            : std_logic;
signal aximm_reset          : std_logic;
signal aximm_c_to_w         : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c         : t_axi_mm_lite32_w_to_c;
constant axil_bus           : bus_master_t := new_bus(data_length => 32, address_length => 32);
begin
  
  clkA_gen : process
  begin
    aximm_clk <= '0';
    wait for 5 nS;
    aximm_clk <= '1';
    wait for 5 nS;
    if test_done='1' then
      wait;
    end if;
  end process clkA_gen;
  

  main : process
    --variable test_delay : unsigned(7 downto 0);
    --variable num_tests : integer;

  begin
    test_done   <= '0';
    aximm_reset <= '1';
    test_runner_setup(runner, runner_cfg);
    wait for 100 ns;
    wait until aximm_clk'event and aximm_clk='0';
    aximm_reset <= '0';

    verify_fpga_version(2023,08,09,10,11,12,"00001100",1,2,3,x"DEAD",x"a899959b",0,net,axil_bus);



    test_runner_cleanup(runner); -- Simulation ends here
    test_done  <= '1';
    wait;
  end process main;

uut : entity siriushdl.aximm_fpga_version_1_0
    generic map(
        g_build_year          => 2023,
        g_build_month         => 08,
        g_build_day           => 09,
        g_build_hour          => 10,
        g_build_minute        => 11,
        g_build_second        => 12,
        g_build_flags         => "00001100", -- set the dev and main branch flag and clear the autobuild and release build
        g_build_options       => x"dead",
        g_build_major_version => 1,
        g_build_minor_version => 2,
        g_build_patch_version => 3,
        g_git_hash            => x"a899959b",
        g_rom_filename        => c_init_file
    )
    port map(
        i_aximm_clk    => aximm_clk,
        i_aximm_reset  => aximm_reset,
        i_aximm_c_to_w => aximm_c_to_w,
        o_aximm_w_to_c => aximm_w_to_c
    );

  axi_lite_master_inst: entity vunit_lib.axi_lite_master
    generic map ( -- @suppress "Generic map uses default values. Missing optional actuals: drive_invalid, drive_invalid_val"
      bus_handle => axil_bus)
    port map (
      aclk    => aximm_clk,
      arready => aximm_w_to_c.arready,
      arvalid => aximm_c_to_w.arvalid,
      unsigned(araddr)  => aximm_c_to_w.araddr,
      rready  => aximm_c_to_w.rready,
      rvalid  => aximm_w_to_c.rvalid,
      rdata   => aximm_w_to_c.rdata,
      rresp   => aximm_w_to_c.rresp,
      awready => aximm_w_to_c.awready,
      awvalid => aximm_c_to_w.awvalid,
      unsigned(awaddr)  => aximm_c_to_w.awaddr,
      wready  => aximm_w_to_c.wready,
      wvalid  => aximm_c_to_w.wvalid,
      wdata   => aximm_c_to_w.wdata,
      wstrb   => aximm_c_to_w.wstrb,
      bvalid  => aximm_w_to_c.bvalid,
      bready  => aximm_c_to_w.bready,
      bresp   => aximm_w_to_c.bresp);

    
        

  
  

end architecture tb_aximm_fpga_version_1_0_arch;
