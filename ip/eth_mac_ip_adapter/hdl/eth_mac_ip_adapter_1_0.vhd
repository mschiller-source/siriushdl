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

library cern_general_cores;

entity eth_mac_ip_adapter_1_0 is
  generic (
    arst0_srst1   : std_logic;
    rst_act_lvl   : std_logic;
    seg_bus_width : natural range 64 to 1024;
    num_segs      : natural range 1 to 16
  );
  port (
    --------------------
    -- System Clocks/Resets
    --------------------
    i_reconfig_clk                  : in std_logic; -- 100 MHz reconfig clk
    i_reconfig_clk_arst             : in std_logic; -- Main reset sync'd to reconfig clk 
    i_reconfig_clk_srst             : in std_logic; -- Main reset sync'd to reconfig clk 

    --------------------
    -- Sys IF
    --------------------
    -- Status (synchronous to reconfig_clk)
    o_mac_init_done                 : out std_logic;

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
  
  -- Reset logic
  signal settle_cnt                               : unsigned(10 downto 0);
  signal reset_state                              : t_reset_state; 
  signal mac_status_slv_async                     : std_logic_vector(10 downto 0);
  signal mac_status_slv_sync                      : std_logic_vector(10 downto 0);
  signal i_rst_ack_n_reconfig_clk_sync            : std_logic;
  signal i_tx_rst_ack_n_reconfig_clk_sync         : std_logic;
  signal i_rx_rst_ack_n_reconfig_clk_sync         : std_logic;
  signal i_sys_pll_locked_reconfig_clk_sync       : std_logic;
  signal i_cdr_lock_reconfig_clk_sync             : std_logic;
  signal i_tx_pll_locked_reconfig_clk_sync        : std_logic;
  signal i_tx_lanes_stable_reconfig_clk_sync      : std_logic;
  signal i_rx_pcs_ready_reconfig_clk_sync         : std_logic;
  signal i_rx_block_lock_reconfig_clk_sync        : std_logic;
  signal i_rx_am_lock_reconfig_clk_sync           : std_logic;
  signal i_rx_pcs_fully_aligned_reconfig_clk_sync : std_logic;
  signal mac_init_done_i                          : std_logic;
  signal mac_init_done_tx                         : std_logic;
  signal mac_init_done_rx                         : std_logic;

  signal o_tx_arst_n_i                            : std_logic;
  --signal o_tx_arst_n_i_sync                       : std_logic_vector(2 downto 0);
  signal o_rx_arst_n_i                            : std_logic;
  --signal o_rx_arst_n_i_sync                       : std_logic_vector(2 downto 0);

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
    clk_i     => i_reconfig_clk,
    rst_n_a_i => '1',
    d_i       => mac_status_slv_async,
    q_o       => mac_status_slv_sync
  );

  i_rst_ack_n_reconfig_clk_sync            <=  mac_status_slv_sync(0);
  i_tx_rst_ack_n_reconfig_clk_sync         <=  mac_status_slv_sync(1);
  i_rx_rst_ack_n_reconfig_clk_sync         <=  mac_status_slv_sync(2);
  i_sys_pll_locked_reconfig_clk_sync       <=  mac_status_slv_sync(3);
  i_cdr_lock_reconfig_clk_sync             <=  mac_status_slv_sync(4);
  i_tx_pll_locked_reconfig_clk_sync        <=  mac_status_slv_sync(5);
  i_tx_lanes_stable_reconfig_clk_sync      <=  mac_status_slv_sync(6);
  i_rx_pcs_ready_reconfig_clk_sync         <=  mac_status_slv_sync(7);
  i_rx_block_lock_reconfig_clk_sync        <=  mac_status_slv_sync(8);
  i_rx_am_lock_reconfig_clk_sync           <=  mac_status_slv_sync(9);
  i_rx_pcs_fully_aligned_reconfig_clk_sync <=  mac_status_slv_sync(10);

  
  p_rst_gen : process(i_reconfig_clk_arst, i_reconfig_clk)
    procedure reset is
  begin
      settle_cnt         <= (others=>'0');
      -- State
      reset_state        <= settle;
      -- Reset outputs
      o_arst_n           <= '0';
      o_tx_arst_n_i      <= '0';
      o_rx_arst_n_i      <= '0';
      o_reconfig_reset   <= '1'; -- active high reset
      -- System output
      mac_init_done_i    <= '0';
    end procedure;
  begin
    if(arst0_srst1='0' and i_reconfig_clk_arst=rst_act_lvl) then
       reset;
    elsif(i_reconfig_clk'event and i_reconfig_clk='1') then
      if(arst0_srst1='1' and i_reconfig_clk_srst=rst_act_lvl) then
        reset;
      else
        case(reset_state) is
          when settle =>
            o_reconfig_reset <= '0';
            o_tx_arst_n_i    <= '0';
            o_rx_arst_n_i    <= '0';
            o_arst_n         <= '0';
            mac_init_done_i  <= '0';
            -- Before reading the rst_ack_n signals from the MAC IP,
            -- wait additional time to ensure that the reset values have been correctly propagated 
            -- through the synchronizer chains to their initial states
            settle_cnt <= settle_cnt + 1;
            if(settle_cnt(10)='1') then 
              settle_cnt <= to_unsigned(0,settle_cnt'length);
              reset_state <= wait_for_main_rst_ack;
            end if;

          when wait_for_main_rst_ack =>
            o_arst_n          <= '0'; -- DEFAULT
            if(i_rst_ack_n_reconfig_clk_sync='0') then
              -- o_rst_n acknowledged --> deassert reset
              o_arst_n <= '1';
              reset_state <= wait_for_tx_rst_ack;
            end if;

          when wait_for_sys_pll_lock =>
            if(i_sys_pll_locked_reconfig_clk_sync='1') then
              -- PLL locked which means i_tx_clk and i_rx_clk should be valid now
              -- will be safe to deassert tx/rx_arst_n and synchronize to the tx/rx_clks now
              reset_state <= wait_for_rx_rst_ack;
            end if;

          when wait_for_tx_rst_ack =>
            o_tx_arst_n_i <= '0'; -- DEFAULT
            if(i_tx_rst_ack_n_reconfig_clk_sync='0') then
              -- o_tx_rst_n_i acknowledged --> deassert reset
              o_tx_arst_n_i <= '1';
              reset_state <= wait_for_rx_rst_ack;
            end if;

          when wait_for_rx_rst_ack =>
            o_rx_arst_n_i <= '0'; -- DEFAULT
            if(i_rx_rst_ack_n_reconfig_clk_sync='0') then
              -- o_rx_rst_n_i acknowledged --> deassert reset
              o_rx_arst_n_i <= '1';
              reset_state <= wait_for_ready;
            end if;

          when wait_for_ready =>
            if(i_sys_pll_locked_reconfig_clk_sync='1'       and
               i_cdr_lock_reconfig_clk_sync='1'             and
               i_tx_pll_locked_reconfig_clk_sync='1'        and
               i_tx_lanes_stable_reconfig_clk_sync='1'      and
               i_rx_pcs_ready_reconfig_clk_sync='1'         and
               i_rx_block_lock_reconfig_clk_sync='1'        and
               i_rx_am_lock_reconfig_clk_sync='1'           and
               i_rx_pcs_fully_aligned_reconfig_clk_sync='1'    ) then
              reset_state <= ready;
            end if;

          when ready =>
            mac_init_done_i <= '1';
            if(i_sys_pll_locked_reconfig_clk_sync='0'        or
               i_cdr_lock_reconfig_clk_sync='0'              or
               i_tx_pll_locked_reconfig_clk_sync='0'         or
               i_tx_lanes_stable_reconfig_clk_sync='0'       or
               i_rx_pcs_ready_reconfig_clk_sync='0'          or
               i_rx_block_lock_reconfig_clk_sync='0'         or
               i_rx_am_lock_reconfig_clk_sync='0'            or
               i_rx_pcs_fully_aligned_reconfig_clk_sync='0'    ) then
              mac_init_done_i <= '0';
              reset_state <= settle;
            end if;
        end case;
      end if;
    end if;
  end process;

  o_mac_init_done <= mac_init_done_i;

  -----------------------------
  -- TX
  -----------------------------
  o_tx_arst_n    <= o_tx_arst_n_i;
  o_tx_mac_ready <= i_tx_mac_ready;

  mac_init_done_tx_sync : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => false,
    g_width     => 1
  )
  port map(
    clk_i     => i_tx_clk,
    rst_n_a_i => '1',
    d_i(0)    => mac_init_done_i,
    q_o(0)    => mac_init_done_tx 
  );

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
        if(mac_init_done_tx='1') then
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
      if(mac_init_done_tx='1') then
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

  -----------------------------
  -- RX
  -----------------------------
  o_rx_arst_n <= o_rx_arst_n_i;

  mac_init_done_rx_sync : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => false,
    g_width     => 1
  )
  port map(
    clk_i     => i_rx_clk,
    rst_n_a_i => '1',
    d_i(0)    => mac_init_done_i,
    q_o(0)    => mac_init_done_rx 
  );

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

        if(mac_init_done_rx='1') then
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
      if(mac_init_done_rx='1') then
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

  -- Assign RX outputs
  o_rx_mac_seg_bus_if.seg_bus.valid     <= rx_mac_seg_bus_if_ctrl.valid;
  o_rx_mac_seg_bus_if.seg_bus.inframe   <= rx_mac_seg_bus_if_ctrl.inframe;
  o_rx_mac_seg_bus_if.seg_bus.eop_empty <= rx_mac_seg_bus_if_ctrl.eop_empty;
  o_rx_mac_seg_bus_if.seg_bus.data      <= rx_mac_seg_bus_if_data;
  o_rx_mac_seg_bus_if.fcs_error         <= rx_mac_seg_bus_if_fcs_error;
  o_rx_mac_seg_bus_if.error             <= rx_mac_seg_bus_if_error;
  o_rx_mac_seg_bus_if.status            <= rx_mac_seg_bus_if_status;


end architecture;