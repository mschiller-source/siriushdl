--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  addrdecode_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Address decoder for a bus crossbar
--
-- A VHDL translation of addrdecode.v from the WB2AXIP project (Gisselquist Technology, LLC,
-- Apache License 2.0, https://github.com/ZipCPU/wb2axip), without its formal properties.
-- It behaves the same as the Verilog on every clock cycle. Generics and ports keep the names
-- of the Verilog; the one-bit parameters are 0 or 1.
--
-- A request (i_valid, i_addr, i_data) goes in and the same request comes out with o_decode
-- added. o_decode has one bit for each slave and one more, bit NS, that is set when the
-- address belongs to no slave. At most one bit is set. The handshake is valid/stall
-- (stall is the opposite of ready).
--
--   NS              number of slaves
--   AW              width of the address
--   DW              width of the data that travels with the address
--   SLAVE_ADDR      address of each slave, NS*AW bits, slave k in bits k*AW+AW-1 downto k*AW
--                   (counted from the right end of the vector)
--   SLAVE_MASK      the address bits that have to match for each slave, same layout.
--                   A slave 0 with a mask of zero is the default slave: it gets every
--                   address that no other slave claims, and bit NS is then never set.
--   ACCESS_ALLOWED  one bit per slave, slave 0 at the right end, 0: the slave is never
--                   selected. At least NS bits, the NS at the right end are used.
--   OPT_REGISTERED  1: the outputs are registered (one clock of delay), 0: combinational
--   OPT_LOWPOWER    1: with OPT_REGISTERED, o_addr, o_data and o_decode are zero whenever
--                   o_valid is low
--
-- Unlike the Verilog, SLAVE_ADDR and SLAVE_MASK have no default value.
--------------------------------------------------------------------------------
-- Copyright (C) 2019-2024 Gisselquist Technology, LLC (original Verilog)
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA. (VHDL translation)
-- Licensed under the Apache License, Version 2.0: http://www.apache.org/licenses/LICENSE-2.0
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;

entity addrdecode_1_0 is
  generic (
    NS             : natural := 8;
    AW             : natural := 32;
    DW             : natural := 32+32/8+1+1;
    SLAVE_ADDR     : std_logic_vector;
    SLAVE_MASK     : std_logic_vector;
    ACCESS_ALLOWED : std_logic_vector := (63 downto 0 => '1');
    OPT_REGISTERED : natural range 0 to 1 := 0;
    OPT_LOWPOWER   : natural range 0 to 1 := 0
  );
  port (
    i_clk    : in  std_logic;
    i_reset  : in  std_logic;
    i_valid  : in  std_logic;
    o_stall  : out std_logic;
    i_addr   : in  std_logic_vector(AW-1 downto 0);
    i_data   : in  std_logic_vector(DW-1 downto 0);
    o_valid  : out std_logic;
    i_stall  : in  std_logic;
    o_decode : out std_logic_vector(NS downto 0);
    o_addr   : out std_logic_vector(AW-1 downto 0);
    o_data   : out std_logic_vector(DW-1 downto 0)
  );
end entity addrdecode_1_0;

architecture rtl of addrdecode_1_0 is

  -- The n bits at the right end of v, with the index range n-1 downto 0
  function f_low_bits(v : std_logic_vector; n : natural) return std_logic_vector is
    alias a : std_logic_vector(v'length-1 downto 0) is v;
  begin
    return a(n-1 downto 0);
  end function;

  -- The generics with a known index range, whatever range the actual had
  constant c_slave_addr     : std_logic_vector(NS*AW-1 downto 0) := f_low_bits(SLAVE_ADDR, NS*AW);
  constant c_slave_mask     : std_logic_vector(NS*AW-1 downto 0) := f_low_bits(SLAVE_MASK, NS*AW);
  constant c_access_allowed : std_logic_vector(NS-1 downto 0)    := f_low_bits(ACCESS_ALLOWED, NS);

  -- '1' when every bit is 0, '0' when some bit is 1, otherwise undefined
  -- (the result of "v == 0" in Verilog)
  function f_is_zero(v : std_logic_vector) return std_logic is
    variable unknown : boolean := false;
  begin
    for i in v'range loop
      if v(i) = '1' or v(i) = 'H' then
        return '0';
      elsif v(i) /= '0' and v(i) /= 'L' then
        unknown := true;
      end if;
    end loop;
    if unknown then
      return 'X';
    end if;
    return '1';
  end function;

  -- '1' when some bit is 1 (the result of "|v" in Verilog)
  function f_or(v : std_logic_vector) return std_logic is
    variable r : std_logic := '0';
  begin
    for i in v'range loop
      r := r or v(i);
    end loop;
    return r;
  end function;

  -- OPT_NONESEL says whether an address can belong to no slave. That is the case unless
  -- slave 0 is a default slave: no mask bits set, and access allowed.
  function f_opt_nonesel return boolean is
  begin
    return c_access_allowed(0) /= '1' or f_is_zero(c_slave_mask(AW-1 downto 0)) /= '1';
  end function;

  constant OPT_NONESEL : boolean := f_opt_nonesel;

  constant c_addr_zero   : std_logic_vector(AW-1 downto 0) := (others => '0');
  constant c_data_zero   : std_logic_vector(DW-1 downto 0) := (others => '0');
  constant c_decode_zero : std_logic_vector(NS downto 0)   := (others => '0');

  signal request    : std_logic_vector(NS downto 0);
  signal prerequest : std_logic_vector(NS-1 downto 0);
  signal r_request  : std_logic_vector(NS-1 downto 0);

begin

  assert SLAVE_ADDR'length = NS*AW and SLAVE_MASK'length = NS*AW
    report "addrdecode_1_0: SLAVE_ADDR and SLAVE_MASK must have NS*AW bits" severity failure;
  assert ACCESS_ALLOWED'length >= NS
    report "addrdecode_1_0: ACCESS_ALLOWED must have at least NS bits" severity failure;

  -- prerequest: one bit per slave, set when the address is the slave's address
  prerequest_proc : process(all)
  begin
    for i_m in 0 to NS-1 loop
      prerequest(i_m) <= f_is_zero((i_addr xor c_slave_addr(i_m*AW+AW-1 downto i_m*AW))
                                  and c_slave_mask(i_m*AW+AW-1 downto i_m*AW))
                        and c_access_allowed(i_m);
    end loop;
  end process prerequest_proc;

  -- request for the slaves
  no_default_request_gen : if OPT_NONESEL generate
    request_proc : process(all)
    begin
      for i_m in 0 to NS-1 loop
        r_request(i_m) <= i_valid and prerequest(i_m);
      end loop;
    end process request_proc;
  end generate no_default_request_gen;

  single_slave_gen : if (not OPT_NONESEL) and NS = 1 generate
    r_request(0) <= i_valid;
  end generate single_slave_gen;

  general_case_gen : if (not OPT_NONESEL) and NS /= 1 generate
    -- Slave 0 is the default slave: it is selected only when no other slave is
    request_proc : process(all)
    begin
      for i_m in 0 to NS-1 loop
        r_request(i_m) <= i_valid and prerequest(i_m);
      end loop;
      if f_or(prerequest(NS-1 downto 1)) = '1' then
        r_request(0) <= '0';
      end if;
    end process request_proc;
  end generate general_case_gen;

  request(NS-1 downto 0) <= r_request;

  -- request(NS): a valid request with an address that belongs to no slave
  generate_nonsel_slave_gen : if OPT_NONESEL generate
    request(NS) <= i_valid and f_is_zero(prerequest);
  end generate generate_nonsel_slave_gen;

  no_nonesel_slave_gen : if not OPT_NONESEL generate
    request(NS) <= '0';
  end generate no_nonesel_slave_gen;

  -- o_valid, o_addr, o_data, o_decode, o_stall
  gen_reg_outputs : if OPT_REGISTERED = 1 generate
    signal r_valid  : std_logic := '0';
    signal r_stall  : std_logic;
    signal r_addr   : std_logic_vector(AW-1 downto 0) := (others => '0');
    signal r_data   : std_logic_vector(DW-1 downto 0) := (others => '0');
    signal r_decode : std_logic_vector(NS downto 0)   := (others => '0');
  begin

    o_valid  <= r_valid;
    o_stall  <= r_stall;
    o_addr   <= r_addr;
    o_data   <= r_data;
    o_decode <= r_decode;

    o_valid_proc : process(i_clk)
    begin
      if rising_edge(i_clk) then
        if i_reset = '1' then
          r_valid <= '0';
        elsif r_stall = '0' then
          r_valid <= i_valid;
        end if;
      end if;
    end process o_valid_proc;

    o_addr_data_proc : process(i_clk)
    begin
      if rising_edge(i_clk) then
        if i_reset = '1' and OPT_LOWPOWER = 1 then
          r_addr <= c_addr_zero;
          r_data <= c_data_zero;
        elsif (r_valid = '0' or i_stall = '0') and (i_valid = '1' or OPT_LOWPOWER = 0) then
          r_addr <= i_addr;
          r_data <= i_data;
        elsif OPT_LOWPOWER = 1 and i_stall = '0' then
          r_addr <= c_addr_zero;
          r_data <= c_data_zero;
        end if;
      end if;
    end process o_addr_data_proc;

    o_decode_proc : process(i_clk)
    begin
      if rising_edge(i_clk) then
        if i_reset = '1' then
          r_decode <= c_decode_zero;
        elsif (r_valid = '0' or i_stall = '0') and (i_valid = '1' or OPT_LOWPOWER = 0) then
          r_decode <= request;
        elsif OPT_LOWPOWER = 1 and i_stall = '0' then
          r_decode <= c_decode_zero;
        end if;
      end if;
    end process o_decode_proc;

    r_stall <= r_valid and i_stall;

  end generate gen_reg_outputs;

  gen_combinatorial_outputs : if OPT_REGISTERED = 0 generate
    o_valid  <= i_valid;
    o_stall  <= i_stall;
    o_addr   <= i_addr;
    o_data   <= i_data;
    o_decode <= request;
  end generate gen_combinatorial_outputs;

end architecture rtl;
