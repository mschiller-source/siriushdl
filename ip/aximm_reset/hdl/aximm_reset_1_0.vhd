--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  aximm_reset
-- Created by: Matthew Schiller
-- Created on: March 1, 2024
-- Description: Provides staged reset outputs on the target clock domain
-- Software controls reset staging from the AXI register
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
library cern_general_cores;

entity aximm_reset_1_0 is
  generic (
    g_pipereset             : integer_array(15 downto 0) := (others => 0); -- max 15
    g_num_reset_outputs     : integer range 1 to 16
  );
  port (
    i_aximm_clk             : in    std_logic;
    i_aximm_reset           : in    std_logic; -- positive asserted reset!
    i_aximm_c_to_w          : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
    o_aximm_w_to_c          : out   t_axi_mm_lite32_w_to_c;

    i_reset_clk             : in std_logic_vector(g_num_reset_outputs-1 downto 0);
    o_reset                 : out std_logic_vector(g_num_reset_outputs-1 downto 0) -- positive asserted reset
  );
end aximm_reset_1_0;

architecture aximm_reset_1_0_arch of aximm_reset_1_0 is
signal reset_control_aximm      : std_logic_vector(15 downto 0);
signal reset_n_rclk             : std_logic_vector(15 downto 0) := (others => '0');
signal reset_rclk               : slv_array(15 downto 0)(15 downto 0);
signal reset_status_aximm       : std_logic_vector(15 downto 0) := (others => '0'); -- default unused domains to not reset

begin
axi_cheby_inst : entity work.aximm_reset_cheby_1_0
  port map(
    aclk                => i_aximm_clk,
    areset_n            => not(i_aximm_reset),
    awvalid             => i_aximm_c_to_w.awvalid,
    awready             => o_aximm_w_to_c.awready,
    awaddr              => std_logic_vector(i_aximm_c_to_w.awaddr(2 downto 2)),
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
    araddr              => std_logic_vector(i_aximm_c_to_w.araddr(2 downto 2)),
    arprot              => i_aximm_c_to_w.arprot,
    rvalid              => o_aximm_w_to_c.rvalid,
    rready              => i_aximm_c_to_w.rready,
    rdata               => o_aximm_w_to_c.rdata,
    rresp               => o_aximm_w_to_c.rresp,
    ResetControl_o      => reset_control_aximm,
    ResetControl_wr_o   => open,
    ResetStatus_i       => reset_status_aximm
  );



cc_gen : for idx in 0 to g_num_reset_outputs-1 generate
  reset_double_regA : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => 1
    ) 
    port map(
      clk_i     => i_reset_clk(idx),
      rst_n_a_i => '1', -- don't reset these
      d_i(0)    => reset_control_aximm(idx),
      q_o(0)    => reset_n_rclk(idx)
    ) ;
  reset_rclk(idx)(0)       <= not (reset_n_rclk(idx));
  reg_reset_proc : process (i_reset_clk(idx))
  begin
    if rising_edge(i_reset_clk(idx)) then
      reset_rclk(idx)(15 downto 1) <= reset_rclk(idx)(14 downto 0);
    end if;
  end process reg_reset_proc;

  o_reset(idx)          <= reset_rclk(idx)(g_pipereset(idx)); 
  reset_double_regB : entity cern_general_cores.gc_sync_register
    generic map(
      g_no_timing => true,
      g_width   => 1
    ) 
    port map(
      clk_i     => i_aximm_clk,
      rst_n_a_i => '1', -- don't reset these
      d_i(0)    => reset_rclk(idx)(g_pipereset(idx)),
      q_o(0)    => reset_status_aximm(idx)
    ) ;

end generate cc_gen;




end architecture aximm_reset_1_0_arch;

