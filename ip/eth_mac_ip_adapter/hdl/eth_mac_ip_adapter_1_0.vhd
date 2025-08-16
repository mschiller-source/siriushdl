--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Adaptation layer for Intel Ethernet MAC Hard IP
--  - Works for any bus width and number of segments supported by the Intel Ethernet MAC Hard IP
--  - Manages resets and high-level status
--  - Converts from internal segmented bus format to Intel segmeneted bus format
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.f_log2_ceil;
  use siriushdl.pkg_sirius_def.slv_array;
  use siriushdl.seg_bus_package_common.all;
  use siriushdl.seg_bus_package.all;
  use siriushdl.pkg_sirius_axi_def.all;

library cern_general_cores;

entity eth_mac_ip_adapter_1_0 is
  generic (
    arst0_srst1          : std_logic;
    rst_act_lvl          : std_logic;
    seg_bus_width        : natural range 64 to 1024;
    num_segs             : natural range 1 to 16;
    g_tx_seg_bus_if_regs : boolean;
    g_rx_seg_bus_if_regs : boolean
  );
  port (
    --------------------
    -- AXI
    --------------------
    i_aximm_clk                     : in  std_logic; -- 100 MHz reconfig clk
    i_aximm_reset                   : in  std_logic; -- Main reset sync'd to reconfig clk 
    i_aximm_c_to_w                  : in  t_axi_mm_lite32_c_to_w;
    o_aximm_w_to_c                  : out t_axi_mm_lite32_w_to_c;

    o_xcvr_regs_select              : out std_logic_vector(3 downto 0);
    o_xcvr_regs_addr_ext            : out std_logic_vector(3 downto 0);

    --------------------
    -- Sys IF
    --------------------
    -- TX Seg Bus (sys defined version) synchronous to MAC provided tx_clk
    o_tx_arst_n_sync                : out std_logic;
    o_tx_mac_ready                  : out std_logic;
    i_tx_mac_seg_bus_if             : in  tx_mac_seg_bus_if_record;

    -- RX Seg Bus (sys defined version) synchronous to MAC provided rx_clk
    o_rx_arst_n_sync                : out std_logic;
    o_rx_mac_seg_bus_if             : out rx_mac_seg_bus_if_record;

    --------------------
    -- IP Clocks/Resets
    --------------------
    i_tx_clk                        : in std_logic;
    i_tx_clk_arst                   : in std_logic;
    i_tx_clk_srst                   : in std_logic;

    i_rx_clk                        : in std_logic;
    i_rx_clk_arst                   : in std_logic;
    i_rx_clk_srst                   : in std_logic;

    -- Resets (generated internally)
    o_reconfig_reset                : out std_logic;
    o_arst_n                        : out std_logic;
    o_tx_arst_n                     : out std_logic;
    o_rx_arst_n                     : out std_logic;
    o_mac_tx_clk_srst               : out std_logic;

    o_avl_byte_en_inv               : out std_logic;

    --------------------
    -- IP IF
    --------------------
    -- Status
    i_rst_ack_n                     : in  std_logic;
    i_tx_rst_ack_n                  : in  std_logic;
    i_rx_rst_ack_n                  : in  std_logic;
    i_sys_pll_locked                : in  std_logic;
    i_cdr_lock                      : in  std_logic;
    i_tx_pll_locked                 : in  std_logic;
    i_tx_lanes_stable               : in  std_logic;
    i_rx_pcs_ready                  : in  std_logic;
    i_rx_block_lock                 : in  std_logic;
    i_rx_am_lock                    : in  std_logic;
    i_rx_pcs_fully_aligned          : in  std_logic;
  
    -- TX Seg Bus (IP defined version) synchronous to MAC provided tx_clk
    o_tx_mac_data                   : out std_logic_vector(seg_bus_width-1 downto 0);
    o_tx_mac_valid                  : out std_logic;
    o_tx_mac_inframe                : out std_logic_vector(num_segs-1 downto 0);
    o_tx_mac_eop_empty              : out std_logic_vector(num_segs*3-1 downto 0);
    i_tx_mac_ready                  : in  std_logic;
    o_tx_mac_error                  : out std_logic_vector(num_segs-1 downto 0);
    o_tx_mac_skip_crc               : out std_logic_vector(num_segs-1 downto 0);

    -- RX Seg Bus (IP defined version) synchronous to MAC provided rx_clk
    i_rx_mac_data                   : in  std_logic_vector(seg_bus_width-1 downto 0);
    i_rx_mac_valid                  : in  std_logic;
    i_rx_mac_inframe                : in  std_logic_vector(num_segs-1 downto 0);
    i_rx_mac_eop_empty              : in  std_logic_vector(num_segs*3-1 downto 0);
    i_rx_mac_fcs_error              : in  std_logic_vector(num_segs-1 downto 0);
    i_rx_mac_error                  : in  std_logic_vector(num_segs*2-1 downto 0);
    i_rx_mac_status                 : in  std_logic_vector(num_segs*3-1 downto 0)
  );
end entity;

architecture rtl of eth_mac_ip_adapter_1_0 is

  --------------------------------------------
  --------------------------------------------
  -- Types
  --------------------------------------------
  --------------------------------------------
  type t_reset_state is (
    settle,
    wait_for_main_rst_ack,
    wait_for_sys_pll_lock,
    wait_for_tx_rst_ack,
    wait_for_rx_rst_ack,
    wait_for_ready,
    ready
  );

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant seg_width_bits  : natural := seg_bus_width/num_segs;
  constant seg_width_bytes : natural := seg_width_bits/8;
  -- +1 to make sure there are enough bits to actually represent the number
  -- E.g. Representing 8 takes 4 bits but f_log2_ceil(8) = 3
  constant eop_empty_bits  : natural := f_log2_ceil((seg_width_bytes-1)+1);

  -- The seg_bus_if_record is broken up into fragments that may compose larger segments of the segmented bus
  -- The max number of fragments is 16

  --------------------------------------------
  --------------------------------------------
  -- Signals
  --------------------------------------------
  --------------------------------------------
  
  -- Resets
  --signal settle_cnt                               : unsigned(10 downto 0);
  --signal reset_state                              : t_reset_state; 
  signal ip_resets_aximm_c_to_w                   : t_axi_mm_lite32_c_to_w;
  signal ip_resets_aximm_w_to_c                   : t_axi_mm_lite32_w_to_c;
  signal ip_reset_clks_slv                        : std_logic_vector(4 downto 0);
  signal ip_resets_slv                            : std_logic_vector(4 downto 0);
  signal mac_tx_clk_srst0                         : std_logic;
  signal mac_tx_clk_srst1                         : std_logic;
  signal mac_tx_clk_srst2                         : std_logic;

  -- Status
  signal mac_status_slv_async                     : std_logic_vector(10 downto 0);
  signal mac_status_slv_sync                      : std_logic_vector(10 downto 0);
  signal i_rst_ack_n_aximm_clk_sync               : std_logic;
  signal i_tx_rst_ack_n_aximm_clk_sync            : std_logic;
  signal i_rx_rst_ack_n_aximm_clk_sync            : std_logic;
  signal i_sys_pll_locked_aximm_clk_sync          : std_logic;
  signal i_cdr_lock_aximm_clk_sync                : std_logic;
  signal i_tx_pll_locked_aximm_clk_sync           : std_logic;
  signal i_tx_lanes_stable_aximm_clk_sync         : std_logic;
  signal i_rx_pcs_ready_aximm_clk_sync            : std_logic;
  signal i_rx_block_lock_aximm_clk_sync           : std_logic;
  signal i_rx_am_lock_aximm_clk_sync              : std_logic;
  signal i_rx_pcs_fully_aligned_aximm_clk_sync    : std_logic;

  signal ip_resets_ack_slv                        : std_logic_vector(31 downto 0);
  signal ip_resets_tx_stats_slv                   : std_logic_vector(31 downto 0);
  signal ip_resets_rx_stats_slv                   : std_logic_vector(31 downto 0);

  -- Ctrl
  signal ip_resets_tx_data_path_en                : std_logic;
  signal ip_resets_tx_data_path_en_tx_clk_sync    : std_logic;
  signal ip_resets_rx_data_path_en                : std_logic;
  signal ip_resets_rx_data_path_en_rx_clk_sync    : std_logic;

  -- Rx
  signal rx_mac_seg_bus_if_ctrl                   : seg_bus_if_ctrl_record(
                                                     inframe(num_segs-1 downto 0),
                                                     eop_empty(num_segs-1 downto 0)(eop_empty_bits-1 downto 0)
                                                    );
  signal rx_mac_seg_bus_if_data                   : slv_array(num_segs-1 downto 0)(seg_width_bits-1 downto 0);
  signal rx_mac_seg_bus_if_fcs_error              : std_logic_vector(num_segs-1 downto 0);
  signal rx_mac_seg_bus_if_error                  : slv_array(num_segs-1 downto 0)(1 downto 0);
  signal rx_mac_seg_bus_if_status                 : slv_array(num_segs-1 downto 0)(2 downto 0);

begin

--TODO: Should these be driven to something else?
o_tx_arst_n_sync <= '0';
o_rx_arst_n_sync <= '0';


  -----------------------------
  -- Clock/Reset
  -----------------------------
  -- Synchronize the lock and ready statuses from the MAC to reconfig_clk_i
  -- NOTE: The Intel F-Tile Ethernet Hard IP User Guide says these signals are asynchronous.
  --       It is not clear how to safely capture, extend, and synchronize a pulse when there is not a clear source clock domain.
  --       For now, the assumption is that these status signals have hysteresis or are otherwise impossible to miss.
  --       E.g. if a lock deasserts, it stays deasserted until the next reset.
  --       If it is possible to miss a pulse on one of the status signals, the assumption is that it is inconsequential to MAC operations
  --       E.g. local/remote_fault_status are available via configuration registers and have minimal impact on design operations
  mac_status_slv_async(0)  <= i_rst_ack_n;
  mac_status_slv_async(1)  <= i_tx_rst_ack_n;
  mac_status_slv_async(2)  <= i_rx_rst_ack_n;
  mac_status_slv_async(3)  <= i_sys_pll_locked;
  mac_status_slv_async(4)  <= i_cdr_lock;
  mac_status_slv_async(5)  <= i_tx_pll_locked;
  mac_status_slv_async(6)  <= i_tx_lanes_stable;
  mac_status_slv_async(7)  <= i_rx_pcs_ready;
  mac_status_slv_async(8)  <= i_rx_block_lock;
  mac_status_slv_async(9)  <= i_rx_am_lock;
  mac_status_slv_async(10) <= i_rx_pcs_fully_aligned;


  mac_status_sync : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => false,
    g_width     => mac_status_slv_async'length
  )
  port map(
    clk_i     => i_aximm_clk,
    rst_n_a_i => '1',
    d_i       => mac_status_slv_async,
    q_o       => mac_status_slv_sync
  );

  i_rst_ack_n_aximm_clk_sync            <=  mac_status_slv_sync(0);
  i_tx_rst_ack_n_aximm_clk_sync         <=  mac_status_slv_sync(1);
  i_rx_rst_ack_n_aximm_clk_sync         <=  mac_status_slv_sync(2);
  i_sys_pll_locked_aximm_clk_sync       <=  mac_status_slv_sync(3);
  i_cdr_lock_aximm_clk_sync             <=  mac_status_slv_sync(4);
  i_tx_pll_locked_aximm_clk_sync        <=  mac_status_slv_sync(5);
  i_tx_lanes_stable_aximm_clk_sync      <=  mac_status_slv_sync(6);
  i_rx_pcs_ready_aximm_clk_sync         <=  mac_status_slv_sync(7);
  i_rx_block_lock_aximm_clk_sync        <=  mac_status_slv_sync(8);
  i_rx_am_lock_aximm_clk_sync           <=  mac_status_slv_sync(9);
  i_rx_pcs_fully_aligned_aximm_clk_sync <=  mac_status_slv_sync(10);


  ip_resets_ack_slv(0)                  <= i_rst_ack_n_aximm_clk_sync;
  ip_resets_ack_slv(1)                  <= i_tx_rst_ack_n_aximm_clk_sync;
  ip_resets_ack_slv(2)                  <= i_rx_rst_ack_n_aximm_clk_sync;
  ip_resets_ack_slv(31 downto 3)        <= (others=>'0');

  ip_resets_tx_stats_slv(0)             <= i_sys_pll_locked_aximm_clk_sync;
  ip_resets_tx_stats_slv(1)             <= i_tx_pll_locked_aximm_clk_sync;
  ip_resets_tx_stats_slv(2)             <= i_tx_lanes_stable_aximm_clk_sync;
  ip_resets_tx_stats_slv(31 downto 3)   <= (others=>'0');

  ip_resets_rx_stats_slv(0)             <= i_cdr_lock_aximm_clk_sync;
  ip_resets_rx_stats_slv(1)             <= i_rx_block_lock_aximm_clk_sync;
  ip_resets_rx_stats_slv(2)             <= i_rx_am_lock_aximm_clk_sync;
  ip_resets_rx_stats_slv(3)             <= i_rx_pcs_fully_aligned_aximm_clk_sync;
  ip_resets_rx_stats_slv(4)             <= i_rx_pcs_ready_aximm_clk_sync;
  ip_resets_rx_stats_slv(31 downto 5)   <= (others=>'0');

  eth_mac_ip_adapter_regs : entity siriushdl.eth_mac_ip_adapter_cheby_1_0
    port map(
      aclk                 => i_aximm_clk,
      areset_n             => not(i_aximm_reset),

      awvalid              => i_aximm_c_to_w.awvalid,
      awaddr               => std_logic_vector(i_aximm_c_to_w.awaddr(4 downto 2)),
      awprot               => i_aximm_c_to_w.awprot,
      wvalid               => i_aximm_c_to_w.wvalid,
      wdata                => i_aximm_c_to_w.wdata,
      wstrb                => i_aximm_c_to_w.wstrb,
      bready               => i_aximm_c_to_w.bready,
      arvalid              => i_aximm_c_to_w.arvalid,
      araddr               => std_logic_vector(i_aximm_c_to_w.araddr(4 downto 2)),
      arprot               => i_aximm_c_to_w.arprot,
      rready               => i_aximm_c_to_w.rready,

      awready              => o_aximm_w_to_c.awready,
      wready               => o_aximm_w_to_c.wready,
      bvalid               => o_aximm_w_to_c.bvalid,
      bresp                => o_aximm_w_to_c.bresp,
      arready              => o_aximm_w_to_c.arready,
      rvalid               => o_aximm_w_to_c.rvalid,
      rdata                => o_aximm_w_to_c.rdata,
      rresp                => o_aximm_w_to_c.rresp,
    
      -- AXI-4 lite bus ip_resets
      ip_resets_awvalid_o   => ip_resets_aximm_c_to_w.awvalid,
      unsigned(ip_resets_awaddr_o) => ip_resets_aximm_c_to_w.awaddr(2 downto 2),
      ip_resets_awprot_o    => ip_resets_aximm_c_to_w.awprot,
      ip_resets_wvalid_o    => ip_resets_aximm_c_to_w.wvalid,
      ip_resets_wdata_o     => ip_resets_aximm_c_to_w.wdata,
      ip_resets_wstrb_o     => ip_resets_aximm_c_to_w.wstrb,
      ip_resets_bready_o    => ip_resets_aximm_c_to_w.bready,
      ip_resets_arvalid_o   => ip_resets_aximm_c_to_w.arvalid,
      unsigned(ip_resets_araddr_o) => ip_resets_aximm_c_to_w.araddr(2 downto 2),
      ip_resets_arprot_o    => ip_resets_aximm_c_to_w.arprot,
      ip_resets_rready_o    => ip_resets_aximm_c_to_w.rready,

      ip_resets_awready_i   => ip_resets_aximm_w_to_c.awready,
      ip_resets_wready_i    => ip_resets_aximm_w_to_c.wready,
      ip_resets_bvalid_i    => ip_resets_aximm_w_to_c.bvalid,
      ip_resets_bresp_i     => ip_resets_aximm_w_to_c.bresp,
      ip_resets_arready_i   => ip_resets_aximm_w_to_c.arready,
      ip_resets_rvalid_i    => ip_resets_aximm_w_to_c.rvalid,
      ip_resets_rdata_i     => ip_resets_aximm_w_to_c.rdata,
      ip_resets_rresp_i     => ip_resets_aximm_w_to_c.rresp,

      -- REG ip_reset_acks
      ip_reset_acks_i       => ip_resets_ack_slv,
    
      -- REG ip_tx_stats
      ip_tx_stats_i        => ip_resets_tx_stats_slv,
    
      -- REG ip_rx_stats
      ip_rx_stats_i        => ip_resets_rx_stats_slv,

      -- REG data_path_ctrl
      data_path_ctrl_tx_data_path_en_o  => ip_resets_tx_data_path_en,
      data_path_ctrl_rx_data_path_en_o  => ip_resets_rx_data_path_en,

      -- REG avl_bus_ctrl
      avl_bus_ctrl_avl_byte_en_inv_o => o_avl_byte_en_inv,

      -- REG xcvr_regs_ctrl
      xcvr_regs_ctrl_xcvr_select_o => o_xcvr_regs_select,
      xcvr_regs_ctrl_avl_addr_ext_o => o_xcvr_regs_addr_ext
    );

  ip_reset_controller : entity siriushdl.aximm_reset_1_0
    generic map(
      g_pipereset             => (others=>0),
      g_num_reset_outputs     => 5
    )
    port map(
      i_aximm_clk             => i_aximm_clk,
      i_aximm_reset           => i_aximm_reset,
      i_aximm_c_to_w          => ip_resets_aximm_c_to_w,
      o_aximm_w_to_c          => ip_resets_aximm_w_to_c,
    
      i_reset_clk             => ip_reset_clks_slv,
      o_reset                 => ip_resets_slv
    );

  ip_reset_clks_slv(0) <= i_aximm_clk;
  ip_reset_clks_slv(1) <= i_aximm_clk;
  ip_reset_clks_slv(2) <= i_aximm_clk;
  ip_reset_clks_slv(3) <= i_aximm_clk;
  ip_reset_clks_slv(4) <= i_tx_clk;
  
  o_reconfig_reset <= ip_resets_slv(0); -- reconfig_reset is active high
  o_arst_n         <= not(ip_resets_slv(1));
  o_tx_arst_n      <= not(ip_resets_slv(2));
  o_rx_arst_n      <= not(ip_resets_slv(3));

  p_mac_tx_clk_sync : process(i_tx_clk)
  begin
    if(i_tx_clk'event and i_tx_clk='1') then
        mac_tx_clk_srst0 <= ip_resets_slv(4);
        mac_tx_clk_srst1 <= mac_tx_clk_srst0;
        mac_tx_clk_srst2 <= mac_tx_clk_srst1;
    end if;
  end process;

  o_mac_tx_clk_srst <= mac_tx_clk_srst2; 
    
  -----------------------------
  -- TX
  -----------------------------
  o_tx_mac_ready <= i_tx_mac_ready;

  tx_data_path_en_sync : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => false,
    g_width     => 1
  )
  port map(
    clk_i     => i_tx_clk,
    rst_n_a_i => '1',
    d_i(0)    => ip_resets_tx_data_path_en,
    q_o(0)    => ip_resets_tx_data_path_en_tx_clk_sync 
  );

  gen_tx_seg_bus_if_regs : if(g_tx_seg_bus_if_regs) generate
  begin
    p_tx_if_ctrl_xlat : process(i_tx_clk, i_tx_clk_arst)
      procedure reset is
      begin
        o_tx_mac_valid     <= '0';
        o_tx_mac_inframe   <= (others=>'0');
        o_tx_mac_eop_empty <= (others=>'0');
        o_tx_mac_error     <= (others=>'0');
        o_tx_mac_skip_crc  <= (others=>'0');
      end procedure;
    begin
      if(arst0_srst1='0' and i_tx_clk_arst=rst_act_lvl) then
         reset;
      elsif(i_tx_clk'event and i_tx_clk='1') then
        if(arst0_srst1='1' and i_tx_clk_srst=rst_act_lvl) then
          reset;
        else
          -- The significance of the IP's interface flows from right to left byte-wise.
          -- Within each byte, significance is left to right.
          -- E.g. The first transmitted byte of the IP's interface is o_tx_mac_data[7:0]
          --
          -- The significance of the internal seg_bus_if_record flows from left to right byte-wise.
          -- Within each byte, significance is left to right.
          -- E.g. The first transmitted byte of the seg_bus_if_record is data[frag_15][63:0]
          if(ip_resets_tx_data_path_en_tx_clk_sync='1') then
            -- valid
            o_tx_mac_valid <= i_tx_mac_seg_bus_if.seg_bus.valid;

            for seg in 0 to num_segs-1 loop
              -- inframe
              o_tx_mac_inframe(seg) <= i_tx_mac_seg_bus_if.seg_bus.inframe(num_segs-1-seg);
              -- eop_empty
              o_tx_mac_eop_empty((seg+1)*eop_empty_bits-1 downto seg*eop_empty_bits) <= i_tx_mac_seg_bus_if.seg_bus.eop_empty(num_segs-1-seg)(eop_empty_bits-1 downto 0);
              -- status/error control
              o_tx_mac_error(seg) <= i_tx_mac_seg_bus_if.error(num_segs-1-seg);
              o_tx_mac_skip_crc(seg) <= i_tx_mac_seg_bus_if.skip_crc(num_segs-1-seg);
            end loop;
          else
            -- Don't signal to the MAC IP until it is ready
            -- valid
            o_tx_mac_valid <= '0';

            for seg in 0 to num_segs-1 loop
              -- inframe
              o_tx_mac_inframe(seg) <= '0';
              -- eop_empty
              o_tx_mac_eop_empty((seg+1)*eop_empty_bits-1 downto seg*eop_empty_bits) <= (others=>'0');
              -- status/error control
              o_tx_mac_error(seg) <= '0';
              o_tx_mac_skip_crc(seg) <= '0';
            end loop;
          end if;
        end if;
      end if;
    end process;

    -- Don't bother resetting data since it is always accompanied by control signals that are reset
    p_tx_if_data_xlat : process(i_tx_clk)
      variable v_tx_seg_bus_if_byte                 : std_logic_vector(7 downto 0);
    begin
      if(i_tx_clk'event and i_tx_clk='1') then
        -- The significance of the IP's interface flows from right to left byte-wise.
        -- Within each byte, significance is left to right.
        -- E.g. The first transmitted byte of the IP's interface is o_tx_mac_data[7:0]
        --
        -- The significance of the internal seg_bus_if_record flows from left to right byte-wise.
        -- Within each byte, significance is left to right.
        -- E.g. The first transmitted byte of the seg_bus_if_record is data[frag_15][63:0]
        if(ip_resets_tx_data_path_en_tx_clk_sync='1') then
          for seg in 0 to num_segs-1 loop
            -- data
            for byte in 0 to seg_width_bytes-1 loop
              v_tx_seg_bus_if_byte := i_tx_mac_seg_bus_if.seg_bus.data(num_segs-1-seg)((seg_width_bytes-byte)*8-1 downto (seg_width_bytes-byte-1)*8); -- @suppress "Superfluous reset: 'v_tx_seg_bus_if_byte' is not a register"
              o_tx_mac_data((seg*seg_width_bytes+byte+1)*8-1 downto (seg*seg_width_bytes+byte)*8) <= v_tx_seg_bus_if_byte;
            end loop;
          end loop;
        else
          for seg in 0 to num_segs-1 loop
            -- data
            for byte in 0 to seg_width_bytes-1 loop
              o_tx_mac_data((seg*seg_width_bytes+byte+1)*8-1 downto (seg*seg_width_bytes+byte)*8) <= (others=>'0');
            end loop;
          end loop;
        end if;
      end if;
    end process;
  else generate
  begin
    -- valid
    o_tx_mac_valid <= i_tx_mac_seg_bus_if.seg_bus.valid;
    gen_seg_bus_segments : for seg in num_segs-1 downto 0 generate
    begin
      -- The significance of the IP's interface flows from right to left byte-wise.
      -- Within each byte, significance is left to right.
      -- E.g. The first transmitted byte of the IP's interface is o_tx_mac_data[7:0]
      --
      -- The significance of the internal seg_bus_if_record flows from left to right byte-wise.
      -- Within each byte, significance is left to right.
      -- E.g. The first transmitted byte of the seg_bus_if_record is data[frag_15][63:0]
      -- inframe
      o_tx_mac_inframe(seg) <= i_tx_mac_seg_bus_if.seg_bus.inframe(num_segs-1-seg);
      -- eop_empty
      o_tx_mac_eop_empty((seg+1)*eop_empty_bits-1 downto seg*eop_empty_bits) <= i_tx_mac_seg_bus_if.seg_bus.eop_empty(num_segs-1-seg)(eop_empty_bits-1 downto 0);
      -- status/error control
      o_tx_mac_error(seg) <= i_tx_mac_seg_bus_if.error(num_segs-1-seg);
      o_tx_mac_skip_crc(seg) <= i_tx_mac_seg_bus_if.skip_crc(num_segs-1-seg);
      -- data
      gen_data_bytes : for byte in 0 to seg_width_bytes-1 generate
        signal tx_seg_bus_if_byte : std_logic_vector(7 downto 0);
      begin
        tx_seg_bus_if_byte <= i_tx_mac_seg_bus_if.seg_bus.data(num_segs-1-seg)((seg_width_bytes-byte)*8-1 downto (seg_width_bytes-byte-1)*8); -- @suppress "Superfluous reset: 'v_tx_seg_bus_if_byte' is not a register"
        o_tx_mac_data((seg*seg_width_bytes+byte+1)*8-1 downto (seg*seg_width_bytes+byte)*8) <= tx_seg_bus_if_byte;
      end generate;
    end generate;
  end generate;

  -----------------------------
  -- RX
  -----------------------------

  rx_data_path_en_sync : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => false,
    g_width     => 1
  )
  port map(
    clk_i     => i_rx_clk,
    rst_n_a_i => '1',
    d_i(0)    => ip_resets_rx_data_path_en,
    q_o(0)    => ip_resets_rx_data_path_en_rx_clk_sync 
  );

  gen_rx_seg_bus_if_regs : if(g_rx_seg_bus_if_regs) generate
  begin
    p_rx_if_ctrl_xlat : process(i_rx_clk, i_rx_clk_arst)
      procedure reset is
      begin
        seg_bus_if_ctrl_null(rx_mac_seg_bus_if_ctrl);
        rx_mac_seg_bus_if_fcs_error <= (others=>'0');
        rx_mac_seg_bus_if_error     <= (others=>(others=>'0'));
        rx_mac_seg_bus_if_status    <= (others=>(others=>'0'));
      end procedure;
    begin
      if(arst0_srst1='0' and i_rx_clk_arst=rst_act_lvl) then
        reset;
      elsif(i_rx_clk'event and i_rx_clk='1') then
        if(arst0_srst1='1' and i_rx_clk_srst=rst_act_lvl) then
          reset;
        else
          -- The significance of the IP's interface flows from right to left byte-wise.
          -- Within each byte, significance is left to right.
          -- E.g. The first received byte of the IP's interface is i_rx_mac_data[7:0]
          --
          -- The significance of the internal seg_bus_if_record flows from left to right byte-wise.
          -- Within each byte, significance is left to right.
          -- E.g. The first received byte of the seg_bus_if_record is data[frag_15][63:0]

          if(ip_resets_rx_data_path_en_rx_clk_sync='1') then
            -- valid
            rx_mac_seg_bus_if_ctrl.valid <= i_rx_mac_valid;

            for seg in 0 to num_segs-1 loop
              -- inframe
              rx_mac_seg_bus_if_ctrl.inframe(num_segs-1-seg) <= i_rx_mac_inframe(seg);
              -- eop_empty
              rx_mac_seg_bus_if_ctrl.eop_empty(num_segs-1-seg) <= i_rx_mac_eop_empty((seg+1)*eop_empty_bits-1 downto seg*eop_empty_bits);
              -- status
              rx_mac_seg_bus_if_fcs_error(num_segs-1-seg) <= i_rx_mac_fcs_error(seg);
              rx_mac_seg_bus_if_error(num_segs-1-seg)     <= i_rx_mac_error((seg+1)*2-1 downto seg*2);
              rx_mac_seg_bus_if_status(num_segs-1-seg)    <= i_rx_mac_status((seg+1)*3-1 downto seg*3);
            end loop;
          else
            -- Ignore all RX outputs from the MAC IP until the initialization phase is done
            seg_bus_if_ctrl_null(rx_mac_seg_bus_if_ctrl);
            rx_mac_seg_bus_if_fcs_error <= (others=>'0');
            rx_mac_seg_bus_if_error     <= (others=>(others=>'0'));
            rx_mac_seg_bus_if_status    <= (others=>(others=>'0'));
          end if;
        end if;
      end if;
    end process;

    p_rx_if_data_xlat : process(i_rx_clk)
      variable v_rx_seg_bus_if_byte : std_logic_vector(7 downto 0);
    begin
      if(i_rx_clk'event and i_rx_clk='1') then
        -- The significance of the IP's interface flows from right to left byte-wise.
        -- Within each byte, significance is left to right.
        -- E.g. The first received byte of the IP's interface is i_rx_mac_data[7:0]
        --
        -- The significance of the internal seg_bus_if_record flows from left to right byte-wise.
        -- Within each byte, significance is left to right.
        -- E.g. The first received byte of the seg_bus_if_record is data[frag_15][63:0]
        if(ip_resets_rx_data_path_en_rx_clk_sync='1') then
          for seg in 0 to num_segs-1 loop
            -- data
            for byte in 0 to seg_width_bytes-1 loop
              v_rx_seg_bus_if_byte := i_rx_mac_data((seg*seg_width_bytes+byte+1)*8-1 downto (seg*seg_width_bytes+byte)*8); -- @suppress "Superfluous reset: 'v_rx_seg_bus_if_byte' is not a register"
              rx_mac_seg_bus_if_data(num_segs-1-seg)((seg_width_bytes-byte)*8-1 downto (seg_width_bytes-byte-1)*8) <= v_rx_seg_bus_if_byte;
            end loop;
          end loop;
        else
          -- Ignore all RX outputs from the MAC IP until the initialization phase is done
          rx_mac_seg_bus_if_data <= (others=>(others=>'0'));
        end if;
      end if;
    end process;
  else generate
  begin
    -- valid
    rx_mac_seg_bus_if_ctrl.valid <= i_rx_mac_valid;
    gen_seg_bus_segments : for seg in num_segs-1 downto 0 generate
    begin
      -- The significance of the IP's interface flows from right to left byte-wise.
      -- Within each byte, significance is left to right.
      -- E.g. The first received byte of the IP's interface is i_rx_mac_data[7:0]
      --
      -- The significance of the internal seg_bus_if_record flows from left to right byte-wise.
      -- Within each byte, significance is left to right.
      -- E.g. The first received byte of the seg_bus_if_record is data[frag_15][63:0]
      -- inframe
      rx_mac_seg_bus_if_ctrl.inframe(num_segs-1-seg) <= i_rx_mac_inframe(seg);
      -- eop_empty
      rx_mac_seg_bus_if_ctrl.eop_empty(num_segs-1-seg) <= i_rx_mac_eop_empty((seg+1)*eop_empty_bits-1 downto seg*eop_empty_bits);
      -- status
      rx_mac_seg_bus_if_fcs_error(num_segs-1-seg) <= i_rx_mac_fcs_error(seg);
      rx_mac_seg_bus_if_error(num_segs-1-seg)     <= i_rx_mac_error((seg+1)*2-1 downto seg*2);
      rx_mac_seg_bus_if_status(num_segs-1-seg)    <= i_rx_mac_status((seg+1)*3-1 downto seg*3);
      -- data
      gen_data_bytes : for byte in 0 to seg_width_bytes-1 generate
        signal rx_seg_bus_if_byte : std_logic_vector(7 downto 0);
      begin
        rx_seg_bus_if_byte <= i_rx_mac_data((seg*seg_width_bytes+byte+1)*8-1 downto (seg*seg_width_bytes+byte)*8); -- @suppress "Superfluous reset: 'v_rx_seg_bus_if_byte' is not a register"
        rx_mac_seg_bus_if_data(num_segs-1-seg)((seg_width_bytes-byte)*8-1 downto (seg_width_bytes-byte-1)*8) <= rx_seg_bus_if_byte;
      end generate;
    end generate;
  end generate;

  -- Assign RX outputs
  o_rx_mac_seg_bus_if.seg_bus.valid     <= rx_mac_seg_bus_if_ctrl.valid;
  o_rx_mac_seg_bus_if.seg_bus.inframe   <= rx_mac_seg_bus_if_ctrl.inframe;
  o_rx_mac_seg_bus_if.seg_bus.eop_empty <= rx_mac_seg_bus_if_ctrl.eop_empty;
  o_rx_mac_seg_bus_if.seg_bus.data      <= rx_mac_seg_bus_if_data;
  o_rx_mac_seg_bus_if.fcs_error         <= rx_mac_seg_bus_if_fcs_error;
  o_rx_mac_seg_bus_if.error             <= rx_mac_seg_bus_if_error;
  o_rx_mac_seg_bus_if.status            <= rx_mac_seg_bus_if_status;


end architecture;
