--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
--
-- Unit name:  skidbuffer_1_0
-- Created by: Claude (Anthropic)
-- Created on: 2026-12-20
-- Description: Skid buffer for a valid/ready handshake
--
-- A VHDL translation of skidbuffer.v from the WB2AXIP project (Gisselquist Technology, LLC,
-- Apache License 2.0, https://github.com/ZipCPU/wb2axip), without its formal properties.
-- It behaves the same as the Verilog on every clock cycle. Generics and ports keep the names
-- of the Verilog; the one-bit parameters are 0 or 1.
--
-- o_ready can be registered because one word of storage (the "skid" register) catches the
-- word that arrives in the cycle the downstream side stalls.
--
--   OPT_LOWPOWER     1: data outputs are zero whenever valid is low
--   OPT_OUTREG       1: o_valid and o_data are registered, 0: they are combinational
--   OPT_PASSTHROUGH  1: no buffer at all, inputs are wired to outputs
--   DW               width of the data
--   OPT_INITIAL      1: registers start at zero, 0: they start undefined
--------------------------------------------------------------------------------
-- Copyright (C) 2019-2024 Gisselquist Technology, LLC (original Verilog)
-- Copyright (C) 2026 Associated Universities, Inc. Washington DC, USA. (VHDL translation)
-- Licensed under the Apache License, Version 2.0: http://www.apache.org/licenses/LICENSE-2.0
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;

entity skidbuffer_1_0 is
  generic (
    OPT_LOWPOWER    : natural range 0 to 1 := 0;
    OPT_OUTREG      : natural range 0 to 1 := 1;
    OPT_PASSTHROUGH : natural range 0 to 1 := 0;
    DW              : natural              := 8;
    OPT_INITIAL     : natural range 0 to 1 := 1
  );
  port (
    i_clk   : in  std_logic;
    i_reset : in  std_logic;
    i_valid : in  std_logic;
    o_ready : out std_logic;
    i_data  : in  std_logic_vector(DW-1 downto 0);
    o_valid : out std_logic;
    i_ready : in  std_logic;
    o_data  : out std_logic_vector(DW-1 downto 0)
  );
end entity skidbuffer_1_0;

architecture rtl of skidbuffer_1_0 is

  -- Start value of a register: zero with OPT_INITIAL, undefined without (as in the Verilog)
  function f_init return std_logic is
  begin
    if OPT_INITIAL = 1 then
      return '0';
    end if;
    return 'U';
  end function;

  constant c_zero : std_logic_vector(DW-1 downto 0) := (others => '0');

begin

  passthrough_gen : if OPT_PASSTHROUGH = 1 generate
    o_valid <= i_valid;
    o_ready <= i_ready;
    o_data  <= c_zero when (i_valid = '0' and OPT_LOWPOWER = 1) else i_data;
  end generate passthrough_gen;

  logic_gen : if OPT_PASSTHROUGH = 0 generate
    signal r_valid   : std_logic := f_init;
    signal r_data    : std_logic_vector(DW-1 downto 0) := (others => f_init);
    signal o_ready_i : std_logic;
    signal o_valid_i : std_logic;
  begin

    o_ready_i <= not r_valid;
    o_ready   <= o_ready_i;
    o_valid   <= o_valid_i;

    -- The skid register holds a word when one arrived while the output was stalled
    r_valid_proc : process(i_clk)
    begin
      if rising_edge(i_clk) then
        if i_reset = '1' then
          r_valid <= '0';
        elsif (i_valid = '1' and o_ready_i = '1') and (o_valid_i = '1' and i_ready = '0') then
          r_valid <= '1';
        elsif i_ready = '1' then
          r_valid <= '0';
        end if;
      end if;
    end process r_valid_proc;

    r_data_proc : process(i_clk)
    begin
      if rising_edge(i_clk) then
        if OPT_LOWPOWER = 1 and i_reset = '1' then
          r_data <= c_zero;
        elsif OPT_LOWPOWER = 1 and (o_valid_i = '0' or i_ready = '1') then
          r_data <= c_zero;
        elsif (OPT_LOWPOWER = 0 or OPT_OUTREG = 0 or i_valid = '1') and o_ready_i = '1' then
          r_data <= i_data;
        end if;
      end if;
    end process r_data_proc;

    net_output_gen : if OPT_OUTREG = 0 generate
      o_valid_i <= '1' when i_reset = '0' and (i_valid = '1' or r_valid = '1') else '0';

      o_data <= r_data when r_valid = '1' else
                i_data when (OPT_LOWPOWER = 0 or i_valid = '1') else
                c_zero;
    end generate net_output_gen;

    reg_output_gen : if OPT_OUTREG = 1 generate
      signal ro_valid : std_logic := f_init;
      signal ro_data  : std_logic_vector(DW-1 downto 0) := (others => f_init);
    begin
      o_valid_i <= ro_valid;
      o_data    <= ro_data;

      ro_valid_proc : process(i_clk)
      begin
        if rising_edge(i_clk) then
          if i_reset = '1' then
            ro_valid <= '0';
          elsif ro_valid = '0' or i_ready = '1' then
            ro_valid <= i_valid or r_valid;
          end if;
        end if;
      end process ro_valid_proc;

      ro_data_proc : process(i_clk)
      begin
        if rising_edge(i_clk) then
          if OPT_LOWPOWER = 1 and i_reset = '1' then
            ro_data <= c_zero;
          elsif ro_valid = '0' or i_ready = '1' then
            if r_valid = '1' then
              ro_data <= r_data;
            elsif OPT_LOWPOWER = 0 or i_valid = '1' then
              ro_data <= i_data;
            else
              ro_data <= c_zero;
            end if;
          end if;
        end if;
      end process ro_data_proc;
    end generate reg_output_gen;

  end generate logic_gen;

end architecture rtl;
