----------------------------------------------------------------------------------
-- Company: NRAO
-- Engineer: Sylas Ashton
-- 
-- Create Date: 07/24/2023 12:01:06 PM
-- Design Name: 
-- Module Name: AXIS_FIFO - Behavioral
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
use ieee.numeric_std.all;
use IEEE.math_real.all;
library siriushdl;
use siriushdl.pkg_sirius_def.all;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity AXIS_FIFO is
  GENERIC
  (
    g_size                    : natural := 1024;
    g_show_ahead              : boolean := false;

    g_almost_empty_threshold  : integer := 0;  -- threshold for almost empty flag
    g_almost_full_threshold   : integer := 0;   -- threshold for almost full flag
    
    TDATA_WIDTH : integer := 32;
    TID_WIDTH   : integer := 8;
    TDEST_WIDTH : integer := 8;
    TUSER_WIDTH : integer := 8;
    ASYNC : boolean := False
  );
  Port 
  ( 
     s00_ACLK   : in  STD_LOGIC;
     s00_ARESET : in  STD_LOGIC;
     
     s00_TVALID : in  STD_LOGIC;
     s00_TREADY : out STD_LOGIC;
     s00_TDATA  : in  STD_LOGIC_VECTOR(TDATA_WIDTH   - 1 downto 0);
     s00_TSTRB  : in  STD_LOGIC_VECTOR(TDATA_WIDTH/8 - 1 downto 0);
     s00_TKEEP  : in  STD_LOGIC_VECTOR(TDATA_WIDTH/8 - 1 downto 0);
     s00_TLAST  : in  STD_LOGIC;
     s00_TID    : in  STD_LOGIC_VECTOR(TID_WIDTH     - 1 downto 0);
     s00_TDEST  : in  STD_LOGIC_VECTOR(TDEST_WIDTH   - 1 downto 0);
     s00_TUSER  : in  STD_LOGIC_VECTOR(TUSER_WIDTH   - 1 downto 0);
     s00_TWAKEUP : in  STD_LOGIC;
     s00_TSTART : in STD_LOGIC;
     
     m00_ACLK   : in  STD_LOGIC;
     m00_ARESET : in  STD_LOGIC;
     
     m00_TVALID : out STD_LOGIC;
     m00_TREADY : in  STD_LOGIC;
     m00_TDATA  : out STD_LOGIC_VECTOR(TDATA_WIDTH   - 1 downto 0);
     m00_TSTRB  : out STD_LOGIC_VECTOR(TDATA_WIDTH/8 - 1 downto 0);
     m00_TKEEP  : out STD_LOGIC_VECTOR(TDATA_WIDTH/8 - 1 downto 0);
     m00_TLAST  : out STD_LOGIC;
     m00_TID    : out STD_LOGIC_VECTOR(TID_WIDTH     - 1 downto 0);
     m00_TDEST  : out STD_LOGIC_VECTOR(TDEST_WIDTH   - 1 downto 0);
     m00_TUSER  : out STD_LOGIC_VECTOR(TUSER_WIDTH   - 1 downto 0);
     m00_TWAKEUP : out  STD_LOGIC;
     m00_TSTART : out STD_LOGIC
   );
end AXIS_FIFO;

architecture Behavioral of AXIS_FIFO is

  component fifo_sync_1_0 is
    generic (
      g_data_width              : natural;
      g_pipe_width              : natural := 1;
      g_size                    : natural;
      g_show_ahead              : boolean := false;
  
      g_almost_empty_threshold  : integer := 0;  -- threshold for almost empty flag
      g_almost_full_threshold   : integer := 0   -- threshold for almost full flag
  
      );
    
    port(
      i_clk                     : in  std_logic;
      i_reset                   : in  std_logic;
      
      i_wr_data                 : in  std_logic_vector(g_data_width-1 downto 0);
      i_wren                    : in  std_logic;
      
      i_rden                    : in  std_logic;
      -- rd pipe allows data to be passed with equal pipe delay as the rden to rddata output
      -- This is sometimes useful for start and last flags for example.
      i_rd_pipe                 : in  std_logic_vector(g_pipe_width-1 downto 0) := (others => '0');
      o_rd_data                 : out std_logic_vector(g_data_width-1 downto 0);
      o_rddata_valid            : out std_logic;
      o_rd_pipe                 : out std_logic_vector(g_pipe_width-1 downto 0);
      
      -- Status Flags
      o_empty                   : out std_logic;
      o_full                    : out std_logic;
      o_almost_empty            : out std_logic;
      o_almost_full             : out std_logic;
      o_count                   : out unsigned(f_log2_ceil(g_size) downto 0);
      
      -- Error Flags
      o_fifo_overflow           : out std_logic;
      o_fifo_underflow          : out std_logic   
      
    );
  end component;
  
  component fifo_async_1_0 is
    generic 
    (
      g_data_width              : natural;
      g_pipe_width              : natural := 1;
      g_size                    : natural;
      g_show_ahead              : boolean := false;
  
      g_almost_empty_threshold  : integer := 0;  -- threshold for almost empty flag
      g_almost_full_threshold   : integer := 0   -- threshold for almost full flag
    );
    port
    (
      i_wrclk                   : in  std_logic;
      i_wrreset                 : in  std_logic;
      
      i_wr_data                 : in  std_logic_vector(g_data_width-1 downto 0);
      i_wren                    : in  std_logic;
      o_full_wrclk              : out std_logic;
      o_almost_full_wrclk       : out std_logic;
  
      
      o_count_wrclk             : out unsigned(f_log2_ceil(g_size) downto 0);
      -- WR Error Flags
      o_fifo_overflow_wrclk     : out std_logic;
      
      -------------------------------------------
      i_rdclk                   : in std_logic;
      i_rdreset                 : in std_logic;
      i_rden                    : in  std_logic;
      -- rd pipe allows data to be passed with equal pipe delay as the rden to rddata output
      -- This is sometimes useful for start and last flags for example.
      i_rd_pipe                 : in  std_logic_vector(g_pipe_width-1 downto 0) := (others => '0');
      o_rd_data                 : out std_logic_vector(g_data_width-1 downto 0);
      o_rddata_valid            : out std_logic;
      o_rd_pipe                 : out std_logic_vector(g_pipe_width-1 downto 0);
      
      -- Status Flags on rdclk
      o_empty_rdclk             : out std_logic;
      --o_full_rdclk              : out std_logic;
      --o_almost_full_rdclk       : out std_logic;
      o_almost_empty_rdclk      : out std_logic;
  
      o_count_rdclk             : out unsigned(f_log2_ceil(g_size) downto 0);
      
      -- RD Error Flags
     
      o_fifo_underflow          : out std_logic   
      
    );
  end component;

  constant meta_data_width : natural := TUSER_WIDTH + TDATA_width/8+TID_WIDTH + TDEST_WIDTH + 3;
  constant g_data_width    : natural := TDATA_WIDTH + meta_data_width;
  constant g_pipe_width    : natural := 1;
  signal fifo_data_in   : std_logic_vector (g_data_width - 1 downto 0);
  signal fifo_data_out  : std_logic_vector (g_data_width - 1 downto 0);
  signal meta_data_out  : std_logic_vector (meta_data_width-1 downto 0);
  signal meta_data_in   : std_logic_vector (meta_data_width-1 downto 0);
  signal m00_TVALIDn    : std_logic;
  signal s00_TREADYn    : std_logic;
  signal i_rd_pipe      : std_logic_vector(g_pipe_width - 1 downto 0) := (others => '0');
  constant TSTRB_WIDTH      : integer := TDATA_WIDTH/8;

  constant TDEST_low        : integer := 0;  
  constant TDEST_high       : integer := TDEST_low       + TDEST_WIDTH - 1;  
  constant TID_low          : integer := TDEST_high      + 1; 
  constant TID_high         : integer := TDEST_low       + TID_WIDTH - 1; 
  constant TSTRB_low        : integer := TID_high        + 1; 
  constant TSTRB_high       : integer := TSTRB_low       + TSTRB_WIDTH - 1; 
  constant TUSER_low        : integer := TSTRB_high      + 1; 
  constant TUSER_high       : integer := TUSER_low       + TUSER_WIDTH - 1; 
  constant TSTART_position  : integer := TUSER_high      + 1;  
  constant TLAST_position   : integer := TSTART_position + 1; 
  constant TWAKEUP_position : integer := TLAST_position  + 1; 
  

begin

  m00_TVALID <= not m00_TVALIDn;
  s00_TREADY <= not s00_TREADYn;
  
  meta_data_in(TWAKEUP_position)            <= s00_TWAKEUP;
  meta_data_in( TLAST_position)             <= s00_TLAST;
  meta_data_in(TSTART_position)             <= s00_TSTART;
  meta_data_in(TUSER_high downto TUSER_low) <= s00_TUSER;
  meta_data_in(TSTRB_high downto TSTRB_low) <= s00_TSTRB;
  meta_data_in(  TID_high downto   TID_low) <= s00_TID;
  meta_data_in(TDEST_high downto TDEST_low) <= s00_TDEST;
  
  m00_TWAKEUP <= meta_data_out(TWAKEUP_position);
  m00_TLAST   <= meta_data_out(TLAST_position);
  m00_TSTART  <= meta_data_out(TSTART_position);
  m00_TUSER   <= meta_data_out(TUSER_high downto TUSER_low);
  m00_TSTRB   <= meta_data_out(TSTRB_high downto TSTRB_low);
  m00_TID     <= meta_data_out(  TID_high downto   TID_low);
  m00_TDEST   <= meta_data_out(TDEST_high downto TDEST_low);
  
  fifo_data_in  <= meta_data_in & s00_TDATA;
  meta_data_out <= fifo_data_out(g_data_width - 1 downto TDATA_WIDTH);
  m00_TDATA     <= fifo_data_out(TDATA_WIDTH  - 1 downto 0);
  i_rd_pipe     <= (others => '0');
  
  SYNC_ASYNC: if ASYNC = False generate
    sync_fifo : fifo_sync_1_0
    generic map
    (
      g_data_width => g_data_width,
      g_pipe_width => g_pipe_width,
      g_size       => g_size,
      g_show_ahead => g_show_ahead,
  
      g_almost_empty_threshold => g_almost_empty_threshold,
      g_almost_full_threshold => g_almost_full_threshold
  
    )
    port map
    (
      i_clk => s00_ACLK,
      i_reset => s00_ARESET,
      
      i_wr_data => fifo_data_in,
      i_wren   => s00_TVALID,
      
      i_rden => m00_TREADY,
      -- rd pipe allows data to be passed with equal pipe delay as the rden to rddata output
      -- This is sometimes useful for start and last flags for example.
      i_rd_pipe  => (others => '0'),
      o_rd_data => fifo_data_out,
      o_rddata_valid => m00_TVALID
      --o_rd_pipe => meta_data_out
      
--      -- Status Flags
--      o_empty                   : out std_logic;
--      o_full                    : out std_logic;
--      o_almost_empty            : out std_logic;
--      o_almost_full             : out std_logic;
--      o_count                   : out unsigned(f_log2_ceil(g_size) downto 0);
      
--      -- Error Flags
--      o_fifo_overflow           : out std_logic;
--      o_fifo_underflow          : out std_logic   
      
    );
  
  else generate
   async_fifo: fifo_async_1_0
    generic map
    (
      g_data_width => g_data_width,
      g_pipe_width => g_pipe_width,
      g_size       => g_size,
      g_show_ahead => g_show_ahead,
  
      g_almost_empty_threshold => g_almost_empty_threshold,
      g_almost_full_threshold => g_almost_full_threshold
    )
    port map
    (
      i_wrclk => s00_ACLK,
      i_wrreset => s00_ARESET,
      
      i_wr_data => fifo_data_in,
      i_wren  => s00_TVALID,
      --o_full_wrclk              : out std_logic;
      o_almost_full_wrclk => s00_TREADYn,
  
      
      --o_count_wrclk             : out unsigned(f_log2_ceil(g_size) downto 0);
      -- WR Error Flags
      --o_fifo_overflow_wrclk     : out std_logic;
      
      -------------------------------------------
      i_rdclk => m00_ACLK,
      i_rdreset => m00_ARESET,
      i_rden  => m00_TREADY,--                  : in  std_logic;
      -- rd pipe allows data to be passed with equal pipe delay as the rden to rddata output
      -- This is sometimes useful for start and last flags for example.
      i_rd_pipe => i_rd_pipe,
      o_rd_data => fifo_data_out,
      --o_rddata_valid            : out std_logic;
      --o_rd_pipe => ,
      
      -- Status Flags on rdclk
      o_empty_rdclk => m00_TVALIDn
      --o_full_rdclk              : out std_logic;
      --o_almost_empty_rdclk => s00_TREADYn
      --o_almost_empty_rdclk      : out std_logic;
  
      --o_count_rdclk             : out unsigned(f_log2_ceil(g_size) downto 0);
      
      -- RD Error Flags
     
      --o_fifo_underflow          : out std_logic   
      
    );
  end generate;


end Behavioral;
