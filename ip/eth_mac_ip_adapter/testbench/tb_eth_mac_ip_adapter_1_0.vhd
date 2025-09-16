--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Segmented Bus BFM Test Bench using the Intel 400G Ethernet MAC Hard IP:
--
-- In this Test Bench there are 5 processes, 4 of which are managed by the sequencer
--  - Process 0: Sequencer
--  - Process 1: Configurer
--  - Process 2: Generator
--  - Process 3: Analyzer
--  - Process 4: Status Monitor
--  - The indexing on the process_flags_record follows the indexing shown here (i.e. process_flags(1) --> configurer)
--
--  - Test cases iterate over all combinations of:
--
--    - Frame Length Mode:
--      - Incrementing (64 - 9600)
--      - Random
--
--    - TX Errors
--      - None
--      - Random
--
--  Expectations:
--    - Correct accounting of all packets (RX = TX; RX Errors = TX Errors)
--    - Correct number of bytes per packet, min/max packet size distribution
--
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.natural_array;
  use siriushdl.common_tb_package.all;
  use siriushdl.random_tb_package.rand_int;
  use siriushdl.protocol_tb_package.all;
  use siriushdl.ethernet_tb_package.all;
  use siriushdl.seg_bus_package_common.all;
  use siriushdl.seg_bus_package.all;
  use siriushdl.seg_bus_tb_package.all;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_c_to_w;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_w_to_c;

entity tb_eth_mac_ip_adapter_1_0 is
  generic (
    seg_bus_width        : natural range 64 to 1024;
    num_segs             : natural range 1 to 16;
    use_external_ip      : boolean;
    g_tx_seg_bus_if_regs : boolean;
    g_rx_seg_bus_if_regs : boolean
  );
  port (
    --------------------
    -- Test Sequencing
    --------------------
    i_aximm_config_done         : in  std_logic;
    o_init_done                 : out std_logic;
    o_config_req                : out std_logic;
    o_test_case_done            : out std_logic;
    o_test_done                 : out std_logic;

    --------------------
    -- AXI-MM
    --------------------
    -- Adapter AXI-MM Interface
    adapter_aximm_reset                    : in  std_logic;
    adapter_aximm_awvalid                  : in  std_logic;
    adapter_aximm_awready                  : out std_logic;
    adapter_aximm_awaddr                   : in  std_logic_vector(31 downto 0);
    adapter_aximm_awprot                   : in  std_logic_vector(2 downto 0);
    adapter_aximm_wvalid                   : in  std_logic;
    adapter_aximm_wready                   : out std_logic;
    adapter_aximm_wdata                    : in  std_logic_vector(31 downto 0);
    adapter_aximm_wstrb                    : in  std_logic_vector(3 downto 0);
    adapter_aximm_bvalid                   : out std_logic;
    adapter_aximm_bready                   : in  std_logic;
    adapter_aximm_bresp                    : out std_logic_vector(1 downto 0);
    adapter_aximm_arvalid                  : in  std_logic;
    adapter_aximm_arready                  : out std_logic;
    adapter_aximm_araddr                   : in  std_logic_vector(31 downto 0);
    adapter_aximm_arprot                   : in  std_logic_vector(2 downto 0);
    adapter_aximm_rvalid                   : out std_logic;
    adapter_aximm_rready                   : in  std_logic;
    adapter_aximm_rdata                    : out std_logic_vector(31 downto 0);
    adapter_aximm_rresp                    : out std_logic_vector(1 downto 0);
    --------------------
    -- IP IF
    --------------------
    -- Clocks
    ext_ip_i_reconfig_clk                  : in  std_logic;

    -- Resets
    ext_ip_o_reconfig_reset                : out std_logic;
    ext_ip_o_arst_n                        : out std_logic;
    ext_ip_o_tx_arst_n                     : out std_logic;
    ext_ip_o_rx_arst_n                     : out std_logic;

    -- Status
    ext_ip_i_rst_ack_n                     : in  std_logic;
    ext_ip_i_tx_rst_ack_n                  : in  std_logic;
    ext_ip_i_rx_rst_ack_n                  : in  std_logic;
    ext_ip_i_sys_pll_locked                : in  std_logic;
    ext_ip_i_cdr_lock                      : in  std_logic;
    ext_ip_i_tx_pll_locked                 : in  std_logic;
    ext_ip_i_tx_lanes_stable               : in  std_logic;
    ext_ip_i_rx_pcs_ready                  : in  std_logic;
    ext_ip_i_rx_block_lock                 : in  std_logic;
    ext_ip_i_rx_am_lock                    : in  std_logic;
    ext_ip_i_rx_pcs_fully_aligned          : in  std_logic;
  
    -- TX Seg Bus (IP defined version)
    ext_ip_i_tx_clk                        : in std_logic;
    ext_ip_o_tx_mac_data                   : out std_logic_vector(seg_bus_width-1 downto 0);
    ext_ip_o_tx_mac_valid                  : out std_logic;
    ext_ip_o_tx_mac_inframe                : out std_logic_vector(num_segs-1 downto 0);
    ext_ip_o_tx_mac_eop_empty              : out std_logic_vector(num_segs*3-1 downto 0);
    ext_ip_i_tx_mac_ready                  : in  std_logic;
    ext_ip_o_tx_mac_error                  : out std_logic_vector(num_segs-1 downto 0);
    ext_ip_o_tx_mac_skip_crc               : out std_logic_vector(num_segs-1 downto 0);

    -- RX Seg Bus (IP defined version)
    ext_ip_i_rx_clk                        : in std_logic;
    ext_ip_i_rx_mac_data                   : in  std_logic_vector(seg_bus_width-1 downto 0);
    ext_ip_i_rx_mac_valid                  : in  std_logic;
    ext_ip_i_rx_mac_inframe                : in  std_logic_vector(num_segs-1 downto 0);
    ext_ip_i_rx_mac_eop_empty              : in  std_logic_vector(num_segs*3-1 downto 0);
    ext_ip_i_rx_mac_fcs_error              : in  std_logic_vector(num_segs-1 downto 0);
    ext_ip_i_rx_mac_error                  : in  std_logic_vector(num_segs*2-1 downto 0);
    ext_ip_i_rx_mac_status                 : in  std_logic_vector(num_segs*3-1 downto 0)
    
  );
end entity;

architecture tb of tb_eth_mac_ip_adapter_1_0 is
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type test_case is record
    frame_len_mode  : natural;
    err_inject_mode : natural;
  end record;

  type test_case_array is array (natural range <>) of test_case;

  type test_config_record is record
    tx_config    : tx_config_record;
    frame_config : ethernet_frame_def;
    rx_config    : rx_config_record;
  end record;

  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------

  function generate_test_cases(test_params_frame_len_mode  : natural_array;
                               test_params_err_inject_mode : natural_array) return test_case_array is
    constant num_test_cases : natural := test_params_frame_len_mode'length * test_params_err_inject_mode'length;
    variable test_case_index : natural;
    variable test_cases : test_case_array(num_test_cases-1 downto 0);
  begin
    for frame_len_mode_index in test_params_frame_len_mode'range loop
      for err_inject_mode_index in test_params_err_inject_mode'range loop
        test_cases(test_case_index).frame_len_mode  := test_params_frame_len_mode(frame_len_mode_index);
        test_cases(test_case_index).err_inject_mode := test_params_err_inject_mode(err_inject_mode_index);
        test_case_index := test_case_index + 1;
      end loop;
    end loop;
    return test_cases;
  end function;

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant tb_name : string := "tb_eth_mac_ip_shim.vhd";

  constant seg_width_bits  : natural := seg_bus_width/num_segs;
  constant seg_width_bytes : natural := seg_width_bits/8;
  -- +1 to make sure there are enough bits to actually represent the number
  -- E.g. Representing 8 takes 4 bits but f_log2_ceil(8) = 3
  constant eop_empty_bits  : natural := f_log2_ceil((seg_width_bytes-1)+1);

  -- Test with different packet size arrival patterns
  constant test_params_frame_len_mode : natural_array(1 downto 0) := (
    0 => 1, -- Incrementing packet size
    1 => 2  -- Random packet sizes
  );

  -- Test with different error modes to validate the IP shim can pass error signals
  constant test_params_err_inject_mode : natural_array(1 downto 0) := (
    0 => 0, -- No errors
    1 => 2  -- Explicit tx_errors (interpretted as either FCS errors or RX errors at random)
  );

  constant num_test_cases : natural := test_params_frame_len_mode'length * test_params_err_inject_mode'length;
  
  constant test_cases : test_case_array(num_test_cases-1 downto 0) := generate_test_cases(test_params_frame_len_mode, test_params_err_inject_mode);

  constant num_processes  : natural := 4;
  --constant p_0_sequencer  : natural := 0;
  constant p_1_config     : natural := 1;
  constant p_2_gen        : natural := 2;
  constant p_3_ana        : natural := 3;

  constant num_tests : natural := test_cases'length;
  constant run_test : run_test_array(num_tests-1 downto 0) := (others=>true);

  constant num_clks : natural := 2;

  constant mac_pll_clk_mhz       : real := 415.078125;
  constant mac_pll_clk_period_ns : time := (1.0/(mac_pll_clk_mhz/1.0E3)) * 1.0 ns;

  constant eth_mac_tx_clk_mhz : real := 390.625;

  constant clk_config : clk_config_array(num_clks-1 downto 0) := (
    -- Ethernet MAC IP PLL Clock
    0 => (period_ns      => mac_pll_clk_period_ns, -- 415.078125 MHz
          duty_cycle_pct => 0.50),                 -- 50% duty cycle

    -- Ethernet MAC IP Reconfiguration Clock
    1 => (period_ns      => 10.0 ns, -- 100.00 MHz
          duty_cycle_pct => 0.50)    -- 50% duty cycle

  );

  constant rst_config : rst_config_record := (
    active_lvl          => '1',
    pre_rst_duration_ns => 0.0 ns,
    rst_duration_ns     => 100.0 ns
  );

  constant test_config_null : test_config_record := (
    tx_config    => tx_config_null,
    frame_config => ethernet_frame_def_null,
    rx_config    => rx_config_null
  );


  --------------------------------------------
  --------------------------------------------
  -- Signals
  --------------------------------------------
  --------------------------------------------
  -- Generated clocks
  signal clk_slv       : std_logic_vector(num_clks-1 downto 0);

  -- Generated resets
  signal arst          : std_logic;
  signal clk_arst      : std_logic_vector(num_clks-1 downto 0) := (others=>rst_config.active_lvl);
  signal clk_srst      : std_logic_vector(num_clks-1 downto 0) := (others=>rst_config.active_lvl);

  -- Misc. signals
  signal process_flags : process_flags_array(num_processes-1 downto 0) := (others=>process_flags_z);
  signal test_flags    : test_flags_array(num_tests-1 downto 0) := (others=>test_flags_z);
  signal now_ns        : std_logic_vector(31 downto 0);
  
  -- Configurer
  signal test_config   : test_config_record := test_config_null;
  
  -- Generator
  signal seg_bus_tx_if : seg_bus_if_record(
                           data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                           inframe(num_segs-1 downto 0),
                           eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                         );
  signal tx_error      : std_logic_vector(num_segs-1 downto 0);
  signal tx_stats      : tx_stats_record;
  
  -- Clocks/Resets
  signal aximm_clk          : std_logic;
  signal aximm_clk_arst     : std_logic; -- @suppress "Signal aximm_clk_arst is never read"
  signal aximm_clk_srst     : std_logic; -- @suppress "Signal aximm_clk_srst is never read"
  signal eth_mac_pll_clk       : std_logic;
  signal eth_mac_pll_srst      : std_logic;
  signal tx_clk                : std_logic;
  signal tx_clk_srst           : std_logic;
  signal rx_clk                : std_logic;
  signal rx_clk_srst           : std_logic;

  -- Receiever
  signal seg_bus_rx_ready : std_logic; -- @suppress "Signal seg_bus_rx_ready is never read"
  signal seg_bus_rx_if    : seg_bus_if_record(
                              data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                              inframe(num_segs-1 downto 0),
                              eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                            );
  signal rx_error         : std_logic_vector(num_segs-1 downto 0);
  signal rx_stats         : rx_stats_record;
  
  -- Fake IP
  signal fake_ip_i_arst_n                  : std_logic;
  signal fake_ip_i_tx_arst_n               : std_logic;
  signal fake_ip_i_rx_arst_n               : std_logic;
  signal fake_ip_o_rst_ack_n               : std_logic;
  signal fake_ip_o_tx_rst_ack_n            : std_logic;
  signal fake_ip_o_rx_rst_ack_n            : std_logic;
  signal fake_ip_o_sys_pll_locked          : std_logic;
  signal fake_ip_o_cdr_lock                : std_logic;
  signal fake_ip_o_tx_pll_locked           : std_logic;
  signal fake_ip_o_tx_lanes_stable         : std_logic;
  signal fake_ip_o_rx_pcs_ready            : std_logic;
  signal fake_ip_o_rx_block_lock           : std_logic;
  signal fake_ip_o_rx_am_lock              : std_logic;
  signal fake_ip_o_rx_pcs_fully_aligned    : std_logic;
  signal fake_ip_i_tx_mac_data             : std_logic_vector(seg_bus_width-1 downto 0);
  signal fake_ip_i_tx_mac_valid            : std_logic;
  signal fake_ip_i_tx_mac_inframe          : std_logic_vector(num_segs-1 downto 0);
  signal fake_ip_i_tx_mac_eop_empty        : std_logic_vector(num_segs*3-1 downto 0);
  signal fake_ip_o_tx_mac_ready            : std_logic;
  signal fake_ip_i_tx_mac_error            : std_logic_vector(num_segs-1 downto 0);
  signal fake_ip_i_tx_mac_skip_crc         : std_logic_vector(num_segs-1 downto 0); -- @suppress "Signal fake_ip_i_tx_mac_skip_crc is never read"
  signal fake_ip_o_rx_mac_data             : std_logic_vector(seg_bus_width-1 downto 0);
  signal fake_ip_o_rx_mac_valid            : std_logic;
  signal fake_ip_o_rx_mac_inframe          : std_logic_vector(num_segs-1 downto 0);
  signal fake_ip_o_rx_mac_eop_empty        : std_logic_vector(num_segs*3-1 downto 0);
  signal fake_ip_o_rx_mac_fcs_error        : std_logic_vector(num_segs-1 downto 0);
  signal fake_ip_o_rx_mac_error            : std_logic_vector(num_segs*2-1 downto 0);
  signal fake_ip_o_rx_mac_status           : std_logic_vector(num_segs*3-1 downto 0);

  -- UUT
  signal adapter_axi_mm_c_to_w             : t_axi_mm_lite32_c_to_w;
  signal adapter_axi_mm_w_to_c             : t_axi_mm_lite32_w_to_c;

  signal tx_mac_seg_bus_tx_ready           : std_logic;
  signal tx_mac_seg_bus_if                 : tx_mac_seg_bus_if_record(
                                              seg_bus(
                                                data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                                                inframe(num_segs-1 downto 0),
                                                eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                              ),
                                              error(num_segs-1 downto 0),
                                              skip_crc(num_segs-1 downto 0)
                                             );  
  signal rx_mac_seg_bus_if                 : rx_mac_seg_bus_if_record(
                                              seg_bus(
                                                data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                                                inframe(num_segs-1 downto 0),
                                                eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                              ),
                                              fcs_error(num_segs-1 downto 0),
                                              error(num_segs-1 downto 0)(1 downto 0),
                                              status(num_segs-1 downto 0)(2 downto 0)
                                             );  
  signal ip_i_reconfig_clk                 : std_logic;
  signal ip_o_reconfig_reset               : std_logic;
  signal ip_o_arst_n                       : std_logic;
  signal ip_o_tx_arst_n                    : std_logic;
  signal ip_o_rx_arst_n                    : std_logic;
  signal ip_i_rst_ack_n                    : std_logic;
  signal ip_i_tx_rst_ack_n                 : std_logic;
  signal ip_i_rx_rst_ack_n                 : std_logic;
  signal ip_i_sys_pll_locked               : std_logic;
  signal ip_i_cdr_lock                     : std_logic;
  signal ip_i_tx_pll_locked                : std_logic;
  signal ip_i_tx_lanes_stable              : std_logic;
  signal ip_i_rx_pcs_ready                 : std_logic;
  signal ip_i_rx_block_lock                : std_logic;
  signal ip_i_rx_am_lock                   : std_logic;
  signal ip_i_rx_pcs_fully_aligned         : std_logic;
  signal ip_o_tx_mac_data                  : std_logic_vector(seg_bus_width-1 downto 0);
  signal ip_o_tx_mac_valid                 : std_logic;
  signal ip_o_tx_mac_inframe               : std_logic_vector(num_segs-1 downto 0);
  signal ip_o_tx_mac_eop_empty             : std_logic_vector(num_segs*3-1 downto 0);
  signal ip_i_tx_mac_ready                 : std_logic;
  signal ip_o_tx_mac_error                 : std_logic_vector(num_segs-1 downto 0);
  signal ip_o_tx_mac_skip_crc              : std_logic_vector(num_segs-1 downto 0);
  signal ip_i_rx_mac_data                  : std_logic_vector(seg_bus_width-1 downto 0);
  signal ip_i_rx_mac_valid                 : std_logic;
  signal ip_i_rx_mac_inframe               : std_logic_vector(num_segs-1 downto 0);
  signal ip_i_rx_mac_eop_empty             : std_logic_vector(num_segs*3-1 downto 0);
  signal ip_i_rx_mac_fcs_error             : std_logic_vector(num_segs-1 downto 0);
  signal ip_i_rx_mac_error                 : std_logic_vector(num_segs*2-1 downto 0);
  signal ip_i_rx_mac_status                : std_logic_vector(num_segs*3-1 downto 0);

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

  -----------------------------
  -- Assign clocks/resets for distributation
  -----------------------------
  eth_mac_pll_clk   <= clk_slv(0);
  eth_mac_pll_srst  <= clk_srst(0);

  aximm_clk      <= clk_slv(1);
  aximm_clk_arst <= clk_arst(1);
  aximm_clk_srst <= clk_srst(1);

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
    o_init_done  <= '0';
    o_config_req <= '0';
    o_test_case_done <= '0';
    o_test_done <= '0';
    
    -- Reset
    async_reset(rst_config, arst);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Give user feedback by showing the test is in progress
        test_in_progress(test_select, test_flags);

        o_init_done  <= '1'; -- Python waits on this to make sure the TB is in a stable state

        -- Wait for all signals to init first then give the Python code control to finish
        -- configuration of the register-space
        o_config_req <= '1'; -- Python waits on this before configuring regs

        -- Wait for Python to tell us the config is done
        wait until (aximm_clk'event and aximm_clk='1');
        while(i_aximm_config_done/='1') loop
          wait until (aximm_clk'event and aximm_clk='1');
        end loop;
      
        -- Clear these out now that the config for this iteration is done
        o_config_req <= '0';
        o_test_case_done <= '0';

        -- Setup config for the test first
        start_process(p_1_config, process_flags);
        wait_for_process_to_finish(p_1_config, process_flags);

        -- Start the test generator/analyzer
        start_selected_processes((p_2_gen, p_3_ana), process_flags);

        -- Wait for the test case to complete
        wait_for_process_to_finish(p_2_gen, process_flags);
        wait_for_process_to_finish(p_3_ana, process_flags);

        -- Check for errors
        check_test_results(test_select, process_flags, test_flags);

        -- Finish the test
        test_done(test_select, test_flags);
      else
        -- This test was skipped
        test_skipped(test_select, test_flags);
      end if;

      -- Final test reporting
      o_test_case_done <= '1'; -- Python waits to see this before proceeding
      report_on_test(tb_name, test_select, test_flags);
    end loop;

    -- Summarize the results
    o_test_done <= '1'; -- Python waits on this before finalizing test
    report_test_summary(tb_name, test_flags);

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- Config
  -----------------------------
  p_config : process
    variable test_config_i : test_config_record;
    variable num_tx_pkts   : natural;
    variable frame_len_min : natural; -- @suppress "Variable frame_len_min is never read"
    variable frame_len_max : natural; -- @suppress "Variable frame_len_max is never read"
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_1_config, process_flags);

    test_config_i := test_config_null;
    test_config <= test_config_i;
    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the configurer when to start
        wait_for_process_start(p_1_config, process_flags);

        -- Configurer stimulus
      
        -- Assign high-level parameters
        if(test_cases(test_select).frame_len_mode=1) then
          -- Incrementing
          -- Test all packet sizes
          num_tx_pkts := max_frame_bytes - min_frame_bytes;
          frame_len_min := min_frame_bytes;
          frame_len_max := max_frame_bytes;
        else
          -- Random
          num_tx_pkts := 1000;
          -- Use a small range of packet sizes during random tests to increase coverage of packet scenarios
          frame_len_min := 128;
          frame_len_max := 512;
        end if;

        -- Configure the transmitter
        test_config_i.tx_config                   := tx_config_null; -- DEFAULT
        test_config_i.tx_config.seg_bus_width     := seg_bus_width;
        test_config_i.tx_config.num_segs          := num_segs;
        test_config_i.tx_config.valid_mode        := 1; -- Intel Agilex 7 Eth MAC IP Mode
        test_config_i.tx_config.tx_latency        := test_select+1; -- tx_latency is a positive so the range is 0 to ...
        test_config_i.tx_config.num_tx_pkts       := num_tx_pkts;	
        test_config_i.tx_config.tx_rate_gbps      := -1.0; -- Negative indicates to transmit as quickly as the bus allows
        test_config_i.tx_config.frame_len_mode    := test_cases(test_select).frame_len_mode;
        test_config_i.tx_config.frame_len_min     := min_frame_bytes;
        test_config_i.tx_config.frame_len_max     := max_frame_bytes;
        test_config_i.tx_config.seed1             := 1;
        test_config_i.tx_config.seed2             := 2;
        test_config_i.tx_config.payload_fill_mode := 2; -- 2 = Random
        test_config_i.tx_config.add_fcs           := true;
        test_config_i.tx_config.err_inject_mode   := test_cases(test_select).err_inject_mode;
        test_config_i.tx_config.err_inject_cnt    := 100;

        -- Configure the receiver
        test_config_i.rx_config                                      := rx_config_null; -- DEFAULT
        test_config_i.rx_config.seg_bus_width                        := seg_bus_width;
        test_config_i.rx_config.num_segs                             := num_segs;
        test_config_i.tx_config.valid_mode                           := 1; -- Intel Agilex 7 Eth MAC IP Mode
        test_config_i.rx_config.bp_config.actual_seg_bus_clk_mhz     := mac_pll_clk_mhz;
        test_config_i.rx_config.bp_config.target_avg_seg_bus_clk_mhz := eth_mac_tx_clk_mhz;
        test_config_i.rx_config.num_rx_pkts                          := num_tx_pkts;	
        test_config_i.rx_config.check_fcs                            := true;

        -- Format a generic Ethernet frame to set expectations between TX and RX
        test_config_i.frame_config                                       := ethernet_frame_def_null; -- DEFAULT
        test_config_i.frame_config.ethernet_frame_header.mac_da          := x"010203040506";
        test_config_i.frame_config.ethernet_frame_header.mac_sa          := x"0708090A0B0C";
        test_config_i.frame_config.ethernet_frame_header.vlan1_tag_valid := '0';
        test_config_i.frame_config.ethernet_frame_header.vlan2_tag_valid := '0';
        test_config_i.frame_config.ethernet_frame_header.ether_type      := x"86DD"; -- IPv6 (but no header yet)

        test_config <= test_config_i;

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
  -- Packet Transmitter
  -----------------------------
  p_gen : process
    variable protocol_wrapper : protocol_wrapper_record := null_protocol_wrapper;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_2_gen, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the generator when to start
        wait_for_process_start(p_2_gen, process_flags);

        -- Generator stimulus
        -- Grab the Ethernet frame from the config process and generate an Ethernet frame wrapper
        protocol_wrapper := get_ethernet_protocol_wrapper(test_config.frame_config);

        seg_bus_if_null(seg_bus_tx_if);
        seg_bus_tx(test_config.tx_config,
                   protocol_wrapper,
                   now_ns,
                   tx_clk,
                   tx_mac_seg_bus_tx_ready,
                   seg_bus_tx_if,
                   tx_error,
                   tx_stats);
      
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
  -- Packet Receiver
  -----------------------------
  p_ana : process
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_3_ana, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the analyzer when to start
        wait_for_process_start(p_3_ana, process_flags);

        -- Analyzer stimulus
        -- seg_bus_package.vhd defines a maximum fragment size (64 bits)
        -- As the bus_width test parameter decreases in size, the size of a segment can't be smaller than the fragment
        -- Skip num_segs test parameters that would cause a bus_width to produce segments smaller than a fragment
        seg_bus_rx(test_config.rx_config,
                   now_ns,
                   rx_clk,
                   seg_bus_rx_ready, -- unused
                   seg_bus_rx_if,
                   rx_error,
                   rx_stats);

        -- Wait for the final signal assignments on the rx_stats output to avoid a delta delay issue
        wait for 1 ns;

        -- seg_bus_rx won't finish until it's received all of the required packets
        -- At this point, tx_stats will be valid

        -- Expecting to receive as many packets as transmitted
        if(rx_stats.rx_pkts/=test_config.tx_config.num_tx_pkts) then
          assert (false) report "tb_eth_mac_ip_shim.vhd: Analyzer received an unexpected number of packets." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive as many bytes as transmitted
        if(rx_stats.rx_bytes /= tx_stats.tx_bytes) then
          assert (false) report "tb_eth_mac_ip_shim.vhd: Analyzer received an unexpected number of bytes." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive identical distribution of packets so min/max should match
        if(rx_stats.min_rx_frame /= tx_stats.min_tx_frame) then
          assert (false) report "tb_eth_mac_ip_shim.vhd: Analyzer received an unexpected min frame size." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive identical distribution of packets so min/max should match
        if(rx_stats.max_rx_frame /= tx_stats.max_tx_frame) then
          assert (false) report "tb_eth_mac_ip_shim.vhd: Analyzer received an unexpected max frame size." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting no FCS errors
        if(rx_stats.fcs_errs /= 0) then
          assert (false) report "tb_eth_mac_ip_shim.vhd: Analyzer received an unexpected number of FCS errors." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive some number of errors based on the err_inject mode
        if(test_config.tx_config.err_inject_mode=0) then
          if(rx_stats.rx_errs /= 0) then
            assert (false) report "tb_eth_mac_ip_shim.vhd: Analyzer received an unexpected number of RX errors." severity error;
            process_error(p_3_ana, process_flags);
          end if;
        elsif(test_config.tx_config.err_inject_mode=2) then
          if(rx_stats.rx_errs /= test_config.tx_config.err_inject_cnt) then
            assert (false) report "tb_eth_mac_ip_shim.vhd: Analyzer received an unexpected number of RX errors." severity error;
            process_error(p_3_ana, process_flags);
          end if;
        else
          assert (false) report "tb_eth_mac_ip_shim.vhd: Unexpected err_inject_mode. Unable to evaluate results." severity warning;
          process_error(p_3_ana, process_flags);
        end if;

        -- Let the other processes know the analyzer has finished
        process_done(p_3_ana, process_flags);

        -- Now wait for all remaining components of the test to finish
        wait_for_test_to_complete(test_select, test_flags);

        -- Clear the process status and wrap up for this test
        init_process_status_flags(p_3_ana, process_flags);
      end if;
    end loop;

    -- Final wait to end process
    wait;
  end process;

  -----------------------------
  -- IP Model (if using)
  -----------------------------
  -- A really simple model of the 400G Ethernet MAC IP
  -- Doesn't necessarily represent reality but attempts to get close
  g_fake_ip : if(not use_external_ip) generate
  begin
    -- Clock assignments
    ip_i_reconfig_clk <= aximm_clk; -- Make an assignment again to keep delta delays sync'd

    tx_clk            <= eth_mac_pll_clk;
    tx_clk_srst       <= eth_mac_pll_srst;

    rx_clk            <= eth_mac_pll_clk;
    rx_clk_srst       <= eth_mac_pll_srst;

    p_fake_mac_ip_main_rst_seq : process
      procedure power_up is
      begin
        fake_ip_o_rst_ack_n               <= 'X';
        fake_ip_o_sys_pll_locked          <= 'X';
      end procedure;
      procedure reset is
      begin
        fake_ip_o_rst_ack_n               <= '1';
        fake_ip_o_sys_pll_locked          <= '0';
      end procedure;
    begin
      while (fake_ip_i_arst_n/='0') loop
        power_up;
        wait for 100 ns;
      end loop;

      reset;

      -- System PLL locks first
      wait for 1 us;
      fake_ip_o_sys_pll_locked          <= '1';

      while (fake_ip_i_arst_n='0') loop
        wait for 100 ns;
        -- Acknowledge resets
        fake_ip_o_rst_ack_n <= fake_ip_i_arst_n;
      end loop;

      -- Reset acknowledgements eventually go away
      wait for 100 ns;
      fake_ip_o_rst_ack_n <= fake_ip_i_arst_n;

      while(fake_ip_i_arst_n='1') loop
        wait for 100 ns;
      end loop;
    end process;

    p_fake_mac_ip_tx_rst_seq : process
      procedure power_up is
      begin
        fake_ip_o_tx_rst_ack_n            <= 'X';
        fake_ip_o_cdr_lock                <= 'X';
        fake_ip_o_tx_pll_locked           <= 'X';
        fake_ip_o_tx_lanes_stable         <= 'X';
      end procedure;
      procedure reset is
      begin
        fake_ip_o_tx_rst_ack_n            <= '1';
        fake_ip_o_cdr_lock                <= '0';
        fake_ip_o_tx_pll_locked           <= '0';
        fake_ip_o_tx_lanes_stable         <= '0';
      end procedure;
    begin
      while (fake_ip_i_tx_arst_n/='0') loop
        power_up;
        wait for 100 ns;
      end loop;

      reset;

      while (fake_ip_i_tx_arst_n='0') loop
        wait for 100 ns;
        -- Acknowledge resets
        fake_ip_o_tx_rst_ack_n <= fake_ip_i_tx_arst_n;
      end loop;

      -- Reset acknowledgements eventually go away
      wait for 100 ns;
      fake_ip_o_tx_rst_ack_n <= fake_ip_i_tx_arst_n;

      -- MAC IP status eventually locks one by one
      wait for 1 us;
      fake_ip_o_tx_pll_locked           <= '1';

      wait for 1 us;
      fake_ip_o_cdr_lock                <= '1';

      wait for 1 us;
      fake_ip_o_tx_lanes_stable         <= '1';

      -- Wait for another TX reset
      while(fake_ip_i_tx_arst_n='1') loop
        wait for 100 ns;
      end loop;
    end process;

    p_fake_mac_ip_rx_rst_seq : process
      procedure power_up is
      begin
        fake_ip_o_rx_rst_ack_n            <= 'X';
        fake_ip_o_rx_pcs_ready            <= 'X';
        fake_ip_o_rx_block_lock           <= 'X';
        fake_ip_o_rx_am_lock              <= 'X';
        fake_ip_o_rx_pcs_fully_aligned    <= 'X';
      end procedure;
      procedure reset is
      begin
        fake_ip_o_rx_rst_ack_n            <= '1';
        fake_ip_o_rx_pcs_ready            <= '0';
        fake_ip_o_rx_block_lock           <= '0';
        fake_ip_o_rx_am_lock              <= '0';
        fake_ip_o_rx_pcs_fully_aligned    <= '0';
      end procedure;
    begin
      while (fake_ip_i_rx_arst_n/='0') loop
        power_up;
        wait for 100 ns;
      end loop;

      reset;

      while (fake_ip_i_rx_arst_n='0') loop
        wait for 100 ns;
        -- Acknowledge resets
        fake_ip_o_rx_rst_ack_n <= fake_ip_i_rx_arst_n;
      end loop;

      -- Reset acknowledgements eventually go away
      wait for 100 ns;
      fake_ip_o_rx_rst_ack_n <= fake_ip_i_rx_arst_n;

      -- MAC IP status eventually locks one by one
      wait for 1 us;
      fake_ip_o_rx_block_lock           <= '1';

      wait for 1 us;
      fake_ip_o_rx_am_lock              <= '1';

      wait for 1 us;
      fake_ip_o_rx_pcs_fully_aligned    <= '1';

      wait for 1 us;
      fake_ip_o_rx_pcs_ready            <= '1';

      -- Wait for another RX reset
      while(fake_ip_i_rx_arst_n='1') loop
        wait for 100 ns;
      end loop;
    end process;

    p_fake_mac_ip_tx : process(tx_clk)
      variable credit   : real := 0.0;
      variable seed1    : integer := 1;
      variable seed2    : integer := 2;
      variable rand_err : natural;
    begin
      if(tx_clk'event and tx_clk='1') then
        -- Generate TX Ready
        credit := credit + test_config.rx_config.bp_config.target_avg_seg_bus_clk_mhz;
        if(credit > test_config.rx_config.bp_config.target_avg_seg_bus_clk_mhz) then
          fake_ip_o_tx_mac_ready <= '1';
          credit := credit - test_config.rx_config.bp_config.actual_seg_bus_clk_mhz;
        else
          fake_ip_o_tx_mac_ready <= '0';
        end if;

        -- Loopback
        fake_ip_o_rx_mac_data      <=  fake_ip_i_tx_mac_data;
        fake_ip_o_rx_mac_valid     <=  fake_ip_i_tx_mac_valid;
        fake_ip_o_rx_mac_inframe   <=  fake_ip_i_tx_mac_inframe;
        fake_ip_o_rx_mac_eop_empty <=  fake_ip_i_tx_mac_eop_empty;
        for seg in 0 to num_segs-1 loop
          if(fake_ip_i_tx_mac_error(seg)='1') then
            -- Randomly select if this should be an RX error or an FCS error (to improve test coverage)
            rand_int(0,1, seed1, seed2, rand_err);
            if(rand_err=0) then
              -- RX Error (which has 2 bits per segment)
              -- Produce a random error (i.e. "01" "10" or "11")
              rand_int(1,3, seed1, seed2, rand_err);
              fake_ip_o_rx_mac_fcs_error(seg) <= '0';
              fake_ip_o_rx_mac_error((seg+1)*2-1 downto seg*2) <=  std_logic_vector(to_unsigned(rand_err,2));
            else
              -- FCS Error (1 bit per segment
              fake_ip_o_rx_mac_fcs_error(seg) <= '1';
              fake_ip_o_rx_mac_error((seg+1)*2-1 downto seg*2) <=  std_logic_vector(to_unsigned(0,2));
            end if;
          else
            fake_ip_o_rx_mac_fcs_error(seg) <= '0';
            fake_ip_o_rx_mac_error((seg+1)*2-1 downto seg*2) <=  std_logic_vector(to_unsigned(0,2));
          end if;
        end loop;
        fake_ip_o_rx_mac_status    <=  (others=>'0');
      end if;
    end process;

    -- Assign all of the appropriate fake_ip_* signals to the appropriate UUT signals
    ip_i_rst_ack_n                     <= fake_ip_o_rst_ack_n;
    ip_i_tx_rst_ack_n                  <= fake_ip_o_tx_rst_ack_n;
    ip_i_rx_rst_ack_n                  <= fake_ip_o_rx_rst_ack_n;
    ip_i_sys_pll_locked                <= fake_ip_o_sys_pll_locked;
    ip_i_cdr_lock                      <= fake_ip_o_cdr_lock;
    ip_i_tx_pll_locked                 <= fake_ip_o_tx_pll_locked;
    ip_i_tx_lanes_stable               <= fake_ip_o_tx_lanes_stable;
    ip_i_rx_pcs_ready                  <= fake_ip_o_rx_pcs_ready;
    ip_i_rx_block_lock                 <= fake_ip_o_rx_block_lock;
    ip_i_rx_am_lock                    <= fake_ip_o_rx_am_lock;
    ip_i_rx_pcs_fully_aligned          <= fake_ip_o_rx_pcs_fully_aligned;
    ip_i_tx_mac_ready                  <= fake_ip_o_tx_mac_ready;
    ip_i_rx_mac_data                   <= fake_ip_o_rx_mac_data;
    ip_i_rx_mac_valid                  <= fake_ip_o_rx_mac_valid;
    ip_i_rx_mac_inframe                <= fake_ip_o_rx_mac_inframe;
    ip_i_rx_mac_eop_empty              <= fake_ip_o_rx_mac_eop_empty;
    ip_i_rx_mac_fcs_error              <= fake_ip_o_rx_mac_fcs_error;
    ip_i_rx_mac_error                  <= fake_ip_o_rx_mac_error;
    ip_i_rx_mac_status                 <= fake_ip_o_rx_mac_status;
    
    -- Assign all of the appropriate UUT signals to the appropriate fake_ip_* signals
    fake_ip_i_arst_n                   <= ip_o_arst_n;
    fake_ip_i_tx_arst_n                <= ip_o_tx_arst_n;
    fake_ip_i_rx_arst_n                <= ip_o_rx_arst_n;
    fake_ip_i_tx_mac_data              <= ip_o_tx_mac_data;
    fake_ip_i_tx_mac_valid             <= ip_o_tx_mac_valid;
    fake_ip_i_tx_mac_inframe           <= ip_o_tx_mac_inframe;
    fake_ip_i_tx_mac_eop_empty         <= ip_o_tx_mac_eop_empty;
    fake_ip_i_tx_mac_error             <= ip_o_tx_mac_error;
    fake_ip_i_tx_mac_skip_crc          <= ip_o_tx_mac_skip_crc;
  end generate;

  -----------------------------
  -- Externa IP (if using)
  -----------------------------
  g_ext_ip : if(use_external_ip) generate
  begin
    -- Clock assignments
    ip_i_reconfig_clk      <= ext_ip_i_reconfig_clk; -- Make an assignment again to keep delta delays sync'd
    tx_clk                 <= ext_ip_i_tx_clk;
    rx_clk                 <= ext_ip_i_rx_clk;
    
    -- Resets
    ext_ip_o_reconfig_reset                 <= ip_o_reconfig_reset;
    ext_ip_o_arst_n                         <= ip_o_arst_n;
    ext_ip_o_tx_arst_n                      <= ip_o_tx_arst_n;
    ext_ip_o_rx_arst_n                      <= ip_o_rx_arst_n;

    -- Status
    ip_i_rst_ack_n                          <= ext_ip_i_rst_ack_n;
    ip_i_tx_rst_ack_n                       <= ext_ip_i_tx_rst_ack_n;
    ip_i_rx_rst_ack_n                       <= ext_ip_i_rx_rst_ack_n;
    ip_i_sys_pll_locked                     <= ext_ip_i_sys_pll_locked;
    ip_i_cdr_lock                           <= ext_ip_i_cdr_lock;
    ip_i_tx_pll_locked                      <= ext_ip_i_tx_pll_locked;
    ip_i_tx_lanes_stable                    <= ext_ip_i_tx_lanes_stable;
    ip_i_rx_pcs_ready                       <= ext_ip_i_rx_pcs_ready;
    ip_i_rx_block_lock                      <= ext_ip_i_rx_block_lock;
    ip_i_rx_am_lock                         <= ext_ip_i_rx_am_lock;
    ip_i_rx_pcs_fully_aligned               <= ext_ip_i_rx_pcs_fully_aligned;

    -- TX Seg Bus (IP defined version)
    ext_ip_o_tx_mac_data                    <= ip_o_tx_mac_data;
    ext_ip_o_tx_mac_valid                   <= ip_o_tx_mac_valid;
    ext_ip_o_tx_mac_inframe                 <= ip_o_tx_mac_inframe;
    ext_ip_o_tx_mac_eop_empty               <= ip_o_tx_mac_eop_empty;
    ip_i_tx_mac_ready                       <= ext_ip_i_tx_mac_ready;
    ext_ip_o_tx_mac_error                   <= ip_o_tx_mac_error;
    ext_ip_o_tx_mac_skip_crc                <= ip_o_tx_mac_skip_crc;

    -- RX Seg Bus (IP defined version)
    ip_i_rx_mac_data                        <= ext_ip_i_rx_mac_data;
    ip_i_rx_mac_valid                       <= ext_ip_i_rx_mac_valid;
    ip_i_rx_mac_inframe                     <= ext_ip_i_rx_mac_inframe;
    ip_i_rx_mac_eop_empty                   <= ext_ip_i_rx_mac_eop_empty;
    ip_i_rx_mac_fcs_error                   <= ext_ip_i_rx_mac_fcs_error;
    ip_i_rx_mac_error                       <= ext_ip_i_rx_mac_error;
    ip_i_rx_mac_status                      <= ext_ip_i_rx_mac_status;

  end generate;

  -----------------------------
  -- UUT
  -----------------------------
  -- AXI connections
  adapter_axi_mm_c_to_w.awvalid   <= adapter_aximm_awvalid;
  adapter_axi_mm_c_to_w.awaddr    <= unsigned(adapter_aximm_awaddr);
  adapter_axi_mm_c_to_w.awprot    <= adapter_aximm_awprot;
  adapter_axi_mm_c_to_w.wvalid    <= adapter_aximm_wvalid;
  adapter_axi_mm_c_to_w.wdata     <= adapter_aximm_wdata;
  adapter_axi_mm_c_to_w.wstrb     <= adapter_aximm_wstrb;
  adapter_axi_mm_c_to_w.bready    <= adapter_aximm_bready;
  adapter_axi_mm_c_to_w.arvalid   <= adapter_aximm_arvalid;
  adapter_axi_mm_c_to_w.araddr    <= unsigned(adapter_aximm_araddr);
  adapter_axi_mm_c_to_w.arprot    <= adapter_aximm_arprot;
  adapter_axi_mm_c_to_w.rready    <= adapter_aximm_rready;

  adapter_aximm_awready          <= adapter_axi_mm_w_to_c.awready;
  adapter_aximm_wready           <= adapter_axi_mm_w_to_c.wready;
  adapter_aximm_bvalid           <= adapter_axi_mm_w_to_c.bvalid;
  adapter_aximm_bresp            <= adapter_axi_mm_w_to_c.bresp;
  adapter_aximm_arready          <= adapter_axi_mm_w_to_c.arready;
  adapter_aximm_rvalid           <= adapter_axi_mm_w_to_c.rvalid;
  adapter_aximm_rdata            <= adapter_axi_mm_w_to_c.rdata;
  adapter_aximm_rresp            <= adapter_axi_mm_w_to_c.rresp;

  -- Seg Bus
  tx_mac_seg_bus_if.seg_bus  <= seg_bus_tx_if;
  tx_mac_seg_bus_if.error    <= tx_error;
  tx_mac_seg_bus_if.skip_crc <= (others=>'0');

  seg_bus_rx_if              <= rx_mac_seg_bus_if.seg_bus;
  g_rx_error : for seg in num_segs-1 downto 0 generate
  begin
    rx_error(seg) <= or(rx_mac_seg_bus_if.error(seg)) or rx_mac_seg_bus_if.fcs_error(seg);
  end generate;

  uut : entity siriushdl.eth_mac_ip_adapter_1_0(rtl)
    generic map (
      arst0_srst1          => '0',
      rst_act_lvl          => rst_config.active_lvl,
      seg_bus_width        => seg_bus_width,
      num_segs             => num_segs,
      g_tx_seg_bus_if_regs => g_tx_seg_bus_if_regs,
      g_rx_seg_bus_if_regs => g_rx_seg_bus_if_regs
    )
    port map (
      --------------------
      -- AXI
      --------------------
      i_aximm_clk                     => ip_i_reconfig_clk,
      i_aximm_reset                   => adapter_aximm_reset,
      i_aximm_c_to_w                  => adapter_axi_mm_c_to_w,
      o_aximm_w_to_c                  => adapter_axi_mm_w_to_c,

      o_xcvr_regs_select              => open,
      o_xcvr_regs_addr_ext            => open,

      --------------------
      -- Sys IF
      --------------------
      -- TX Seg Bus (sys defined version) synchronous to MAC provided tx_clk
      o_tx_arst_n_sync                => open,
      o_tx_mac_ready                  => tx_mac_seg_bus_tx_ready,
      i_tx_mac_seg_bus_if             => tx_mac_seg_bus_if,

      -- RX Seg Bus (sys defined version) synchronous to MAC provided rx_clk
      o_rx_arst_n_sync                => open,
      o_rx_mac_seg_bus_if             => rx_mac_seg_bus_if,

      --------------------
      -- IP Clocks/Resets
      --------------------
      -- From Ethernet MAC IP
      i_tx_clk                        => tx_clk,
      i_tx_clk_arst                   => not(rst_config.active_lvl),
      i_tx_clk_srst                   => tx_clk_srst,

      i_rx_clk                        => rx_clk,
      i_rx_clk_arst                   => not(rst_config.active_lvl),
      i_rx_clk_srst                   => rx_clk_srst,

      -- Resets (generated internally)
      o_reconfig_reset                => ip_o_reconfig_reset,
      o_arst_n                        => ip_o_arst_n,
      o_tx_arst_n                     => ip_o_tx_arst_n,
      o_rx_arst_n                     => ip_o_rx_arst_n,

      --------------------
      -- IP IF
      --------------------
      -- Status
      i_rst_ack_n                     => ip_i_rst_ack_n,
      i_tx_rst_ack_n                  => ip_i_tx_rst_ack_n,
      i_rx_rst_ack_n                  => ip_i_rx_rst_ack_n,
      i_sys_pll_locked                => ip_i_sys_pll_locked,
      i_cdr_lock                      => ip_i_cdr_lock,
      i_tx_pll_locked                 => ip_i_tx_pll_locked,
      i_tx_lanes_stable               => ip_i_tx_lanes_stable,
      i_rx_pcs_ready                  => ip_i_rx_pcs_ready,
      i_rx_block_lock                 => ip_i_rx_block_lock,
      i_rx_am_lock                    => ip_i_rx_am_lock,
      i_rx_pcs_fully_aligned          => ip_i_rx_pcs_fully_aligned,
  
      -- TX Seg Bus (IP defined version) synchronous to MAC provided tx_clk
      o_tx_mac_data                   => ip_o_tx_mac_data,
      o_tx_mac_valid                  => ip_o_tx_mac_valid,
      o_tx_mac_inframe                => ip_o_tx_mac_inframe,
      o_tx_mac_eop_empty              => ip_o_tx_mac_eop_empty,
      i_tx_mac_ready                  => ip_i_tx_mac_ready,
      o_tx_mac_error                  => ip_o_tx_mac_error,
      o_tx_mac_skip_crc               => ip_o_tx_mac_skip_crc,

      -- RX Seg Bus (IP defined version) synchronous to MAC provided rx_clk
      i_rx_mac_data                   => ip_i_rx_mac_data,
      i_rx_mac_valid                  => ip_i_rx_mac_valid,
      i_rx_mac_inframe                => ip_i_rx_mac_inframe,
      i_rx_mac_eop_empty              => ip_i_rx_mac_eop_empty,
      i_rx_mac_fcs_error              => ip_i_rx_mac_fcs_error,
      i_rx_mac_error                  => ip_i_rx_mac_error,
      i_rx_mac_status                 => ip_i_rx_mac_status
    );

end architecture;