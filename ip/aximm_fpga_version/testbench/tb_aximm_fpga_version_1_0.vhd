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

entity tb_aximm_fpga_version_1_0 is
  generic (
    runner_cfg : string);
end entity tb_aximm_fpga_version_1_0;

architecture tb_aximm_fpga_version_1_0_arch of tb_aximm_fpga_version_1_0 is
constant c_init_file        : string := tb_path(runner_cfg) & "dpram_init.txt";
signal test_done            : std_logic;
signal aximm_clk            : std_logic;
signal aximm_reset          : std_logic;
signal aximm_c_to_w         : axi_mm_lite32_c_to_w;
signal aximm_w_to_c         : axi_mm_lite32_w_to_c;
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
    check_bus(net,axil_bus,c_AXIMM_FPGA_VERSION_GIT_HASH_159_128_ADDR,check_var,"GI128 not as expected"); 

    check_var := x"583811f0";
    check_bus(net,axil_bus,c_AXIMM_FPGA_VERSION_GIT_HASH_127_96_ADDR,check_var,"GIT96 not as expected"); 

    check_var := x"5d6d7808";
    check_bus(net,axil_bus,c_AXIMM_FPGA_VERSION_GIT_HASH_95_64_ADDR,check_var,"GIT64 not as expected"); 

    check_var := x"a7bdfe5f";
    check_bus(net,axil_bus,c_AXIMM_FPGA_VERSION_GIT_HASH_63_32_ADDR,check_var,"GIT32 not as expected"); 

    check_var := x"3203dc93";
    check_bus(net,axil_bus,c_AXIMM_FPGA_VERSION_GIT_HASH_31_00_ADDR,check_var,"GIT00 not as expected"); 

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

uut : entity siriushdl.aximm_fpga_version_1_0
    generic map(
        g_build_year          => 2023,
        g_build_month         => 08,
        g_build_day           => 09,
        g_build_hour          => 10,
        g_build_minute        => 11,
        g_build_second        => 12,
        g_build_flags         => "00001100", -- set the dev and main branch flag and clear the autobuild and release build
        g_build_major_version => 1,
        g_build_minor_version => 2,
        g_build_patch_version => 3,
        g_git_hash            => x"a899959b_583811f0_5d6d7808_a7bdfe5f_3203dc93",
        g_rom_filename        => c_init_file
    )
    port map(
        i_aximm_clk    => aximm_clk,
        i_aximm_reset  => aximm_reset,
        i_aximm_c_to_w => aximm_c_to_w,
        o_aximm_w_to_c => aximm_w_to_c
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

    
        

  
  

end architecture tb_aximm_fpga_version_1_0_arch;
