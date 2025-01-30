--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  cc_bus_ack_sync_1_0
-- Created by: Matthew Schiller
-- Created on: September 27, 2023
-- Description: Ack Based Clock Crossing Block

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;

entity cc_bus_ack_sync_1_0 is
  generic(
    g_delay_valid_clkb_cycles     : integer range 2 to 255 := 2;
    g_extra_pipe_regs             : natural := 0;
    g_data_width                  : positive := 32
  );
  port(
    i_clkA                        : in std_logic;
    i_reset_clkA                  : in std_logic;
    i_data_clkA                   : in std_logic_vector(g_data_width-1 downto 0);
    i_data_valid_clkA             : in std_logic;
    o_data_ready_clkA             : out std_logic; -- operates like AXI Tready, When '0' we can not accept data (even if i_Data_valid='1') when '1' data will be accepted
    o_data_ack_clkA               : out std_logic; -- pulses high when ready for another data sample
    
    i_clkB                        : in std_logic;
    i_reset_clkB                  : in std_logic;
    o_data                        : out std_logic_vector(g_data_width-1 downto 0);
    o_data_valid                  : out std_logic
  );
end entity cc_bus_ack_sync_1_0;

architecture cc_bus_ack_sync_1_0_arch of cc_bus_ack_sync_1_0 is

signal latched_data_clkB_p2       : std_logic_vector(g_data_width downto 0);
signal latched_data_clkB          : std_logic_vector(g_data_width downto 0);

--signal send_valid_to_output_side  : std_logic;
--signal data_valid_p_clkB          : std_logic;
--signal data_captured_clkA         : std_logic;
signal data_valid_delay           : std_logic_vector(g_delay_valid_clkb_cycles downto 0);
--signal return_ack                 : std_logic;

signal return_ack_clkA_p2         : std_logic;
signal return_ack_clkA            : std_logic;
--signal pulse_sync_ready_clkB      : std_logic;

signal data_reg                   : slv_array(g_extra_pipe_regs+1 downto 0)(g_data_width-1 downto 0);
signal data_valid_reg             : std_logic_vector(g_extra_pipe_regs+1 downto 0);
signal d_ready                    : std_logic;

signal reset_hold_clkA_p2 : std_logic;
signal reset_hold_clkA : std_logic;


begin

--o_data_ready_clkA <= ready_for_new_data and pulse_sync_ready;

cc_bus_ack_block : block
  signal latched_data_clkA          : std_logic_vector(g_data_width downto 0);
  signal latched_data_clkB_p1       : std_logic_vector(g_data_width downto 0);
  signal return_ack                 : std_logic;
  signal return_ack_clkA_p1         : std_logic; 
  signal reset_hold_clkA_p1 			: std_logic;
  signal reset_hold_clkB 				: std_logic;
begin


  ack_sync_dd_reg : process (i_clkB)
  begin
    if rising_edge(i_clkB) then
      latched_data_clkB_p1 <= latched_data_clkA;
      latched_data_clkB_p2 <= latched_data_clkB_p1;
      latched_data_clkB    <= latched_data_clkB_p2;
    end if;
  end process ack_sync_dd_reg;

  ackr_sync_dd_reg : process (i_clkA) 
  begin
    if rising_edge(i_clkA) then
      return_ack_clkA_p1  <= return_ack;
      return_ack_clkA_p2  <= return_ack_clkA_p1;
      return_ack_clkA     <= return_ack_clkA_p2;
      reset_hold_clkA_p1  <= reset_hold_clkB;
      reset_hold_clkA_p2  <= reset_hold_clkA_p1;
      reset_hold_clkA     <= reset_hold_clkA_p2;
    end if;
  end process ackr_sync_dd_reg;



--data_double_reg : entity cern_general_cores.gc_sync_register
--  generic map(
--    g_width   => g_data_width
--  ) 
--  port map(
--    clk_i     => i_clkB,
--    rst_n_a_i => '1', -- don't reset these
--    d_i       => latched_data_clkA,
--    q_o       => latched_data_clkB
--  ) ;

o_data_ready_clkA <= d_ready;
 
data_input_proc : process(i_clkA)
begin
  if rising_edge(i_clkA) then
    o_data_ack_clkA                                 <= '0';
    if latched_data_clkA(g_data_width)='0' and return_ack_clkA='0' then
      d_ready                                       <= '1';
      
    else
      d_ready                                       <= '0';
    end if;
    
    if d_ready='1' then
      if i_data_valid_clkA='1' then
        latched_data_clkA(g_data_width)             <= '1';
        d_ready                                     <= '0';
        latched_data_clkA(g_data_width-1 downto 0)  <= i_data_clkA;
      end if;    
    end if;
    if return_ack_clkA='1' then
      if latched_data_clkA(g_data_width)='1' then
        o_data_ack_clkA                             <= '1';
      end if;
      latched_data_clkA(g_data_width)               <= '0';
    end if;

    if i_reset_clkA='1' or reset_hold_clkA='1' then
      latched_data_clkA(g_data_width)               <= '0';
      d_ready                                       <= '0';
    end if;
  end if;
end process data_input_proc;
    
data_output_proc : process (i_clkB)
begin
  if rising_edge(i_clkB) then
    reset_hold_clkB     <= i_reset_clkB;
    data_valid_delay    <= data_valid_delay(data_valid_delay'length-2 downto 0) & latched_data_clkB(g_data_width) ;

    data_valid_reg(0)   <= '0';
    if data_valid_delay(data_valid_delay'length-1)='0' and data_valid_delay(data_valid_delay'length-2)='1' then
      data_reg(0)       <= latched_data_clkB(g_data_width-1 downto 0);
      data_valid_reg(0) <= '1';
      return_ack        <= '1';
    end if;
    if return_ack='1' and data_valid_delay(data_valid_delay'length-2)='0' then
      return_ack        <= '0';
    end if;

    data_reg(data_reg'length-1 downto 1)  <= data_reg(data_reg'length-2 downto 0);
    data_valid_reg(data_valid_reg'length-1 downto 1) <= data_valid_reg(data_valid_reg'length-2 downto 0);
    if i_reset_clkB='1' then
      return_ack        <= '0';
      data_valid_reg    <= (others => '0');
    end if;
  end if;
end process data_output_proc;

o_data <= data_reg(g_extra_pipe_regs);
o_data_valid <= data_valid_reg(g_extra_pipe_regs);
    
end block cc_bus_ack_block;
end architecture cc_bus_ack_sync_1_0_arch;
