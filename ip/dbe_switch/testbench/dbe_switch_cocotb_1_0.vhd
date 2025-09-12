--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- A test bench template for quickly deploying a unit test.
--
-- Features:
--  - Provides a common framework for sequencing, controlling, and evaluating disparate test bench elements
--  - Clock generation
--  - Reset generation
--  - Reset synchronization
--  - Supports any number of test cases
--  - Supports any number of processes that need to be run in parallel
--
-- In this example template there are 9 processes, 8 of which are managed by the sequencer
--  - Process  0: Sequencer
--  - Process  1: Configurer
--  - Process  2: Generator (Ingress Ports 0)
--  - Process  3: Generator (Ingress Ports 1)
--  - Process  4: Generator (Ingress Ports 2)
--  - Process  5: Generator (Ingress Ports 3)
--  - Process  6: Analyzer  (Egress Port 0)
--  - Process  7: Analyzer  (Egress Port 1)
--  - Process  8: Analyzer  (Egress Port 2)
--  - Process  9: Analyzer  (Egress Port 3)
--  - The indexing on the process_flags_record follows the indexing shown here (i.e. process_flags(1) --> configurer)
--					
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
--library vunit_lib;
--  context vunit_lib.vunit_context;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  -- Fill in libraries as needed
  use siriushdl.common_tb_package.all;
  use siriushdl.seg_bus_tb_package.all;
  use siriushdl.protocol_tb_package.all;
  use siriushdl.ethernet_tb_package.all;
  use siriushdl.ipv4_tb_package.all;
  use siriushdl.seg_bus_package_common.all;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.unsigned_array;
  use siriushdl.pkg_sirius_def.natural_array;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_c_to_w;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_w_to_c;

entity dbe_switch_cocotb_1_0 is
  generic(
    g_allow_ing       : std_logic_vector(3 downto 0);
    g_allow_hairpin   : std_logic_vector(3 downto 0);
    g_allow_egr       : std_logic_vector(3 downto 0);
    g_num_streams_log : natural
    --runner_cfg        : string -- Required by VUnit
  );
  port(
    -- Test Sequencing
    i_aximm_config_done         : in  std_logic;
    o_init_done                 : out std_logic;
    o_test_done                 : out std_logic;

    -- Test Config
    i_sop_seg_mode              : in  natural;
    i_err_inject_mode           : in  natural;
    i_frame_len_min             : in  natural;
    i_frame_len_max             : in  natural;

    i_gen0_tx_seed1             : in  natural;
    i_gen0_tx_seed2             : in  natural;
    i_gen0_tx_pkts              : in  natural;
    i_gen0_tx_rate_gbps         : in  real;
    i_gen0_tx_err_inject_mode   : in  natural;
    i_gen0_tx_err_inject_cnt    : in  natural;

    i_gen1_tx_seed1             : in  natural;
    i_gen1_tx_seed2             : in  natural;
    i_gen1_tx_pkts              : in  natural;
    i_gen1_tx_rate_gbps         : in  real;
    i_gen1_tx_err_inject_mode   : in  natural;
    i_gen1_tx_err_inject_cnt    : in  natural;

    i_gen2_tx_seed1             : in  natural;
    i_gen2_tx_seed2             : in  natural;
    i_gen2_tx_pkts              : in  natural;
    i_gen2_tx_rate_gbps         : in  real;
    i_gen2_tx_err_inject_mode   : in  natural;
    i_gen2_tx_err_inject_cnt    : in  natural;

    i_gen3_tx_seed1             : in  natural;
    i_gen3_tx_seed2             : in  natural;
    i_gen3_tx_pkts              : in  natural;
    i_gen3_tx_rate_gbps         : in  real;
    i_gen3_tx_err_inject_mode   : in  natural;
    i_gen3_tx_err_inject_cnt    : in  natural;

    i_ana0_rx_pkts              : in  natural;
    i_ana1_rx_pkts              : in  natural;
    i_ana2_rx_pkts              : in  natural;
    i_ana3_rx_pkts              : in  natural;

    -- Test Results
    o_gen0_tx_bytes             : out natural;
    o_gen0_tx_ok_min            : out natural;
    o_gen0_tx_ok_max            : out natural;
    o_gen0_tx_err_bytes         : out natural;
    o_gen0_tx_err_min           : out natural;
    o_gen0_tx_err_max           : out natural;
    o_ana0_rx_pkts              : out natural;
    o_ana0_rx_bytes             : out natural;
    o_ana0_rx_min               : out natural;
    o_ana0_rx_max               : out natural;
    o_ana0_rx_errs              : out natural;
    o_ana0_rx_fcs_errs          : out natural;
    o_ana0_rx_lat_errs          : out natural;

    o_gen1_tx_bytes             : out natural;
    o_gen1_tx_ok_min            : out natural;
    o_gen1_tx_ok_max            : out natural;
    o_gen1_tx_err_bytes         : out natural;
    o_gen1_tx_err_min           : out natural;
    o_gen1_tx_err_max           : out natural;
    o_ana1_rx_pkts              : out natural;
    o_ana1_rx_bytes             : out natural;
    o_ana1_rx_min               : out natural;
    o_ana1_rx_max               : out natural;
    o_ana1_rx_errs              : out natural;
    o_ana1_rx_fcs_errs          : out natural;
    o_ana1_rx_lat_errs          : out natural;

    o_gen2_tx_bytes             : out natural;
    o_gen2_tx_ok_min            : out natural;
    o_gen2_tx_ok_max            : out natural;
    o_gen2_tx_err_bytes         : out natural;
    o_gen2_tx_err_min           : out natural;
    o_gen2_tx_err_max           : out natural;
    o_ana2_rx_pkts              : out natural;
    o_ana2_rx_bytes             : out natural;
    o_ana2_rx_min               : out natural;
    o_ana2_rx_max               : out natural;
    o_ana2_rx_errs              : out natural;
    o_ana2_rx_fcs_errs          : out natural;
    o_ana2_rx_lat_errs          : out natural;

    o_gen3_tx_bytes             : out natural;
    o_gen3_tx_ok_min            : out natural;
    o_gen3_tx_ok_max            : out natural;
    o_gen3_tx_err_bytes         : out natural;
    o_gen3_tx_err_min           : out natural;
    o_gen3_tx_err_max           : out natural;
    o_ana3_rx_pkts              : out natural;
    o_ana3_rx_bytes             : out natural;
    o_ana3_rx_min               : out natural;
    o_ana3_rx_max               : out natural;
    o_ana3_rx_errs              : out natural;
    o_ana3_rx_fcs_errs          : out natural;
    o_ana3_rx_lat_errs          : out natural;

    -- DBE Switch AXI MM Interface
    switch_aximm_reset          : in  std_logic;
    switch_aximm_awvalid        : in  std_logic;
    switch_aximm_awready        : out std_logic;
    switch_aximm_awaddr         : in  std_logic_vector(31 downto 0);
    switch_aximm_awprot         : in  std_logic_vector(2 downto 0);
    switch_aximm_wvalid         : in  std_logic;
    switch_aximm_wready         : out std_logic;
    switch_aximm_wdata          : in  std_logic_vector(31 downto 0);
    switch_aximm_wstrb          : in  std_logic_vector(3 downto 0);
    switch_aximm_bvalid         : out std_logic;
    switch_aximm_bready         : in  std_logic;
    switch_aximm_bresp          : out std_logic_vector(1 downto 0);
    switch_aximm_arvalid        : in  std_logic;
    switch_aximm_arready        : out std_logic;
    switch_aximm_araddr         : in  std_logic_vector(31 downto 0);
    switch_aximm_arprot         : in  std_logic_vector(2 downto 0);
    switch_aximm_rvalid         : out std_logic;
    switch_aximm_rready         : in  std_logic;
    switch_aximm_rdata          : out std_logic_vector(31 downto 0);
    switch_aximm_rresp          : out std_logic_vector(1 downto 0)

  );
end entity;

architecture tb of dbe_switch_cocotb_1_0 is
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant tb_name : string := "dbe_switch_cocotb_1_0.vhd";

  constant num_processes : natural := 10;
  --constant p_0_sequencer : natural := 0;
  constant p_1_config    : natural := 1;
  constant p_2_gen0      : natural := 2;
  constant p_3_gen1      : natural := 3;
  constant p_4_gen2      : natural := 4;
  constant p_5_gen3      : natural := 5;
  constant p_6_ana0      : natural := 6;
  constant p_7_ana1      : natural := 7;
  constant p_8_ana2      : natural := 8;
  constant p_9_ana3      : natural := 9;

  constant num_tests     : natural := 1;

  constant run_test : run_test_array(num_tests-1 downto 0) := (
    0 => true
  );

  constant c_eth_400g_tx_clk_mhz       : real := 390.625;
  constant c_eth_400g_tx_clk_period_ns : time := (1.0/(c_eth_400g_tx_clk_mhz/1.0E3)) * 1.0 ns;

  -- Give each switch port a unique clock
  constant c_mac0_tx_clk_mhz            : real := 400.0;
  constant c_mac0_tx_clk_period_ns      : time := (1.0/(c_mac0_tx_clk_mhz/1.0E3)) * 1.0 ns;

  constant c_mac1_tx_clk_mhz            : real := 405.0;
  constant c_mac1_tx_clk_period_ns      : time := (1.0/(c_mac1_tx_clk_mhz/1.0E3)) * 1.0 ns;

  constant c_mac2_tx_clk_mhz            : real := 410.0;
  constant c_mac2_tx_clk_period_ns      : time := (1.0/(c_mac2_tx_clk_mhz/1.0E3)) * 1.0 ns;

  constant c_mac3_tx_clk_mhz            : real := 415.078125;
  constant c_mac3_tx_clk_period_ns      : time := (1.0/(c_mac3_tx_clk_mhz/1.0E3)) * 1.0 ns;

  constant num_clks : natural := 5;
  constant clk_config : clk_config_array(num_clks-1 downto 0) := (
    -- AXI clock
    0 => (period_ns      => 10.0 ns,                     -- 100 MHz
          duty_cycle_pct => 0.50),                       -- 50% duty cycle
    -- MAC 0 clock
    1 => (period_ns      => c_mac0_tx_clk_period_ns,     -- 400 MHz
          duty_cycle_pct => 0.50),                       -- 50% duty cycle
    -- MAC 1 clock
    2 => (period_ns      => c_mac1_tx_clk_period_ns,     -- 405 MHz
          duty_cycle_pct => 0.50),                       -- 50% duty cycle
    -- MAC 2 clock
    3 => (period_ns      => c_mac2_tx_clk_period_ns,     -- 410 MHz
          duty_cycle_pct => 0.50),                       -- 50% duty cycle
    -- MAC 3 clock
    4 => (period_ns      => c_mac3_tx_clk_period_ns,     -- 415.078125 MHz
          duty_cycle_pct => 0.50)                        -- 50% duty cycle
  );

  constant rst_config : rst_config_record := (
    active_lvl          => '1',
    pre_rst_duration_ns => 10.0 ns,
    rst_duration_ns     => 100.0 ns
  );

  -- Config for the DBE Switch
  constant c_num_ports            : natural := 4;
  constant c_seg_bus_width        : natural := 1024;
  constant c_num_segs             : natural := 16;
  constant c_seg_width_bits       : natural := c_seg_bus_width/c_num_segs;
  constant c_seg_width_bytes      : natural := c_seg_width_bits/8;
  constant c_eop_empty_bits       : natural := f_log2_ceil(c_seg_width_bytes-1); -- Last segment must contain at least one byte of data

  --------------------------------------------
  --------------------------------------------
  -- Signals
  --------------------------------------------
  --------------------------------------------
  signal clk_slv                     : std_logic_vector(num_clks-1 downto 0);
  signal arst                        : std_logic := rst_config.active_lvl;
  signal clk_arst                    : std_logic_vector(num_clks-1 downto 0) := (others=>rst_config.active_lvl); -- @suppress "Signal clk_arst is never read"
  signal clk_srst                    : std_logic_vector(num_clks-1 downto 0) := (others=>rst_config.active_lvl); -- @suppress "Signal clk_srst is never read"
  signal process_flags               : process_flags_array(num_processes-1 downto 0) := (others=>process_flags_z);
  signal test_flags                  : test_flags_array(num_tests-1 downto 0) := (others=>test_flags_z);
  signal now_ns                      : std_logic_vector(31 downto 0);

  signal axi_clk                     : std_logic; 
  signal axi_srst                    : std_logic; 

  signal ing_clk_inputs              : std_logic_vector(c_num_ports-1 downto 0); 
  signal ing_srst_inputs             : std_logic_vector(c_num_ports-1 downto 0); 

  signal egr_clk_inputs              : std_logic_vector(c_num_ports-1 downto 0); 
  signal egr_srst_inputs             : std_logic_vector(c_num_ports-1 downto 0); 

  -- Configurer
  signal gen_tx_configs              : tx_config_record_array(c_num_ports-1 downto 0);
  signal ana_rx_configs              : rx_config_record_array(c_num_ports-1 downto 0);
  
  -- Generators
  signal gen_seg_bus_if              : seg_bus_if_record_array(c_num_ports-1 downto 0)(
                                         data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                         inframe(c_num_segs-1 downto 0),
                                         eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                       );
  signal gen_tx_ready                : std_logic_vector(c_num_ports-1 downto 0);
  signal gen_tx_error                : slv_array(c_num_ports-1 downto 0)(c_num_segs-1 downto 0);
  signal gen_tx_stats                : tx_stats_record_array(c_num_ports-1 downto 0);
  signal gen_pkt_meta_valid          : std_logic_vector(c_num_ports-1 downto 0);
  signal gen_pkt_meta_stream_id      : slv_array(c_num_ports-1 downto 0)(c_pkt_attr_record_null.stream_id'range);

  
  -- Analyzers
  signal ana_rx_error                : slv_array(c_num_ports-1 downto 0)(c_num_segs-1 downto 0);
  signal ana_rx_stats                : rx_stats_record_array(c_num_ports-1 downto 0);
  signal ana_seg_bus_ready           : std_logic_vector(c_num_ports-1 downto 0);
  signal ana_seg_bus_if              : seg_bus_if_record_array(c_num_ports-1 downto 0)(
                                           data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                           inframe(c_num_segs-1 downto 0),
                                           eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                        );
  signal ana_rx_pkts                 : natural_array(c_num_ports-1 downto 0);
  signal ana_rx_bytes                : natural_array(c_num_ports-1 downto 0);
  signal ana_rx_min                  : natural_array(c_num_ports-1 downto 0);
  signal ana_rx_max                  : natural_array(c_num_ports-1 downto 0);
  signal ana_rx_errs                 : natural_array(c_num_ports-1 downto 0);
  signal ana_rx_fcs_errs             : natural_array(c_num_ports-1 downto 0);
  signal ana_rx_lat_errs             : natural_array(c_num_ports-1 downto 0);
                                 
  -- Data logging Utilities
  signal data_log_frame_valid        : std_logic_vector(c_num_ports-1 downto 0);
  signal data_log_frame              : protocol_frame_record_array(c_num_ports-1 downto 0);

  -- Monitors
  signal parser_etype_err_cnt        : natural_array(c_num_ports-1 downto 0);
  signal parser_ipv4_hdr_err_cnt     : natural_array(c_num_ports-1 downto 0);
  signal parser_ipv4_prot_err_cnt    : natural_array(c_num_ports-1 downto 0);

  -- UUT
  -- AXI connections
  signal gen_axi_mm_c_to_w           : t_axi_mm_lite32_c_to_w;
  signal gen_axi_mm_w_to_c           : t_axi_mm_lite32_w_to_c;
  
  -- DBE Switch                                     
  signal switch_axi_mm_c_to_w        : t_axi_mm_lite32_c_to_w;
  signal switch_axi_mm_w_to_c        : t_axi_mm_lite32_w_to_c;
  signal ing_port_seg_bus_if         : seg_bus_if_record_array(c_num_ports-1 downto 0)(
                                          data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                          inframe(c_num_segs-1 downto 0),
                                          eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                       );
  signal ing_port_seg_bus_abort      : slv_array(c_num_ports-1 downto 0)(c_num_segs-1 downto 0);
  signal ing_port_meta_valid         : std_logic_vector(c_num_ports-1 downto 0);
  signal ing_port_meta_stream_id     : slv_array(c_num_ports-1 downto 0)(c_pkt_attr_record_null.stream_id'range);

  signal egr_port_seg_bus_ready      : std_logic_vector(c_num_ports-1 downto 0);
  signal egr_port_seg_bus_if         : seg_bus_if_record_array(c_num_ports-1 downto 0)(
                                          data(c_num_segs-1 downto 0)(c_seg_width_bits-1 downto 0),
                                          inframe(c_num_segs-1 downto 0),
                                          eop_empty(c_num_segs-1 downto 0)(c_eop_empty_bits-1 downto 0)
                                       );

begin
  -----------------------------
  -- Clocks
  -----------------------------
  g_clks : for i in 0 to num_clks-1 generate
  begin
      p_clk_gen : process
      begin
        clk_gen(clk_config(i), clk_slv(i));
        wait;
      end process;

      p_clk_arst_gen : process(arst, clk_slv(i))
      begin
        if(arst=rst_config.active_lvl) then
          clk_arst(i) <= rst_config.active_lvl;
        elsif(clk_slv(i)'event and clk_slv(i)='1') then
          clk_arst(i) <= not rst_config.active_lvl;
        end if;
      end process;

      p_clk_srst_gen : process(clk_slv(i))
      begin
        if(clk_slv(i)'event and clk_slv(i)='1') then
          clk_srst(i) <= arst;
        end if;
      end process;
  end generate;

  -- AXIMM Clock
  axi_clk  <= clk_slv(0);
  axi_srst <= clk_srst(0);

  -- MAC 0 Clock (Ingress/Egress 0)
  ing_clk_inputs(0)  <= clk_slv(1);
  ing_srst_inputs(0) <= clk_srst(1);

  egr_clk_inputs(0)  <= clk_slv(1);
  egr_srst_inputs(0) <= clk_srst(1);

  -- MAC 1 Clock (Ingress/Egress 1)
  ing_clk_inputs(1)  <= clk_slv(2);
  ing_srst_inputs(1) <= clk_srst(2);

  egr_clk_inputs(1)  <= clk_slv(2);
  egr_srst_inputs(1) <= clk_srst(2);

  -- MAC 2 Clock (Ingress/Egress 2)
  ing_clk_inputs(2)  <= clk_slv(3);
  ing_srst_inputs(2) <= clk_srst(3);

  egr_clk_inputs(2)  <= clk_slv(3);
  egr_srst_inputs(2) <= clk_srst(3);

  -- MAC 3 Clock (Ingress/Egress 3)
  ing_clk_inputs(3)  <= clk_slv(4);
  ing_srst_inputs(3) <= clk_srst(4);

  egr_clk_inputs(3)  <= clk_slv(4);
  egr_srst_inputs(3) <= clk_srst(4);

  -----------------------------
  -- Timestamp
  -----------------------------
  p_timestamp : process
  begin
    run_timestamp(now_ns);
    wait;
  end process;

  -----------------------------
  -- Sequencer
  -----------------------------
  p_test_sequencer : process
  begin
    -- Control flow of tests here
    init_all_test_flags(test_flags);
    init_all_process_sequencer_flags(process_flags);
    o_init_done <= '0';
    o_test_done <= '0';
    
    -- Reset
    async_reset(rst_config, arst);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Give user feedback by showing the test is in progress
        test_in_progress(test_select, test_flags);

        -- Wait for all signals to init first then give the Python code control to finish
        -- configuration of the register-space
        o_init_done <= '1';
        
        -- Setup config for the test first
        start_process(p_1_config, process_flags);
        wait_for_process_to_finish(p_1_config, process_flags);

        -- Start the test generator/analyzer
        start_selected_processes((p_2_gen0,
                                  p_3_gen1,
                                  p_4_gen2,
                                  p_5_gen3,
                                  p_6_ana0,
                                  p_7_ana1,
                                  p_8_ana2,
                                  p_9_ana3),
                                  process_flags);

        -- Wait for the test case to complete
        wait_for_process_to_finish(p_2_gen0,       process_flags);
        wait_for_process_to_finish(p_3_gen1,       process_flags);
        wait_for_process_to_finish(p_4_gen2,       process_flags);
        wait_for_process_to_finish(p_5_gen3,       process_flags);
        wait_for_process_to_finish(p_6_ana0,       process_flags);
        wait_for_process_to_finish(p_7_ana1,       process_flags);
        wait_for_process_to_finish(p_8_ana2,       process_flags);
        wait_for_process_to_finish(p_9_ana3,       process_flags);

        -- Check for errors
        check_test_results(test_select, process_flags, test_flags);

        -- Finish the test
        test_done(test_select, test_flags);
      else
        -- This test was skipped
        test_skipped(test_select, test_flags);
      end if;

      -- Don't report on process results
      -- cocotb will handle final pass/fail
      --report_on_test(tb_name, test_select, test_flags);
    end loop;

    -- Don't report on process results
    -- cocotb will handle final pass/fail
    --report_test_summary(tb_name, test_flags);

    -- Final wait to end process
    o_test_done <= '1';
    wait;
  end process;

  -----------------------------
  -- Config
  -----------------------------
  p_config : process
    variable v_gen0_tx_config : tx_config_record;
    variable v_gen1_tx_config : tx_config_record;
    variable v_gen2_tx_config : tx_config_record;
    variable v_gen3_tx_config : tx_config_record;

    variable v_ana0_rx_config : rx_config_record;
    variable v_ana1_rx_config : rx_config_record;
    variable v_ana2_rx_config : rx_config_record;
    variable v_ana3_rx_config : rx_config_record;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_1_config, process_flags);

    v_gen0_tx_config := tx_config_null;
    v_gen1_tx_config := tx_config_null;
    v_gen2_tx_config := tx_config_null;
    v_gen3_tx_config := tx_config_null;
    gen_tx_configs(0) <= v_gen0_tx_config;
    gen_tx_configs(1) <= v_gen1_tx_config;
    gen_tx_configs(2) <= v_gen2_tx_config;
    gen_tx_configs(3) <= v_gen3_tx_config;

    v_ana0_rx_config := rx_config_null;
    v_ana1_rx_config := rx_config_null;
    v_ana2_rx_config := rx_config_null;
    v_ana3_rx_config := rx_config_null;
    ana_rx_configs(0) <= v_ana0_rx_config;
    ana_rx_configs(1) <= v_ana1_rx_config;
    ana_rx_configs(2) <= v_ana2_rx_config;
    ana_rx_configs(3) <= v_ana3_rx_config;

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the configurer when to start
        wait_for_process_start(p_1_config, process_flags);

        -- Configurer stimulus
        
        -- Wait for Python to finish writing to config registers
        -- and providing access to key parameters via the TB ports
        while i_aximm_config_done/='1' loop
          wait for 100 ns;
        end loop;

        -- Now that the Python portion of the test config has finished,
        -- it is safe to use the values provided to inform the receivers how long to run

        -- Configure the generators
        v_gen0_tx_config.seg_bus_width                        := c_seg_bus_width;
        v_gen0_tx_config.num_segs                             := c_num_segs;
        v_gen0_tx_config.tx_latency                           := 1; -- tx_latency is a positive so the range is 0 to ...
        v_gen0_tx_config.bp_src                               := 1; -- Internal backpressure
        v_gen0_tx_config.bp_config.bp_mode                    := 2; -- Clock-based approximation
        v_gen0_tx_config.bp_config.actual_seg_bus_clk_mhz     := c_mac0_tx_clk_mhz;
        v_gen0_tx_config.bp_config.target_avg_seg_bus_clk_mhz := c_eth_400g_tx_clk_mhz; -- Clock-based approximation
        v_gen0_tx_config.num_tx_pkts                          := i_gen0_tx_pkts;	
        v_gen0_tx_config.tx_rate_gbps                         := i_gen0_tx_rate_gbps;
        v_gen0_tx_config.sop_seg_mode                         := i_sop_seg_mode;
        v_gen0_tx_config.frame_len_mode                       := 2; -- Random
        v_gen0_tx_config.frame_len_min                        := i_frame_len_min;
        v_gen0_tx_config.frame_len_max                        := i_frame_len_max;
        v_gen0_tx_config.seed1                                := i_gen0_tx_seed1;
        v_gen0_tx_config.seed2                                := i_gen0_tx_seed2;
        v_gen0_tx_config.payload_fill_mode                    := 2; -- Random
        v_gen0_tx_config.add_fcs                              := true;
        v_gen0_tx_config.err_inject_mode                      := i_gen0_tx_err_inject_mode;
        v_gen0_tx_config.err_inject_cnt                       := i_gen0_tx_err_inject_cnt;

        v_gen1_tx_config.seg_bus_width                        := c_seg_bus_width;
        v_gen1_tx_config.num_segs                             := c_num_segs;
        v_gen1_tx_config.tx_latency                           := 1; -- tx_latency is a positive so the range is 0 to ...
        v_gen1_tx_config.bp_src                               := 1; -- Internal backpressure
        v_gen1_tx_config.bp_config.bp_mode                    := 2; -- Clock-based approximation
        v_gen1_tx_config.bp_config.actual_seg_bus_clk_mhz     := c_mac1_tx_clk_mhz;
        v_gen1_tx_config.bp_config.target_avg_seg_bus_clk_mhz := c_eth_400g_tx_clk_mhz; -- Clock-based approximation
        v_gen1_tx_config.num_tx_pkts                          := i_gen1_tx_pkts;	
        v_gen1_tx_config.tx_rate_gbps                         := i_gen1_tx_rate_gbps;
        v_gen1_tx_config.sop_seg_mode                         := i_sop_seg_mode;
        v_gen1_tx_config.frame_len_mode                       := 2; -- Random
        v_gen1_tx_config.frame_len_min                        := i_frame_len_min;
        v_gen1_tx_config.frame_len_max                        := i_frame_len_max;
        v_gen1_tx_config.seed1                                := i_gen1_tx_seed1;
        v_gen1_tx_config.seed2                                := i_gen1_tx_seed2;
        v_gen1_tx_config.payload_fill_mode                    := 2; -- Random
        v_gen1_tx_config.add_fcs                              := true;
        v_gen1_tx_config.err_inject_mode                      := i_gen1_tx_err_inject_mode;
        v_gen1_tx_config.err_inject_cnt                       := i_gen1_tx_err_inject_cnt;

        v_gen2_tx_config.seg_bus_width                        := c_seg_bus_width;
        v_gen2_tx_config.num_segs                             := c_num_segs;
        v_gen2_tx_config.tx_latency                           := 1; -- tx_latency is a positive so the range is 0 to ...
        v_gen2_tx_config.bp_src                               := 1; -- Internal backpressure
        v_gen2_tx_config.bp_config.bp_mode                    := 2; -- Clock-based approximation
        v_gen2_tx_config.bp_config.actual_seg_bus_clk_mhz     := c_mac2_tx_clk_mhz;
        v_gen2_tx_config.bp_config.target_avg_seg_bus_clk_mhz := c_eth_400g_tx_clk_mhz; -- Clock-based approximation
        v_gen2_tx_config.num_tx_pkts                          := i_gen2_tx_pkts;	
        v_gen2_tx_config.tx_rate_gbps                         := i_gen2_tx_rate_gbps;
        v_gen2_tx_config.sop_seg_mode                         := i_sop_seg_mode;
        v_gen2_tx_config.frame_len_mode                       := 2; -- Random
        v_gen2_tx_config.frame_len_min                        := i_frame_len_min;
        v_gen2_tx_config.frame_len_max                        := i_frame_len_max;
        v_gen2_tx_config.seed1                                := i_gen2_tx_seed1;
        v_gen2_tx_config.seed2                                := i_gen2_tx_seed2;
        v_gen2_tx_config.payload_fill_mode                    := 2; -- Random
        v_gen2_tx_config.add_fcs                              := true;
        v_gen2_tx_config.err_inject_mode                      := i_gen2_tx_err_inject_mode;
        v_gen2_tx_config.err_inject_cnt                       := i_gen2_tx_err_inject_cnt;

        v_gen3_tx_config.seg_bus_width                        := c_seg_bus_width;
        v_gen3_tx_config.num_segs                             := c_num_segs;
        v_gen3_tx_config.tx_latency                           := 1; -- tx_latency is a positive so the range is 0 to ...
        v_gen3_tx_config.bp_src                               := 1; -- Internal backpressure
        v_gen3_tx_config.bp_config.bp_mode                    := 2; -- Clock-based approximation
        v_gen3_tx_config.bp_config.actual_seg_bus_clk_mhz     := c_mac3_tx_clk_mhz;
        v_gen3_tx_config.bp_config.target_avg_seg_bus_clk_mhz := c_eth_400g_tx_clk_mhz; -- Clock-based approximation
        v_gen3_tx_config.num_tx_pkts                          := i_gen3_tx_pkts;	
        v_gen3_tx_config.tx_rate_gbps                         := i_gen3_tx_rate_gbps;
        v_gen3_tx_config.sop_seg_mode                         := i_sop_seg_mode;
        v_gen3_tx_config.frame_len_mode                       := 2; -- Random
        v_gen3_tx_config.frame_len_min                        := i_frame_len_min;
        v_gen3_tx_config.frame_len_max                        := i_frame_len_max;
        v_gen3_tx_config.seed1                                := i_gen3_tx_seed1;
        v_gen3_tx_config.seed2                                := i_gen3_tx_seed2;
        v_gen3_tx_config.payload_fill_mode                    := 2; -- Random
        v_gen3_tx_config.add_fcs                              := true;
        v_gen3_tx_config.err_inject_mode                      := i_gen3_tx_err_inject_mode;
        v_gen3_tx_config.err_inject_cnt                       := i_gen3_tx_err_inject_cnt;

        -- Configure the receivers
        v_ana0_rx_config                                      := rx_config_null; -- DEFAULT
        v_ana0_rx_config.seg_bus_width                        := 1024;
        v_ana0_rx_config.num_segs                             := 16;
        v_ana0_rx_config.seed1                                := i_gen0_tx_seed1;
        v_ana0_rx_config.seed2                                := i_gen0_tx_seed2;
        v_ana0_rx_config.valid_mode                           := 1; -- Intel Agilex 7 Eth MAC IP Mode
        v_ana0_rx_config.expected_rx_latency                  := 7; -- Analyzer -> Egress Port -> Analyzer == 7 clocks
        v_ana0_rx_config.bp_config.bp_mode                    := 2; -- 2 -> Clock rate based backpressure
        v_ana0_rx_config.bp_config.actual_seg_bus_clk_mhz     := c_mac0_tx_clk_mhz;
        v_ana0_rx_config.bp_config.target_avg_seg_bus_clk_mhz := c_eth_400g_tx_clk_mhz;
        v_ana0_rx_config.num_rx_pkts                          := i_ana0_rx_pkts;	
        v_ana0_rx_config.check_fcs                            := true;	

        v_ana1_rx_config                                      := rx_config_null; -- DEFAULT
        v_ana1_rx_config.seg_bus_width                        := 1024;
        v_ana1_rx_config.num_segs                             := 16;
        v_ana1_rx_config.seed1                                := i_gen1_tx_seed1;
        v_ana1_rx_config.seed2                                := i_gen1_tx_seed2;
        v_ana1_rx_config.valid_mode                           := 1; -- Intel Agilex 7 Eth MAC IP Mode
        v_ana1_rx_config.expected_rx_latency                  := 7; -- Analyzer -> Egress Port -> Analyzer == 7 clocks
        v_ana1_rx_config.bp_config.bp_mode                    := 2; -- 2 -> Clock rate based backpressure
        v_ana1_rx_config.bp_config.actual_seg_bus_clk_mhz     := c_mac1_tx_clk_mhz;
        v_ana1_rx_config.bp_config.target_avg_seg_bus_clk_mhz := c_eth_400g_tx_clk_mhz;
        v_ana1_rx_config.num_rx_pkts                          := i_ana1_rx_pkts;	
        v_ana1_rx_config.check_fcs                            := true;	
        
        v_ana2_rx_config                                      := rx_config_null; -- DEFAULT
        v_ana2_rx_config.seg_bus_width                        := 1024;
        v_ana2_rx_config.num_segs                             := 16;
        v_ana2_rx_config.seed1                                := i_gen2_tx_seed1;
        v_ana2_rx_config.seed2                                := i_gen2_tx_seed2;
        v_ana2_rx_config.valid_mode                           := 1; -- Intel Agilex 7 Eth MAC IP Mode
        v_ana2_rx_config.expected_rx_latency                  := 7; -- Analyzer -> Egress Port -> Analyzer == 7 clocks
        v_ana2_rx_config.bp_config.bp_mode                    := 2; -- 2 -> Clock rate based backpressure
        v_ana2_rx_config.bp_config.actual_seg_bus_clk_mhz     := c_mac2_tx_clk_mhz;
        v_ana2_rx_config.bp_config.target_avg_seg_bus_clk_mhz := c_eth_400g_tx_clk_mhz;
        v_ana2_rx_config.num_rx_pkts                          := i_ana2_rx_pkts;	
        v_ana2_rx_config.check_fcs                            := true;	
        
        v_ana3_rx_config                                      := rx_config_null; -- DEFAULT
        v_ana3_rx_config.seg_bus_width                        := 1024;
        v_ana3_rx_config.num_segs                             := 16;
        v_ana3_rx_config.seed1                                := i_gen3_tx_seed1;
        v_ana3_rx_config.seed2                                := i_gen3_tx_seed2;
        v_ana3_rx_config.valid_mode                           := 1; -- Intel Agilex 7 Eth MAC IP Mode
        v_ana3_rx_config.expected_rx_latency                  := 7; -- Analyzer -> Egress Port -> Analyzer == 7 clocks
        v_ana3_rx_config.bp_config.bp_mode                    := 2; -- 2 -> Clock rate based backpressure
        v_ana3_rx_config.bp_config.actual_seg_bus_clk_mhz     := c_mac3_tx_clk_mhz;
        v_ana3_rx_config.bp_config.target_avg_seg_bus_clk_mhz := c_eth_400g_tx_clk_mhz;
        v_ana3_rx_config.num_rx_pkts                          := i_ana3_rx_pkts;	
        v_ana3_rx_config.check_fcs                            := true;	
        
        -- Make the final assignment to the signals
        gen_tx_configs(0) <= v_gen0_tx_config;
        gen_tx_configs(1) <= v_gen1_tx_config;
        gen_tx_configs(2) <= v_gen2_tx_config;
        gen_tx_configs(3) <= v_gen3_tx_config;

        ana_rx_configs(0) <= v_ana0_rx_config;
        ana_rx_configs(1) <= v_ana1_rx_config;
        ana_rx_configs(2) <= v_ana2_rx_config;
        ana_rx_configs(3) <= v_ana3_rx_config;

        -- Let the other processes know the configurer has finished
        process_done(p_1_config, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_1_config, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Generator
  -----------------------------
  gen_gens : for gen_id in 0 to c_num_ports-1 generate
  begin
    p_gen_id : process
      variable frame_config     : ethernet_frame_def;
      variable protocol_wrapper : protocol_wrapper_record := null_protocol_wrapper;
    begin
      gen_pkt_meta_valid(gen_id)     <= '0';
      gen_pkt_meta_stream_id(gen_id) <= (others=>'0');

      -- Start setup and control sequence here
      init_process_status_flags(p_2_gen0+gen_id, process_flags);

      for test_select in 0 to num_tests-1 loop
        if(run_test(test_select)) then
          -- Let the sequencer tell the generator when to start
          wait_for_process_start(p_2_gen0+gen_id, process_flags);

          -- Generator stimulus
          frame_config := ethernet_frame_def_null;
          frame_config                                       := ethernet_frame_def_null; -- DEFAULT
          frame_config.ethernet_frame_header.mac_da          := x"7E0101010101";
          frame_config.ethernet_frame_header.mac_sa          := x"7E1010101010";
          frame_config.ethernet_frame_header.vlan1_tag_valid := '0';
          frame_config.ethernet_frame_header.vlan2_tag_valid := '0';
          frame_config.ethernet_frame_header.ether_type      := x"0800"; -- IPv4 (but no header yet)

          protocol_wrapper := get_ethernet_protocol_wrapper(frame_config);

          seg_bus_tx(gen_tx_configs(gen_id),
                     protocol_wrapper,
                     now_ns,
                     ing_clk_inputs(gen_id),
                     gen_tx_ready(gen_id),
                     gen_seg_bus_if(gen_id),
                     gen_tx_error(gen_id),
                     gen_tx_stats(gen_id));
        
          -- Let the other processes know the generator has finished
          process_done(p_2_gen0+gen_id, process_flags);

          -- Now wait for all remaining components of the test to finish
          wait_for_test_to_complete(test_select, test_flags);

          -- Clear the process status and wrap up for this test
          init_process_status_flags(p_2_gen0+gen_id, process_flags);
        end if;
      end loop;

      -- Final wait to end process
      wait;
    end process;

    ing_port_seg_bus_if(gen_id)     <= gen_seg_bus_if(gen_id);
    ing_port_seg_bus_abort(gen_id)  <= gen_tx_error(gen_id);
    ing_port_meta_valid(gen_id)     <= gen_pkt_meta_valid(gen_id);
    ing_port_meta_stream_id(gen_id) <= gen_pkt_meta_stream_id(gen_id); 
    
    -- Unused; backpressure generated internally to mimic MAC operations
    gen_tx_ready(gen_id) <= '0';
  end generate;

  -----------------------------
  -- Analyzers
  -----------------------------
  gen_anas : for ana_id in 0 to c_num_ports-1 generate
  begin
    p_ana_id : process
    begin
      ana_rx_pkts(ana_id)     <= 0;
      ana_rx_bytes(ana_id)    <= 0;
      ana_rx_min(ana_id)      <= 0;
      ana_rx_max(ana_id)      <= 0;
      ana_rx_errs(ana_id)     <= 0;
      ana_rx_fcs_errs(ana_id) <= 0;
      ana_rx_lat_errs(ana_id) <= 0;

      -- Start setup and control sequence here
      init_process_status_flags(p_6_ana0+ana_id, process_flags);

      for test_select in 0 to num_tests-1 loop
        if(run_test(test_select)) then
          -- Let the sequencer tell the analyzer when to start
          wait_for_process_start(p_6_ana0+ana_id, process_flags);

          -- Analyzer stimulus
          seg_bus_rx(ana_rx_configs(ana_id),
                     now_ns,
                     egr_clk_inputs(ana_id),
                     ana_seg_bus_ready(ana_id),
                     ana_seg_bus_if(ana_id),
                     ana_rx_error(ana_id),
                     ana_rx_stats(ana_id));

          wait for 10 ns;

          ana_rx_pkts(ana_id)     <= ana_rx_stats(ana_id).rx_pkts;
          ana_rx_bytes(ana_id)    <= ana_rx_stats(ana_id).rx_bytes;
          ana_rx_min(ana_id)      <= ana_rx_stats(ana_id).min_rx_frame;
          ana_rx_max(ana_id)      <= ana_rx_stats(ana_id).max_rx_frame;
          ana_rx_errs(ana_id)     <= ana_rx_stats(ana_id).rx_errs;
          ana_rx_fcs_errs(ana_id) <= ana_rx_stats(ana_id).fcs_errs;
          ana_rx_lat_errs(ana_id) <= ana_rx_stats(ana_id).rx_latency_errs;

          -- Let the other processes know the analyzer has finished
          process_done(p_6_ana0+ana_id, process_flags);

          -- Now wait for all remaining components of the test to finish
          wait_for_test_to_complete(test_select, test_flags);

          -- Clear the process status and wrap up for this test
          init_process_status_flags(p_6_ana0+ana_id, process_flags);
        end if;
      end loop;

      -- Final wait to end process
      wait;
    end process;
    ana_rx_error(ana_id)           <= (others=>'0');
    ana_seg_bus_if(ana_id)         <= egr_port_seg_bus_if(ana_id);
    egr_port_seg_bus_ready(ana_id) <= ana_seg_bus_ready(ana_id);

  end generate;

  -- Break out results to TB top-level ports
  o_gen0_tx_bytes     <= gen_tx_stats(0).tx_bytes;
  o_gen0_tx_ok_min    <= gen_tx_stats(0).tx_ok_min;
  o_gen0_tx_ok_max    <= gen_tx_stats(0).tx_ok_max;
  o_gen0_tx_err_bytes <= gen_tx_stats(0).tx_err_bytes;
  o_gen0_tx_err_min   <= gen_tx_stats(0).tx_err_min;
  o_gen0_tx_err_max   <= gen_tx_stats(0).tx_err_max;
  o_ana0_rx_pkts      <= ana_rx_pkts(0);
  o_ana0_rx_bytes     <= ana_rx_bytes(0);
  o_ana0_rx_min       <= ana_rx_min(0);
  o_ana0_rx_max       <= ana_rx_max(0);
  o_ana0_rx_errs      <= ana_rx_errs(0);
  o_ana0_rx_fcs_errs  <= ana_rx_fcs_errs(0);
  o_ana0_rx_lat_errs  <= ana_rx_lat_errs(0);

  o_gen1_tx_bytes     <= gen_tx_stats(1).tx_bytes;
  o_gen1_tx_ok_min    <= gen_tx_stats(1).tx_ok_min;
  o_gen1_tx_ok_max    <= gen_tx_stats(1).tx_ok_max;
  o_gen1_tx_err_bytes <= gen_tx_stats(1).tx_err_bytes;
  o_gen1_tx_err_min   <= gen_tx_stats(1).tx_err_min;
  o_gen1_tx_err_max   <= gen_tx_stats(1).tx_err_max;
  o_ana1_rx_pkts      <= ana_rx_pkts(1);
  o_ana1_rx_bytes     <= ana_rx_bytes(1);
  o_ana1_rx_min       <= ana_rx_min(1);
  o_ana1_rx_max       <= ana_rx_max(1);
  o_ana1_rx_errs      <= ana_rx_errs(1);
  o_ana1_rx_fcs_errs  <= ana_rx_fcs_errs(1);
  o_ana1_rx_lat_errs  <= ana_rx_lat_errs(1);

  o_gen2_tx_bytes     <= gen_tx_stats(2).tx_bytes;
  o_gen2_tx_ok_min    <= gen_tx_stats(2).tx_ok_min;
  o_gen2_tx_ok_max    <= gen_tx_stats(2).tx_ok_max;
  o_gen2_tx_err_bytes <= gen_tx_stats(2).tx_err_bytes;
  o_gen2_tx_err_min   <= gen_tx_stats(2).tx_err_min;
  o_gen2_tx_err_max   <= gen_tx_stats(2).tx_err_max;
  o_ana2_rx_pkts      <= ana_rx_pkts(2);
  o_ana2_rx_bytes     <= ana_rx_bytes(2);
  o_ana2_rx_min       <= ana_rx_min(2);
  o_ana2_rx_max       <= ana_rx_max(2);
  o_ana2_rx_errs      <= ana_rx_errs(2);
  o_ana2_rx_fcs_errs  <= ana_rx_fcs_errs(2);
  o_ana2_rx_lat_errs  <= ana_rx_lat_errs(2);

  o_gen3_tx_bytes     <= gen_tx_stats(3).tx_bytes;
  o_gen3_tx_ok_min    <= gen_tx_stats(3).tx_ok_min;
  o_gen3_tx_ok_max    <= gen_tx_stats(3).tx_ok_max;
  o_gen3_tx_err_bytes <= gen_tx_stats(3).tx_err_bytes;
  o_gen3_tx_err_min   <= gen_tx_stats(3).tx_err_min;
  o_gen3_tx_err_max   <= gen_tx_stats(3).tx_err_max;
  o_ana3_rx_pkts      <= ana_rx_pkts(3);
  o_ana3_rx_bytes     <= ana_rx_bytes(3);
  o_ana3_rx_min       <= ana_rx_min(3);
  o_ana3_rx_max       <= ana_rx_max(3);
  o_ana3_rx_errs      <= ana_rx_errs(3);
  o_ana3_rx_fcs_errs  <= ana_rx_fcs_errs(3);
  o_ana3_rx_lat_errs  <= ana_rx_lat_errs(3);

  -----------------------------
  -- UUT
  -----------------------------
    
  -- AXI connections
  switch_axi_mm_c_to_w.awvalid   <= switch_aximm_awvalid;
  switch_axi_mm_c_to_w.awaddr    <= unsigned(switch_aximm_awaddr);
  switch_axi_mm_c_to_w.awprot    <= switch_aximm_awprot;
  switch_axi_mm_c_to_w.wvalid    <= switch_aximm_wvalid;
  switch_axi_mm_c_to_w.wdata     <= switch_aximm_wdata;
  switch_axi_mm_c_to_w.wstrb     <= switch_aximm_wstrb;
  switch_axi_mm_c_to_w.bready    <= switch_aximm_bready;
  switch_axi_mm_c_to_w.arvalid   <= switch_aximm_arvalid;
  switch_axi_mm_c_to_w.araddr    <= unsigned(switch_aximm_araddr);
  switch_axi_mm_c_to_w.arprot    <= switch_aximm_arprot;
  switch_axi_mm_c_to_w.rready    <= switch_aximm_rready;

  switch_aximm_awready          <= switch_axi_mm_w_to_c.awready;
  switch_aximm_wready           <= switch_axi_mm_w_to_c.wready;
  switch_aximm_bvalid           <= switch_axi_mm_w_to_c.bvalid;
  switch_aximm_bresp            <= switch_axi_mm_w_to_c.bresp;
  switch_aximm_arready          <= switch_axi_mm_w_to_c.arready;
  switch_aximm_rvalid           <= switch_axi_mm_w_to_c.rvalid;
  switch_aximm_rdata            <= switch_axi_mm_w_to_c.rdata;
  switch_aximm_rresp            <= switch_axi_mm_w_to_c.rresp;

  switch : entity siriushdl.dbe_switch_1_0
    generic map(
      g_num_ports            => c_num_ports,
      g_dist_pipe_len        => 3,
      g_allow_ing            => g_allow_ing,
      g_allow_hairpin        => g_allow_hairpin,
      g_allow_egr            => g_allow_egr,
      g_num_streams_log      => 6,
      g_buffer_depth_bytes   => 65536,
      g_max_frame_size_bytes => 16384,
      g_min_frame_size_bytes => 128,
      g_stats_bits           => 38,
      g_tod_bits             => 32,
      g_async                => true
    )
    port map(
      -------------------------
      -- AXI Clock/Reset
      -------------------------
      i_aximm_clk                 => axi_clk,
      i_aximm_reset               => switch_aximm_reset,

      -------------------------
      -- AXI IF (AXI clock domain)
      -------------------------
      i_aximm_c_to_w              => switch_axi_mm_c_to_w,
      o_aximm_w_to_c              => switch_axi_mm_w_to_c,

      -------------------------
      -- Source Ethernet Clock/Reset
      -------------------------
      i_src_clk                   => ing_clk_inputs,
      i_src_rst                   => ing_srst_inputs,

      i_src_seg_bus_if            => ing_port_seg_bus_if,
      i_src_pkt_abort             => ing_port_seg_bus_abort,
      i_src_pkt_meta_valid        => ing_port_meta_valid,
      i_src_pkt_meta_stream_id    => ing_port_meta_stream_id,

      -------------------------
      -- Dest Ethernet Clock/Reset
      -------------------------
      i_dest_clk                  => egr_clk_inputs,
      i_dest_rst                  => egr_srst_inputs,

      i_dest_port_ready           => egr_port_seg_bus_ready,
      o_dest_seg_bus_if           => egr_port_seg_bus_if

    );
end architecture;
