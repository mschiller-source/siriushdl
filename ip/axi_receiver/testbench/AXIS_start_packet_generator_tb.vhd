----------------------------------------------------------------------------------
-- Company: NRAO
-- Engineer: Sylas Ashton
-- 
-- Create Date: 07/18/2023 10:44:17 AM
-- Design Name: 
-- Module Name: AXIS_start_packet_generator_tb - Behavioral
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

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity AXIS_start_packet_generator_tb is
    
end AXIS_start_packet_generator_tb;

architecture Behavioral of AXIS_start_packet_generator_tb is

component AXIS_start_packet_generator is
  GENERIC
  (
    TDATA_WIDTH : integer := 256;
    TID_WIDTH   : integer := 256;
    TDEST_WIDTH : integer := 256;
    TUSER_WIDTH : integer := 256
  );
  Port 
  (
    ACLK       : in  STD_LOGIC;
    ARESET     : in  STD_LOGIC;
     
    s00_TVALID : in  STD_LOGIC;
    s00_TREADY : out STD_LOGIC;
    s00_TDATA  : in  STD_LOGIC_VECTOR(TDATA_WIDTH   - 1 downto 0);
    s00_TSTRB  : in  STD_LOGIC_VECTOR(TDATA_WIDTH/8 - 1 downto 0);
    s00_TKEEP  : in  STD_LOGIC_VECTOR(TDATA_WIDTH/8 - 1 downto 0);
    s00_TLAST  : in  STD_LOGIC;
    s00_TID    : in  STD_LOGIC;
    s00_TDEST  : in  STD_LOGIC_VECTOR(TDEST_WIDTH   - 1 downto 0);
    s00_TUSER  : in  STD_LOGIC_VECTOR(TUSER_WIDTH   - 1 downto 0);
    s00_TWAKEUP : in  STD_LOGIC;
     
    m00_TVALID : out STD_LOGIC;
    m00_TREADY : in  STD_LOGIC;
    m00_TDATA  : out STD_LOGIC_VECTOR(TDATA_WIDTH   - 1 downto 0);
    m00_TSTRB  : out STD_LOGIC_VECTOR(TDATA_WIDTH/8 - 1 downto 0);
    m00_TKEEP  : out STD_LOGIC_VECTOR(TDATA_WIDTH/8 - 1 downto 0);
    m00_TLAST  : out STD_LOGIC;
    m00_TID    : out STD_LOGIC;
    m00_TDEST  : out STD_LOGIC_VECTOR(TDEST_WIDTH   - 1 downto 0);
    m00_TUSER  : out STD_LOGIC_VECTOR(TUSER_WIDTH   - 1 downto 0);
    m00_TWAKEUP : out  STD_LOGIC;
    m00_TSTART : out STD_LOGIC
  );
  end component;

  constant clk_period : time := 10 ns;

  constant TDATA_WIDTH : integer := 256;
  constant TID_WIDTH   : integer := 256;
  constant TDEST_WIDTH : integer := 256;
  constant TUSER_WIDTH : integer := 256;

  signal ACLK       : STD_LOGIC := '0';
  signal ARESET     : STD_LOGIC := '0';
 
  signal s00_TVALID : STD_LOGIC := '0';
  signal s00_TREADY : STD_LOGIC;
  signal s00_TDATA  : STD_LOGIC_VECTOR(TDATA_WIDTH   - 1 downto 0) := (others => '0');
  signal s00_TSTRB  : STD_LOGIC_VECTOR(TDATA_WIDTH/8 - 1 downto 0) := (others => '0');
  signal s00_TKEEP  : STD_LOGIC_VECTOR(TDATA_WIDTH/8 - 1 downto 0) := (others => '0');
  signal s00_TLAST  : STD_LOGIC := '0';
  signal s00_TID    : STD_LOGIC := '0';
  signal s00_TDEST  : STD_LOGIC_VECTOR(TDEST_WIDTH   - 1 downto 0) := (others => '0');
  signal s00_TUSER  : STD_LOGIC_VECTOR(TUSER_WIDTH   - 1 downto 0) := (others => '0');
  signal s00_TWAKEUP : STD_LOGIC := '0';
  
  signal m00_TVALID : STD_LOGIC;
  signal m00_TREADY : STD_LOGIC := '0';
  signal m00_TDATA  : STD_LOGIC_VECTOR(TDATA_WIDTH   - 1 downto 0);
  signal m00_TSTRB  : STD_LOGIC_VECTOR(TDATA_WIDTH/8 - 1 downto 0);
  signal m00_TKEEP  : STD_LOGIC_VECTOR(TDATA_WIDTH/8 - 1 downto 0);
  signal m00_TLAST  : STD_LOGIC;
  signal m00_TID    : STD_LOGIC;
  signal m00_TDEST  : STD_LOGIC_VECTOR(TDEST_WIDTH   - 1 downto 0);
  signal m00_TUSER  : STD_LOGIC_VECTOR(TUSER_WIDTH   - 1 downto 0);
  signal m00_TWAKEUP : STD_LOGIC;
  signal m00_TSTART : STD_LOGIC;

begin

  UUT: AXIS_start_packet_generator
    GENERIC map
    (
      TDATA_WIDTH => TDATA_WIDTH,
      TID_WIDTH   => TID_WIDTH,
      TDEST_WIDTH => TDEST_WIDTH,
      TUSER_WIDTH => TUSER_WIDTH
    )
    Port map
    (
      ACLK   => ACLK,
      ARESET => ARESET,
     
      s00_TVALID => s00_TVALID,
      s00_TREADY => s00_TREADY,
      s00_TDATA  => s00_TDATA,
      s00_TSTRB  => s00_TSTRB,
      s00_TKEEP  => s00_TKEEP,
      s00_TLAST  => s00_TLAST,
      s00_TID    => s00_TID,
      s00_TDEST  => s00_TDEST,
      s00_TUSER  => s00_TUSER,
      s00_TWAKEUP => s00_TWAKEUP,
     
      m00_TVALID => m00_TVALID,
      m00_TREADY => m00_TREADY,
      m00_TDATA  => m00_TDATA,
      m00_TSTRB  => m00_TSTRB,
      m00_TKEEP  => m00_TKEEP,
      m00_TLAST  => m00_TLAST,
      m00_TID    => m00_TID,
      m00_TDEST  => m00_TDEST,
      m00_TUSER  => m00_TUSER,
      m00_TWAKEUP => m00_TWAKEUP,
      m00_TSTART => m00_TSTART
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
      m00_TREADY <= '1';
      wait for clk_period;
      ARESET <= '1';
      wait for 100*clk_period;
      
      s00_TSTRB <= std_logic_vector(to_unsigned(19,TDATA_WIDTH/8));
      s00_TKEEP <= std_logic_vector(to_unsigned(28,TDATA_WIDTH/8));
      s00_TDEST <= std_logic_vector(to_unsigned(37,TDEST_WIDTH));
      s00_TUSER <= std_logic_vector(to_unsigned(46,TUSER_WIDTH));
      for I in 0 to 9 loop
        for J in 0 to I loop
          s00_TVALID <= '1';
          s00_TLAST  <= '1';
          s00_TDATA <= std_logic_vector(to_unsigned(J+100*I,TDATA_WIDTH));
          wait for clk_period/2;
          assert m00_TSTART = '1' report "m00_TSTART invalid in repeated short packet" severity error;
          wait for clk_period/2;
        end loop;
        s00_TVALID <= '0';
        s00_TLAST  <= '0';
        wait for clk_period/2;
        assert m00_TSTART = '0' report "m00_TSTART invalid after repeated short packet" severity error;
        wait for clk_period/2;
        wait for clk_period*9;
      end loop;
      wait for 100*clk_period;
      
      s00_TSTRB <= std_logic_vector(to_unsigned(28,TDATA_WIDTH/8));
      s00_TKEEP <= std_logic_vector(to_unsigned(37,TDATA_WIDTH/8));
      s00_TDEST <= std_logic_vector(to_unsigned(46,TDEST_WIDTH));
      s00_TUSER <= std_logic_vector(to_unsigned(55,TUSER_WIDTH));
      for I in 0 to 9 loop
        for J in 0 to I loop
          s00_TVALID <= '1';
          s00_TLAST  <= '0';
          s00_TDATA <= std_logic_vector(to_unsigned(J+100*I+100000,TDATA_WIDTH));
          wait for clk_period/2;
          if(J = 0)then
            assert m00_TSTART = '1' report "m00_TSTART invalid at start of repeated long packet" severity error;
          else
            assert m00_TSTART = '0' report "m00_TSTART invalid in repeated long packet" severity error;
          end if;
          wait for clk_period/2;
        end loop;
        s00_TVALID <= '1';
        s00_TLAST  <= '1';
        wait for clk_period/2;
        assert m00_TSTART = '0' report "m00_TSTART invalid at end of repeated long packet" severity error;
        wait for clk_period/2;
      end loop;
      s00_TVALID <= '0';
      s00_TLAST  <= '0';
      wait for 100*clk_period;
      
      s00_TSTRB <= std_logic_vector(to_unsigned(37,TDATA_WIDTH/8));
      s00_TKEEP <= std_logic_vector(to_unsigned(46,TDATA_WIDTH/8));
      s00_TDEST <= std_logic_vector(to_unsigned(55,TDEST_WIDTH));
      s00_TUSER <= std_logic_vector(to_unsigned(64,TUSER_WIDTH));
      for I in 0 to 9 loop
        for J in 0 to I loop
          s00_TVALID <= '1';
          s00_TLAST  <= '0';
          s00_TDATA <= std_logic_vector(to_unsigned(J+100*I+200000,TDATA_WIDTH));
          wait for clk_period/2;
          if(J = 0)then
            assert m00_TSTART = '1' report "m00_TSTART invalid at start of seperated long packet" severity error;
          else
            assert m00_TSTART = '0' report "m00_TSTART invalid in seperated long packet" severity error;
          end if;
          wait for clk_period/2;
        end loop;
        s00_TVALID <= '1';
        s00_TLAST  <= '1';
        wait for clk_period/2;
        assert m00_TSTART = '0' report "m00_TSTART invalid at end of seperated long packet" severity error;
        wait for clk_period/2;
        s00_TVALID <= '0';
        s00_TLAST  <= '0';
        wait for clk_period/2;
        assert m00_TSTART = '0' report "m00_TSTART invalid after seperated long packet" severity error;
        wait for clk_period/2;
        wait for clk_period*9;
      end loop;      
      wait for 100*clk_period;
      
      
      s00_TSTRB <= std_logic_vector(to_unsigned(46,TDATA_WIDTH/8));
      s00_TKEEP <= std_logic_vector(to_unsigned(55,TDATA_WIDTH/8));
      s00_TDEST <= std_logic_vector(to_unsigned(64,TDEST_WIDTH));
      s00_TUSER <= std_logic_vector(to_unsigned(73,TUSER_WIDTH));
      for I in 0 to 9 loop
        for J in 0 to I loop
          s00_TVALID <= '1';
          s00_TLAST  <= '0';
          s00_TDATA <= std_logic_vector(to_unsigned(J+100*I+300000,TDATA_WIDTH));
          wait for clk_period/2;
          if(J = 0)then
            assert m00_TSTART = '1' report "m00_TSTART invalid at start of seperated long packet with TVALID modulation" severity error;
          else
            assert m00_TSTART = '0' report "m00_TSTART invalid in seperated long packet with TVALID modulation" severity error;
          end if;
          wait for clk_period/2;
          s00_TVALID <= '0';
          wait for clk_period/2;
          assert m00_TSTART = '0' report "m00_TSTART invalid in seperated long packet with TVALID modulation" severity error;
          wait for clk_period/2;
        end loop;
        s00_TVALID <= '1';
        s00_TLAST  <= '1';
        wait for clk_period/2;
        assert m00_TSTART = '0' report "m00_TSTART invalid at end of seperated long packet with TVALID modulation" severity error;
        wait for clk_period/2;
        s00_TVALID <= '0';
        s00_TLAST  <= '0';
        wait for clk_period/2;
        assert m00_TSTART = '0' report "m00_TSTART invalid after seperated long packet with TVALID modulation" severity error;
        wait for clk_period/2;
        wait for clk_period*9;
      end loop;      
      wait for 100*clk_period;
      
      wait;
    end process;

end Behavioral;