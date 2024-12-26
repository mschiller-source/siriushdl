--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dual_port_memory_1_0
-- Created by: Matthew Schiller
-- Created on: October 31, 2023
-- Description: Implement a dual port memory
-- 
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library cern_general_cores;
use cern_general_cores.genram_pkg.all;
library siriushdl;
use siriushdl.pkg_sirius_def.all;

entity dual_port_memory_1_0 is
  generic (
    -- standard parameters
    g_data_width                : natural := 16;
    g_size                      : natural := 256;
    g_reg_inputs_clka           : boolean := true;
    g_reg_outputs_clka          : boolean := true;
    g_reg_inputs_clkb           : boolean := true;
    g_reg_outputs_clkb          : boolean := true;
    
    g_with_byte_enable          : boolean := false;
    g_addr_conflict_resolution  : string  := "read_first";
    g_init_file                 : string  := "/tmp/test.txt";  -- appears to be a text file with bit-vectors 1 per line  eg 11011110101011011011111011101111 on the first line would load address 0 = 0xDEADBEEF
    g_dual_clock                : boolean := true;
    g_fail_if_file_not_found    : boolean := true
    );

  port (
    

    -- Port A
    i_clkA                      : in  std_logic;
    i_resetA                    : in std_logic := '0';      -- synchronous reset, active high
    i_byte_write_enable_clkA    : in  std_logic_vector((g_data_width+7)/8-1 downto 0);
    i_write_enable_clkA         : in  std_logic;
    i_address_clkA              : in  unsigned(f_log2_ceil(g_size)-1 downto 0);
    i_wr_data_clkA              : in  std_logic_vector(g_data_width-1 downto 0);
    o_rd_data_clkA              : out std_logic_vector(g_data_width-1 downto 0);
    -- Port B is Read only

    i_clkB                      : in  std_logic;
    i_resetB                    : in  std_logic := '0';      -- synchronous reset, active high
    i_byte_write_enable_clkB    : in  std_logic_vector((g_data_width+7)/8-1 downto 0);
    i_write_enable_clkB         : in  std_logic;
    i_address_clkB              : in  unsigned(f_log2_ceil(g_size)-1 downto 0);
    i_wr_data_clkB              : in  std_logic_vector(g_data_width-1 downto 0);
    o_rd_data_clkB              : out std_logic_vector(g_data_width-1 downto 0)
    );
end entity dual_port_memory_1_0;

architecture dual_port_memory_1_0_arch of dual_port_memory_1_0 is
  signal sel_byte_write_enable_clkB : std_logic_vector((g_data_width+7)/8-1 downto 0);
  signal sel_write_enable_clkB      : std_logic;
  signal sel_address_clkB           : std_logic_vector(f_log2_ceil(g_size)-1 downto 0);
  signal sel_wr_data_clkB           : std_logic_vector(g_data_width-1 downto 0);
  signal rd_data_clkB               : std_logic_vector(g_data_width-1 downto 0);
  signal reg_wr_dataB               : std_logic_vector(g_data_width-1 downto 0);
  signal reg_addressB               : std_logic_vector(f_log2_ceil(g_size)-1 downto 0);
  signal reg_rd_data_clkB           : std_logic_vector(g_data_width-1 downto 0);
  signal reg_ben_clkB               : std_logic_vector((g_data_width+7)/8-1 downto 0);
  signal reg_wen_clkB               : std_logic;
  signal sel_byte_write_enable_clkA : std_logic_vector((g_data_width+7)/8-1 downto 0);
  signal sel_write_enable_clkA      : std_logic;
  signal sel_address_clkA           : std_logic_vector(f_log2_ceil(g_size)-1 downto 0);
  signal sel_wr_data_clkA           : std_logic_vector(g_data_width-1 downto 0);
  signal rd_data_clkA               : std_logic_vector(g_data_width-1 downto 0);
  signal reg_wr_dataA               : std_logic_vector(g_data_width-1 downto 0);
  signal reg_addressA               : std_logic_vector(f_log2_ceil(g_size)-1 downto 0);
  signal reg_rd_data_clkA           : std_logic_vector(g_data_width-1 downto 0);
  signal reg_ben_clkA               : std_logic_vector((g_data_width+7)/8-1 downto 0);
  signal reg_wen_clkA               : std_logic;
  
begin

gc_ram_inst : entity cern_general_cores.generic_dpram
  generic map(
    g_data_width                => g_data_width,
    g_size                      => g_size,
    g_with_byte_enable          => g_with_byte_enable,
    g_addr_conflict_resolution  => g_addr_conflict_resolution,
    g_init_file                 => g_init_file,
    g_dual_clock                => g_dual_clock,
    g_fail_if_file_not_found    => g_fail_if_file_not_found,
    g_implementation_hint       => "auto"
  ) 
  port map(
    rst_n_i                     => '1', -- underlying blocks don't actually use reset.
    clka_i                      => i_clkA,
    bwea_i                      => sel_byte_write_enable_clkA,
    wea_i                       => sel_write_enable_clkA,
    aa_i                        => sel_address_clkA,
    da_i                        => sel_wr_data_clkA,
    qa_o                        => rd_data_clkA,
    clkb_i                      => i_clkB,
    bweb_i                      => sel_byte_write_enable_clkB,
    web_i                       => sel_write_enable_clkB,
    ab_i                        => sel_address_clkB,
    db_i                        => sel_wr_data_clkB,
    qb_o                        => rd_data_clkB
  ) ;

sel_byte_write_enable_clkB  <= (others => '0') when g_dual_clock else reg_ben_clkB when g_reg_inputs_clkb else i_byte_write_enable_clkB;
sel_write_enable_clkB       <= '0' when g_dual_clock else reg_wen_clkB when g_reg_inputs_clkb else i_write_enable_clkB;
sel_address_clkB            <= reg_addressB when g_reg_inputs_clkb else std_logic_vector(i_address_clkB);
sel_wr_data_clkB            <= reg_wr_dataB when g_reg_inputs_clkb else i_wr_data_clkB;
o_rd_data_clkB              <= reg_rd_data_clkB when g_reg_outputs_clkb else rd_data_clkB;


sel_byte_write_enable_clkA  <= reg_ben_clkA when g_reg_inputs_clka else i_byte_write_enable_clkA;
sel_write_enable_clkA       <= reg_wen_clkA when g_reg_inputs_clka else i_write_enable_clkA;
sel_address_clkA            <= reg_addressA when g_reg_inputs_clka else std_logic_vector(i_address_clkA);
sel_wr_data_clkA            <= reg_wr_dataA when g_reg_inputs_clka else i_wr_data_clkA;
o_rd_data_clkA              <= reg_rd_data_clkA when g_reg_outputs_clka else rd_data_clkA;
    
clkB_registers : process (i_clkB)
begin
  if rising_edge(i_clkB) then
    reg_wr_dataB      <= i_wr_data_clkB;
    reg_addressB      <= std_logic_vector(i_address_clkB);
    reg_rd_data_clkB  <= rd_data_clkB;
    reg_ben_clkB      <= i_byte_write_enable_clkB;
    reg_wen_clkB      <= i_write_enable_clkB;
    if i_write_enable_clkB='1' and g_dual_clock then
      report "Dual Clock True Dual Port not supported!" severity failure;
    end if;
    if i_resetB='1' then
      reg_rd_data_clkB<= (others => '0');
    end if;
  end if;
end process clkB_registers;

clkA_registers : process (i_clkA)
begin
  if rising_edge(i_clkA) then
    reg_wr_dataA      <= i_wr_data_clkA;
    reg_addressA      <= std_logic_vector(i_address_clkA);
    reg_rd_data_clkA  <= rd_data_clkA;
    reg_ben_clkA      <= i_byte_write_enable_clkA;
    reg_wen_clkA      <= i_write_enable_clkA;
    if i_resetA='1' then
      reg_rd_data_clkA<= (others => '0');
    end if;
  end if;
end process clkA_registers;
end architecture dual_port_memory_1_0_arch;
