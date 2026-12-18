--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  cc_pulse_sync
-- Created by: Matthew Schiller
-- Created on: December 12, 2022
-- Description: This block uses an acknowledge-based scheme to pass a signal from one clock domain to another
-- It will require constaints on the underflying gc_sync block to be properly constrained.

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
--
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;


entity cc_pulse_sync_1_0 is
  port(
    i_clkA                  : in std_logic;
    i_clkA_reset            : in std_logic;
    i_input_pulse_clkA      : in std_logic;   -- Clock A
    o_ready_for_pulse_clkA  : out std_logic;  -- '1' ready to transfer a pulse
    o_pulse_ack_clkA        : out std_logic;  -- Pulsed High when Pulse transfered (ready for another!)
    
    i_clkB                  : in std_logic;
    i_clkB_reset            : in std_logic; 
    o_output_pulse_clkB     : out std_logic
  );
end entity cc_pulse_sync_1_0;

architecture cc_pulse_sync_1_0_arch of cc_pulse_sync_1_0 is
signal reset_n_clka     : std_logic;
signal d_p_i_clka       : std_logic;
signal pulse_ack_clka   : std_logic;
signal pulse_ready_clka : std_logic;
signal pulse_ready_clka_d1  : std_logic;
signal pulse_ack_clka_d1 : std_logic;
signal input_pulse_clkA : std_logic;
signal ready_clka       : std_logic;  -- the synchronizer's ready, registered for the output
signal ready_mask_clka  : std_logic;  -- '1' from a taken pulse until ready_clka shows it
signal ready_out_clka   : std_logic;  -- copy of the ready output, to read it back
signal reset_n_clkb     : std_logic;
signal q_p_o_clkb       : std_logic;
signal q_p_o_clkb_d1    : std_logic;
begin
reg_input : process (i_clkA)
variable v_ready_mask : std_logic;
begin
  if rising_edge(i_clkA) then
    reset_n_clka              <= not(i_clkA_reset);
    -- Only a pulse sent while ready is taken
    input_pulse_clkA          <= i_input_pulse_clkA and ready_out_clka;
    -- The synchronizer's ready takes four clocks to show a pulse that was taken. Until it does, the
    -- mask keeps the ready output low, so that a pulse sent while the output says ready is never lost.
    v_ready_mask              := ready_mask_clka;
    if i_input_pulse_clkA='1' and ready_out_clka='1' then
      v_ready_mask            := '1';
    elsif ready_clka='0' then
      v_ready_mask            := '0';
    end if;
    ready_mask_clka           <= v_ready_mask;
    ready_out_clka            <= pulse_ready_clka_d1 and not v_ready_mask;
    o_ready_for_pulse_clkA    <= pulse_ready_clka_d1 and not v_ready_mask;
    d_p_i_clka                <= input_pulse_clkA and pulse_ready_clka;
    o_pulse_ack_clkA          <= pulse_ack_clka_d1;
    pulse_ack_clka_d1         <= pulse_ack_clka;
    pulse_ready_clka_d1       <= pulse_ready_clka;
    ready_clka                <= pulse_ready_clka_d1;
    if i_clkA_reset='1' then
      d_p_i_clka              <= '0';
      o_pulse_ack_clkA        <= '0';
      ready_clka              <= '0';
      ready_out_clka          <= '0';
      o_ready_for_pulse_clkA  <= '0';
      ready_mask_clka         <= '0';
      input_pulse_clkA        <= '0';
    end if;
  end if;
end process reg_input;

reg_output : process (i_clkB)
begin
  if rising_edge(i_clkB) then
    reset_n_clkb            <= not(i_clkB_reset);
    o_output_pulse_clkB     <= q_p_o_clkb_d1;
    q_p_o_clkb_d1           <= q_p_o_clkb;
    if i_clkB_reset='1' then
      o_output_pulse_clkB   <= '0';
    end if;
  end if;
end process reg_output;

cc_pulse_inst : entity cern_general_cores.gc_pulse_synchronizer2
  port map(
    clk_in_i    => i_clkA,
    rst_in_n_i  => reset_n_clka,
    clk_out_i   => i_clkB,
    rst_out_n_i => reset_n_clkb,
    d_ready_o   => pulse_ready_clka,
    d_ack_p_o   => pulse_ack_clka,
    d_p_i       => d_p_i_clka,
    q_p_o       => q_p_o_clkb
  ) ;

end architecture cc_pulse_sync_1_0_arch;
