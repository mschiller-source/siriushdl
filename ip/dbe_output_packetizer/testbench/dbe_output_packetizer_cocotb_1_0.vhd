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
--  - Process 0: Sequencer
--  - Process 1: Configurer
--  - Process 2: Generator
--  - Process 3: Analyzer (Egress Port 0)
--  - Process 4: Analyzer (Egress Port 1)
--  - Process 5: Packet Collector (Egress Port 0)
--  - Process 6: Packet Collector (Egress Port 1)
--  - Process 7: Packet Parser (Egress Port 0)
--  - Process 8: Packet Parser (Egress Port 1)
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
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_c_to_w;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_w_to_c;

entity dbe_output_packetizer_cocotb_1_0 is
  generic(
    g_num_streams_log : natural
    --runner_cfg        : string -- Required by VUnit
  );
  port(
    -- Test Sequencing
    i_aximm_config_done         : in  std_logic;
    o_init_done                 : out std_logic;
    o_test_done                 : out std_logic;
    i_start_ext_client          : in  std_logic;

    -- Test Config
    i_data_gen_bytes            : in  natural;
    i_ana0_rx_pkts              : in  natural;
    i_ana1_rx_pkts              : in  natural;
    i_ana2_rx_pkts              : in  natural;

    -- Test Results
    o_ana0_rx_pkts              : out natural;
    o_ana0_rx_bytes             : out natural;
    o_ana0_rx_min               : out natural;
    o_ana0_rx_max               : out natural;
    o_ana0_rx_lat_errs          : out natural;

    o_ana1_rx_pkts              : out natural;
    o_ana1_rx_bytes             : out natural;
    o_ana1_rx_min               : out natural;
    o_ana1_rx_max               : out natural;
    o_ana1_rx_lat_errs          : out natural;

    o_ana2_rx_pkts              : out natural;
    o_ana2_rx_bytes             : out natural;
    o_ana2_rx_min               : out natural;
    o_ana2_rx_max               : out natural;
    o_ana2_rx_lat_errs          : out natural;

    o_parser0_etype_err_cnt     : out natural;
    o_parser0_ipv4_hdr_err_cnt  : out natural;
    o_parser0_ipv4_prot_err_cnt : out natural;

    o_parser1_etype_err_cnt     : out natural;
    o_parser1_ipv4_hdr_err_cnt  : out natural;
    o_parser1_ipv4_prot_err_cnt : out natural;

    o_parser2_etype_err_cnt     : out natural;
    o_parser2_ipv4_hdr_err_cnt  : out natural;
    o_parser2_ipv4_prot_err_cnt : out natural;

    -- Generator AXI MM Interface
    gen_aximm_reset             : in  std_logic;
    gen_aximm_awvalid           : in  std_logic;
    gen_aximm_awready           : out std_logic;
    gen_aximm_awaddr            : in  std_logic_vector(31 downto 0);
    gen_aximm_awprot            : in  std_logic_vector(2 downto 0);
    gen_aximm_wvalid            : in  std_logic;
    gen_aximm_wready            : out std_logic;
    gen_aximm_wdata             : in  std_logic_vector(31 downto 0);
    gen_aximm_wstrb             : in  std_logic_vector(3 downto 0);
    gen_aximm_bvalid            : out std_logic;
    gen_aximm_bready            : in  std_logic;
    gen_aximm_bresp             : out std_logic_vector(1 downto 0);
    gen_aximm_arvalid           : in  std_logic;
    gen_aximm_arready           : out std_logic;
    gen_aximm_araddr            : in  std_logic_vector(31 downto 0);
    gen_aximm_arprot            : in  std_logic_vector(2 downto 0);
    gen_aximm_rvalid            : out std_logic;
    gen_aximm_rready            : in  std_logic;
    gen_aximm_rdata             : out std_logic_vector(31 downto 0);
    gen_aximm_rresp             : out std_logic_vector(1 downto 0);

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

architecture tb of dbe_output_packetizer_cocotb_1_0 is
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
  constant tb_name : string := "dbe_output_packetizer_cocotb_1_0.vhd"; -- @suppress "Unused declaration"

  constant num_processes : natural := 12;
  --constant p_0_sequencer : natural := 0;
  constant p_1_config    : natural := 1;
  constant p_2_gen       : natural := 2;
  constant p_3_ana0      : natural := 3;
  constant p_4_ana1      : natural := 4;
  constant p_5_ana2      : natural := 5;
  constant p_6_data_log0 : natural := 6;
  constant p_7_data_log1 : natural := 7;
  constant p_8_data_log2 : natural := 8;
  constant p_9_parser0   : natural := 9;
  constant p_10_parser1  : natural := 10;
  constant p_11_parser2  : natural := 11;

  constant num_tests     : natural := 1;

  constant run_test : run_test_array(num_tests-1 downto 0) := (
    0 => true
  );

  constant c_eth_400g_tx_clk_mhz       : real := 390.625;
  constant c_eth_400g_tx_clk_period_ns : time := (1.0/(c_eth_400g_tx_clk_mhz/1.0E3)) * 1.0 ns;

  constant c_mac0_tx_clk_mhz            : real := 415.078125;
  constant c_mac0_tx_clk_period_ns      : time := (1.0/(c_mac0_tx_clk_mhz/1.0E3)) * 1.0 ns;

  constant c_mac1_tx_clk_mhz            : real := 400.0; -- Just something different than MAC 0
  constant c_mac1_tx_clk_period_ns      : time := (1.0/(c_mac1_tx_clk_mhz/1.0E3)) * 1.0 ns;

  constant c_mac2_tx_clk_mhz            : real := 405.0; -- Just something different than MAC 0 and MAC 1
  constant c_mac2_tx_clk_period_ns      : time := (1.0/(c_mac2_tx_clk_mhz/1.0E3)) * 1.0 ns;

  constant num_clks : natural := 5;
  constant clk_config : clk_config_array(num_clks-1 downto 0) := (
    -- AXI clock
    0 => (period_ns      => 10.0 ns,                     -- 100 MHz
          duty_cycle_pct => 0.50),                       -- 50% duty cycle
    -- Generator clock
    1 => (period_ns      => c_eth_400g_tx_clk_period_ns, -- 390.625 MHz
          duty_cycle_pct => 0.50),                       -- 50% duty cycle
    -- Analyzer 0 clock
    2 => (period_ns      => c_mac0_tx_clk_period_ns,     -- 415.078125 MHz
          duty_cycle_pct => 0.50),                       -- 50% duty cycle
    -- Analyzer 1 clock
    3 => (period_ns      => c_mac1_tx_clk_period_ns,     -- 400 MHz
          duty_cycle_pct => 0.50),                       -- 50% duty cycle
    -- Analyzer 1 clock
    4 => (period_ns      => c_mac2_tx_clk_period_ns,     -- 405 MHz
          duty_cycle_pct => 0.50)                        -- 50% duty cycle
  );

  constant rst_config : rst_config_record := (
    active_lvl          => '1',
    pre_rst_duration_ns => 10.0 ns,
    rst_duration_ns     => 100.0 ns
  );

  -- Config for the DBE Switch
  constant c_num_ports        : natural := 3;

  -- Port 0 Ingress connected to Generator
  -- Port 0 Egress connected to Analyzer 0 and physical loopback to Port 1 Ingress
  constant c_port0_allow_ing      : std_logic := '1';
  constant c_port0_allow_hairpin  : std_logic := '1';
  constant c_port0_allow_egr      : std_logic := '1';

  -- Port 1 Ingress connected to physical loopback from Port 0 Egress
  -- Port 1 Egress connected to Analyzer 1
  constant c_port1_allow_ing      : std_logic := '1';
  constant c_port1_allow_hairpin  : std_logic := '0';
  constant c_port1_allow_egr      : std_logic := '1';

  -- Port 2 Ingress unconnected
  -- Port 2 Egress connected to Analyzer 2
  constant c_port2_allow_ing      : std_logic := '0';
  constant c_port2_allow_hairpin  : std_logic := '0';
  constant c_port2_allow_egr      : std_logic := '1';

  -- Create Switch generics from port versions
  constant c_switch_allow_ing      : std_logic_vector(c_num_ports-1 downto 0) := c_port2_allow_ing & c_port1_allow_ing & c_port0_allow_ing;
  constant c_switch_allow_hairpin  : std_logic_vector(c_num_ports-1 downto 0) := c_port2_allow_hairpin & c_port1_allow_hairpin & c_port0_allow_hairpin;
  constant c_switch_allow_egr      : std_logic_vector(c_num_ports-1 downto 0) := c_port2_allow_egr & c_port1_allow_egr & c_port0_allow_egr;

  -- Parameters to emulate the subband generator
  -- Controls how much data is written per stream in a single xfer from the subband generator
  constant c_data_bytes_per_chunk : natural := 1008;
  constant c_chunk_words          : natural := 16;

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
  signal axi_srst                    : std_logic;  -- @suppress "Signal axi_srst is never read"

  signal ing_clk_inputs              : std_logic_vector(c_num_ports-1 downto 0); 
  signal ing_srst_inputs             : std_logic_vector(c_num_ports-1 downto 0); 

  signal egr_clk_inputs              : std_logic_vector(c_num_ports-1 downto 0); 
  signal egr_srst_inputs             : std_logic_vector(c_num_ports-1 downto 0); 

  -- Configurer
  signal ana0_rx_config              : rx_config_record := rx_config_null;
  signal ana1_rx_config              : rx_config_record := rx_config_null;
  signal ana2_rx_config              : rx_config_record := rx_config_null;
  
  -- Generator
  signal input_queue_req             : std_logic;
  signal input_queue_stream_id       : unsigned(g_num_streams_log-1 downto 0);
  signal input_queue_bytes_avail     : unsigned(15 downto 0);

  signal client_req                  : std_logic_vector(1 downto 0);
  signal client_stream_id            : slv_array(1 downto 0)(g_num_streams_log-1 downto 0);
  signal client_bytes_avail          : unsigned_array(1 downto 0)(15 downto 0);
  
  -- Analyzers
  signal ana0_rx_error               : std_logic_vector(15 downto 0);
  signal ana0_rx_stats               : rx_stats_record;
  signal ana0_seg_bus_ready          : std_logic;
  signal ana0_seg_bus_rx_if          : seg_bus_if_record(
                                          data(15 downto 0)(63 downto 0),
                                          inframe(15 downto 0),
                                          eop_empty(15 downto 0)(2 downto 0)
                                       );

  signal ana1_rx_error               : std_logic_vector(15 downto 0);
  signal ana1_rx_stats               : rx_stats_record;
  signal ana1_seg_bus_ready          : std_logic;
  signal ana1_seg_bus_rx_if          : seg_bus_if_record(
                                          data(15 downto 0)(63 downto 0),
                                          inframe(15 downto 0),
                                          eop_empty(15 downto 0)(2 downto 0)
                                       );

  signal ana2_rx_error               : std_logic_vector(15 downto 0);
  signal ana2_rx_stats               : rx_stats_record;
  signal ana2_seg_bus_ready          : std_logic;
  signal ana2_seg_bus_rx_if          : seg_bus_if_record(
                                          data(15 downto 0)(63 downto 0),
                                          inframe(15 downto 0),
                                          eop_empty(15 downto 0)(2 downto 0)
                                       );
                                 
  -- Data logging Utilities
  signal data_log_0_frame_valid      : std_logic;
  signal data_log_0_frame            : protocol_frame_record;

  signal data_log_1_frame_valid      : std_logic;
  signal data_log_1_frame            : protocol_frame_record;

  signal data_log_2_frame_valid      : std_logic; -- @suppress "Signal data_log_2_frame_valid is never read"
  signal data_log_2_frame            : protocol_frame_record; -- @suppress "Signal data_log_2_frame is never read"

  -- Monitors
  signal parser0_etype_err_cnt       : natural;
  signal parser0_ipv4_hdr_err_cnt    : natural;
  signal parser0_ipv4_prot_err_cnt   : natural;

  signal parser1_etype_err_cnt       : natural;
  signal parser1_ipv4_hdr_err_cnt    : natural;
  signal parser1_ipv4_prot_err_cnt   : natural;

  signal parser2_etype_err_cnt       : natural;
  signal parser2_ipv4_hdr_err_cnt    : natural;
  signal parser2_ipv4_prot_err_cnt   : natural;

  -- UUT
  -- AXI connections
  signal gen_axi_mm_c_to_w           : t_axi_mm_lite32_c_to_w;
  signal gen_axi_mm_w_to_c           : t_axi_mm_lite32_w_to_c;
  signal gen_seg_bus_if              : seg_bus_if_record(
                                          data(15 downto 0)(63 downto 0),
                                          inframe(15 downto 0),
                                          eop_empty(15 downto 0)(2 downto 0)
                                       );
  signal gen_pkt_meta_valid          : std_logic;
  signal gen_pkt_meta_stream_id      : std_logic_vector(c_pkt_attr_record_null.stream_id'range);

  -- DBE Switch                                     
  signal switch_axi_mm_c_to_w        : t_axi_mm_lite32_c_to_w;
  signal switch_axi_mm_w_to_c        : t_axi_mm_lite32_w_to_c;
  signal ing_port_seg_bus_if         : seg_bus_if_record_array(c_num_ports-1 downto 0)(
                                          data(15 downto 0)(63 downto 0),
                                          inframe(15 downto 0),
                                          eop_empty(15 downto 0)(2 downto 0)
                                       );
  signal ing_port_seg_bus_abort      : slv_array(c_num_ports-1 downto 0)(15 downto 0);
  signal ing_port_meta_valid         : std_logic_vector(c_num_ports-1 downto 0);
  signal ing_port_meta_stream_id     : slv_array(c_num_ports-1 downto 0)(c_pkt_attr_record_null.stream_id'range);

  signal egr_port_seg_bus_ready      : std_logic_vector(c_num_ports-1 downto 0);
  signal egr_port_seg_bus_if         : seg_bus_if_record_array(c_num_ports-1 downto 0)(
                                          data(15 downto 0)(63 downto 0),
                                          inframe(15 downto 0),
                                          eop_empty(15 downto 0)(2 downto 0)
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

  axi_clk  <= clk_slv(0);
  axi_srst <= clk_srst(0);

  -- Ingres Port 0 (Generator)
  ing_clk_inputs(0)  <= clk_slv(1);
  ing_srst_inputs(0) <= clk_srst(1);

  -- Ingres Port 1 (Analyzer 0 Loopback which uses same clock/rst as Analyzer 0)
  ing_clk_inputs(1)  <= clk_slv(2);
  ing_srst_inputs(1) <= clk_srst(2);

  -- Egress Port 0 (Analyzer 0)
  egr_clk_inputs(0)  <= clk_slv(2);
  egr_srst_inputs(0) <= clk_srst(2);
                        
  -- Egress Port 1 (Analyzer 1)
  egr_clk_inputs(1)  <= clk_slv(3);
  egr_srst_inputs(1) <= clk_srst(3);
                        
  -- Egress Port 2 (Analyzer 2)
  egr_clk_inputs(2)  <= clk_slv(4);
  egr_srst_inputs(2) <= clk_srst(4);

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
        start_selected_processes((p_2_gen,
                                  p_3_ana0,
                                  p_4_ana1,
                                  p_5_ana2,
                                  p_6_data_log0,
                                  p_7_data_log1,
                                  p_8_data_log2,
                                  p_9_parser0,
                                  p_10_parser1,
                                  p_11_parser2),
                                  process_flags);

        -- Wait for the test case to complete
        wait_for_process_to_finish(p_2_gen,       process_flags);
        wait_for_process_to_finish(p_3_ana0,      process_flags);
        wait_for_process_to_finish(p_4_ana1,      process_flags);
        wait_for_process_to_finish(p_5_ana2,      process_flags);
        wait_for_process_to_finish(p_6_data_log0, process_flags);
        wait_for_process_to_finish(p_7_data_log1, process_flags);
        wait_for_process_to_finish(p_8_data_log2, process_flags);
        wait_for_process_to_finish(p_9_parser0,   process_flags);
        wait_for_process_to_finish(p_10_parser1,  process_flags);
        wait_for_process_to_finish(p_11_parser2,  process_flags);

        -- Check for errors
        check_test_results(test_select, process_flags, test_flags);

        -- Finish the test
        test_done(test_select, test_flags);
      else
        -- This test was skipped
        test_skipped(test_select, test_flags);
      end if;

      -- Final test reporting
      -- Dont' report on test
      -- Let cocotb infer results from asserts
      --report_on_test(tb_name, test_select, test_flags);
    end loop;

    -- Summarize the results
    -- Dont' report on test
    -- Let cocotb infer results from asserts
    --report_test_summary(tb_name, test_flags);

    -- Final wait to end process
    o_test_done <= '1';
    wait;
  end process;

  -----------------------------
  -- Config
  -----------------------------
  p_config : process
    variable v_ana0_rx_config : rx_config_record;
    variable v_ana1_rx_config : rx_config_record;
    variable v_ana2_rx_config : rx_config_record;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_1_config, process_flags);

    v_ana0_rx_config := rx_config_null;
    v_ana1_rx_config := rx_config_null;
    v_ana2_rx_config := rx_config_null;
    ana0_rx_config <= v_ana0_rx_config;
    ana1_rx_config <= v_ana1_rx_config;
    ana2_rx_config <= v_ana2_rx_config;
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

        -- Configure the receivers
        v_ana0_rx_config                                      := rx_config_null; -- DEFAULT
        v_ana0_rx_config.seg_bus_width                        := 1024;
        v_ana0_rx_config.num_segs                             := 16;
        v_ana0_rx_config.seed1                                := 1;
        v_ana0_rx_config.seed2                                := 2;
        v_ana0_rx_config.valid_mode                           := 1; -- Intel Agilex 7 Eth MAC IP Mode
        v_ana0_rx_config.expected_rx_latency                  := 7; -- Analyzer -> Egress Port -> Analyzer == 7 clocks
        v_ana0_rx_config.bp_config.bp_mode                    := 2; -- 2 -> Clock rate based backpressure
        v_ana0_rx_config.bp_config.bp_min_on                  := 0;
        v_ana0_rx_config.bp_config.bp_max_on                  := 10;
        v_ana0_rx_config.bp_config.bp_min_off                 := 0;
        v_ana0_rx_config.bp_config.bp_max_off                 := 20;
        v_ana0_rx_config.bp_config.actual_seg_bus_clk_mhz     := c_mac0_tx_clk_mhz;
        v_ana0_rx_config.bp_config.target_avg_seg_bus_clk_mhz := c_eth_400g_tx_clk_mhz;
        v_ana0_rx_config.num_rx_pkts                          := i_ana0_rx_pkts;	

        -- Analyzer 1 uses eth_mac_0 tx_clk 
        v_ana1_rx_config                                      := rx_config_null; -- DEFAULT
        v_ana1_rx_config.seg_bus_width                        := 1024;
        v_ana1_rx_config.num_segs                             := 16;
        v_ana1_rx_config.seed1                                := 3;
        v_ana1_rx_config.seed2                                := 4;
        v_ana1_rx_config.valid_mode                           := 1; -- Intel Agilex 7 Eth MAC IP Mode
        v_ana1_rx_config.expected_rx_latency                  := 7; -- Analyzer -> Egress Port -> Analyzer == 7 clocks
        v_ana1_rx_config.bp_config.bp_mode                    := 2; -- 2 -> Clock rate based backpressure
        v_ana1_rx_config.bp_config.bp_min_on                  := 0;
        v_ana1_rx_config.bp_config.bp_max_on                  := 10;
        v_ana1_rx_config.bp_config.bp_min_off                 := 0;
        v_ana1_rx_config.bp_config.bp_max_off                 := 20;
        v_ana1_rx_config.bp_config.actual_seg_bus_clk_mhz     := c_mac1_tx_clk_mhz;
        v_ana1_rx_config.bp_config.target_avg_seg_bus_clk_mhz := c_eth_400g_tx_clk_mhz;
        v_ana1_rx_config.num_rx_pkts                          := i_ana1_rx_pkts;	
        
        v_ana2_rx_config                                      := rx_config_null; -- DEFAULT
        v_ana2_rx_config.seg_bus_width                        := 1024;
        v_ana2_rx_config.num_segs                             := 16;
        v_ana2_rx_config.seed1                                := 5;
        v_ana2_rx_config.seed2                                := 6;
        v_ana2_rx_config.valid_mode                           := 1; -- Intel Agilex 7 Eth MAC IP Mode
        v_ana2_rx_config.expected_rx_latency                  := 7; -- Analyzer -> Egress Port -> Analyzer == 7 clocks
        v_ana2_rx_config.bp_config.bp_mode                    := 2; -- 2 -> Clock rate based backpressure
        v_ana2_rx_config.bp_config.bp_min_on                  := 0;
        v_ana2_rx_config.bp_config.bp_max_on                  := 10;
        v_ana2_rx_config.bp_config.bp_min_off                 := 0;
        v_ana2_rx_config.bp_config.bp_max_off                 := 20;
        v_ana2_rx_config.bp_config.actual_seg_bus_clk_mhz     := c_mac2_tx_clk_mhz;
        v_ana2_rx_config.bp_config.target_avg_seg_bus_clk_mhz := c_eth_400g_tx_clk_mhz;
        v_ana2_rx_config.num_rx_pkts                          := i_ana2_rx_pkts;	
        
        -- Make the final assignment to the signals
        ana0_rx_config <= v_ana0_rx_config;
        ana1_rx_config <= v_ana1_rx_config;
        ana2_rx_config <= v_ana2_rx_config;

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
  p_gen : process
    variable v_bytes     : natural;
    variable v_chunk_cnt : natural;
    variable v_stream_id : natural;
  begin
    -- Init control signals
    input_queue_req         <= '0';
    input_queue_stream_id   <= (others=>'0');
    input_queue_bytes_avail <= to_unsigned(c_data_bytes_per_chunk,input_queue_bytes_avail'length);

    -- Start setup and control sequence here
    init_process_status_flags(p_2_gen, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the generator when to start
        wait_for_process_start(p_2_gen, process_flags);

        while(i_start_ext_client/='1') loop
          wait until ing_clk_inputs(0)'event and ing_clk_inputs(0)='1';
        end loop;

        -- Generator stimulus
        v_bytes := 0;
        v_stream_id := 0;
        while v_bytes < i_data_gen_bytes loop
          v_chunk_cnt := 0;
          while v_chunk_cnt < c_chunk_words-1 loop 
            wait until ing_clk_inputs(0)'event and ing_clk_inputs(0)='1';
            v_chunk_cnt := v_chunk_cnt + 1;
          end loop;
          input_queue_req   <= '1';

          wait until ing_clk_inputs(0)'event and ing_clk_inputs(0)='1';
          input_queue_req   <= '0';
          
          -- Only allow one input queue to consume half of all available streams
          if(v_stream_id=2**(g_num_streams_log-1)-1) then
            v_stream_id := 0;
          else
            v_stream_id := v_stream_id + 1; 
          end if;
          input_queue_stream_id <= to_unsigned(v_stream_id,input_queue_stream_id'length);
          v_bytes := v_bytes + c_data_bytes_per_chunk;
        end loop;

        -- Let the other processes know the generator has finished
        process_done(p_2_gen, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_2_gen, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Analyzers
  -----------------------------
  p_ana0 : process
  begin
    o_ana0_rx_pkts     <= 0;
    o_ana0_rx_bytes    <= 0;
    o_ana0_rx_min      <= 0;
    o_ana0_rx_max      <= 0;
    o_ana0_rx_lat_errs <= 0;
    -- Start setup and control sequence here
    init_process_status_flags(p_3_ana0, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_3_ana0, process_flags);

        -- Analyzer stimulus
        seg_bus_rx(ana0_rx_config,
                   now_ns,
                   egr_clk_inputs(0),
                   ana0_seg_bus_ready,
                   ana0_seg_bus_rx_if,
                   ana0_rx_error,
                   ana0_rx_stats);

        wait for 10 ns;

        o_ana0_rx_pkts     <= ana0_rx_stats.rx_pkts;
        o_ana0_rx_bytes    <= ana0_rx_stats.rx_bytes;
        o_ana0_rx_min      <= ana0_rx_stats.min_rx_frame;
        o_ana0_rx_max      <= ana0_rx_stats.max_rx_frame;
        o_ana0_rx_lat_errs <= ana0_rx_stats.rx_latency_errs;

        -- Let the other processes know the analyzer has finished
        process_done(p_3_ana0, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_3_ana0, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;
  ana0_rx_error <= x"0000";
  ana0_seg_bus_rx_if <= egr_port_seg_bus_if(0);
  egr_port_seg_bus_ready(0) <= ana0_seg_bus_ready;

  p_ana1 : process
  begin
    o_ana1_rx_pkts     <= 0;
    o_ana1_rx_bytes    <= 0;
    o_ana1_rx_min      <= 0;
    o_ana1_rx_max      <= 0;
    o_ana1_rx_lat_errs <= 0;
    -- Start setup and control sequence here
    init_process_status_flags(p_4_ana1, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_4_ana1, process_flags);

        -- Analyzer stimulus
        seg_bus_rx(ana1_rx_config,
                   now_ns,
                   egr_clk_inputs(1),
                   ana1_seg_bus_ready,
                   ana1_seg_bus_rx_if,
                   ana1_rx_error,
                   ana1_rx_stats);

        wait for 10 ns;

        o_ana1_rx_pkts     <= ana1_rx_stats.rx_pkts;
        o_ana1_rx_bytes    <= ana1_rx_stats.rx_bytes;
        o_ana1_rx_min      <= ana1_rx_stats.min_rx_frame;
        o_ana1_rx_max      <= ana1_rx_stats.max_rx_frame;
        o_ana1_rx_lat_errs <= ana1_rx_stats.rx_latency_errs;

        -- Let the other processes know the analyzer has finished
        process_done(p_4_ana1, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_4_ana1, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;
  ana1_rx_error <= x"0000";
  ana1_seg_bus_rx_if <= egr_port_seg_bus_if(1);
  egr_port_seg_bus_ready(1) <= ana1_seg_bus_ready;

  p_ana2 : process
  begin
    o_ana2_rx_pkts     <= 0;
    o_ana2_rx_bytes    <= 0;
    o_ana2_rx_min      <= 0;
    o_ana2_rx_max      <= 0;
    o_ana2_rx_lat_errs <= 0;
    -- Start setup and control sequence here
    init_process_status_flags(p_5_ana2, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_5_ana2, process_flags);

        -- Analyzer stimulus
        seg_bus_rx(ana2_rx_config,
                   now_ns,
                   egr_clk_inputs(2),
                   ana2_seg_bus_ready,
                   ana2_seg_bus_rx_if,
                   ana2_rx_error,
                   ana2_rx_stats);

        wait for 10 ns;

        o_ana2_rx_pkts     <= ana2_rx_stats.rx_pkts;
        o_ana2_rx_bytes    <= ana2_rx_stats.rx_bytes;
        o_ana2_rx_min      <= ana2_rx_stats.min_rx_frame;
        o_ana2_rx_max      <= ana2_rx_stats.max_rx_frame;
        o_ana2_rx_lat_errs <= ana2_rx_stats.rx_latency_errs;

        -- Let the other processes know the analyzer has finished
        process_done(p_5_ana2, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_5_ana2, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;
  ana2_rx_error <= x"0000";
  ana2_seg_bus_rx_if <= egr_port_seg_bus_if(2);
  egr_port_seg_bus_ready(2) <= ana2_seg_bus_ready;

  -----------------------------
  -- Data Logging Utilities
  -----------------------------
  p_packet_data_log_0 : process
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_6_data_log0, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_6_data_log0, process_flags);

        -- Wrap packets into a covenient format
        collect_packets(ana0_rx_config,
                        egr_clk_inputs(0),
                        ana0_seg_bus_rx_if,
                        data_log_0_frame_valid,
                        data_log_0_frame);

        -- Let the other processes know the analyzer has finished
        process_done(p_6_data_log0, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_6_data_log0, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  p_packet_data_log_1 : process
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_7_data_log1, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_7_data_log1, process_flags);

        -- Wrap packets into a covenient format
        collect_packets(ana1_rx_config,
                        egr_clk_inputs(1),
                        ana1_seg_bus_rx_if,
                        data_log_1_frame_valid,
                        data_log_1_frame);

        -- Let the other processes know the analyzer has finished
        process_done(p_7_data_log1, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_7_data_log1, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  p_packet_data_log_2 : process
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_8_data_log2, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_8_data_log2, process_flags);

        -- Wrap packets into a covenient format
        collect_packets(ana2_rx_config,
                        egr_clk_inputs(2),
                        ana2_seg_bus_rx_if,
                        data_log_2_frame_valid,
                        data_log_2_frame);

        -- Let the other processes know the analyzer has finished
        process_done(p_8_data_log2, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_8_data_log2, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Monitors
  -----------------------------
  p_packet_parser_0 : process
    variable v_pkt_cnt             : natural;
    variable v_eth_hdr             : ethernet_frame_def;
    variable v_eth_inner_protocol  : protocol_frame_record;
    variable v_ipv4_hdr            : ipv4_header_def;
    variable v_ipv4_inner_protocol : protocol_frame_record; -- @suppress "Variable v_ipv4_inner_protocol is never read"
    variable v_ipv4_checksum_err   : boolean;
  begin
    -- Start setup and control sequence here
    parser0_etype_err_cnt <= 0;
    parser0_ipv4_hdr_err_cnt <= 0;
    parser0_ipv4_prot_err_cnt <= 0;
    init_process_status_flags(p_9_parser0, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_9_parser0, process_flags);

        -- Parse packets and check for errors and expectations
        v_pkt_cnt := 0;
        while v_pkt_cnt < ana0_rx_config.num_rx_pkts loop
          wait until egr_clk_inputs(0)'event and egr_clk_inputs(0)='1';
          if(data_log_0_frame_valid='1') then
            v_pkt_cnt := v_pkt_cnt + 1;
            parse_ethernet_header(false, data_log_0_frame, v_eth_hdr, v_eth_inner_protocol);

            -- Check for unexpected protocols
            if(v_eth_hdr.ethernet_frame_header.ether_type/=x"0800") then
              -- Only expecting IPv4 in this test
              parser0_etype_err_cnt <= parser0_etype_err_cnt + 1;
            else
              -- Must be an IPv4 packet
              parse_ipv4_frame(v_eth_inner_protocol, v_ipv4_hdr, v_ipv4_inner_protocol, v_ipv4_checksum_err);
              if(v_ipv4_checksum_err) then
                parser0_ipv4_hdr_err_cnt <= parser0_ipv4_hdr_err_cnt + 1;
              else
                -- Header is good so prot is reliable
                if(v_ipv4_hdr.prot/=x"11") then
                  parser0_ipv4_prot_err_cnt <= parser0_ipv4_prot_err_cnt + 1;
                end if;
              end if;

            end if;
          end if;
        end loop;

        -- Let the other processes know the analyzer has finished
        process_done(p_9_parser0, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_9_parser0, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  o_parser0_etype_err_cnt      <= parser0_etype_err_cnt;
  o_parser0_ipv4_hdr_err_cnt   <= parser0_ipv4_hdr_err_cnt;
  o_parser0_ipv4_prot_err_cnt  <= parser0_ipv4_prot_err_cnt;

  p_packet_parser_1 : process
    variable v_pkt_cnt             : natural;
    variable v_eth_hdr             : ethernet_frame_def;
    variable v_eth_inner_protocol  : protocol_frame_record;
    variable v_ipv4_hdr            : ipv4_header_def;
    variable v_ipv4_inner_protocol : protocol_frame_record; -- @suppress "Variable v_ipv4_inner_protocol is never read"
    variable v_ipv4_checksum_err   : boolean;
  begin
    -- Start setup and control sequence here
    parser1_etype_err_cnt <= 0;
    parser1_ipv4_hdr_err_cnt <= 0;
    parser1_ipv4_prot_err_cnt <= 0;
    init_process_status_flags(p_10_parser1, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_10_parser1, process_flags);

        -- Parse packets and check for errors and expectations
        v_pkt_cnt := 0;
        while v_pkt_cnt < ana0_rx_config.num_rx_pkts loop
          wait until egr_clk_inputs(2)'event and egr_clk_inputs(2)='1';
          if(data_log_1_frame_valid='1') then
            v_pkt_cnt := v_pkt_cnt + 1;
            parse_ethernet_header(false, data_log_1_frame, v_eth_hdr, v_eth_inner_protocol);

            -- Check for unexpected protocols
            if(v_eth_hdr.ethernet_frame_header.ether_type/=x"0800") then
              -- Only expecting IPv4 in this test
              parser1_etype_err_cnt <= parser1_etype_err_cnt + 1;
            else
              -- Must be an IPv4 packet
              parse_ipv4_frame(v_eth_inner_protocol, v_ipv4_hdr, v_ipv4_inner_protocol, v_ipv4_checksum_err);
              if(v_ipv4_checksum_err) then
                parser1_ipv4_hdr_err_cnt <= parser1_ipv4_hdr_err_cnt + 1;
              else
                -- Header is good so prot is reliable
                if(v_ipv4_hdr.prot/=x"11") then
                  parser1_ipv4_prot_err_cnt <= parser1_ipv4_prot_err_cnt + 1;
                end if;
              end if;

            end if;
          end if;
        end loop;

        -- Let the other processes know the analyzer has finished
        process_done(p_10_parser1, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_10_parser1, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  o_parser1_etype_err_cnt      <= parser1_etype_err_cnt;
  o_parser1_ipv4_hdr_err_cnt   <= parser1_ipv4_hdr_err_cnt;
  o_parser1_ipv4_prot_err_cnt  <= parser1_ipv4_prot_err_cnt;

  p_packet_parser_2 : process
    variable v_pkt_cnt             : natural;
    variable v_eth_hdr             : ethernet_frame_def;
    variable v_eth_inner_protocol  : protocol_frame_record;
    variable v_ipv4_hdr            : ipv4_header_def;
    variable v_ipv4_inner_protocol : protocol_frame_record; -- @suppress "Variable v_ipv4_inner_protocol is never read"
    variable v_ipv4_checksum_err   : boolean;
  begin
    -- Start setup and control sequence here
    parser2_etype_err_cnt <= 0;
    parser2_ipv4_hdr_err_cnt <= 0;
    parser2_ipv4_prot_err_cnt <= 0;
    init_process_status_flags(p_11_parser2, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_11_parser2, process_flags);

        -- Parse packets and check for errors and expectations
        v_pkt_cnt := 0;
        while v_pkt_cnt < ana0_rx_config.num_rx_pkts loop
          wait until egr_clk_inputs(2)'event and egr_clk_inputs(2)='1';
          if(data_log_1_frame_valid='1') then
            v_pkt_cnt := v_pkt_cnt + 1;
            parse_ethernet_header(false, data_log_1_frame, v_eth_hdr, v_eth_inner_protocol);

            -- Check for unexpected protocols
            if(v_eth_hdr.ethernet_frame_header.ether_type/=x"0800") then
              -- Only expecting IPv4 in this test
              parser2_etype_err_cnt <= parser2_etype_err_cnt + 1;
            else
              -- Must be an IPv4 packet
              parse_ipv4_frame(v_eth_inner_protocol, v_ipv4_hdr, v_ipv4_inner_protocol, v_ipv4_checksum_err);
              if(v_ipv4_checksum_err) then
                parser2_ipv4_hdr_err_cnt <= parser2_ipv4_hdr_err_cnt + 1;
              else
                -- Header is good so prot is reliable
                if(v_ipv4_hdr.prot/=x"11") then
                  parser2_ipv4_prot_err_cnt <= parser2_ipv4_prot_err_cnt + 1;
                end if;
              end if;

            end if;
          end if;
        end loop;

        -- Let the other processes know the analyzer has finished
        process_done(p_11_parser2, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_11_parser2, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  o_parser2_etype_err_cnt      <= parser2_etype_err_cnt;
  o_parser2_ipv4_hdr_err_cnt   <= parser2_ipv4_hdr_err_cnt;
  o_parser2_ipv4_prot_err_cnt  <= parser2_ipv4_prot_err_cnt;

  -----------------------------
  -- UUT
  -----------------------------
    
  -- AXI connections
  gen_axi_mm_c_to_w.awvalid   <= gen_aximm_awvalid;
  gen_axi_mm_c_to_w.awaddr    <= unsigned(gen_aximm_awaddr);
  gen_axi_mm_c_to_w.awprot    <= gen_aximm_awprot;
  gen_axi_mm_c_to_w.wvalid    <= gen_aximm_wvalid;
  gen_axi_mm_c_to_w.wdata     <= gen_aximm_wdata;
  gen_axi_mm_c_to_w.wstrb     <= gen_aximm_wstrb;
  gen_axi_mm_c_to_w.bready    <= gen_aximm_bready;
  gen_axi_mm_c_to_w.arvalid   <= gen_aximm_arvalid;
  gen_axi_mm_c_to_w.araddr    <= unsigned(gen_aximm_araddr);
  gen_axi_mm_c_to_w.arprot    <= gen_aximm_arprot;
  gen_axi_mm_c_to_w.rready    <= gen_aximm_rready;

  gen_aximm_awready          <= gen_axi_mm_w_to_c.awready;
  gen_aximm_wready           <= gen_axi_mm_w_to_c.wready;
  gen_aximm_bvalid           <= gen_axi_mm_w_to_c.bvalid;
  gen_aximm_bresp            <= gen_axi_mm_w_to_c.bresp;
  gen_aximm_arready          <= gen_axi_mm_w_to_c.arready;
  gen_aximm_rvalid           <= gen_axi_mm_w_to_c.rvalid;
  gen_aximm_rdata            <= gen_axi_mm_w_to_c.rdata;
  gen_aximm_rresp            <= gen_axi_mm_w_to_c.rresp;

  -- Client Interface (from input queues)
  -- Just attach the input queue to both clients for now
  client_req(0)         <= input_queue_req;
  client_stream_id(0)   <= std_logic_vector(input_queue_stream_id);
  client_bytes_avail(0) <= input_queue_bytes_avail;

  client_req(1)         <= input_queue_req;
  client_stream_id(1)   <= std_logic_vector(input_queue_stream_id+(2**(g_num_streams_log-1))); -- Use the upper half of the stream IDs for this client
  client_bytes_avail(1) <= input_queue_bytes_avail;


  uut : entity siriushdl.dbe_output_packetizer_1_0
    generic map(
      g_use_internal_client  => true,
      g_num_clients          => 2,
      g_num_streams_log      => g_num_streams_log
    )
    port map(

      -------------------------
      -- AXI Clock/Reset
      -------------------------
      i_axi_clk                 => axi_clk,
      i_axi_reset               => gen_aximm_reset, -- Use aximm_reset instead of axi_srst because the cocotb uses the reset it produces (still sync to axi_clk though)

      -------------------------
      -- AXI IF (AXI clock domain)
      -------------------------
      i_axi_c_to_w              => gen_axi_mm_c_to_w,
      o_axi_w_to_c              => gen_axi_mm_w_to_c,

      -------------------------
      -- Ethernet Clock/Reset
      -------------------------
      i_eth_clk                 => ing_clk_inputs(0),
      i_eth_rst                 => ing_srst_inputs(0),

      -------------------------
      -- Stream Queue Status Interface
      -------------------------
      i_client_req              => client_req,
      i_client_stream_id        => client_stream_id,
      i_client_bytes_avail      => client_bytes_avail,

      -------------------------
      -- Output (Eth clock domain)
      -------------------------
      i_dest_port_ready         => '1',
      o_gen_seg_bus_if          => gen_seg_bus_if,
      o_gen_pkt_meta_valid      => gen_pkt_meta_valid,
      o_gen_pkt_meta_stream_id  => gen_pkt_meta_stream_id
    );

  -----------------------------
  -- DBE Switch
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

  ---------------------------
  -- Ing Port 0 (Generator)
  ---------------------------
  ing_port_seg_bus_if(0)     <= gen_seg_bus_if;
  ing_port_seg_bus_abort(0)  <= x"0000";
  ing_port_meta_valid(0)     <= gen_pkt_meta_valid;
  ing_port_meta_stream_id(0) <= gen_pkt_meta_stream_id;

  ---------------------------
  -- Ing Port 1 (Analyzer 0 Loopback)
  ---------------------------
  ing_port_seg_bus_if(1)     <= egr_port_seg_bus_if(0);
  ing_port_seg_bus_abort(1)  <= x"0000";
  ing_port_meta_valid(1)     <= '0';
  ing_port_meta_stream_id(1) <= (others=>'0');

  switch : entity siriushdl.dbe_switch_1_0
    generic map(
      g_num_ports            => c_num_ports,
      g_dist_pipe_len        => 3,
      g_allow_ing            => c_switch_allow_ing,
      g_allow_hairpin        => c_switch_allow_hairpin,
      g_allow_egr            => c_switch_allow_egr,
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
