---------------------------------------------------------------------------------
-- NRAO ngVLA
---------------------------------------------------------------------------------
-- Segmented Bus BFM Test Bench using the Intel 400G Ethernet MAC Hard IP:
--
-- In this Test Bench there are 5 processes, 4 of which are managed by the sequencer
--  - Process 0: Sequencer
--  - Process 1: Configurer
--  - Process 2: Generator
--  - Process 3: Analyzer
--  - Process 4: Statis Monitor
--  - The indexing on the process_flags_record follows the indexing shown here (i.e. process_flags(1) --> configurer)
--
-- Segmented Bus BFM Test Bench:
--  - Test cases iterate over all combinations of:
--    - Frame Len Mode:
--      - Random
--      - Incrementing
--
--    - Tx Rate
--      - Full bus capacity (tx_rate_gbps<0.0)
--      - 1/2 bus capacity
--      - 1/4 bus capacity
--
--    - SOP Segment Mode:
--      - Optimal
--      - Random
--
--  Expectations:
--	  - Expect to receive correct number of pkts, bytes per packet, min/max packet size distribution
--
--    - Expect to receive traffic within +/- specified tolerate of the specified tx_rate
--      - Bus capacity (width * clk_rate_mhz) does not translate identically to how much traffic
--        is transmitted over the bus. The bus is segmneted so packets can only start on certain
--        sections of the bus. These wasted parts of the bus reduce the over transmission rate.
--
--      - Bus efficiency is packet size and segmenet size dependent so overall throughput is
--        estimated for the given tx_config. 
--
--      - The random SOP segment mode further reduces the efficiency of the bus. It is difficult
--        to estimate these efficiency reductions. For now, tx_rate is not validated when using
--        the random SOP Segment Mode.

---------------------------------------------------------------------------------
-- Copyright NRAO 11/18/2024
---------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.natural_array;
  use siriushdl.pkg_sirius_def.boolean_array;
  use siriushdl.pkg_sirius_def.real_array;
  use siriushdl.pkg_sirius_def.slv_array;


library work;
  use work.common_tb_package.all;
  use work.ethernet_package.all;
  use work.seg_bus_package.all;
  use work.data_path_package_common.all;
  use work.data_path_package.all;
  use work.random_package.rand_int;

entity tb_packet_buffer is
  generic (
    --tb_run_path     : string;
    seg_bus_width   : natural range 64 to 1024;
    num_segs        : natural range 1 to 16;
    async           : boolean
  );
end entity;

architecture tb of tb_packet_buffer is
  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type test_case is record
    wr_faster_than_rd : boolean;
    sop_seg_mode      : natural;
    tx_rate_gbps      : real;
    rx_rate_gbps      : real;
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

  function generate_test_cases(test_params_wr_faster_than_rd : boolean_array;
                               test_params_sop_seg_mode      : natural_array;
                               test_params_tx_rate_gbps      : real_array;
                               test_params_rx_rate_gbps      : real_array) return test_case_array is
    constant num_test_cases : natural := test_params_wr_faster_than_rd'length *
                                         test_params_sop_seg_mode'length *
                                         test_params_tx_rate_gbps'length *
                                         test_params_rx_rate_gbps'length;
    variable test_case_index : natural;
    variable test_cases : test_case_array(num_test_cases-1 downto 0);
  begin
    for wr_faster_than_read_index in test_params_wr_faster_than_rd'range loop
      for sop_seg_mode_index in test_params_sop_seg_mode'range loop
        for tx_rate_gbps_index in test_params_tx_rate_gbps'range loop
          for rx_rate_gbps_index in test_params_rx_rate_gbps'range loop
            test_cases(test_case_index).wr_faster_than_rd := test_params_wr_faster_than_rd(wr_faster_than_read_index);
            test_cases(test_case_index).sop_seg_mode := test_params_sop_seg_mode(sop_seg_mode_index);
            test_cases(test_case_index).tx_rate_gbps := test_params_tx_rate_gbps(tx_rate_gbps_index);
            test_cases(test_case_index).rx_rate_gbps := test_params_rx_rate_gbps(rx_rate_gbps_index);
            test_case_index := test_case_index + 1;
          end loop;
        end loop;
      end loop;
    end loop;
    return test_cases;
  end function;

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant tb_name : string := "tb_packet_buffer.vhd";

  constant seg_width_bits  : natural := seg_bus_width/num_segs;
  constant seg_width_bytes : natural := seg_width_bits/8;
  -- +1 to make sure there are enough bits to actually represent the number
  -- E.g. Representing 8 takes 4 bits but f_log2_ceil(8) = 3
  constant eop_empty_bits  : natural := f_log2_ceil((seg_width_bytes-1)+1);

  constant num_processes  : natural := 4;
  constant p_0_sequencer  : natural := 0;
  constant p_1_config     : natural := 1;
  constant p_2_gen        : natural := 2;
  constant p_3_ana        : natural := 3;

  constant num_clks : natural := 2;

  constant mac_pll_clk_mhz       : real := 415.078125;
  constant mac_pll_clk_period_ns : time := (1.0/(mac_pll_clk_mhz/1.0E3)) * 1.0 ns;

  constant eth_mac_tx_clk_mhz           : real := 390.625;
  constant eth_mac_tx_clk_mhz_period_ns : time := (1.0/(eth_mac_tx_clk_mhz/1.0E3)) * 1.0 ns;

  constant clk_config : clk_config_array(num_clks-1 downto 0) := (
    -- Ethernet MAC IP PLL Clock
    0 => (period_ns      => mac_pll_clk_period_ns, -- 415.078125 MHz
          duty_cycle_pct => 0.50),                 -- 50% duty cycle

    -- Ethernet MAC IP TX Clk
    1 => (period_ns      => eth_mac_tx_clk_mhz_period_ns, -- 390.625 MHz
          duty_cycle_pct => 0.50)                         -- 50% duty cycle
  );

  constant rst_config : rst_config_record := (
    active_lvl          => '1',
    pre_rst_duration_ns => 0.0 ns,
    rst_duration_ns     => 200.0 ns
  );

  constant test_config_null : test_config_record := (
    tx_config    => tx_config_null,
    frame_config => ethernet_frame_def_null,
    rx_config    => rx_config_null
  );

  -- Test with different packet size arrival patterns
  constant test_params_wr_faster_than_rd : boolean_array(1 downto 0) := (
    0 => true, -- Write faster than read
    1 => false -- Read faster than write
  );

  constant test_params_sop_seg_mode : natural_array(1 downto 0) := (
    0 => 1, -- Random debug for now
    1 => 1  -- Random
  );

  constant test_params_tx_rate_gbps : real_array(1 downto 0) := (
    0 => -1.0,                                                 -- Full bus capacity w/ optimal packing
    1 => (real(seg_bus_width) * eth_mac_tx_clk_mhz)/1.0E3/4.0  -- 1/4 bus capacity
  );

  constant test_params_rx_rate_gbps : real_array(1 downto 0) := (
    0 => -1.0,                                                 -- Full bus capacity w/ optimal packing
    1 => (real(seg_bus_width) * eth_mac_tx_clk_mhz)/1.0E3/4.0  -- 1/4 bus capacity
  );

  constant num_test_cases : natural := test_params_wr_faster_than_rd'length *
                                       test_params_sop_seg_mode'length *
                                       test_params_tx_rate_gbps'length *
                                       test_params_rx_rate_gbps'length;
  
  constant test_cases : test_case_array(num_test_cases-1 downto 0) := generate_test_cases(test_params_wr_faster_than_rd,
                                                                                          test_params_sop_seg_mode,
                                                                                          test_params_tx_rate_gbps,
                                                                                          test_params_rx_rate_gbps);

  constant num_tests : natural := test_cases'length;
  constant run_test : run_test_array(num_tests-1 downto 0) := (others=>true);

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

  -- Misc. signals
  signal process_flags : process_flags_array(num_processes-1 downto 0) := (others=>process_flags_z);
  signal test_flags    : test_flags_array(num_tests-1 downto 0) := (others=>test_flags_z);
  signal now_ns        : std_logic_vector(31 downto 0);
  
  -- Configurer
  signal test_config              : test_config_record := test_config_null;
  signal config_wr_faster_than_rd : std_logic;
  
  -- Generator
  signal tx_mac_seg_bus_tx_ready : std_logic;
  signal seg_bus_tx_if : seg_bus_if_record(
                           data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                           inframe(num_segs-1 downto 0),
                           eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                         );
  signal tx_stats      : tx_stats_record;
  
  -- Clocks/Resets
  signal faster_clk        : std_logic;
  signal faster_clk_arst   : std_logic;
  signal slower_clk        : std_logic;
  signal slower_clk_arst   : std_logic;
  signal wr_clk            : std_logic;
  signal wr_clk_arst       : std_logic;
  signal rd_clk            : std_logic;
  signal rd_clk_arst       : std_logic;

  -- Receiever
  signal seg_bus_rx_ready  : std_logic;
  signal seg_bus_rx_if     : seg_bus_if_record(
                               data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                               inframe(num_segs-1 downto 0),
                               eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                             );
  signal rx_frame_valid    : std_logic;
  signal rx_frame_raw      : ethernet_frame_raw;
  signal rx_stats          : rx_stats_record;
  
  -- UUT
  signal pb_rd_pkt_avail   : std_logic_vector(0 downto 0);
  signal pb_rd_pkt_blen    : slv_array(0 downto 0)(15 downto 0);
  signal pb_rd_req         : std_logic_vector(0 downto 0);
  signal pb_rd_byte_length : std_logic_vector(15 downto 0);
  signal pb_rd_sop_loc     : std_logic_vector(f_log2_ceil(num_segs)-1 downto 0);
  signal rd_seg_bus_if     : seg_bus_if_record_array(0 downto 0)(
                               data(num_segs-1 downto 0)(seg_width_bits-1 downto 0),
                               inframe(num_segs-1 downto 0),
                               eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                             );
  signal rd_sop            : slv_array(0 downto 0)(num_segs-1 downto 0);
  signal rd_eop            : slv_array(0 downto 0)(num_segs-1 downto 0);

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
  end generate;

  -----------------------------
  -- Assign clocks/resets for distributation
  -----------------------------
  faster_clk      <= clk_slv(0);
  faster_clk_arst <= clk_arst(0);

  slower_clk      <= clk_slv(1);
  slower_clk_arst <= clk_arst(1);

  g_async_uut : if(async) generate
  begin
    wr_clk      <= faster_clk      when config_wr_faster_than_rd ='1' else slower_clk;
    wr_clk_arst <= faster_clk_arst when config_wr_faster_than_rd ='1' else slower_clk_arst;
    rd_clk      <= slower_clk      when config_wr_faster_than_rd ='1' else faster_clk;
    rd_clk_arst <= slower_clk_arst when config_wr_faster_than_rd ='1' else faster_clk_arst;
  end generate;

  g_sync_uut : if(not async) generate
  begin
    wr_clk      <= faster_clk;
    wr_clk_arst <= faster_clk_arst;
    rd_clk      <= faster_clk;
    rd_clk_arst <= faster_clk_arst;
  end generate;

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

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Give user feedback by showing the test is in progress
        test_in_progress(test_select, test_flags);
      
        -- Setup config for the test first
        start_process(p_1_config, process_flags);
        wait_for_process_to_finish(p_1_config, process_flags);

        -- The configurer changes which clock is being assigned to which port
        -- Reset after the clock changes
        -- Reset
        async_reset(rst_config, arst);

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
      report_on_test(tb_name, test_select, test_flags);
    end loop;

    -- Summarize the results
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
    variable frame_len_min : natural;
    variable frame_len_max : natural;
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
        -- Random
        num_tx_pkts := 1000;
        -- Use a small range of packet sizes during random tests to increase coverage of packet scenarios
        frame_len_min := 129;
        frame_len_max := 512;

        if(test_cases(test_select).wr_faster_than_rd) then
          config_wr_faster_than_rd <= '1';
        else
          config_wr_faster_than_rd <= '0';
        end if;

        -- Configure the transmitter
        test_config_i.tx_config                   := tx_config_null; -- DEFAULT
        test_config_i.tx_config.seg_bus_width     := seg_bus_width;
        test_config_i.tx_config.num_segs          := num_segs;
        test_config_i.tx_config.tx_latency        := test_select+1; -- tx_latency is a positive so the range is 0 to ...
        test_config_i.tx_config.num_tx_pkts       := num_tx_pkts;	
        test_config_i.tx_config.tx_rate_gbps      := test_cases(test_select).tx_rate_gbps;
        test_config_i.tx_config.sop_seg_mode      := test_cases(test_select).sop_seg_mode;
        test_config_i.tx_config.frame_len_mode    := 1; -- Incrementing
        test_config_i.tx_config.frame_len_min     := frame_len_min;
        test_config_i.tx_config.frame_len_max     := frame_len_max;
        test_config_i.tx_config.seed1             := 1;
        test_config_i.tx_config.seed2             := 2;
        test_config_i.tx_config.payload_fill_mode := 1; -- 1 = incrementing

        -- Configure the receiver
        test_config_i.rx_config                            := rx_config_null; -- DEFAULT
        test_config_i.rx_config.seg_bus_width              := seg_bus_width;
        test_config_i.rx_config.num_segs                   := num_segs;
        test_config_i.rx_config.actual_seg_bus_clk_mhz     := mac_pll_clk_mhz;
        test_config_i.rx_config.target_avg_seg_bus_clk_mhz := eth_mac_tx_clk_mhz;
        test_config_i.rx_config.num_rx_pkts                := num_tx_pkts;	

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
    variable frame_wrapper     : ethernet_frame_wrapper := ethernet_frame_wrapper_null;
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_2_gen, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the generator when to start
        wait_for_process_start(p_2_gen, process_flags);

        -- Generator stimulus
        -- Grab the Ethernet frame from the config process and generate an Ethernet frame wrapper
        frame_wrapper := get_ethernet_frame(test_config.frame_config);

        seg_bus_if_null(seg_bus_tx_if);
        seg_bus_tx(test_config.tx_config,
                   frame_wrapper,
                   now_ns,
                   wr_clk,
                   tx_mac_seg_bus_tx_ready,
                   seg_bus_tx_if,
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
                   rd_clk,
                   seg_bus_rx_ready,
                   seg_bus_rx_if,
                   rx_frame_valid,
                   rx_frame_raw,
                   rx_stats);

        -- Wait for the final signal assignments on the rx_stats output to avoid a delta delay issue
        wait for 1 ns;

        -- seg_bus_rx won't finish until it's received all of the required packets
        -- At this point, tx_stats will be valid

        -- Expecting to receive as many packets as transmitted
        if(rx_stats.rx_pkts/=test_config.tx_config.num_tx_pkts) then
          assert (false) report "tb_packet_buffer.vhd: Analyzer received an unexpected number of packets." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive as many bytes as transmitted
        if(rx_stats.rx_bytes /= tx_stats.tx_bytes) then
          assert (false) report "tb_packet_buffer.vhd: Analyzer received an unexpected number of bytes." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive identical distribution of packets so min/max should match
        if(rx_stats.min_rx_frame /= tx_stats.min_tx_frame) then
          assert (false) report "tb_packet_buffer.vhd: Analyzer received an unexpected min frame size." severity error;
          process_error(p_3_ana, process_flags);
        end if;

        -- Expecting to receive identical distribution of packets so min/max should match
        if(rx_stats.max_rx_frame /= tx_stats.max_tx_frame) then
          assert (false) report "tb_packet_buffer.vhd: Analyzer received an unexpected max frame size." severity error;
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
  -- UUT
  -----------------------------
  tx_mac_seg_bus_tx_ready <= '1';

  uut : entity work.packet_buffer(rtl)
    generic map(
      arst0_srst1          => '0',
      rst_act_lvl          => rst_config.active_lvl,
      seg_bus_width        => seg_bus_width,
      num_segs             => num_segs,
      depth_bytes          => 16384,
      max_frame_size_bytes => 9600,
      min_frame_size_bytes => 128,
      async                => async
    )
    port map(
      ----------------------
      -- Write Interface
      ----------------------
      wr_clk                => wr_clk,
      wr_rst                => wr_clk_arst,

      -- Wr Segmented Bus
      wr_seg_bus_if         => seg_bus_tx_if,
      wr_pkt_abort          => (others=>'0'),

      -- Wr Status
      wr_drop               => open,
      wr_sop_err            => open,
      wr_eop_err            => open,
      wr_pkt_ram_overflow   => open,
      wr_meta_fifo_overflow  => open,

      ----------------------
      -- Read Interface
      ----------------------
      rd_clk                => rd_clk,
      rd_rst                => rd_clk_arst,

      -- Rd requests
      rd_pkt_avail          => pb_rd_pkt_avail(0),
      rd_pkt_blen           => pb_rd_pkt_blen(0),
                            
      rd_req                => pb_rd_req(0),
      rd_sop_loc            => pb_rd_sop_loc,
      rd_byte_length        => pb_rd_byte_length,
      rd_pacing             => seg_bus_rx_ready,
                            
      -- Rd Segmented Bus   
      rd_seg_bus_if         => rd_seg_bus_if(0),
      rd_sop                => rd_sop(0),
      rd_eop                => rd_eop(0),

      -- Rd Status
      rd_pkt_ram_underflow  => open,
      rd_meta_fifo_underflow => open
    );

  uut_rdr : entity work.egress_scheduler(rtl)
    generic map(
      arst0_srst1           => '0',
      rst_act_lvl           => rst_config.active_lvl,
      num_pbs               => 1,
      seg_bus_width         => seg_bus_width,
      num_segs              => num_segs,
      depth_bytes           => 16384,
      max_frame_size_bytes  => 9600,
      min_frame_size_bytes  => 128
    )
    port map(
      clk                       => rd_clk,
      rst                       => rd_clk_arst,
    
      ----------------------
      -- Config Interfaces
      ----------------------
      ram_sel                   => (others=>'0'),
      ram_op_req                => '0',
      ram_op_code               => (others=>'0'),
      ram_op_addr               => (others=>'0'),
      ram_op_wr_data            => (others=>'0'),
    
      ram_op_busy               => open,
      ram_op_err                => open,
      ram_op_rd_data            => open,
    
      ----------------------
      -- Read Interfaces
      ----------------------
      -- Pacing
      pacing                 => seg_bus_rx_ready,
      
      -- Packet Buffer Status
      pb_rd_pkt_avail           => pb_rd_pkt_avail,
      pb_rd_pkt_blen            => pb_rd_pkt_blen,
                                
      -- Rd Requests
      pb_rd_req                 => pb_rd_req,
      pb_rd_sop_loc             => pb_rd_sop_loc,
      pb_rd_byte_length         => pb_rd_byte_length,
                                
      -- Rd Segmented Bus
      rd_seg_bus_if             => rd_seg_bus_if,
      rd_sop                    => rd_sop,
      rd_eop                    => rd_eop,
    
      -- Status
      pb_sched_fifo_overflow     => open,
      pb_sched_fifo_underflow    => open,
      port_sched_fifo_overflow   => open,
      port_sched_fifo_underflow  => open,
      port_sched_err             => open,

      ----------------------
      -- Egress Interface
      ----------------------
      egress_seg_bus_if          => seg_bus_rx_if
    
    );


end architecture;