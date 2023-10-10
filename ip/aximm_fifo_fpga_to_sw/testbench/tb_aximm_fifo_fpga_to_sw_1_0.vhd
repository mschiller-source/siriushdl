--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_aximm_fifo_fpga_to_sw_1_0
-- Created by: Matthew Schiller
-- Created on: Oct 10, 2023
-- Description: Testbench for aximm_fifo_fpga_to_sw
-- 
--------------------------------------------------------------------------------
-- Copyright NRAO 10/10/2023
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
use siriushdl.aximm_fifo_fpga_to_sw_cheby_1_0_consts_pkg.all;

entity tb_aximm_fifo_fpga_to_sw_1_0 is
  generic (
    g_use_async_fifo : boolean := true;
    g_prevent_fifo_writes_until_axistart : boolean := true;
    runner_cfg : string);
end entity tb_aximm_fifo_fpga_to_sw_1_0;

architecture tb_aximm_fifo_fpga_to_sw_1_0_arch of tb_aximm_fifo_fpga_to_sw_1_0 is
constant c_init_file        : string := tb_path(runner_cfg) & "dpram_init.txt";
signal test_done            : std_logic;
signal aximm_clk            : std_logic;
signal fpga_clk             : std_logic;
signal aximm_reset          : std_logic;
signal aximm_c_to_w         : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c         : t_axi_mm_lite32_w_to_c;
constant c_fifo_depth       : integer := 8192;

constant axil_bus           : bus_master_t := new_bus(data_length => 32, address_length => 32);
begin
  clkA_gen : process
  begin
    aximm_clk <= '0';
    if g_use_async_fifo then
      wait for 5 nS; --this looks weird but is intended to ensure we have same delta clocks as the clkB_gen which actually changes this
    else
      wait for 5 ns;
    end if;
    aximm_clk <= '1';
    if g_use_async_fifo then
      wait for 5 nS; --this looks weird but is intended to ensure we have same delta clocks as the clkB_gen which actually changes this
    else
      wait for 5 ns;
    end if;
    if test_done='1' then
      wait;
    end if;
  end process clkA_gen;
  clkB_gen : process
  begin
    fpga_clk <= '0';
    if g_use_async_fifo then
      wait for 2 nS; --this looks weird but is intended to ensure we have same delta clocks as the clkB_gen which actually changes this
    else
      wait for 5 ns;
    end if;
    fpga_clk <= '1';
    if g_use_async_fifo then
      wait for 2 nS; --this looks weird but is intended to ensure we have same delta clocks as the clkB_gen which actually changes this
    else
      wait for 5 ns;
    end if;
    if test_done='1' then
      wait;
    end if;
  end process clkB_gen;  

  main : process
    --variable test_delay : unsigned(7 downto 0);
    --variable num_tests : integer;
    variable check_var : std_logic_vector(31 downto 0);
    variable uppercnt  : unsigned(7 downto 0);
    variable lowercnt  : unsigned(7 downto 0);
    variable romaddr   : natural;
  begin
    test_done   <= '0';
    aximm_reset <= '1';
    test_runner_setup(runner, runner_cfg);
    wait for 100 ns;
    wait until aximm_clk'event and aximm_clk='0';
    aximm_reset <= '0';

    check_var := x"00000000";
    check_var(15+c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_BUILD_YEAR_OFFSET downto c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_BUILD_YEAR_OFFSET)    := std_logic_vector(to_unsigned(2023,16));
    check_var(7+c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_BUILD_MONTH_OFFSET downto c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_BUILD_MONTH_OFFSET)   := std_logic_vector(to_unsigned(08,8));
    check_var(7+c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_BUILD_DAY_OFFSET downto c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_BUILD_DAY_OFFSET)       := std_logic_vector(to_unsigned(09,8));
    check_bus(net,axil_bus,c_AXIMM_FPGA_VERSION_BUILD_DAY_MONTH_YEAR_ADDR,check_var,"YEAR_MONTH_DAY Not as Expected");
    
    check_var := x"00000000";
    check_var(7+c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_BUILD_HOUR_OFFSET downto c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_BUILD_HOUR_OFFSET)                 := std_logic_vector(to_unsigned(10,8));
    check_var(7+c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_BUILD_MINUTE_OFFSET downto c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_BUILD_MINUTE_OFFSET)             := std_logic_vector(to_unsigned(11,8));
    check_var(7+c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_BUILD_SECOND_OFFSET downto c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_BUILD_SECOND_OFFSET)             := std_logic_vector(to_unsigned(12,8));
    check_var(c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_AUTOBUILD_OFFSET)         := '0';
    check_var(c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_RELEASE_BUILD_OFFSET)     := '0';
    check_var(c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_DEV_BRANCH_OFFSET)        := '1';
    check_var(c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_MAIN_BRANCH_OFFSET)       := '1';

    check_bus(net,axil_bus,c_AXIMM_FPGA_VERSION_BUILD_HH_MM_SS_ADDR,check_var,"HH_MM_SS_FLAGS Not as expected"); 


    check_var := x"a899959b";
    check_bus(net,axil_bus,c_AXIMM_FPGA_VERSION_GIT_HASH_ADDR,check_var,"Git Hash not as expected"); 

    uppercnt := to_unsigned(0,8);
    lowercnt := to_unsigned(192,8);
    for idx in 0 to 255 loop
        romaddr := c_AXIMM_FPGA_VERSION_GITDESCRIBESTRING_ADDR+idx*4;
        report "Checking address 0x" & to_hstring(to_unsigned(romaddr,3)) severity note;
        check_var := std_logic_vector(uppercnt) & std_logic_vector(lowercnt) & std_logic_vector(uppercnt) & std_logic_vector(lowercnt);
        check_bus(net,axil_bus,romaddr,check_var,"ROM not as expected");
        uppercnt := uppercnt + 1;
        lowercnt := lowercnt + 1;
    end loop;



    test_runner_cleanup(runner); -- Simulation ends here
    test_done  <= '1';
    wait;
  end process main;

  uut : entity siriushdl.aximm_fifo_fpga_to_sw_1_0
    generic map(
      g_fifo_depth                         => c_fifo_depth,
      g_prevent_fifo_writes_until_axistart => g_prevent_fifo_writes_until_axistart,
      g_use_async_fifo                     => g_use_async_fifo
    )
    port map(
      i_fpga_clk     => i_fpga_clk,
      i_worker_axis  => i_worker_axis,
      o_worker_axis  => o_worker_axis,
      i_aximm_clk    => i_aximm_clk,
      i_aximm_reset  => i_aximm_reset,
      i_aximm_c_to_w => i_aximm_c_to_w,
      o_aximm_w_to_c => o_aximm_w_to_c
    );
  

  axi_lite_master_inst: entity vunit_lib.axi_lite_master
    generic map (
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



end architecture tb_aximm_fifo_fpga_to_sw_1_0_arch;


