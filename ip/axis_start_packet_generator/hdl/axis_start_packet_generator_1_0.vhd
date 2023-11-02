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
    Generic (
      g_mask_until_tlast : boolean:= false -- when true, data will not be passed out until tlast occurs. 
    );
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
  signal mask_until_tlast : std_logic;
  signal c00_axis : t_axi_s_c_to_w(tdata(i_w00_axis.tdata'length-1 downto 0),tstrb(i_w00_axis.tstrb'length-1 downto 0),tkeep(i_w00_axis.tkeep'length-1 downto 0),tid(i_w00_axis.tid'length-1 downto 0),tuser(i_w00_axis.tuser'length-1 downto 0),tdest(i_w00_axis.tdest'length-1 downto 0));
begin

  c00_axis.tvalid <= i_w00_axis.tvalid when mask_until_tlast='0' else '0';
  o_w00_axis.tready <= i_c00_axis.tready when mask_until_tlast='0' else '1';
  c00_axis.tdata  <= i_w00_axis.tdata; 
  c00_axis.tstrb  <= i_w00_axis.tstrb;
  c00_axis.tkeep  <= i_w00_axis.tkeep;
  c00_axis.tlast  <= i_w00_axis.tlast when mask_until_tlast='0' else '0';
  c00_axis.tid    <= i_w00_axis.tid;
  c00_axis.tdest  <= i_w00_axis.tdest;
  c00_axis.tuser  <= i_w00_axis.tuser;
  
  o_c00_axis <= c00_axis;
  enable <= i_w00_axis.tvalid and i_c00_axis.tready;
  last_enable <= enable and i_w00_axis.tlast;
  
  process(i_axis_clk)
  begin
    if(rising_edge(i_axis_clk))then
      state <= next_state;
      if last_enable ='1' then
        mask_until_tlast  <= '0';
      end if;
      if i_axis_reset='1' then
        if g_mask_until_tlast then
          mask_until_tlast <= '1';
        else
          mask_until_tlast <= '0';
        end if;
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
          c00_axis.tstart <= '1';
        elsif(enable = '1')then
          next_state <= s0;
          c00_axis.tstart <= '1';
        else
          next_state <= idle;
          c00_axis.tstart <= '0';
        end if;
      when s0 =>
        if(last_enable = '1')then
          next_state <= idle;
          c00_axis.tstart <= '0';
        else
          next_state <= s0;
          c00_axis.tstart <= '0';
        end if;
    end case;

  end process;

end axis_start_packet_generator_1_0_arch;