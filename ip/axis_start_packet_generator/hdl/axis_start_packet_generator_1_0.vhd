----------------------------------------------------------------------------------
-- Company: NRAO
-- Engineer: Sylas Ashton
-- 
-- Create Date: 07/17/2023 09:35:58 AM
-- Design Name: 
-- Module Name: AXI_stream_start_packet_generator - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: 
-- 
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
-- 
----------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity axis_start_packet_generator_1_0 is
    Port 
    (
      i_axis_clk      : in  STD_LOGIC;
      i_axis_reset    : in  STD_LOGIC;
       
      -- Worker[slave] input port (From Controller [master])
      i_w00_axis      : in t_axi_s_c_to_w;
      o_w00_axis      : out t_axi_s_w_to_c;

      -- Controller [master] output port (to workers [slaves])
      o_c00_axis      : out t_axi_s_c_to_w;
      i_c00_axis      : in t_axi_s_w_to_c        

    );
end axis_start_packet_generator_1_0;

architecture axis_start_packet_generator_1_0_arch of axis_start_packet_generator_1_0 is

  type state_type is (idle, s0);
  signal state      : state_type := idle;
  signal next_state : state_type;
  
  signal enable : STD_LOGIC;
  signal last_enable : STD_LOGIC;
  
begin

  o_c00_axis.tvalid <= i_w00_axis.tvalid;
  o_w00_axis.tready <= i_c00_axis.tready;
  o_c00_axis.tdata  <= i_w00_axis.tdata; 
  o_c00_axis.tstrb  <= i_w00_axis.tstrb;
  o_c00_axis.tkeep  <= i_w00_axis.tkeep;
  o_c00_axis.tlast  <= i_w00_axis.tlast;
  o_c00_axis.tid    <= i_w00_axis.tid;
  o_c00_axis.tdest  <= i_w00_axis.tdest;
  o_c00_axis.tuser  <= i_w00_axis.tuser;
  o_c00_axis.twakeup  <= i_w00_axis.twakeup;

  
  enable <= i_w00_axis.tvalid and i_c00_axis.tready;
  last_enable <= enable and i_w00_axis.tlast;
  
  process(i_axis_clk)
  begin
    if(rising_edge(i_axis_clk))then
      state <= next_state;
      if i_axis_reset='1' then
        state <= idle;
      end if;
    end if;
  end process;
  
  process(state,last_enable,enable)
  begin
    case(state)is
      when idle =>
        if(last_enable = '1')then
          next_state <= idle;
          o_c00_axis.tstart <= '1';
        elsif(enable = '1')then
          next_state <= s0;
          o_c00_axis.tstart <= '1';
        else
          next_state <= idle;
          o_c00_axis.tstart <= '0';
        end if;
      when s0 =>
        if(last_enable = '1')then
          next_state <= idle;
          o_c00_axis.tstart <= '0';
        else
          next_state <= s0;
          o_c00_axis.tstart <= '0';
        end if;
    end case;

  end process;

end axis_start_packet_generator_1_0_arch;