--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  wb2axip_sfifo_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Synchronous FIFO
--
-- A VHDL translation of wb2axip_sfifo.v (sfifo.v) from the WB2AXIP project (Gisselquist
-- Technology, LLC, https://github.com/ZipCPU/wb2axip), without its formal properties.
-- It behaves the same as the Verilog on every clock cycle. Generics and ports keep the names
-- of the Verilog; the one-bit parameters are 0 or 1.
--
-- The FIFO holds 2**LGFLEN words. A word is written in a cycle with i_wr high and o_full low,
-- and the word on o_data is taken in a cycle with i_rd high and o_empty low. o_fill is the
-- number of words held.
--
--   BW                 width of a word
--   LGFLEN             log2 of the number of words
--   OPT_ASYNC_READ     1: o_data is read from the memory combinationally (distributed RAM),
--                      0: the memory is read with a clock (block RAM) and a word written to
--                         an empty FIFO goes around the memory
--   OPT_WRITE_ON_FULL  1: a full FIFO accepts a word in a cycle in which one is read
--   OPT_READ_ON_EMPTY  1: an empty FIFO passes i_data straight to o_data in a cycle in which
--                         a word is written
--------------------------------------------------------------------------------
-- Original Verilog written by Dan Gisselquist, Gisselquist Technology, LLC, and granted to
-- the public domain by its author; the WB2AXIP project is under the Apache License 2.0.
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA. (VHDL translation)
-- Licensed under the Apache License, Version 2.0: http://www.apache.org/licenses/LICENSE-2.0
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

entity wb2axip_sfifo_1_0 is
  generic (
    BW                : natural              := 8;
    LGFLEN            : natural              := 4;
    OPT_ASYNC_READ    : natural range 0 to 1 := 1;
    OPT_WRITE_ON_FULL : natural range 0 to 1 := 0;
    OPT_READ_ON_EMPTY : natural range 0 to 1 := 0
  );
  port (
    i_clk   : in  std_logic;
    i_reset : in  std_logic;
    -- Write interface
    i_wr    : in  std_logic;
    i_data  : in  std_logic_vector(BW-1 downto 0);
    o_full  : out std_logic;
    o_fill  : out std_logic_vector(LGFLEN downto 0);
    -- Read interface
    i_rd    : in  std_logic;
    o_data  : out std_logic_vector(BW-1 downto 0);
    o_empty : out std_logic
  );
end entity wb2axip_sfifo_1_0;

architecture rtl of wb2axip_sfifo_1_0 is

  constant FLEN : natural := 2**LGFLEN;

  type t_mem is array (0 to FLEN-1) of std_logic_vector(BW-1 downto 0);

  -- With the registered read, word 0 of the memory starts at zero (as in the Verilog); the
  -- rest of the memory starts undefined
  function f_mem_init return t_mem is
    variable m : t_mem;
  begin
    if OPT_ASYNC_READ = 0 then
      m(0) := (others => '0');
    end if;
    return m;
  end function;

  function f_sl(b : boolean) return std_logic is
  begin
    if b then
      return '1';
    end if;
    return '0';
  end function;

  constant c_almost_full : unsigned(LGFLEN downto 0) := to_unsigned(FLEN-1, LGFLEN+1);
  constant c_full        : unsigned(LGFLEN downto 0) := to_unsigned(FLEN, LGFLEN+1);

  signal r_full   : std_logic := '0';
  signal r_empty  : std_logic := '1';
  signal mem      : t_mem := f_mem_init;
  signal wr_addr  : unsigned(LGFLEN downto 0) := (others => '0');
  signal rd_addr  : unsigned(LGFLEN downto 0) := (others => '0');
  signal fill     : unsigned(LGFLEN downto 0) := (others => '0');

  signal o_full_i  : std_logic;
  signal o_empty_i : std_logic;
  signal w_wr      : std_logic;
  signal w_rd      : std_logic;
  signal wr_rd     : std_logic_vector(1 downto 0);

begin

  assert LGFLEN >= 1
    report "wb2axip_sfifo_1_0: LGFLEN must be at least 1"
    severity failure;

  w_wr  <= i_wr and not o_full_i;
  w_rd  <= i_rd and not o_empty_i;
  wr_rd <= w_wr & w_rd;

  o_full  <= o_full_i;
  o_empty <= o_empty_i;
  o_fill  <= std_logic_vector(fill);

  ------------------------------------------------------------------------------
  -- Write half
  ------------------------------------------------------------------------------

  -- Number of words in the FIFO
  o_fill_proc : process(i_clk)
  begin
    if rising_edge(i_clk) then
      if i_reset = '1' then
        fill <= (others => '0');
      else
        case wr_rd is
          when "01"   => fill <= fill - 1;
          when "10"   => fill <= fill + 1;
          when others => fill <= wr_addr - rd_addr;
        end case;
      end if;
    end if;
  end process o_fill_proc;

  r_full_proc : process(i_clk)
  begin
    if rising_edge(i_clk) then
      if i_reset = '1' then
        r_full <= '0';
      else
        case wr_rd is
          when "01"   => r_full <= '0';
          when "10"   => r_full <= f_sl(fill = c_almost_full);
          when others => r_full <= f_sl(fill = c_full);
        end case;
      end if;
    end if;
  end process r_full_proc;

  o_full_i <= '0' when (i_rd = '1' and OPT_WRITE_ON_FULL = 1) else r_full;

  -- Write pointer
  wr_addr_proc : process(i_clk)
  begin
    if rising_edge(i_clk) then
      if i_reset = '1' then
        wr_addr <= (others => '0');
      elsif w_wr = '1' then
        wr_addr <= wr_addr + 1;
      end if;
    end if;
  end process wr_addr_proc;

  -- Write to the memory
  mem_write_proc : process(i_clk)
  begin
    if rising_edge(i_clk) then
      if w_wr = '1' then
        mem(to_integer(wr_addr(LGFLEN-1 downto 0))) <= i_data;
      end if;
    end if;
  end process mem_write_proc;

  ------------------------------------------------------------------------------
  -- Read half
  ------------------------------------------------------------------------------

  -- Read pointer
  rd_addr_proc : process(i_clk)
  begin
    if rising_edge(i_clk) then
      if i_reset = '1' then
        rd_addr <= (others => '0');
      elsif w_rd = '1' then
        rd_addr <= rd_addr + 1;
      end if;
    end if;
  end process rd_addr_proc;

  r_empty_proc : process(i_clk)
  begin
    if rising_edge(i_clk) then
      if i_reset = '1' then
        r_empty <= '1';
      else
        case wr_rd is
          when "01"   => r_empty <= f_sl(fill <= 1);
          when "10"   => r_empty <= '0';
          when others => null;
        end case;
      end if;
    end if;
  end process r_empty_proc;

  o_empty_i <= '0' when (OPT_READ_ON_EMPTY = 1 and i_wr = '1') else r_empty;

  -- Combinational read; an empty FIFO shows the word being written
  asynchronous_read_on_empty_gen : if OPT_ASYNC_READ = 1 and OPT_READ_ON_EMPTY = 1 generate
    o_data <= i_data when r_empty = '1' else
              mem(to_integer(rd_addr(LGFLEN-1 downto 0)));
  end generate asynchronous_read_on_empty_gen;

  -- Combinational read
  asynchronous_read_gen : if OPT_ASYNC_READ = 1 and OPT_READ_ON_EMPTY = 0 generate
    o_data <= mem(to_integer(rd_addr(LGFLEN-1 downto 0)));
  end generate asynchronous_read_gen;

  -- Clocked read. The memory is read one word ahead, each time a word is taken. A word that
  -- is written while the FIFO is empty (or holds its last word, which is being taken) would
  -- come out of the memory too late, so it is also kept in a bypass register.
  registered_read_gen : if OPT_ASYNC_READ = 0 generate
    signal bypass_valid : std_logic := '0';
    signal bypass_data  : std_logic_vector(BW-1 downto 0);
    signal rd_data      : std_logic_vector(BW-1 downto 0) := (others => '0');
    signal rd_next      : unsigned(LGFLEN-1 downto 0);
  begin

    rd_next <= rd_addr(LGFLEN-1 downto 0) + 1;

    bypass_valid_proc : process(i_clk)
    begin
      if rising_edge(i_clk) then
        if i_reset = '1' then
          bypass_valid <= '0';
        elsif r_empty = '1' or i_rd = '1' then
          if i_wr = '0' then
            bypass_valid <= '0';
          elsif r_empty = '1' or (i_rd = '1' and fill = 1) then
            bypass_valid <= '1';
          else
            bypass_valid <= '0';
          end if;
        end if;
      end if;
    end process bypass_valid_proc;

    bypass_data_proc : process(i_clk)
    begin
      if rising_edge(i_clk) then
        if r_empty = '1' or i_rd = '1' then
          bypass_data <= i_data;
        end if;
      end if;
    end process bypass_data_proc;

    rd_data_proc : process(i_clk)
    begin
      if rising_edge(i_clk) then
        if w_rd = '1' then
          rd_data <= mem(to_integer(rd_next));
        end if;
      end if;
    end process rd_data_proc;

    o_data <= i_data      when (OPT_READ_ON_EMPTY = 1 and r_empty = '1') else
              bypass_data when bypass_valid = '1' else
              rd_data;
  end generate registered_read_gen;

end architecture rtl;
