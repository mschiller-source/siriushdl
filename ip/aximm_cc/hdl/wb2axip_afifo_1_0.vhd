--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  wb2axip_afifo_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Asynchronous FIFO (write and read side on unrelated clocks)
--
-- A VHDL translation of afifo.v (module wb2axip_afifo) from the WB2AXIP project (Gisselquist
-- Technology, LLC, Apache License 2.0, https://github.com/ZipCPU/wb2axip), without its formal
-- properties. It behaves the same as the Verilog on every clock cycle. Generics and ports keep
-- the names of the Verilog; the one-bit parameters are 0 or 1.
--
-- The write and read addresses are kept as Gray codes and each is carried into the other clock
-- domain through a chain of NFF registers. The write side compares its own address with the
-- synchronized read address to make o_wr_full, the read side does the reverse for o_rd_empty.
-- Both resets are asynchronous and active low. The memory is read without a clock.
--
--   LGFIFO              log2 of the number of entries, 2 or more
--   WIDTH               number of bits in an entry
--   NFF                 number of registers in each clock crossing, 2 or more
--   WRITE_ON_POSEDGE    1: the write side uses the rising edge of i_wclk, 0: the falling edge
--   OPT_REGISTER_READS  1: o_rd_data and o_rd_empty are registered (one more cycle of latency)
--                       0: they come straight from the memory and the address comparison
--
-- One difference from the Verilog in simulation only: while the read side has never been
-- reset its read address is undefined. The Verilog then reads undefined data, this unit reads
-- entry 0.
--------------------------------------------------------------------------------
-- Copyright (C) 2019-2024 Gisselquist Technology, LLC (original Verilog)
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA. (VHDL translation)
-- Licensed under the Apache License, Version 2.0: http://www.apache.org/licenses/LICENSE-2.0
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

entity wb2axip_afifo_1_0 is
  generic (
    LGFIFO             : natural              := 3;
    WIDTH              : natural              := 16;
    NFF                : natural              := 2;
    WRITE_ON_POSEDGE   : natural range 0 to 1 := 1;
    OPT_REGISTER_READS : natural range 0 to 1 := 1
  );
  port (
    -- Write side
    i_wclk       : in  std_logic;
    i_wr_reset_n : in  std_logic;
    i_wr         : in  std_logic;
    i_wr_data    : in  std_logic_vector(WIDTH-1 downto 0);
    o_wr_full    : out std_logic;
    -- Read side
    i_rclk       : in  std_logic;
    i_rd_reset_n : in  std_logic;
    i_rd         : in  std_logic;
    o_rd_data    : out std_logic_vector(WIDTH-1 downto 0);
    o_rd_empty   : out std_logic
  );
end entity wb2axip_afifo_1_0;

architecture rtl of wb2axip_afifo_1_0 is

  -- Index of the top bit of an address: one more bit than needed to address the memory
  constant MSB : natural := LGFIFO;

  subtype t_addr is std_logic_vector(LGFIFO downto 0);
  type t_mem is array (0 to 2**LGFIFO-1) of std_logic_vector(WIDTH-1 downto 0);

  -- Binary to Gray code
  function f_gray(a : t_addr) return t_addr is
  begin
    return a xor ('0' & a(LGFIFO downto 1));
  end function;

  -- Equality as Verilog "==" gives it: '0' when a defined bit differs, '1' when all bits are
  -- equal, undefined when that cannot be told
  function f_eq(a, b : t_addr) return std_logic is
    variable r : std_logic := '1';
  begin
    for i in a'range loop
      r := r and (a(i) xnor b(i));
    end loop;
    return r;
  end function;

  signal mem : t_mem;

  signal rd_addr, wr_addr           : t_addr;
  signal rd_wgray, wr_rgray         : t_addr;
  signal next_rd_addr, next_wr_addr : t_addr;
  signal rgray, wgray               : t_addr;
  -- The clock crossing registers, all but the last stage, newest value in the lowest bits
  signal rgray_cross, wgray_cross   : std_logic_vector((LGFIFO+1)*(NFF-1)-1 downto 0);

  signal lcl_rd_data  : std_logic_vector(WIDTH-1 downto 0);
  signal lcl_read     : std_logic;
  signal lcl_rd_empty : std_logic;
  signal wr_full      : std_logic;

  attribute keep      : boolean;
  attribute ASYNC_REG : string;
  attribute keep of rgray, wgray                  : signal is true;
  attribute keep of rgray_cross, wgray_cross      : signal is true;
  attribute ASYNC_REG of rgray_cross, wgray_cross : signal is "TRUE";

begin

  assert LGFIFO >= 2
    report "wb2axip_afifo_1_0: LGFIFO = " & integer'image(LGFIFO) & " is not supported, it has to be 2 or more"
    severity failure;
  assert NFF >= 2
    report "wb2axip_afifo_1_0: NFF = " & integer'image(NFF) & " is not supported, it has to be 2 or more"
    severity failure;
  assert WIDTH >= 1
    report "wb2axip_afifo_1_0: WIDTH = " & integer'image(WIDTH) & " is not supported, it has to be 1 or more"
    severity failure;

  ------------------------------------------------------------------------------
  -- Write side: address, memory write and the read address brought over.
  -- The two branches differ only in the clock edge they use. The clock is used directly,
  -- not through an inverted copy, so that no simulation delta is added to it.
  ------------------------------------------------------------------------------
  next_wr_addr <= std_logic_vector(unsigned(wr_addr) + 1);

  posedge_writes_gen : if WRITE_ON_POSEDGE = 1 generate

    wr_addr_proc : process(i_wclk, i_wr_reset_n)
    begin
      if i_wr_reset_n = '0' then
        wr_addr <= (others => '0');
        wgray   <= (others => '0');
      elsif rising_edge(i_wclk) then
        if i_wr = '1' and wr_full = '0' then
          wr_addr <= next_wr_addr;
          wgray   <= f_gray(next_wr_addr);
        end if;
      end if;
    end process wr_addr_proc;

    mem_write_proc : process(i_wclk)
    begin
      if rising_edge(i_wclk) then
        if i_wr = '1' and wr_full = '0' then
          mem(to_integer(unsigned(wr_addr(LGFIFO-1 downto 0)))) <= i_wr_data;
        end if;
      end if;
    end process mem_write_proc;

    -- read address -> wr_rgray
    rgray_cross_proc : process(i_wclk, i_wr_reset_n)
      variable v_shift : std_logic_vector((LGFIFO+1)*NFF-1 downto 0);
    begin
      if i_wr_reset_n = '0' then
        wr_rgray    <= (others => '0');
        rgray_cross <= (others => '0');
      elsif rising_edge(i_wclk) then
        v_shift     := rgray_cross & rgray;
        wr_rgray    <= v_shift(v_shift'high downto rgray_cross'length);
        rgray_cross <= v_shift(rgray_cross'range);
      end if;
    end process rgray_cross_proc;

  end generate posedge_writes_gen;

  negedge_writes_gen : if WRITE_ON_POSEDGE = 0 generate

    wr_addr_proc : process(i_wclk, i_wr_reset_n)
    begin
      if i_wr_reset_n = '0' then
        wr_addr <= (others => '0');
        wgray   <= (others => '0');
      elsif falling_edge(i_wclk) then
        if i_wr = '1' and wr_full = '0' then
          wr_addr <= next_wr_addr;
          wgray   <= f_gray(next_wr_addr);
        end if;
      end if;
    end process wr_addr_proc;

    mem_write_proc : process(i_wclk)
    begin
      if falling_edge(i_wclk) then
        if i_wr = '1' and wr_full = '0' then
          mem(to_integer(unsigned(wr_addr(LGFIFO-1 downto 0)))) <= i_wr_data;
        end if;
      end if;
    end process mem_write_proc;

    -- read address -> wr_rgray
    rgray_cross_proc : process(i_wclk, i_wr_reset_n)
      variable v_shift : std_logic_vector((LGFIFO+1)*NFF-1 downto 0);
    begin
      if i_wr_reset_n = '0' then
        wr_rgray    <= (others => '0');
        rgray_cross <= (others => '0');
      elsif falling_edge(i_wclk) then
        v_shift     := rgray_cross & rgray;
        wr_rgray    <= v_shift(v_shift'high downto rgray_cross'length);
        rgray_cross <= v_shift(rgray_cross'range);
      end if;
    end process rgray_cross_proc;

  end generate negedge_writes_gen;

  ------------------------------------------------------------------------------
  -- Read side: address, memory read and the write address brought over
  ------------------------------------------------------------------------------
  next_rd_addr <= std_logic_vector(unsigned(rd_addr) + 1);

  rd_addr_proc : process(i_rclk, i_rd_reset_n)
  begin
    if i_rd_reset_n = '0' then
      rd_addr <= (others => '0');
      rgray   <= (others => '0');
    elsif rising_edge(i_rclk) then
      if lcl_read = '1' and lcl_rd_empty = '0' then
        rd_addr <= next_rd_addr;
        rgray   <= f_gray(next_rd_addr);
      end if;
    end if;
  end process rd_addr_proc;

  lcl_rd_data <= mem(to_integer(unsigned(rd_addr(LGFIFO-1 downto 0))));

  -- write address -> rd_wgray
  wgray_cross_proc : process(i_rclk, i_rd_reset_n)
    variable v_shift : std_logic_vector((LGFIFO+1)*NFF-1 downto 0);
  begin
    if i_rd_reset_n = '0' then
      rd_wgray    <= (others => '0');
      wgray_cross <= (others => '0');
    elsif rising_edge(i_rclk) then
      v_shift     := wgray_cross & wgray;
      rd_wgray    <= v_shift(v_shift'high downto wgray_cross'length);
      wgray_cross <= v_shift(wgray_cross'range);
    end if;
  end process wgray_cross_proc;

  ------------------------------------------------------------------------------
  -- Flags
  ------------------------------------------------------------------------------
  -- Full: the write address is one whole turn ahead of the read address. In Gray code that
  -- is the same value with the top two bits inverted.
  wr_full   <= f_eq(wr_rgray, (not wgray(MSB downto MSB-1)) & wgray(MSB-2 downto 0));
  o_wr_full <= wr_full;

  lcl_rd_empty <= f_eq(rd_wgray, rgray);

  registered_read_gen : if OPT_REGISTER_READS = 1 generate
    signal rd_empty : std_logic;
  begin

    -- The output register is refilled when it is empty or when its word is taken
    lcl_read   <= rd_empty or i_rd;
    o_rd_empty <= rd_empty;

    rd_empty_proc : process(i_rclk, i_rd_reset_n)
    begin
      if i_rd_reset_n = '0' then
        rd_empty <= '1';
      elsif rising_edge(i_rclk) then
        if lcl_read = '1' then
          rd_empty <= lcl_rd_empty;
        end if;
      end if;
    end process rd_empty_proc;

    rd_data_proc : process(i_rclk)
    begin
      if rising_edge(i_rclk) then
        if lcl_read = '1' then
          o_rd_data <= lcl_rd_data;
        end if;
      end if;
    end process rd_data_proc;

  end generate registered_read_gen;

  combinatorial_flags_gen : if OPT_REGISTER_READS = 0 generate
    lcl_read   <= i_rd;
    o_rd_empty <= lcl_rd_empty;
    o_rd_data  <= lcl_rd_data;
  end generate combinatorial_flags_gen;

end architecture rtl;
