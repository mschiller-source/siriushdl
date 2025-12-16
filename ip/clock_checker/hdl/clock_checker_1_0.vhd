--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  clock_checker_1_0
-- Created by: Matthew Schiller
-- Created on: July 25, 2024
-- Description: Provides counters on primary clock domains, which can be used to verify clocks
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.clock_checker_cheby_1_0_consts_pkg.all;
library cern_general_cores;

entity clock_checker_1_0 is
  port (
    i_aximm_clk             : in    std_logic;
    i_aximm_reset           : in    std_logic; -- positive asserted reset!
    i_aximm_c_to_w          : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
    o_aximm_w_to_c          : out   t_axi_mm_lite32_w_to_c;

    i_dsp_pll_lock          : in std_logic;
    i_dsp625_pll_lock       : in std_logic;
    i_jesd_fpga_pll_lock    : in std_logic;
    i_sys_pll_lock          : in std_logic_vector(3 downto 0);
    i_jesd_locked_to_ref    : in std_logic_vector(1 downto 0);
    i_jesd_locked_to_data   : in std_logic_vector(1 downto 0);
    i_dsp_clk               : in std_logic;
    i_jesd_xcvr_clk         : in std_logic_vector(1 downto 0);
    i_jesd_frame_clk        : in std_logic;
    i_ddra_clk              : in std_logic;
    i_ddrb_clk              : in std_logic;
    i_dsp625_clk            : in std_logic;   
    i_eth_mac_0_tx_pll_lock : in std_logic;
    i_eth_mac_0_tx_clk      : in std_logic;
    i_eth_mac_1_tx_pll_lock : in std_logic;
    i_eth_mac_1_tx_clk      : in std_logic
  );
end clock_checker_1_0;

architecture clock_checker_1_0_arch of clock_checker_1_0 is
signal axi_counter                  : unsigned(31 downto 0);
signal dsp_counter                  : unsigned(31 downto 0);
signal dsp_counter625               : unsigned(31 downto 0);
signal frame_counter                : unsigned(31 downto 0);
signal xcvrA_counter                : unsigned(31 downto 0);
signal xcvrB_counter                : unsigned(31 downto 0);

signal dsp_counter_axi_clk          : std_logic_vector(31 downto 0);
signal dsp_counter625_axi_clk       : std_logic_vector(31 downto 0);
signal dsp_counter_cc_ready         : std_logic;
signal dsp_counter625_cc_ready      : std_logic;

signal jesd_frame_counter_axi_clk   : std_logic_vector(31 downto 0);
signal frame_counter_cc_ready       : std_logic;

signal jesdA_xcvr_axi_clk           : std_logic_vector(31 downto 0);
signal jesdB_xcvr_axi_clk           : std_logic_vector(31 downto 0);

signal PLLStatus_axi_clk            : std_logic_vector(31 downto 0);
signal xcvrA_counter_cc_ready       : std_logic;
signal xcvrB_counter_cc_ready       : std_logic;

signal ddra_counter                 : unsigned(31 downto 0);
signal ddrb_counter                 : unsigned(31 downto 0);
signal ddra_counter_cc_ready        : std_logic;
signal ddrb_counter_cc_ready        : std_logic;
signal ddracnt_axi_clk              : std_logic_vector(31 downto 0);
signal ddrbcnt_axi_clk              : std_logic_vector(31 downto 0);
signal eth_mac_0_tx_counter         : unsigned(31 downto 0);
signal eth_mac_1_tx_counter         : unsigned(31 downto 0);
signal eth_mac_0_tx_counter_cc_ready: std_logic;
signal eth_mac_1_tx_counter_cc_ready: std_logic;
signal eth_mac_0_tx_cnt_axi_clk     : std_logic_vector(31 downto 0);
signal eth_mac_1_tx_cnt_axi_clk     : std_logic_vector(31 downto 0);
signal reset_frame_clk              : std_logic;
signal reset_dsp                    : std_logic;
signal reset_dsp625                 : std_logic;
signal reset_xcvr_clk               : std_logic_vector(1 downto 0);
signal reset_ddra_clk               : std_logic;
signal reset_ddrb_clk               : std_logic;
signal reset_eth_mac_0_tx_clk       : std_logic;
signal reset_eth_mac_1_tx_clk       : std_logic;
signal reset_aximm_c_to_w       : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal reset_aximm_w_to_c       : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;
begin

aximm_reset_1_0_inst : entity work.aximm_reset_1_0
  generic map(
    g_pipereset         => (others => 0),
    g_num_reset_outputs => 9
  )
  port map(
    i_aximm_clk    => i_aximm_clk,
    i_aximm_reset  => i_aximm_reset,
    i_aximm_c_to_w => reset_aximm_c_to_w,
    o_aximm_w_to_c => reset_aximm_w_to_c,
    i_reset_clk(0) => i_dsp_clk,
    i_reset_clk(1) => i_jesd_frame_clk,
    i_reset_clk(3 downto 2) => i_jesd_xcvr_clk,
    i_reset_clk(4) => i_ddra_clk,
    i_reset_clk(5) => i_ddrb_clk,
    i_reset_clk(6) => i_eth_mac_0_tx_clk,
    i_reset_clk(7) => i_eth_mac_1_tx_clk,
    i_reset_clk(8) => i_dsp625_clk,

    o_reset(0)     => reset_dsp,
    o_reset(1)     => reset_frame_clk,
    o_reset(3 downto 2)     => reset_xcvr_clk,
    o_reset(4)     => reset_ddra_clk,
    o_reset(5)     => reset_ddrb_clk,
    o_reset(6)     => reset_eth_mac_0_tx_clk,
    o_reset(7)     => reset_eth_mac_1_tx_clk,
    o_reset(8)     => reset_dsp625
  );



axi_cheby_inst : entity work.clock_checker_cheby_1_0
  port map(
    aclk                => i_aximm_clk,
    areset_n            => not(i_aximm_reset),
    awvalid             => i_aximm_c_to_w.awvalid,
    awready             => o_aximm_w_to_c.awready,
    awaddr              => std_logic_vector(i_aximm_c_to_w.awaddr(5 downto 2)),
    awprot              => i_aximm_c_to_w.awprot,
    wvalid              => i_aximm_c_to_w.wvalid,
    wready              => o_aximm_w_to_c.wready,
    wdata               => i_aximm_c_to_w.wdata,
    wstrb               => i_aximm_c_to_w.wstrb,
    bvalid              => o_aximm_w_to_c.bvalid,
    bready              => i_aximm_c_to_w.bready,
    bresp               => o_aximm_w_to_c.bresp,
    arvalid             => i_aximm_c_to_w.arvalid,
    arready             => o_aximm_w_to_c.arready,
    araddr              => std_logic_vector(i_aximm_c_to_w.araddr(5 downto 2)),
    arprot              => i_aximm_c_to_w.arprot,
    rvalid              => o_aximm_w_to_c.rvalid,
    rready              => i_aximm_c_to_w.rready,
    rdata               => o_aximm_w_to_c.rdata,
    rresp               => o_aximm_w_to_c.rresp,
        -- DSP PLL status
    PLLStatus_i         => PLLStatus_axi_clk,
    ClockCount_AXI_i    => std_logic_vector(axi_counter),
    ClockCount_DSP_i    => dsp_counter_axi_clk,
    ClockCount_JESD_FRAME_i => jesd_frame_counter_axi_clk,
    ClockCount_JESDA_XCVR_i => jesdA_xcvr_axi_clk,
    ClockCount_Eth_MAC_0_TX_CLK_i => eth_mac_0_tx_cnt_axi_clk,
    ClockCount_Eth_MAC_1_TX_CLK_i => eth_mac_1_tx_cnt_axi_clk,

    ClockCount_DDRA_i => ddracnt_axi_clk,
    ClockCount_DDRB_i => ddrbcnt_axi_clk,
    ClkCntReset_awvalid_o                => reset_aximm_c_to_w.awvalid,
    ClkCntReset_awready_i                => reset_aximm_w_to_c.awready,
    unsigned(ClkCntReset_awaddr_o)       => reset_aximm_c_to_w.awaddr(2 downto 2),
    ClkCntReset_awprot_o                 => reset_aximm_c_to_w.awprot,
    ClkCntReset_wvalid_o                 => reset_aximm_c_to_w.wvalid,
    ClkCntReset_wready_i                 => reset_aximm_w_to_c.wready,
    ClkCntReset_wdata_o                  => reset_aximm_c_to_w.wdata,
    ClkCntReset_wstrb_o                  => reset_aximm_c_to_w.wstrb,
    ClkCntReset_bvalid_i                 => reset_aximm_w_to_c.bvalid,
    ClkCntReset_bready_o                 => reset_aximm_c_to_w.bready,
    ClkCntReset_bresp_i                  => reset_aximm_w_to_c.bresp,
    ClkCntReset_arvalid_o                => reset_aximm_c_to_w.arvalid,
    ClkCntReset_arready_i                => reset_aximm_w_to_c.arready,
    unsigned(ClkCntReset_araddr_o)       => reset_aximm_c_to_w.araddr(2 downto 2),
    ClkCntReset_arprot_o                 => reset_aximm_c_to_w.arprot,
    ClkCntReset_rvalid_i                 => reset_aximm_w_to_c.rvalid,
    ClkCntReset_rready_o                 => reset_aximm_c_to_w.rready,
    ClkCntReset_rdata_i                  => reset_aximm_w_to_c.rdata,
    ClkCntReset_rresp_i                  => reset_aximm_w_to_c.rresp,
    ClockCount_DSP_CLK625_i              => dsp_counter625_axi_clk,
    ClockCount_JESDB_XCVR_i => jesdB_xcvr_axi_clk
  );
PLLStatus_axi_clk(31 downto c_CLOCK_CHECKER_PLLSTATUS_DSP_CLK625_PLL_LOCK_OFFSET+1) <= (others => '0');

axi_cnt : process (i_aximm_clk)
begin
    if rising_edge(i_aximm_clk) then
        axi_counter <= axi_counter + 1;
    end if;
end process axi_cnt;
dsp_cnt : process (i_dsp_clk)
begin
    if rising_edge(i_dsp_clk) then
        dsp_counter <= dsp_counter + 1;
    end if;
end process dsp_cnt;
ddra_cnt : process (i_ddra_clk)
begin
    if rising_edge(i_ddra_clk) then
        ddra_counter <= ddra_counter + 1;
    end if;
end process ddra_cnt;
ddrb_cnt : process (i_ddrb_clk)
begin
    if rising_edge(i_ddrb_clk) then
        ddrb_counter <= ddrb_counter + 1;
    end if;
end process ddrb_cnt;

eth_mac_0_tx_cnt : process (i_eth_mac_0_tx_clk)
begin
    if rising_edge(i_eth_mac_0_tx_clk) then
        eth_mac_0_tx_counter <= eth_mac_0_tx_counter + 1;
    end if;
end process eth_mac_0_tx_cnt;

eth_mac_1_tx_cnt : process (i_eth_mac_1_tx_clk)
begin
    if rising_edge(i_eth_mac_1_tx_clk) then
        eth_mac_1_tx_counter <= eth_mac_1_tx_counter + 1;
    end if;
end process eth_mac_1_tx_cnt;

dsp625_clk_cnt : process (i_dsp625_clk)
begin
    if rising_edge(i_dsp625_clk) then
        dsp_counter625 <= dsp_counter625 + 1;
    end if;
end process dsp625_clk_cnt;


dsp_counter_cc : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => dsp_counter'length
  )
  port map(
    i_clkA                    => i_dsp_clk,
    i_reset_clkA              => reset_dsp,
    i_data_clkA               => std_logic_vector(dsp_counter),
    i_data_valid_clkA         => dsp_counter_cc_ready,
    o_data_ready_clkA         => dsp_counter_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => dsp_counter_axi_clk,
    o_data_valid              => open
  );
dsp625_counter_cc : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => dsp_counter'length
  )
  port map(
    i_clkA                    => i_dsp625_clk,
    i_reset_clkA              => reset_dsp625,
    i_data_clkA               => std_logic_vector(dsp_counter625),
    i_data_valid_clkA         => dsp_counter625_cc_ready,
    o_data_ready_clkA         => dsp_counter625_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => dsp_counter625_axi_clk,
    o_data_valid              => open
  );

frame_cnt : process (i_jesd_frame_clk)
begin
    if rising_edge(i_jesd_frame_clk) then
        frame_counter   <= frame_counter + 1;
    end if;
end process frame_cnt;

frame_counter_cc : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => dsp_counter'length
  )
  port map(
    i_clkA                    => i_jesd_frame_clk,
    i_reset_clkA              => reset_frame_clk,
    i_data_clkA               => std_logic_vector(frame_counter),
    i_data_valid_clkA         => frame_counter_cc_ready,
    o_data_ready_clkA         => frame_counter_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => jesd_frame_counter_axi_clk,
    o_data_valid              => open
  );


xcvr_cntA : process (i_jesd_xcvr_clk(0))
begin
    if rising_edge(i_jesd_xcvr_clk(0)) then
        xcvrA_counter   <= xcvrA_counter + 1;
    end if;
end process xcvr_cntA;
xcvr_cntB : process (i_jesd_xcvr_clk(1))
begin
    if rising_edge(i_jesd_xcvr_clk(1)) then
        xcvrB_counter   <= xcvrB_counter + 1;
    end if;
end process xcvr_cntB;


xcvrA_counter_cc : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => xcvrA_counter'length
  )
  port map(
    i_clkA                    => i_jesd_xcvr_clk(0),
    i_reset_clkA              => reset_xcvr_clk(0),
    i_data_clkA               => std_logic_vector(xcvrA_counter),
    i_data_valid_clkA         => xcvrA_counter_cc_ready,
    o_data_ready_clkA         => xcvrA_counter_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => jesdA_xcvr_axi_clk,
    o_data_valid              => open
  );
xcvrB_counter_cc : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => xcvrB_counter'length
  )
  port map(
    i_clkA                    => i_jesd_xcvr_clk(1),
    i_reset_clkA              => reset_xcvr_clk(1),
    i_data_clkA               => std_logic_vector(xcvrB_counter),
    i_data_valid_clkA         => xcvrB_counter_cc_ready,
    o_data_ready_clkA         => xcvrB_counter_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => jesdB_xcvr_axi_clk,
    o_data_valid              => open
  );

ddra_counter_cc : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => ddra_counter'length
  )
  port map(
    i_clkA                    => i_ddra_clk,
    i_reset_clkA              => reset_ddra_clk,
    i_data_clkA               => std_logic_vector(ddra_counter),
    i_data_valid_clkA         => ddra_counter_cc_ready,
    o_data_ready_clkA         => ddra_counter_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => ddracnt_axi_clk,
    o_data_valid              => open
  );

ddrb_counter_cc : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => ddrb_counter'length
  )
  port map(
    i_clkA                    => i_ddrb_clk,
    i_reset_clkA              => reset_ddrb_clk,
    i_data_clkA               => std_logic_vector(ddrb_counter),
    i_data_valid_clkA         => ddrb_counter_cc_ready,
    o_data_ready_clkA         => ddrb_counter_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => ddrbcnt_axi_clk,
    o_data_valid              => open
  );

eth_mac_0_tx_counter_cc : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => eth_mac_0_tx_counter'length
  )
  port map(
    i_clkA                    => i_eth_mac_0_tx_clk,
    i_reset_clkA              => reset_eth_mac_0_tx_clk,
    i_data_clkA               => std_logic_vector(eth_mac_0_tx_counter),
    i_data_valid_clkA         => eth_mac_0_tx_counter_cc_ready,
    o_data_ready_clkA         => eth_mac_0_tx_counter_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => eth_mac_0_tx_cnt_axi_clk,
    o_data_valid              => open
  );

eth_mac_1_tx_counter_cc : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => eth_mac_1_tx_counter'length
  )
  port map(
    i_clkA                    => i_eth_mac_1_tx_clk,
    i_reset_clkA              => reset_eth_mac_1_tx_clk,
    i_data_clkA               => std_logic_vector(eth_mac_1_tx_counter),
    i_data_valid_clkA         => eth_mac_1_tx_counter_cc_ready,
    o_data_ready_clkA         => eth_mac_1_tx_counter_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data                    => eth_mac_1_tx_cnt_axi_clk,
    o_data_valid              => open
  );

  dsp_pll_lock_cc : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => 1
    ) 
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i(0)    => i_dsp_pll_lock,
      q_o(0)    => PLLStatus_axi_clk(c_CLOCK_CHECKER_PLLSTATUS_DSPPLL_OFFSET)
    );

  jesd_fpga_pll_lock_cc : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => 1
    ) 
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i(0)    => i_jesd_fpga_pll_lock,
      q_o(0)    => PLLStatus_axi_clk(c_CLOCK_CHECKER_PLLSTATUS_JESDFPGAPLL_OFFSET)
    ) ;

  lock_ref_cc : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => i_jesd_locked_to_ref'length
    ) 
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i       => i_jesd_locked_to_ref,
      q_o       => PLLStatus_axi_clk(c_CLOCK_CHECKER_PLLSTATUS_JESDXCVRPLLLOCKREFB_OFFSET downto c_CLOCK_CHECKER_PLLSTATUS_JESDXCVRPLLLOCKREFA_OFFSET)
    );

  lock_data_cc : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => i_jesd_locked_to_data'length
    ) 
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i       => i_jesd_locked_to_data,
      q_o       => PLLStatus_axi_clk(c_CLOCK_CHECKER_PLLSTATUS_JESDXCVRPLLLOCKDATAB_OFFSET downto c_CLOCK_CHECKER_PLLSTATUS_JESDXCVRPLLLOCKDATAA_OFFSET)
    );

  syslock_data_cc : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => i_sys_pll_lock'length
    ) 
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i       => i_sys_pll_lock,
      q_o       => PLLStatus_axi_clk(c_CLOCK_CHECKER_PLLSTATUS_SYSLOCKD_OFFSET downto c_CLOCK_CHECKER_PLLSTATUS_SYSLOCKA_OFFSET)
    );

  eth_mac_0_tx_pll_lock_cc : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => 1
    ) 
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i(0)    => i_eth_mac_0_tx_pll_lock,
      q_o(0)    => PLLStatus_axi_clk(c_CLOCK_CHECKER_PLLSTATUS_ETH_MAC_0_TX_PLL_LOCK_OFFSET)
    );

  eth_mac_1_tx_pll_lock_cc : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => 1
    ) 
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i(0)    => i_eth_mac_1_tx_pll_lock,
      q_o(0)    => PLLStatus_axi_clk(c_CLOCK_CHECKER_PLLSTATUS_ETH_MAC_1_TX_PLL_LOCK_OFFSET)
    );
  dsp625_clk_pll_lock_cc : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => 1
    ) 
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i(0)    => i_dsp625_pll_lock,
      q_o(0)    => PLLStatus_axi_clk(c_CLOCK_CHECKER_PLLSTATUS_DSP_CLK625_PLL_LOCK_OFFSET)
    );
end architecture clock_checker_1_0_arch;

