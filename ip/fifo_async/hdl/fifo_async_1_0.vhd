--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  fifo_async_1_0
-- Created by: Matthew Schiller
-- Created on: October 31, 2023
-- Description: Implement an async fifo
-- 
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;

entity fifo_async_1_0 is
  generic (
    g_data_width              : natural;
    g_pipe_width              : natural := 1;
    g_size                    : natural;
    g_show_ahead              : boolean := false;

    g_almost_empty_threshold  : integer := 0;  -- threshold for almost empty flag
    g_almost_full_threshold   : integer := 0   -- threshold for almost full flag

    );
  
  port(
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
end entity fifo_async_1_0;

architecture fifo_async_1_0_arch of fifo_async_1_0 is

signal rd_pipe            : std_logic_vector(g_pipe_width downto 0);
signal rd_pipe_d1         : std_logic_vector(g_pipe_width downto 0);
signal count              : std_logic_vector(f_log2_ceil(g_size)-1 downto 0);
signal almost_empty       : std_logic;
--signal almost_full        : std_logic;
signal fifo_empty         : std_logic;
signal fifo_full          : std_logic;
signal wr_data            : std_logic_vector(g_data_width-1 downto 0);
signal wren               : std_logic;
signal rden               : std_logic;
signal rden_to_fifo       : std_logic;
signal rd_data            : std_logic_vector(g_data_width-1 downto 0);
signal fifo_full_wrclk    : std_logic;
--signal almost_empty_wrclk : std_logic;
signal almost_full_wrclk  : std_logic;
signal count_wrclk        : std_logic_vector(f_log2_ceil(g_size)-1 downto 0);
--signal rd_pipe_d2     : std_logic_vector(g_pipe_width downto 0);
begin

-- We want flags the underlying fifo doesn't support,
-- So we'll run the fifo un-registered mode, and use the signals
-- to Calculate what we really want.
-- We'll also add registers to wr and rd data to give
-- tools options.  Note this will mean registers are always on
-- Users of this fifo will need to understand the pipe delay
-- on Flags. See documentation for Timing Diagrams.
wr_side_helper : process (i_wrclk)
begin
  if rising_edge(i_wrclk) then
    
    wr_data               <= i_wr_data;
    wren                  <= i_wren;
    o_fifo_overflow_wrclk <= fifo_full_wrclk and wren;
    o_full_wrclk          <= fifo_full_wrclk;

    o_almost_full_wrclk   <= almost_full_wrclk;
    if fifo_full_wrclk='0' then
      o_count_wrclk       <= resize(unsigned(count_wrclk),o_count_wrclk'length);
    else
      o_count_wrclk       <= to_unsigned(g_size,o_count_wrclk'length);
    end if;
    if i_wrreset='1' then
      wren                <= '0';
    end if;
  end if;
end process wr_side_helper;


gc_async_fifo : entity cern_general_cores.inferred_async_fifo
  generic map(
    g_data_width             => g_data_width,
    g_size                   => g_size,
    g_show_ahead             => g_show_ahead,
    g_with_rd_empty          => true,
    g_with_rd_full           => true,
    g_with_rd_almost_empty   => true,
    g_with_rd_almost_full    => false,
    g_with_rd_count          => true,
    g_with_wr_empty          => false,
    g_with_wr_full           => true,
    g_with_wr_almost_empty   => false,
    g_with_wr_almost_full    => true,
    g_with_wr_count          => true,
    g_almost_empty_threshold => g_almost_empty_threshold,
    g_almost_full_threshold  => g_almost_full_threshold,
    g_memory_implementation_hint => "auto"
  ) 
  port map(
    clk_wr_i          => i_wrclk,
    wr_rst_i          => i_wrreset,
    d_i               => wr_data,
    we_i              => wren,
    wr_empty_o        => open,
    wr_full_o         => fifo_full_wrclk,
    wr_almost_empty_o => open,
    wr_almost_full_o  => almost_full_wrclk,
    wr_count_o        => count_wrclk,
    clk_rd_i          => i_rdclk,
    rd_rst_i          => i_rdreset,
    q_o               => rd_data,
    rd_i              => rden_to_fifo,
    rd_empty_o        => fifo_empty,
    rd_full_o         => fifo_full,
    rd_almost_empty_o => almost_empty,
    rd_almost_full_o  => open,
    rd_count_o        => count
  ) ;


rden_to_fifo <= rden and not fifo_empty;
    
    
-- We want flags the underlying fifo doesn't support,
-- So we'll run the fifo un-registered mode, and use the signals
-- to Calculate what we really want.
-- We'll also add registers to wr and rd data to give
-- tools options.  Note this will mean registers are always on
-- Users of this fifo will need to understand the pipe delay
-- on Flags. See documentation for Timing Diagrams.
rdclk_helper_proc : process (i_rdclk)
begin
  if rising_edge(i_rdclk) then
    
    rden                  <= i_rden; 
    o_rd_data             <= rd_data;
    -- only create the ack if the fifo is not empty.
    rd_pipe               <= i_rd_pipe & '0'; -- the enable flag will be added later
    rd_pipe_d1            <= rd_pipe(rd_pipe'length-1 downto 1) & (rden_to_fifo);
    --rd_pipe_d2      <= rd_pipe_d1;
    o_rddata_valid        <= rd_pipe_d1(0);
    o_rd_pipe             <= rd_pipe_d1(rd_pipe_d1'length-1 downto 1);

    o_fifo_underflow      <= fifo_empty and rden; -- underflows can still cause errors, but won't pass to the actual fifo
    o_empty_rdclk         <= fifo_empty;
    --o_full_rdclk          <= fifo_full;
    o_almost_empty_rdclk  <= almost_empty;
    --o_almost_full_rdclk   <= almost_full;
    if fifo_full='0' then
      o_count_rdclk <= resize(unsigned(count),o_count_rdclk'length);
    else
      o_count_rdclk <= to_unsigned(g_size,o_count_rdclk'length);
    end if;
    if i_rdreset='1' then
      rden                <= '0';
      o_rddata_valid      <= '0';
    end if;
  end if;
end process rdclk_helper_proc;

end architecture fifo_async_1_0_arch;
