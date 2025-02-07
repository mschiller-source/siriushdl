--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Simple synchronous FIFO with a fast turn around time needed for the scheduler
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library work;
  use work.pkg_sirius_def.f_log2_ceil;

entity sched_fifo is
  generic (
    arst0_srst1             : std_logic;
    rst_act_lvl             : std_logic;
    data_width              : natural;
    depth                   : natural
  );
  port(
    clk                     : in  std_logic;
    rst                     : in  std_logic;
    
    wr_data                 : in  std_logic_vector(data_width-1 downto 0);
    wr_en                   : in  std_logic;
    
    rd_en                   : in  std_logic;
    rd_data                 : out std_logic_vector(data_width-1 downto 0);
    rd_valid                : out std_logic;
    
    -- Status Flags
    empty                   : out std_logic;
    full                    : out std_logic;
    count                   : out unsigned(f_log2_ceil(depth) downto 0);
    
    -- Error Flags
    overflow                : out std_logic;
    underflow               : out std_logic   
  );
end entity sched_fifo;

architecture rtl of sched_fifo is
  ---------------------------------------------------
  -- Constants
  ---------------------------------------------------
  constant depth_log : natural := f_log2_ceil(depth);

  ---------------------------------------------------
  -- Signals
  ---------------------------------------------------
  signal rst_sync          : std_logic_vector(2 downto 0);
  signal srst              : std_logic;

  -- Write
  signal wr_ptr            : unsigned(depth_log-1 downto 0);

  -- Read
  signal rd_ptr            : unsigned(depth_log-1 downto 0);
begin

  p_srst : process(clk)
  begin
    if(clk'event and clk='1') then
      rst_sync <= rst_sync(1 downto 0) & rst;
      if(rst_sync(2)=rst_act_lvl) then
        srst <= '1';
      else
        srst <= '0';
      end if;
    end if;
  end process;

  p_fifo : process(clk,rst)
    procedure reset is
    begin
      -- Write
      wr_ptr    <= (others=>'0');
      -- Read
      rd_ptr    <= (others=>'0');
      rd_valid  <= '0';
      -- Status
      full      <= '0';
      empty     <= '1';
      count     <= (others=>'0');
      overflow  <= '0';
      underflow <= '0';
    end procedure;
  begin
    if(arst0_srst1='0' and rst=rst_act_lvl) then
      reset;
    elsif(clk'event and clk='1') then
      if(arst0_srst1='1' and rst=rst_act_lvl) then
        reset;
      else
        underflow <= '0'; -- DEFAULT
        overflow  <= '0'; -- DEFAULT
        if(full='1') then
          -- Only reads allowed while full
          if(rd_en='1') then
            full <= '0';
            count <= count - 1;
            rd_ptr <= rd_ptr + 1;
          end if;

          rd_valid <= rd_en;

          if(wr_en='1') then
            overflow <= '1';
            assert (false) report "sched_fifo.vhd: Overflow! Write to FIFO when full." severity error;
          end if;

        elsif(empty='1') then
          -- Only writes allowed while empty
          if(wr_en='1') then
            empty <= '0';
            count <= count + 1;
            wr_ptr <= wr_ptr + 1;
          end if;

          rd_valid <= '0';

          if(rd_en='1') then
            underflow <= '1';
            assert (false) report "sched_fifo.vhd: Underflow! Read from FIFO when empty." severity error;
          end if;
        else
          if(wr_en='1') then
            wr_ptr <= wr_ptr + 1;
          end if;

          rd_valid <= rd_en;

          if(rd_en='1') then
            rd_ptr <= rd_ptr + 1;
          end if;

          if(wr_en='1' and rd_en='1') then
            count <= count;
          elsif(wr_en='1') then
            count <= count + 1;
            if(count=depth-1) then
              full <= '1';
            end if;
          elsif(rd_en='1') then
            count <= count - 1;
            if(count=1) then
              empty <= '1';
            end if;
          end if;
        end if;
      end if;
    end if;
  end process;
    
  ram : entity work.dual_port_memory_1_0(dual_port_memory_1_0_arch)
    generic map(
      -- standard parameters
      g_data_width                => data_width,
      g_size                      => depth,
      g_reg_inputs_clka           => false,
      g_reg_outputs_clka          => false,
      g_reg_inputs_clkb           => false,
      g_reg_outputs_clkb          => false,
      g_with_byte_enable          => false,
      g_addr_conflict_resolution  => "read_first",
      g_init_file                 => "",
      g_dual_clock                => false,
      g_fail_if_file_not_found    => false
    )
    port map(
      -- Port A
      i_clkA                      => clk,
      i_resetA                    => srst,
      i_byte_write_enable_clkA    => (others=>'1'),
      i_write_enable_clkA         => wr_en,
      i_address_clkA              => wr_ptr,
      i_wr_data_clkA              => wr_data,
      o_rd_data_clkA              => open,

      -- Port B is Read only
      i_clkB                      => clk,
      i_resetB                    => srst,
      i_byte_write_enable_clkB    => (others=>'0'),
      i_write_enable_clkB         => '0',
      i_address_clkB              => rd_ptr,
      i_wr_data_clkB              => (others=>'0'),
      o_rd_data_clkB              => rd_data
    );
end architecture;