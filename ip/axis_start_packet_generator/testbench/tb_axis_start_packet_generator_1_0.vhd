--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  tb_axis_start_packet_generator_1_0
-- Created by: Sylas Ashton
-- Created on: 07/18/2023
-- Description: AXIS_start_packet_generator_tb - Behavioral

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;


use IEEE.NUMERIC_STD.ALL;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

library vunit_lib; 
context vunit_lib.vunit_context;



entity tb_axis_start_packet_generator_1_0 is
  generic ( 
    --g_number_random_checks : integer := 1000;
    runner_cfg : string);    
end tb_axis_start_packet_generator_1_0;

architecture tb_axis_start_packet_generator_1_0_arch of tb_axis_start_packet_generator_1_0 is

  constant clk_period : time := 10 ns;

  constant TDATA_WIDTH : integer := 256;
  constant TID_WIDTH   : integer := 256;
  constant TDEST_WIDTH : integer := 256;
  constant TUSER_WIDTH : integer := 256;

  signal ACLK       : STD_LOGIC := '0';
  signal ARESET     : STD_LOGIC := '0';
 

  


  signal w00_axis_i : t_axi_s_c_to_w(tdata(TDATA_WIDTH-1 downto 0),tstrb(((TDATA_WIDTH/8)-1) downto 0),tkeep(((TDATA_WIDTH/8)-1) downto 0),tid(TID_WIDTH-1 downto 0),tdest(TDEST_WIDTH-1 downto 0),tuser(TUSER_WIDTH-1 downto 0)); -- @suppress "All references must have the same capitalization as their declaration: Expected 'TDATA_WIDTH' but was 'TDATA_width'" -- @suppress "All references must have the same capitalization as their declaration: Expected 'TID_WIDTH' but was 'TID_width'"
  signal w00_axis_o : t_axi_s_w_to_c; -- @suppress "Signal w00_axis_o is never read"
  signal c00_axis_o : t_axi_s_c_to_w(tdata(TDATA_WIDTH-1 downto 0),tstrb(((TDATA_WIDTH/8)-1) downto 0),tkeep(((TDATA_WIDTH/8)-1) downto 0),tid(TID_WIDTH-1 downto 0),tdest(TDEST_WIDTH-1 downto 0),tuser(TUSER_WIDTH-1 downto 0)); -- @suppress "All references must have the same capitalization as their declaration: Expected 'TID_WIDTH' but was 'TID_width'" -- @suppress "All references must have the same capitalization as their declaration: Expected 'TDATA_WIDTH' but was 'TDATA_width'"
  signal c00_axis_i : t_axi_s_w_to_c;

begin

  UUT: entity siriushdl.axis_start_packet_generator_1_0
    Generic map
    (
      g_mask_until_tlast => false
    )
    Port map
    (
      i_axis_clk   => ACLK,
      i_axis_reset => ARESET,
      -- Worker[slave] input port (From Controller [master])
      i_w00_axis      => w00_axis_i,
      o_w00_axis      => w00_axis_o,

      -- Controller [master] output port (to workers [slaves])
      o_c00_axis      => c00_axis_o,
      i_c00_axis      => c00_axis_i

    );

  CLK: process
    begin
      ACLK <= '1';
      wait for clk_period/2;
      ACLK <= '0';
      wait for clk_period/2;
    end process;

  SIM: process
    begin
      test_runner_setup(runner, runner_cfg);
      while test_suite loop
        
        c00_axis_i.tready <= '1';
        wait for clk_period;
        ARESET <= '1';
        wait for 100*clk_period;
        ARESET <= '0';
        wait for 100*clk_period;

        if run("SylasTest") then
          w00_axis_i.tstrb <= std_logic_vector(to_unsigned(19,TDATA_WIDTH/8));
          w00_axis_i.tkeep <= std_logic_vector(to_unsigned(28,TDATA_WIDTH/8));
          w00_axis_i.tdest <= std_logic_vector(to_unsigned(37,TDEST_WIDTH));
          w00_axis_i.tuser <= std_logic_vector(to_unsigned(46,TUSER_WIDTH));
          for I in 0 to 9 loop
            for J in 0 to I loop
              w00_axis_i.tvalid <= '1';
              w00_axis_i.tlast  <= '1';
              w00_axis_i.tdata <= std_logic_vector(to_unsigned(J+100*I,TDATA_WIDTH));
              wait for clk_period/2;
              assert c00_axis_o.tstart = '1' report "c00_axis_o.tstart invalid in repeated short packet" severity error;
              wait for clk_period/2;
            end loop;
            w00_axis_i.tvalid <= '0';
            w00_axis_i.tlast  <= '0';
            wait for clk_period/2;
            assert c00_axis_o.tstart = '0' report "c00_axis_o.tstart invalid after repeated short packet" severity error;
            wait for clk_period/2;
            wait for clk_period*9;
          end loop;
          wait for 100*clk_period;
          
          w00_axis_i.tstrb <= std_logic_vector(to_unsigned(28,TDATA_WIDTH/8));
          w00_axis_i.tkeep <= std_logic_vector(to_unsigned(37,TDATA_WIDTH/8));
          w00_axis_i.tdest <= std_logic_vector(to_unsigned(46,TDEST_WIDTH));
          w00_axis_i.tuser <= std_logic_vector(to_unsigned(55,TUSER_WIDTH));
          for I in 0 to 9 loop
            for J in 0 to I loop
              w00_axis_i.tvalid <= '1';
              w00_axis_i.tlast  <= '0';
              w00_axis_i.tdata <= std_logic_vector(to_unsigned(J+100*I+100000,TDATA_WIDTH));
              wait for clk_period/2;
              if(J = 0)then
                assert c00_axis_o.tstart = '1' report "c00_axis_o.tstart invalid at start of repeated long packet" severity error;
              else
                assert c00_axis_o.tstart = '0' report "c00_axis_o.tstart invalid in repeated long packet" severity error;
              end if;
              wait for clk_period/2;
            end loop;
            w00_axis_i.tvalid <= '1';
            w00_axis_i.tlast  <= '1';
            wait for clk_period/2;
            assert c00_axis_o.tstart = '0' report "c00_axis_o.tstart invalid at end of repeated long packet" severity error;
            wait for clk_period/2;
          end loop;
          w00_axis_i.tvalid <= '0';
          w00_axis_i.tlast  <= '0';
          wait for 100*clk_period;
          
          w00_axis_i.tstrb <= std_logic_vector(to_unsigned(37,TDATA_WIDTH/8));
          w00_axis_i.tkeep <= std_logic_vector(to_unsigned(46,TDATA_WIDTH/8));
          w00_axis_i.tdest <= std_logic_vector(to_unsigned(55,TDEST_WIDTH));
          w00_axis_i.tuser <= std_logic_vector(to_unsigned(64,TUSER_WIDTH));
          for I in 0 to 9 loop
            for J in 0 to I loop
              w00_axis_i.tvalid <= '1';
              w00_axis_i.tlast  <= '0';
              w00_axis_i.tdata <= std_logic_vector(to_unsigned(J+100*I+200000,TDATA_WIDTH));
              wait for clk_period/2;
              if(J = 0)then
                assert c00_axis_o.tstart = '1' report "c00_axis_o.tstart invalid at start of seperated long packet" severity error;
              else
                assert c00_axis_o.tstart = '0' report "c00_axis_o.tstart invalid in seperated long packet" severity error;
              end if;
              wait for clk_period/2;
            end loop;
            w00_axis_i.tvalid <= '1';
            w00_axis_i.tlast  <= '1';
            wait for clk_period/2;
            assert c00_axis_o.tstart = '0' report "c00_axis_o.tstart invalid at end of seperated long packet" severity error;
            wait for clk_period/2;
            w00_axis_i.tvalid <= '0';
            w00_axis_i.tlast  <= '0';
            wait for clk_period/2;
            assert c00_axis_o.tstart = '0' report "c00_axis_o.tstart invalid after seperated long packet" severity error;
            wait for clk_period/2;
            wait for clk_period*9;
          end loop;      
          wait for 100*clk_period;
          
          
          w00_axis_i.tstrb <= std_logic_vector(to_unsigned(46,TDATA_WIDTH/8));
          w00_axis_i.tkeep <= std_logic_vector(to_unsigned(55,TDATA_WIDTH/8));
          w00_axis_i.tdest <= std_logic_vector(to_unsigned(64,TDEST_WIDTH));
          w00_axis_i.tuser <= std_logic_vector(to_unsigned(73,TUSER_WIDTH));
          for I in 0 to 9 loop
            for J in 0 to I loop
              w00_axis_i.tvalid <= '1';
              w00_axis_i.tlast  <= '0';
              w00_axis_i.tdata <= std_logic_vector(to_unsigned(J+100*I+300000,TDATA_WIDTH));
              wait for clk_period/2;
              if(J = 0)then
                assert c00_axis_o.tstart = '1' report "c00_axis_o.tstart invalid at start of seperated long packet with TVALID modulation" severity error;
              else
                assert c00_axis_o.tstart = '0' report "c00_axis_o.tstart invalid in seperated long packet with TVALID modulation" severity error;
              end if;
              wait for clk_period/2;
              w00_axis_i.tvalid <= '0';
              wait for clk_period/2;
              assert c00_axis_o.tstart = '0' report "c00_axis_o.tstart invalid in seperated long packet with TVALID modulation" severity error;
              wait for clk_period/2;
            end loop;
            w00_axis_i.tvalid <= '1';
            w00_axis_i.tlast  <= '1';
            wait for clk_period/2;
            assert c00_axis_o.tstart = '0' report "c00_axis_o.tstart invalid at end of seperated long packet with TVALID modulation" severity error;
            wait for clk_period/2;
            w00_axis_i.tvalid <= '0';
            w00_axis_i.tlast  <= '0';
            wait for clk_period/2;
            assert c00_axis_o.tstart = '0' report "c00_axis_o.tstart invalid after seperated long packet with TVALID modulation" severity error;
            wait for clk_period/2;
            wait for clk_period*9;
          end loop;      
          wait for 100*clk_period;
        --elsif run("Random_Vunit_Test") then
        --  null;
        end if;
      end loop;
      test_runner_cleanup(runner); -- Simulation ends here
      wait;
    end process;

end tb_axis_start_packet_generator_1_0_arch;