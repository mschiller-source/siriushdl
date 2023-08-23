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

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity axis_start_packet_generator_1_0 is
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
end axis_start_packet_generator_1_0;

architecture axis_start_packet_generator_1_0_arch of axis_start_packet_generator_1_0 is

  type state_type is (idle, s0);
  signal state      : state_type := idle;
  signal next_state : state_type;
  
  signal enable : STD_LOGIC;
  signal last_enable : STD_LOGIC;
  
begin

  m00_TVALID <= s00_TVALID;
  s00_TREADY <= m00_TREADY;
  m00_TDATA  <= s00_TDATA; 
  m00_TSTRB  <= s00_TSTRB; 
  m00_TKEEP  <= s00_TKEEP; 
  m00_TLAST  <= s00_TLAST; 
  m00_TID    <= s00_TID; 
  m00_TDEST  <= s00_TDEST; 
  m00_TUSER  <= s00_TUSER; 
  m00_TWAKEUP  <= s00_TWAKEUP; 
  m00_TWAKEUP  <= s00_TWAKEUP; 
  
  enable <= s00_TVALID and m00_TREADY;
  last_enable <= enable and s00_TLAST;
  
  process(ACLK)
  begin
    if(rising_edge(ACLK))then
      state <= next_state;
    end if;
  end process;
  
  process(state,last_enable,enable)
  begin
    case(state)is
      when idle =>
        if(last_enable = '1')then
          next_state <= idle;
          m00_TSTART <= '1';
        elsif(enable = '1')then
          next_state <= s0;
          m00_TSTART <= '1';
        else
          next_state <= idle;
          m00_TSTART <= '0';
        end if;
      when s0 =>
        if(last_enable = '1')then
          next_state <= idle;
          m00_TSTART <= '0';
        else
          next_state <= s0;
          m00_TSTART <= '0';
        end if;
      when others =>
        next_state <= idle;
        m00_TSTART <= '0';
    end case;

  end process;

end axis_start_packet_generator_1_0_arch;