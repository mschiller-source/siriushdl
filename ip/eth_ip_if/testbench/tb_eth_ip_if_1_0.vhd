--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--
--------------------------------------------------------------------------------
--
-- Unit name:  tb_eth_ip_if_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-18
-- Description: VUnit testbench for eth_ip_if_1_0.
--   eth_ip_if_1_0 sits between the system and two Intel F-Tile 400G Ethernet MAC
--   hard IPs and their eight transceivers. The hard IPs themselves are not part
--   of it (they are instantiated elsewhere), so everything in the block can be
--   simulated here with models on the IP side of its ports:
--     * the AXI4-Lite register map: IP resets, IP status, control registers
--     * the Avalon-MM bridges to the register maps of the two MACs
--     * the Avalon-MM bridge to the transceiver selected in XCVR_REGS_CTRL
--     * the translation between the system and the IP segmented bus formats
--   AXI4-Lite stimulus is the VUnit axi_lite_master. The Avalon workers are VUnit
--   avalon_slave models with wait requests and a random read latency; a monitor
--   next to each of them records what the bridge puts on the bus.
--------------------------------------------------------------------------------
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA.
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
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
use siriushdl.pkg_sirius_avl_def.all;
use siriushdl.seg_bus_package_common.all;
use siriushdl.seg_bus_package.all;
use siriushdl.dbe_proto_top_eth_cheby_1_0_consts_pkg.all;
use siriushdl.eth_mac_ip_adapter_cheby_1_0_consts_pkg.all;
use siriushdl.aximm_reset_cheby_1_0_consts_pkg.all;

library osvvm;
use osvvm.RandomPkg.all;

entity tb_eth_ip_if_1_0 is
  generic (runner_cfg : string);
end entity tb_eth_ip_if_1_0;

architecture tb_eth_ip_if_1_0_arch of tb_eth_ip_if_1_0 is
-- Avalon workers: 0 to 7 are the transceivers, 8 and 9 the register maps of MAC 0 and MAC 1
constant c_num_workers  : integer := 10;
constant c_mac_worker   : integer := 8;
constant c_window_bytes : integer := 65536; -- every Avalon window of the register map is 64 KiB

-- Base address of the registers of the IP adapter of a MAC
constant c_adapter_addr : integer_array(0 to 1) := (C_DBE_PROTO_TOP_ETH_ETH_MAC_0_IP_ADAPTER_ADDR, C_DBE_PROTO_TOP_ETH_ETH_MAC_1_IP_ADAPTER_ADDR);
constant c_mac_addr     : integer_array(0 to 1) := (C_DBE_PROTO_TOP_ETH_ETH_MAC_0_REGS_ADDR, C_DBE_PROTO_TOP_ETH_ETH_MAC_1_REGS_ADDR);

-- Position of the IP status inputs in the status vector of the testbench
constant c_rst_ack_n            : integer := 0;
constant c_tx_rst_ack_n         : integer := 1;
constant c_rx_rst_ack_n         : integer := 2;
constant c_sys_pll_locked       : integer := 3;
constant c_cdr_lock             : integer := 4;
constant c_tx_pll_locked        : integer := 5;
constant c_tx_lanes_stable      : integer := 6;
constant c_rx_pcs_ready         : integer := 7;
constant c_rx_block_lock        : integer := 8;
constant c_rx_am_lock           : integer := 9;
constant c_rx_pcs_fully_aligned : integer := 10;

subtype t_seg_bus is seg_bus_if_record(data(num_segs-1 downto 0)(seg_width_bits-1 downto 0), inframe(num_segs-1 downto 0), eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0));
type t_seg_bus_array is array (0 to 1) of t_seg_bus;
type t_memory_array is array (0 to c_num_workers-1) of memory_t;
type t_avalon_slave_array is array (0 to c_num_workers-1) of avalon_slave_t;
type t_count_array is array (0 to c_num_workers-1) of natural;

impure function f_new_memories return t_memory_array is
  variable memories : t_memory_array;
begin
  for idx in memories'range loop
    memories(idx) := new_memory;
  end loop;
  return memories;
end function f_new_memories;
constant memories : t_memory_array := f_new_memories;

-- The workers hold off requests with waitrequest and answer reads after a random number of cycles
impure function f_new_workers return t_avalon_slave_array is
  variable workers : t_avalon_slave_array;
begin
  for idx in workers'range loop
    workers(idx) := new_avalon_slave(memory => memories(idx), readdatavalid_high_probability => 0.4, waitrequest_high_probability => 0.3,
                                     name => "avalon worker " & to_string(idx));
  end loop;
  return workers;
end function f_new_workers;
constant workers : t_avalon_slave_array := f_new_workers;

constant axil_bus : bus_master_t := new_bus(data_length => 32, address_length => 32);

signal test_done        : std_logic := '0';
signal aximm_clk        : std_logic := '0';
signal aximm_reset      : std_logic := '1';
signal aximm_c_to_w     : t_axi_mm_lite32_c_to_w;
signal aximm_w_to_c     : t_axi_mm_lite32_w_to_c;
signal if_clk           : std_logic_vector(0 to 1) := "00";

-- Avalon buses, and what the monitors saw on them
signal avl_c_to_w       : t_array_avl_mm_c_to_w(c_num_workers-1 downto 0);
signal avl_w_to_c       : t_array_avl_mm_w_to_c(c_num_workers-1 downto 0);
signal wr_count         : t_count_array := (others => 0);
signal rd_count         : t_count_array := (others => 0);
signal wr_address       : slv_array(0 to c_num_workers-1)(31 downto 0);
signal wr_data          : slv_array(0 to c_num_workers-1)(31 downto 0);
signal wr_byteenable    : slv_array(0 to c_num_workers-1)(3 downto 0);
signal rd_address       : slv_array(0 to c_num_workers-1)(31 downto 0);

-- IP side of a MAC
signal reconfig_reset   : std_logic_vector(0 to 1);
signal arst_n           : std_logic_vector(0 to 1);
signal tx_arst_n        : std_logic_vector(0 to 1);
signal rx_arst_n        : std_logic_vector(0 to 1);
signal ip_status        : slv_array(0 to 1)(10 downto 0) := (others => (others => '0'));
signal ip_tx_data       : slv_array(0 to 1)(seg_bus_width-1 downto 0);
signal ip_tx_valid      : std_logic_vector(0 to 1);
signal ip_tx_inframe    : slv_array(0 to 1)(num_segs-1 downto 0);
signal ip_tx_eop_empty  : slv_array(0 to 1)(num_segs*3-1 downto 0);
signal ip_tx_ready      : std_logic_vector(0 to 1) := "00";
signal ip_tx_error      : slv_array(0 to 1)(num_segs-1 downto 0);
signal ip_tx_skip_crc   : slv_array(0 to 1)(num_segs-1 downto 0);
signal ip_rx_data       : slv_array(0 to 1)(seg_bus_width-1 downto 0) := (others => (others => '0'));
signal ip_rx_valid      : std_logic_vector(0 to 1) := "00";
signal ip_rx_inframe    : slv_array(0 to 1)(num_segs-1 downto 0) := (others => (others => '0'));
signal ip_rx_eop_empty  : slv_array(0 to 1)(num_segs*3-1 downto 0) := (others => (others => '0'));
signal ip_rx_fcs_error  : slv_array(0 to 1)(num_segs-1 downto 0) := (others => (others => '0'));
signal ip_rx_error      : slv_array(0 to 1)(num_segs*2-1 downto 0) := (others => (others => '0'));
signal ip_rx_status     : slv_array(0 to 1)(num_segs*3-1 downto 0) := (others => (others => '0'));

-- System side of a MAC
signal if_clk_srst      : std_logic_vector(0 to 1);
signal sys_tx_ready     : std_logic_vector(0 to 1);
signal sys_tx           : t_seg_bus_array;
signal sys_rx           : t_seg_bus_array;
signal sys_rx_abort     : slv_array(0 to 1)(num_segs-1 downto 0);

begin

  test_runner_watchdog(runner, 5 ms);

  aximm_clk_gen : process
  begin
    aximm_clk <= '0';
    wait for 5 ns;
    aximm_clk <= '1';
    wait for 5 ns;
    if test_done='1' then
      wait;
    end if;
  end process aximm_clk_gen;

  -- The interface clocks of the two MACs: unrelated to the AXI clock and to each other
  if_clk0_gen : process
  begin
    if_clk(0) <= '0';
    wait for 1.7 ns;
    if_clk(0) <= '1';
    wait for 1.7 ns;
    if test_done='1' then
      wait;
    end if;
  end process if_clk0_gen;

  if_clk1_gen : process
  begin
    if_clk(1) <= '0';
    wait for 2.3 ns;
    if_clk(1) <= '1';
    wait for 2.3 ns;
    if test_done='1' then
      wait;
    end if;
  end process if_clk1_gen;

  main : process
    variable rnd       : RandomPType;
    variable buf       : buffer_t;
    variable data      : std_logic_vector(31 downto 0);
    variable old_data  : std_logic_vector(31 downto 0);
    variable expected  : std_logic_vector(31 downto 0);
    variable strobe    : std_logic_vector(3 downto 0);
    variable offset    : natural;
    variable count     : natural;
    variable other     : natural;
    variable status    : std_logic_vector(10 downto 0);
    variable wr_before : t_count_array;
    variable rd_before : t_count_array;
    variable frame_seg : natural;

    -- Wait for the synchronizers between the AXI clock and the interface clocks
    procedure wait_sync is
    begin
      for cycle in 1 to 20 loop
        wait until rising_edge(aximm_clk);
      end loop;
    end procedure wait_sync;

    procedure write_adapter(mac : natural; reg : natural; value : std_logic_vector(31 downto 0)) is
    begin
      write_bus(net, axil_bus, c_adapter_addr(mac) + reg, value);
      wait_until_idle(net, axil_bus);
    end procedure write_adapter;

    procedure check_adapter(mac : natural; reg : natural; value : std_logic_vector(31 downto 0); msg : string) is
    begin
      check_bus(net, axil_bus, c_adapter_addr(mac) + reg, value, "MAC " & to_string(mac) & " " & msg);
    end procedure check_adapter;

    -- The reset outputs of a MAC against the ResetControl bits (bit = '1' releases a reset):
    -- bit 0 reconfig reset (active high), bit 1 IP reset, bit 2 TX reset, bit 3 RX reset (all
    -- active low), bit 4 the reset of the system logic on the interface clock (active high)
    procedure check_resets(mac : natural; control : std_logic_vector(4 downto 0)) is
    begin
      check_equal(reconfig_reset(mac), not control(0), "MAC " & to_string(mac) & " reconfig_reset");
      check_equal(arst_n(mac),         control(1),     "MAC " & to_string(mac) & " arst_n");
      check_equal(tx_arst_n(mac),      control(2),     "MAC " & to_string(mac) & " tx_arst_n");
      check_equal(rx_arst_n(mac),      control(3),     "MAC " & to_string(mac) & " rx_arst_n");
      check_equal(if_clk_srst(mac),    not control(4), "MAC " & to_string(mac) & " if_clk_srst");
    end procedure check_resets;

    -- Only the worker 'active' may have seen 'writes' writes and 'reads' reads since the counts were taken
    procedure check_bus_activity(active : integer; writes : natural; reads : natural) is
    begin
      for idx in 0 to c_num_workers-1 loop
        if idx=active then
          check_equal(wr_count(idx) - wr_before(idx), writes, "writes on Avalon worker " & to_string(idx));
          check_equal(rd_count(idx) - rd_before(idx), reads, "reads on Avalon worker " & to_string(idx));
        else
          check_equal(wr_count(idx) - wr_before(idx), 0, "writes on Avalon worker " & to_string(idx) & ", which was not addressed");
          check_equal(rd_count(idx) - rd_before(idx), 0, "reads on Avalon worker " & to_string(idx) & ", which was not addressed");
        end if;
      end loop;
    end procedure check_bus_activity;

    -- Select a transceiver and the upper address bits of its register window
    procedure select_xcvr(xcvr : natural; addr_ext : natural) is
    begin
      write_adapter(0, C_ETH_MAC_IP_ADAPTER_XCVR_REGS_CTRL_ADDR, std_logic_vector(to_unsigned(addr_ext*16 + xcvr, 32)));
    end procedure select_xcvr;

    impure function random_bit return std_logic is
    begin
      if rnd.RandInt(0, 1)=1 then
        return '1';
      end if;
      return '0';
    end function random_bit;

    impure function random_offset return natural is
    begin
      return 4*rnd.RandInt(0, c_window_bytes/4 - 1);
    end function random_offset;

    -- The bytes of 'data' with their strobe set replace those of 'old_data'
    function merge(old_data : std_logic_vector(31 downto 0); data : std_logic_vector(31 downto 0); strobe : std_logic_vector(3 downto 0)) return std_logic_vector is
      variable result : std_logic_vector(31 downto 0) := old_data;
    begin
      for byte in 0 to 3 loop
        if strobe(byte)='1' then
          result(8*byte+7 downto 8*byte) := data(8*byte+7 downto 8*byte);
        end if;
      end loop;
      return result;
    end function merge;
  begin
    test_runner_setup(runner, runner_cfg);
    -- Random data and addresses follow the seed VUnit gives this test
    rnd.InitSeed(get_string_seed(runner_cfg));
    for idx in 0 to c_num_workers-1 loop
      buf := allocate(memories(idx), c_window_bytes);
    end loop;

    while test_suite loop
      seg_bus_if_null(sys_tx(0));
      seg_bus_if_null(sys_tx(1));
      aximm_reset <= '1';
      wait for 100 ns;
      wait until falling_edge(aximm_clk);
      aximm_reset <= '0';
      wait_sync;

      if run("ip_resets") then
        -- After reset every reset to the IP and to the system is asserted. Software releases them
        -- one by one through ResetControl of the adapter of a MAC; ResetStatus follows, and the
        -- resets of the other MAC do not move.
        check_resets(0, "00000");
        check_resets(1, "00000");
        for mac in 0 to 1 loop
          other := 1 - mac;
          for bit_idx in 0 to 4 loop
            data := (others => '0');
            data(bit_idx) := '1';
            write_adapter(mac, C_ETH_MAC_IP_ADAPTER_IP_RESETS_ADDR + C_AXIMM_RESET_RESETCONTROL_ADDR, data);
            wait_sync;
            check_resets(mac, data(4 downto 0));
            check_resets(other, "00000");
            check_adapter(mac, C_ETH_MAC_IP_ADAPTER_IP_RESETS_ADDR + C_AXIMM_RESET_RESETCONTROL_ADDR, data, "ResetControl");
            -- ResetStatus: '1' while a reset is asserted
            expected := (others => '0');
            expected(4 downto 0) := not data(4 downto 0);
            check_adapter(mac, C_ETH_MAC_IP_ADAPTER_IP_RESETS_ADDR + C_AXIMM_RESET_RESETSTATUS_ADDR, expected, "ResetStatus");
          end loop;
          write_adapter(mac, C_ETH_MAC_IP_ADAPTER_IP_RESETS_ADDR + C_AXIMM_RESET_RESETCONTROL_ADDR, x"0000001F");
          wait_sync;
          check_resets(mac, "11111");
          write_adapter(mac, C_ETH_MAC_IP_ADAPTER_IP_RESETS_ADDR + C_AXIMM_RESET_RESETCONTROL_ADDR, x"00000000");
          wait_sync;
          check_resets(mac, "00000");
        end loop;

      elsif run("ip_status_registers") then
        -- Every status input of the IP shows up in its bit of IP_RESET_ACKS, IP_TX_STATS or
        -- IP_RX_STATS of its MAC, and nowhere else: one input at a time, then all of them.
        for mac in 0 to 1 loop
          other := 1 - mac;
          for step in 0 to 11 loop
            status := (others => '0');
            if step<11 then
              status(step) := '1';
            else
              status := (others => '1');
            end if;
            ip_status(mac) <= status;
            wait_sync;
            expected := (others => '0');
            expected(C_ETH_MAC_IP_ADAPTER_IP_RESET_ACKS_RST_ACK_N_OFFSET)    := status(c_rst_ack_n);
            expected(C_ETH_MAC_IP_ADAPTER_IP_RESET_ACKS_TX_RST_ACK_N_OFFSET) := status(c_tx_rst_ack_n);
            expected(C_ETH_MAC_IP_ADAPTER_IP_RESET_ACKS_RX_RST_ACK_N_OFFSET) := status(c_rx_rst_ack_n);
            check_adapter(mac, C_ETH_MAC_IP_ADAPTER_IP_RESET_ACKS_ADDR, expected, "IP_RESET_ACKS, status input " & to_string(step));
            expected := (others => '0');
            expected(C_ETH_MAC_IP_ADAPTER_IP_TX_STATS_SYS_PLL_LOCKED_OFFSET)  := status(c_sys_pll_locked);
            expected(C_ETH_MAC_IP_ADAPTER_IP_TX_STATS_TX_PLL_LOCKED_OFFSET)   := status(c_tx_pll_locked);
            expected(C_ETH_MAC_IP_ADAPTER_IP_TX_STATS_TX_LANES_STABLE_OFFSET) := status(c_tx_lanes_stable);
            check_adapter(mac, C_ETH_MAC_IP_ADAPTER_IP_TX_STATS_ADDR, expected, "IP_TX_STATS, status input " & to_string(step));
            expected := (others => '0');
            expected(C_ETH_MAC_IP_ADAPTER_IP_RX_STATS_RX_CDR_PLL_LOCKED_OFFSET)    := status(c_cdr_lock);
            expected(C_ETH_MAC_IP_ADAPTER_IP_RX_STATS_RX_BLOCK_LOCK_OFFSET)        := status(c_rx_block_lock);
            expected(C_ETH_MAC_IP_ADAPTER_IP_RX_STATS_RX_AM_LOCK_OFFSET)           := status(c_rx_am_lock);
            expected(C_ETH_MAC_IP_ADAPTER_IP_RX_STATS_RX_PCS_FULLY_ALIGNED_OFFSET) := status(c_rx_pcs_fully_aligned);
            expected(C_ETH_MAC_IP_ADAPTER_IP_RX_STATS_RX_PCS_READY_OFFSET)         := status(c_rx_pcs_ready);
            check_adapter(mac, C_ETH_MAC_IP_ADAPTER_IP_RX_STATS_ADDR, expected, "IP_RX_STATS, status input " & to_string(step));
            -- The other MAC has all its status inputs low
            check_adapter(other, C_ETH_MAC_IP_ADAPTER_IP_RESET_ACKS_ADDR, x"00000000", "IP_RESET_ACKS of the other MAC");
            check_adapter(other, C_ETH_MAC_IP_ADAPTER_IP_TX_STATS_ADDR, x"00000000", "IP_TX_STATS of the other MAC");
            check_adapter(other, C_ETH_MAC_IP_ADAPTER_IP_RX_STATS_ADDR, x"00000000", "IP_RX_STATS of the other MAC");
          end loop;
          ip_status(mac) <= (others => '0');
        end loop;

      elsif run("control_registers") then
        -- DATA_PATH_CTRL, AVL_BUS_CTRL and XCVR_REGS_CTRL are 0 after reset, read back what was
        -- written to their fields, and are separate registers for each MAC.
        for mac in 0 to 1 loop
          check_adapter(mac, C_ETH_MAC_IP_ADAPTER_DATA_PATH_CTRL_ADDR, x"00000000", "DATA_PATH_CTRL after reset");
          check_adapter(mac, C_ETH_MAC_IP_ADAPTER_AVL_BUS_CTRL_ADDR, x"00000000", "AVL_BUS_CTRL after reset");
          check_adapter(mac, C_ETH_MAC_IP_ADAPTER_XCVR_REGS_CTRL_ADDR, x"00000000", "XCVR_REGS_CTRL after reset");
        end loop;
        for mac in 0 to 1 loop
          other := 1 - mac;
          write_adapter(mac, C_ETH_MAC_IP_ADAPTER_DATA_PATH_CTRL_ADDR, x"FFFFFFFF");
          write_adapter(mac, C_ETH_MAC_IP_ADAPTER_AVL_BUS_CTRL_ADDR, x"FFFFFFFF");
          write_adapter(mac, C_ETH_MAC_IP_ADAPTER_XCVR_REGS_CTRL_ADDR, x"FFFFFFFF");
          check_adapter(mac, C_ETH_MAC_IP_ADAPTER_DATA_PATH_CTRL_ADDR, x"00000003", "DATA_PATH_CTRL: TX and RX enable");
          check_adapter(mac, C_ETH_MAC_IP_ADAPTER_AVL_BUS_CTRL_ADDR, x"00000001", "AVL_BUS_CTRL: byte enable invert");
          check_adapter(mac, C_ETH_MAC_IP_ADAPTER_XCVR_REGS_CTRL_ADDR, x"000000FF", "XCVR_REGS_CTRL: select and address extension");
          check_adapter(other, C_ETH_MAC_IP_ADAPTER_DATA_PATH_CTRL_ADDR, x"00000000", "DATA_PATH_CTRL of the other MAC");
          check_adapter(other, C_ETH_MAC_IP_ADAPTER_AVL_BUS_CTRL_ADDR, x"00000000", "AVL_BUS_CTRL of the other MAC");
          check_adapter(other, C_ETH_MAC_IP_ADAPTER_XCVR_REGS_CTRL_ADDR, x"00000000", "XCVR_REGS_CTRL of the other MAC");
          write_adapter(mac, C_ETH_MAC_IP_ADAPTER_DATA_PATH_CTRL_ADDR, x"00000002");
          write_adapter(mac, C_ETH_MAC_IP_ADAPTER_XCVR_REGS_CTRL_ADDR, x"000000A5");
          check_adapter(mac, C_ETH_MAC_IP_ADAPTER_DATA_PATH_CTRL_ADDR, x"00000002", "DATA_PATH_CTRL: RX enable only");
          check_adapter(mac, C_ETH_MAC_IP_ADAPTER_XCVR_REGS_CTRL_ADDR, x"000000A5", "XCVR_REGS_CTRL");
          write_adapter(mac, C_ETH_MAC_IP_ADAPTER_DATA_PATH_CTRL_ADDR, x"00000000");
          write_adapter(mac, C_ETH_MAC_IP_ADAPTER_AVL_BUS_CTRL_ADDR, x"00000000");
          write_adapter(mac, C_ETH_MAC_IP_ADAPTER_XCVR_REGS_CTRL_ADDR, x"00000000");
        end loop;

      elsif run("mac_register_bridge") then
        -- AXI4-Lite writes and reads in the window of a MAC reach the Avalon bus of that MAC, and
        -- only that one, with the address inside the window, the data and the write strobes as
        -- byte enables. The Avalon worker stalls with waitrequest and delays its read data.
        for iteration in 1 to 40 loop
          for mac in 0 to 1 loop
            other    := 1 - mac;
            offset   := random_offset;
            data     := rnd.RandSlv(32);
            old_data := rnd.RandSlv(32);
            strobe   := rnd.RandSlv(4);
            write_word(memories(c_mac_worker + mac), offset, old_data);
            write_word(memories(c_mac_worker + other), offset, not old_data);
            wr_before := wr_count;
            rd_before := rd_count;
            write_bus(net, axil_bus, c_mac_addr(mac) + offset, data, strobe);
            wait_until_idle(net, axil_bus);
            check_bus_activity(c_mac_worker + mac, 1, 0);
            check_equal(wr_address(c_mac_worker + mac)(15 downto 2), to_unsigned(offset/4, 14), "MAC " & to_string(mac) & " Avalon write address");
            check_equal(wr_data(c_mac_worker + mac), data, "MAC " & to_string(mac) & " Avalon write data");
            check_equal(wr_byteenable(c_mac_worker + mac), strobe, "MAC " & to_string(mac) & " Avalon byte enables");
            check_equal(read_word(memories(c_mac_worker + mac), offset, 4), merge(old_data, data, strobe), "MAC " & to_string(mac) & " register after the write");
            check_equal(read_word(memories(c_mac_worker + other), offset, 4), not old_data, "register of the other MAC must not change");
            -- and back through the read channel
            wr_before := wr_count;
            rd_before := rd_count;
            check_bus(net, axil_bus, c_mac_addr(mac) + offset, merge(old_data, data, strobe), "MAC " & to_string(mac) & " read data");
            check_bus_activity(c_mac_worker + mac, 0, 1);
            check_equal(rd_address(c_mac_worker + mac)(15 downto 2), to_unsigned(offset/4, 14), "MAC " & to_string(mac) & " Avalon read address");
          end loop;
        end loop;

      elsif run("mac_byte_enable_invert") then
        -- AVL_BUS_CTRL.avl_byte_en_inv of a MAC inverts the byte enables on the Avalon bus of that
        -- MAC, and of that MAC only.
        for inverted_mac in 0 to 1 loop
          write_adapter(inverted_mac, C_ETH_MAC_IP_ADAPTER_AVL_BUS_CTRL_ADDR, x"00000001");
          for iteration in 1 to 10 loop
            for mac in 0 to 1 loop
              offset   := random_offset;
              data     := rnd.RandSlv(32);
              old_data := rnd.RandSlv(32);
              strobe   := rnd.RandSlv(4);
              write_word(memories(c_mac_worker + mac), offset, old_data);
              write_bus(net, axil_bus, c_mac_addr(mac) + offset, data, strobe);
              wait_until_idle(net, axil_bus);
              if mac=inverted_mac then
                strobe := not strobe;
              end if;
              check_equal(wr_byteenable(c_mac_worker + mac), strobe, "MAC " & to_string(mac) & " Avalon byte enables");
              check_equal(read_word(memories(c_mac_worker + mac), offset, 4), merge(old_data, data, strobe), "MAC " & to_string(mac) & " register after the write");
            end loop;
          end loop;
          write_adapter(inverted_mac, C_ETH_MAC_IP_ADAPTER_AVL_BUS_CTRL_ADDR, x"00000000");
        end loop;

      elsif run("xcvr_read_routing") then
        -- A read in the transceiver window goes to the transceiver selected in XCVR_REGS_CTRL of
        -- MAC 0 and to no other, with the address extension as address bits 19 to 16, and returns
        -- the data of that transceiver.
        for xcvr in 0 to 7 loop
          for iteration in 1 to 4 loop
            offset := random_offset;
            count  := rnd.RandInt(0, 15); -- address extension
            for idx in 0 to 7 loop
              -- a different word in every transceiver, the transceiver number in the top nibble
              data := std_logic_vector(to_unsigned(idx, 4)) & rnd.RandSlv(28);
              write_word(memories(idx), offset, data);
              if idx=xcvr then
                expected := data;
              end if;
            end loop;
            select_xcvr(xcvr, count);
            wr_before := wr_count;
            rd_before := rd_count;
            check_bus(net, axil_bus, C_DBE_PROTO_TOP_ETH_ETH_XCVR_N_REGS_ADDR + offset, expected, "read data of transceiver " & to_string(xcvr));
            check_bus_activity(xcvr, 0, 1);
            check_equal(rd_address(xcvr)(19 downto 2), to_unsigned(count*16384 + offset/4, 18), "Avalon read address of transceiver " & to_string(xcvr));
          end loop;
        end loop;

      elsif run("xcvr_write_routing") then
        -- A write in the transceiver window goes to the selected transceiver and to no other, with
        -- the address extension and the data. A select value without a transceiver (8 to 15)
        -- writes nowhere and does not hang the AXI bus.
        for xcvr in 0 to 7 loop
          for iteration in 1 to 4 loop
            offset := random_offset;
            count  := rnd.RandInt(0, 15);
            data   := rnd.RandSlv(32);
            select_xcvr(xcvr, count);
            wr_before := wr_count;
            rd_before := rd_count;
            write_bus(net, axil_bus, C_DBE_PROTO_TOP_ETH_ETH_XCVR_N_REGS_ADDR + offset, data);
            wait_until_idle(net, axil_bus);
            check_bus_activity(xcvr, 1, 0);
            check_equal(wr_address(xcvr)(19 downto 2), to_unsigned(count*16384 + offset/4, 18), "Avalon write address of transceiver " & to_string(xcvr));
            check_equal(wr_data(xcvr), data, "Avalon write data of transceiver " & to_string(xcvr));
          end loop;
        end loop;
        select_xcvr(12, 3);
        wr_before := wr_count;
        rd_before := rd_count;
        write_bus(net, axil_bus, C_DBE_PROTO_TOP_ETH_ETH_XCVR_N_REGS_ADDR + 16#100#, x"12345678");
        wait_until_idle(net, axil_bus);
        check_bus_activity(-1, 0, 0);

      elsif run("xcvr_write_byte_enables") then
        -- The write strobes of a write in the transceiver window are the byte enables of the
        -- selected transceiver, as they are for the MACs.
        for xcvr in 0 to 7 loop
          select_xcvr(xcvr, 0);
          for iteration in 1 to 4 loop
            offset   := random_offset;
            data     := rnd.RandSlv(32);
            old_data := rnd.RandSlv(32);
            strobe   := rnd.RandSlv(4);
            write_word(memories(xcvr), offset, old_data);
            write_bus(net, axil_bus, C_DBE_PROTO_TOP_ETH_ETH_XCVR_N_REGS_ADDR + offset, data, strobe);
            wait_until_idle(net, axil_bus);
            check_equal(wr_byteenable(xcvr), strobe, "Avalon byte enables of transceiver " & to_string(xcvr));
            check_equal(read_word(memories(xcvr), offset, 4), merge(old_data, data, strobe), "register of transceiver " & to_string(xcvr) & " after the write");
          end loop;
        end loop;

      elsif run("tx_segmented_bus") then
        -- System to IP format, for each MAC with data of its own. The first byte on the wire is
        -- the most significant byte of segment 15 of the system bus and bits 7 to 0 of the IP bus;
        -- inframe and eop_empty follow their segment. Error and skip_crc are tied low, and the
        -- ready of the IP is passed on to the system.
        for iteration in 1 to 20 loop
          for mac in 0 to 1 loop
            for seg in 0 to num_segs-1 loop
              sys_tx(mac).data(seg)      <= rnd.RandSlv(seg_width_bits);
              sys_tx(mac).eop_empty(seg) <= rnd.RandSlv(eop_empty_bits);
            end loop;
            sys_tx(mac).inframe <= rnd.RandSlv(num_segs);
            sys_tx(mac).valid   <= random_bit;
            ip_tx_ready(mac)    <= random_bit;
          end loop;
          wait for 1 ns;
          for mac in 0 to 1 loop
            for wire_byte in 0 to seg_bus_width/8-1 loop
              frame_seg := wire_byte/seg_width_bytes;                 -- segment in wire order
              offset    := seg_width_bits - 8*(wire_byte mod seg_width_bytes); -- one above the byte in the system segment
              check_equal(ip_tx_data(mac)(8*wire_byte+7 downto 8*wire_byte), sys_tx(mac).data(num_segs-1-frame_seg)(offset-1 downto offset-8),
                          "MAC " & to_string(mac) & " TX byte " & to_string(wire_byte));
            end loop;
            for seg in 0 to num_segs-1 loop
              check_equal(ip_tx_inframe(mac)(seg), sys_tx(mac).inframe(num_segs-1-seg), "MAC " & to_string(mac) & " TX inframe of segment " & to_string(seg));
              check_equal(ip_tx_eop_empty(mac)(3*seg+2 downto 3*seg), sys_tx(mac).eop_empty(num_segs-1-seg), "MAC " & to_string(mac) & " TX eop_empty of segment " & to_string(seg));
            end loop;
            check_equal(ip_tx_valid(mac), sys_tx(mac).valid, "MAC " & to_string(mac) & " TX valid");
            check_equal(ip_tx_error(mac), std_logic_vector'(num_segs-1 downto 0 => '0'), "MAC " & to_string(mac) & " TX error");
            check_equal(ip_tx_skip_crc(mac), std_logic_vector'(num_segs-1 downto 0 => '0'), "MAC " & to_string(mac) & " TX skip_crc");
            check_equal(sys_tx_ready(mac), ip_tx_ready(mac), "MAC " & to_string(mac) & " TX ready");
          end loop;
        end loop;

      elsif run("rx_segmented_bus") then
        -- IP to system format, the mirror image of the TX direction. A segment is flagged in the
        -- abort vector when the IP reports an FCS error or either of its two error bits for it.
        for iteration in 1 to 20 loop
          for mac in 0 to 1 loop
            ip_rx_data(mac)      <= rnd.RandSlv(seg_bus_width);
            ip_rx_valid(mac)     <= random_bit;
            ip_rx_inframe(mac)   <= rnd.RandSlv(num_segs);
            ip_rx_eop_empty(mac) <= rnd.RandSlv(num_segs*3);
            ip_rx_status(mac)    <= rnd.RandSlv(num_segs*3);
            -- errors are rare: most segments have none, some have one of the three
            ip_rx_fcs_error(mac) <= rnd.RandSlv(num_segs) and rnd.RandSlv(num_segs);
            ip_rx_error(mac)     <= rnd.RandSlv(num_segs*2) and rnd.RandSlv(num_segs*2) and rnd.RandSlv(num_segs*2);
          end loop;
          wait for 1 ns;
          for mac in 0 to 1 loop
            for wire_byte in 0 to seg_bus_width/8-1 loop
              frame_seg := wire_byte/seg_width_bytes;
              offset    := seg_width_bits - 8*(wire_byte mod seg_width_bytes);
              check_equal(sys_rx(mac).data(num_segs-1-frame_seg)(offset-1 downto offset-8), ip_rx_data(mac)(8*wire_byte+7 downto 8*wire_byte),
                          "MAC " & to_string(mac) & " RX byte " & to_string(wire_byte));
            end loop;
            for seg in 0 to num_segs-1 loop
              check_equal(sys_rx(mac).inframe(num_segs-1-seg), ip_rx_inframe(mac)(seg), "MAC " & to_string(mac) & " RX inframe of segment " & to_string(seg));
              check_equal(sys_rx(mac).eop_empty(num_segs-1-seg), ip_rx_eop_empty(mac)(3*seg+2 downto 3*seg), "MAC " & to_string(mac) & " RX eop_empty of segment " & to_string(seg));
              check_equal(sys_rx_abort(mac)(num_segs-1-seg), ip_rx_fcs_error(mac)(seg) or ip_rx_error(mac)(2*seg) or ip_rx_error(mac)(2*seg+1),
                          "MAC " & to_string(mac) & " RX abort of segment " & to_string(seg));
            end loop;
            check_equal(sys_rx(mac).valid, ip_rx_valid(mac), "MAC " & to_string(mac) & " RX valid");
          end loop;
        end loop;
      end if;
    end loop;

    test_done <= '1';
    test_runner_cleanup(runner); -- Simulation ends here
    wait;
  end process main;

  axi_lite_master_inst : entity vunit_lib.axi_lite_master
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
  aximm_c_to_w.awprot <= "000";
  aximm_c_to_w.arprot <= "000";

  avalon_workers : for idx in 0 to c_num_workers-1 generate
    signal worker_address : std_logic_vector(15 downto 0);
  begin
    -- The memory of a worker is its 64 KiB window: address bits 15 to 2 of the bus
    worker_address <= std_logic_vector(avl_c_to_w(idx).address(15 downto 2)) & "00";

    avalon_slave_inst : entity vunit_lib.avalon_slave
      generic map (avalon_slave => workers(idx))
      port map (
        clk           => aximm_clk,
        address       => worker_address,
        byteenable    => avl_c_to_w(idx).byteenable,
        burstcount    => "1",
        waitrequest   => avl_w_to_c(idx).waitrequest,
        write         => avl_c_to_w(idx).avl_write,
        writedata     => avl_c_to_w(idx).writedata,
        read          => avl_c_to_w(idx).avl_read,
        readdata      => avl_w_to_c(idx).readdata,
        readdatavalid => avl_w_to_c(idx).readdatavalid);

    -- What the bridge had on the bus when the worker took a write or a read
    monitor : process (aximm_clk)
    begin
      if rising_edge(aximm_clk) then
        if avl_c_to_w(idx).avl_write='1' and avl_w_to_c(idx).waitrequest='0' then
          wr_count(idx)      <= wr_count(idx) + 1;
          wr_address(idx)    <= std_logic_vector(avl_c_to_w(idx).address);
          wr_data(idx)       <= avl_c_to_w(idx).writedata;
          wr_byteenable(idx) <= avl_c_to_w(idx).byteenable;
        end if;
        if avl_c_to_w(idx).avl_read='1' and avl_w_to_c(idx).waitrequest='0' then
          rd_count(idx)      <= rd_count(idx) + 1;
          rd_address(idx)    <= std_logic_vector(avl_c_to_w(idx).address);
        end if;
      end if;
    end process monitor;
  end generate avalon_workers;

  uut : entity siriushdl.eth_ip_if_1_0
    port map (
      i_aximm_clk                           => aximm_clk,
      i_aximm_reset                         => aximm_reset,
      i_aximm_c_to_w                        => aximm_c_to_w,
      o_aximm_w_to_c                        => aximm_w_to_c,

      i_eth_mac_400g_0_if_clk               => if_clk(0),
      o_eth_mac_400g_0_reconfig_reset       => reconfig_reset(0),
      o_eth_mac_400g_0_arst_n               => arst_n(0),
      o_eth_mac_400g_0_tx_arst_n            => tx_arst_n(0),
      o_eth_mac_400g_0_rx_arst_n            => rx_arst_n(0),
      o_eth_mac_0_avl_c_to_w                => avl_c_to_w(c_mac_worker + 0),
      i_eth_mac_0_avl_w_to_c                => avl_w_to_c(c_mac_worker + 0),
      i_eth_mac_400g_0_rst_ack_n            => ip_status(0)(c_rst_ack_n),
      i_eth_mac_400g_0_tx_rst_ack_n         => ip_status(0)(c_tx_rst_ack_n),
      i_eth_mac_400g_0_rx_rst_ack_n         => ip_status(0)(c_rx_rst_ack_n),
      i_eth_mac_400g_0_sys_pll_locked       => ip_status(0)(c_sys_pll_locked),
      i_eth_mac_400g_0_cdr_lock             => ip_status(0)(c_cdr_lock),
      i_eth_mac_400g_0_tx_pll_locked        => ip_status(0)(c_tx_pll_locked),
      i_eth_mac_400g_0_tx_lanes_stable      => ip_status(0)(c_tx_lanes_stable),
      i_eth_mac_400g_0_rx_pcs_ready         => ip_status(0)(c_rx_pcs_ready),
      i_eth_mac_400g_0_rx_block_lock        => ip_status(0)(c_rx_block_lock),
      i_eth_mac_400g_0_rx_am_lock           => ip_status(0)(c_rx_am_lock),
      i_eth_mac_400g_0_rx_pcs_fully_aligned => ip_status(0)(c_rx_pcs_fully_aligned),
      o_eth_mac_400g_0_tx_mac_data          => ip_tx_data(0),
      o_eth_mac_400g_0_tx_mac_valid         => ip_tx_valid(0),
      o_eth_mac_400g_0_tx_mac_inframe       => ip_tx_inframe(0),
      o_eth_mac_400g_0_tx_mac_eop_empty     => ip_tx_eop_empty(0),
      i_eth_mac_400g_0_tx_mac_ready         => ip_tx_ready(0),
      o_eth_mac_400g_0_tx_mac_error         => ip_tx_error(0),
      o_eth_mac_400g_0_tx_mac_skip_crc      => ip_tx_skip_crc(0),
      i_eth_mac_400g_0_rx_mac_data          => ip_rx_data(0),
      i_eth_mac_400g_0_rx_mac_valid         => ip_rx_valid(0),
      i_eth_mac_400g_0_rx_mac_inframe       => ip_rx_inframe(0),
      i_eth_mac_400g_0_rx_mac_eop_empty     => ip_rx_eop_empty(0),
      i_eth_mac_400g_0_rx_mac_fcs_error     => ip_rx_fcs_error(0),
      i_eth_mac_400g_0_rx_mac_error         => ip_rx_error(0),
      i_eth_mac_400g_0_rx_mac_status        => ip_rx_status(0),
      o_eth_mac_400g_0_if_clk_srst          => if_clk_srst(0),
      o_eth_mac_400g_0_tx_mac_ready         => sys_tx_ready(0),
      i_eth_mac_400g_0_seg_bus_tx_if        => sys_tx(0),
      o_eth_mac_400g_0_seg_bus_rx_if        => sys_rx(0),
      o_eth_mac_400g_0_seg_bus_rx_abort     => sys_rx_abort(0),

      i_eth_mac_400g_1_if_clk               => if_clk(1),
      o_eth_mac_400g_1_reconfig_reset       => reconfig_reset(1),
      o_eth_mac_400g_1_arst_n               => arst_n(1),
      o_eth_mac_400g_1_tx_arst_n            => tx_arst_n(1),
      o_eth_mac_400g_1_rx_arst_n            => rx_arst_n(1),
      o_eth_mac_1_avl_c_to_w                => avl_c_to_w(c_mac_worker + 1),
      i_eth_mac_1_avl_w_to_c                => avl_w_to_c(c_mac_worker + 1),
      i_eth_mac_400g_1_rst_ack_n            => ip_status(1)(c_rst_ack_n),
      i_eth_mac_400g_1_tx_rst_ack_n         => ip_status(1)(c_tx_rst_ack_n),
      i_eth_mac_400g_1_rx_rst_ack_n         => ip_status(1)(c_rx_rst_ack_n),
      i_eth_mac_400g_1_sys_pll_locked       => ip_status(1)(c_sys_pll_locked),
      i_eth_mac_400g_1_cdr_lock             => ip_status(1)(c_cdr_lock),
      i_eth_mac_400g_1_tx_pll_locked        => ip_status(1)(c_tx_pll_locked),
      i_eth_mac_400g_1_tx_lanes_stable      => ip_status(1)(c_tx_lanes_stable),
      i_eth_mac_400g_1_rx_pcs_ready         => ip_status(1)(c_rx_pcs_ready),
      i_eth_mac_400g_1_rx_block_lock        => ip_status(1)(c_rx_block_lock),
      i_eth_mac_400g_1_rx_am_lock           => ip_status(1)(c_rx_am_lock),
      i_eth_mac_400g_1_rx_pcs_fully_aligned => ip_status(1)(c_rx_pcs_fully_aligned),
      o_eth_mac_400g_1_tx_mac_data          => ip_tx_data(1),
      o_eth_mac_400g_1_tx_mac_valid         => ip_tx_valid(1),
      o_eth_mac_400g_1_tx_mac_inframe       => ip_tx_inframe(1),
      o_eth_mac_400g_1_tx_mac_eop_empty     => ip_tx_eop_empty(1),
      i_eth_mac_400g_1_tx_mac_ready         => ip_tx_ready(1),
      o_eth_mac_400g_1_tx_mac_error         => ip_tx_error(1),
      o_eth_mac_400g_1_tx_mac_skip_crc      => ip_tx_skip_crc(1),
      i_eth_mac_400g_1_rx_mac_data          => ip_rx_data(1),
      i_eth_mac_400g_1_rx_mac_valid         => ip_rx_valid(1),
      i_eth_mac_400g_1_rx_mac_inframe       => ip_rx_inframe(1),
      i_eth_mac_400g_1_rx_mac_eop_empty     => ip_rx_eop_empty(1),
      i_eth_mac_400g_1_rx_mac_fcs_error     => ip_rx_fcs_error(1),
      i_eth_mac_400g_1_rx_mac_error         => ip_rx_error(1),
      i_eth_mac_400g_1_rx_mac_status        => ip_rx_status(1),
      o_eth_mac_400g_1_if_clk_srst          => if_clk_srst(1),
      o_eth_mac_400g_1_tx_mac_ready         => sys_tx_ready(1),
      i_eth_mac_400g_1_seg_bus_tx_if        => sys_tx(1),
      o_eth_mac_400g_1_seg_bus_rx_if        => sys_rx(1),
      o_eth_mac_400g_1_seg_bus_rx_abort     => sys_rx_abort(1),

      o_xcvrs_avl_c_to_w                    => avl_c_to_w(7 downto 0),
      i_xcvrs_avl_w_to_c                    => avl_w_to_c(7 downto 0));

end architecture tb_eth_ip_if_1_0_arch;
