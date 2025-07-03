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
-- In this example template there are 4 processes, 3 of which are managed by the sequencer
--  - Process 0: Sequencer
--  - Process 1: Configurer
--  - Process 2: Generator
--  - Process 3: Analyzer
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
  use siriushdl.seg_bus_package_common.all;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.pkg_sirius_def.unsigned_array;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_c_to_w;
  use siriushdl.pkg_sirius_axi_def.t_axi_mm_lite32_w_to_c;

entity dbe_output_packetizer_cocotb_1_0 is
  generic(
    g_data_gen_bytes  : natural;
    g_num_streams_log : natural
    --runner_cfg        : string -- Required by VUnit
  );
  port(
    -- Test Sequencing
    i_aximm_config_done  : in  std_logic;
    o_init_done          : out std_logic;
    o_test_done          : out std_logic;

    -- AXI MM Interface
    aximm_reset          : in  std_logic;
    aximm_awvalid        : in  std_logic;
    aximm_awready        : out std_logic;
    aximm_awaddr         : in  std_logic_vector(31 downto 0);
    aximm_awprot         : in  std_logic_vector(2 downto 0);
    aximm_wvalid         : in  std_logic;
    aximm_wready         : out std_logic;
    aximm_wdata          : in  std_logic_vector(31 downto 0);
    aximm_wstrb          : in  std_logic_vector(3 downto 0);
    aximm_bvalid         : out std_logic;
    aximm_bready         : in  std_logic;
    aximm_bresp          : out std_logic_vector(1 downto 0);
    aximm_arvalid        : in  std_logic;
    aximm_arready        : out std_logic;
    aximm_araddr         : in  std_logic_vector(31 downto 0);
    aximm_arprot         : in  std_logic_vector(2 downto 0);
    aximm_rvalid         : out std_logic;
    aximm_rready         : in  std_logic;
    aximm_rdata          : out std_logic_vector(31 downto 0);
    aximm_rresp          : out std_logic_vector(1 downto 0)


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
  constant tb_name : string := "dbe_output_packetizer_cocotb_1_0.vhd";

  constant num_processes : natural := 4;
  --constant p_0_sequencer : natural := 0;
  constant p_1_config    : natural := 1;
  constant p_2_gen       : natural := 2;
  constant p_3_ana       : natural := 3;

  constant num_tests     : natural := 1;

  constant run_test : run_test_array(num_tests-1 downto 0) := (
    0 => true
  );

  constant num_clks : natural := 2;
  constant clk_config : clk_config_array(num_clks-1 downto 0) := (
    0 => (period_ns      => 10.0 ns, -- 100 MHz
          duty_cycle_pct => 0.50),   -- 50% duty cycle
    1 => (period_ns      => 2.56 ns, -- 390.625 MHz
          duty_cycle_pct => 0.50)    -- 50% duty cycle
  );

  constant rst_config : rst_config_record := (
    active_lvl          => '1',
    pre_rst_duration_ns => 10.0 ns,
    rst_duration_ns     => 100.0 ns
  );

  constant c_data_bytes_per_chunk : natural := 1008;
  constant c_chunk_words          : natural := 16;

  --------------------------------------------
  --------------------------------------------
  -- Signals
  --------------------------------------------
  --------------------------------------------
  signal clk_slv          : std_logic_vector(num_clks-1 downto 0);
  signal arst             : std_logic := rst_config.active_lvl;
  signal clk_arst         : std_logic_vector(num_clks-1 downto 0) := (others=>rst_config.active_lvl); -- @suppress "Signal clk_arst is never read"
  signal clk_srst         : std_logic_vector(num_clks-1 downto 0) := (others=>rst_config.active_lvl); -- @suppress "Signal clk_srst is never read"
  signal process_flags    : process_flags_array(num_processes-1 downto 0) := (others=>process_flags_z);
  signal test_flags       : test_flags_array(num_tests-1 downto 0) := (others=>test_flags_z);

  signal axi_clk          : std_logic; 
  signal axi_srst         : std_logic; 

  signal eth_clk          : std_logic; 
  signal eth_srst         : std_logic; 
  
  -- Generator
  signal input_queue_req         : std_logic;
  signal input_queue_stream_id   : unsigned(g_num_streams_log-1 downto 0);
  signal input_queue_bytes_avail : unsigned(15 downto 0);

  signal client_req              : std_logic_vector(1 downto 0);
  signal client_stream_id        : slv_array(1 downto 0)(g_num_streams_log-1 downto 0);
  signal client_bytes_avail      : unsigned_array(1 downto 0)(15 downto 0);

  -- UUT
  -- AXI connections
  signal axi_mm_c_to_w           : t_axi_mm_lite32_c_to_w;
  signal axi_mm_w_to_c           : t_axi_mm_lite32_w_to_c;
  signal gen_seg_bus_if          : seg_bus_if_record(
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

  eth_clk  <= clk_slv(1);
  eth_srst <= clk_srst(1);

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
    o_test_done <= '1';
    wait;
  end process;

  -----------------------------
  -- Config
  -----------------------------
  p_config : process
  begin
    -- Start setup and control sequence here
    init_process_status_flags(p_1_config, process_flags);

    for test_select in 0 to num_tests-1 loop
      if(run_test(test_select)) then
        -- Let the sequencer tell the configurer when to start
        wait_for_process_start(p_1_config, process_flags);

        -- Configurer stimulus
        
        -- Wait for Python to finish writing to config registers
        while i_aximm_config_done/='1' loop
          wait for 100 ns;
        end loop;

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

        -- Generator stimulus
        v_bytes := 0;
        v_stream_id := 0;
        while v_bytes < g_data_gen_bytes loop
          v_chunk_cnt := 0;
          while v_chunk_cnt < c_chunk_words-1 loop 
            wait until eth_clk'event and eth_clk='1';
            v_chunk_cnt := v_chunk_cnt + 1;
          end loop;
          input_queue_req   <= '1';

          wait until eth_clk'event and eth_clk='1';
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
  -- Analyzer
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
    
  -- AXI connections
  axi_mm_c_to_w.awvalid   <= aximm_awvalid;
  axi_mm_c_to_w.awaddr    <= unsigned(aximm_awaddr);
  axi_mm_c_to_w.awprot    <= aximm_awprot;
  axi_mm_c_to_w.wvalid    <= aximm_wvalid;
  axi_mm_c_to_w.wdata     <= aximm_wdata;
  axi_mm_c_to_w.wstrb     <= aximm_wstrb;
  axi_mm_c_to_w.bready    <= aximm_bready;
  axi_mm_c_to_w.arvalid   <= aximm_arvalid;
  axi_mm_c_to_w.araddr    <= unsigned(aximm_araddr);
  axi_mm_c_to_w.arprot    <= aximm_arprot;
  axi_mm_c_to_w.rready    <= aximm_rready;

  aximm_awready          <= axi_mm_w_to_c.awready;
  aximm_wready           <= axi_mm_w_to_c.wready;
  aximm_bvalid           <= axi_mm_w_to_c.bvalid;
  aximm_bresp            <= axi_mm_w_to_c.bresp;
  aximm_arready          <= axi_mm_w_to_c.arready;
  aximm_rvalid           <= axi_mm_w_to_c.rvalid;
  aximm_rdata            <= axi_mm_w_to_c.rdata;
  aximm_rresp            <= axi_mm_w_to_c.rresp;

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
      g_num_clients          => 2,
      g_num_clients_log      => 1,
      g_num_streams_log      => g_num_streams_log
    )
    port map(

      -------------------------
      -- AXI Clock/Reset
      -------------------------
      i_axi_clk              => axi_clk,
      i_axi_reset            => aximm_reset, -- Use aximm_reset instead of axi_srst because the cocotb uses the reset it produces (still sync to axi_clk though)

      -------------------------
      -- AXI IF (AXI clock domain)
      -------------------------
      i_axi_c_to_w           => axi_mm_c_to_w,
      o_axi_w_to_c           => axi_mm_w_to_c,

      -------------------------
      -- Ethernet Clock/Reset
      -------------------------
      i_eth_clk              => eth_clk,
      i_eth_rst              => eth_srst,

      -------------------------
      -- Stream Queue Status Interface
      -------------------------
      i_client_req           => client_req,
      i_client_stream_id     => client_stream_id,
      i_client_bytes_avail   => client_bytes_avail,

      -------------------------
      -- AXI IF (AXI clock domain)
      -------------------------
      i_dest_port_ready      => '1',
      o_gen_seg_bus_if       => gen_seg_bus_if
    );

end architecture;