--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_log10_axis_1_0
-- Created by: Matthew Schiller
-- Created on: October 6, 2023
-- Description: Wraps the math_log10 block to make AXI Streaming Compliant.
-- 
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
--library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use ieee.fixed_pkg.all;
use ieee.fixed_float_types.all;
use ieee.math_real.all;
use siriushdl.pkg_sirius_axi_def.all;

entity math_log10_axis_1_0 is
  generic (
    g_use_tid                   : boolean := false;
    g_use_tuser                 : boolean := false;
    g_use_tdest                 : boolean := false;
    g_use_axi_buffer            : boolean := true;  -- when false Tready = wait!
    g_tstart_exists             : boolean := false;
    g_validate_tvalid           : boolean := true; -- when false, i_worker_Axis will be treated as a streaming interface and tvalid will not be qualified by tready.
    g_out_fractional_bits       : natural := 8;
    g_residual_bits             : natural := 10;   -- Defined the loop up table size, the width will be automatically calculated based on the output_multiply
    g_output_multiply           : integer := 10    -- can optionaly multiply by 1, 10, or 20 (note block is not sized for any other values).
    --g_pipe_width                : natural := 1

    );
  
  port(
    i_clk                       : in std_logic;
    i_reset                     : in std_logic;

    i_worker_axis               : in t_axi_s_c_to_w;
    o_worker_axis               : out t_axi_s_w_to_c;
    

      -- Controller [master] output port (to workers [slaves])
    o_controller_axis           : out t_axi_s_c_to_w;
    i_controller_axis           : in t_axi_s_w_to_c;


    o_data_fifo_ovf             : out std_logic;
    o_out_fifo_ovf              : out std_logic;
    o_data_fifo_uf              : out std_logic
    --i_reset                   : in  std_logic;
    
    --i_data                      : in  unsigned(g_input_width-1 downto 0);  
    --i_data_valid                : in  std_logic; 
    --i_pipe                      : in  std_logic_vector(g_pipe_width-1 downto 0) := (others => '0');
    
    
    --o_data                      : out ufixed(f_log2_ceil(g_input_width)+2 downto (-g_out_fractional_bits));
    --o_data_valid                : out std_logic; 
    --o_pipe                      : out std_logic_vector(g_pipe_width-1 downto 0)

  );
end entity math_log10_axis_1_0;

architecture math_log10_axis_1_0_arch of math_log10_axis_1_0 is
signal input_valid                  : std_logic;
constant c_data_in_width            : integer := i_worker_axis.tdata'length;
constant c_data_out_width           : integer := f_log2_ceil(i_worker_axis.tdata'length)+3+g_out_fractional_bits;
constant c_out_tstrb_tkeep_length   : integer := integer(ceil(real(c_data_out_width)/8.0));
constant c_pipe_width               : integer := i_worker_axis.tuser'length + i_worker_axis.tdest'length + i_worker_axis.tid'length+2;
signal pipe_in                      : std_logic_vector(c_pipe_width-1 downto 0);
signal pipe_out                     : std_logic_vector(c_pipe_width-1 downto 0);
signal logic_to_buffer_axis         : t_axi_s_c_to_w(tdata(c_data_out_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(i_worker_axis.tid'length-1 downto 0),tuser(i_worker_axis.tuser'length-1 downto 0),tdest(i_worker_axis.tdest'length-1 downto 0));
signal buffer_axis_to_logic         : t_axi_s_w_to_c;
signal dout                         : ufixed(f_log2_ceil(i_worker_axis.tdata'length)+2 downto (-g_out_fractional_bits));
signal buff_out_axis                : t_axi_s_c_to_w(tdata(c_data_out_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(i_worker_axis.tid'length-1 downto 0),tuser(i_worker_axis.tuser'length-1 downto 0),tdest(i_worker_axis.tdest'length-1 downto 0));

constant c_controller_out_width     : integer := o_controller_axis.tdata'length;
constant c_final_out_tstrb_tkeep_len: integer := integer(ceil(real(c_controller_out_width)/8.0));
begin
o_worker_axis.tready        <= buffer_axis_to_logic.tready;
input_valid                 <= i_worker_axis.tvalid and buffer_axis_to_logic.tready when g_validate_tvalid else i_worker_axis.tvalid;
pipe_in                     <= i_worker_axis.tstart & i_worker_axis.tlast & i_worker_axis.tuser & i_worker_axis.tid & i_worker_axis.tdest;

error_check : process (i_clk)
begin
  if rising_edge(i_clk) then
    if i_reset='0' and input_valid='1' then
      assert signed(i_worker_axis.tkeep)=-1 report "LOG10 does not support Tkeep, must be '1'" severity failure;
      assert signed(i_worker_axis.tstrb)=-1 report "LOG10 does not support Tstrb, must be '1'" severity failure;
    end if;
  end if;
end process error_check;

log10_inst : entity siriushdl.math_log10_1_0
  generic map(
    g_input_width             => c_data_in_width,
    g_out_fractional_bits     => g_out_fractional_bits,
    g_residual_bits           => g_residual_bits,
    g_output_multiply         => g_output_multiply,
    g_pipe_width              => c_pipe_width
  )
  port map(
    i_clk                     => i_clk,
    i_data                    => unsigned(i_worker_axis.tdata),
    i_data_valid              => input_valid,
    i_pipe                    => pipe_in,
    o_data                    => dout,--logic_to_buffer_axis.tdata,
    o_data_valid              => logic_to_buffer_axis.tvalid,
    o_pipe                    => pipe_out
  );
logic_to_buffer_axis.tstrb  <= std_logic_vector(to_signed(-1,c_out_tstrb_tkeep_length));
logic_to_buffer_axis.tkeep  <= std_logic_vector(to_signed(-1,c_out_tstrb_tkeep_length));
logic_to_buffer_axis.tdest  <= pipe_out(i_worker_axis.tdest'left downto 0);
logic_to_buffer_axis.tid    <= pipe_out(i_worker_axis.tdest'length+i_worker_axis.tid'left downto i_worker_axis.tdest'length);
logic_to_buffer_axis.tuser  <= pipe_out(i_worker_axis.tdest'length+i_worker_axis.tid'length+i_worker_axis.tuser'left downto i_worker_axis.tdest'length+i_worker_axis.tid'length);
logic_to_buffer_axis.tlast  <= pipe_out(i_worker_axis.tdest'length+i_worker_axis.tid'length+i_worker_axis.tuser'length);
logic_to_buffer_axis.tstart <= pipe_out(i_worker_axis.tdest'length+i_worker_axis.tid'length+i_worker_axis.tuser'length+1);
logic_to_buffer_axis.tdata  <= to_slv(dout);

buffer_gen : if g_use_axi_buffer generate
  axis_buffer_inst : entity siriushdl.axis_buffer_1_0
    generic map(
      g_data_buffsize           => 32,
      g_meta_buffsize           => 16,
      g_data_almost_full_thresh => 16,
      g_meta_almost_full_thresh => 8,
      g_axi_mode_input          => false,
      g_axi_mode_output         => True,
      g_tstart_exists           => g_tstart_exists,
      g_packet_mode             => false,
      g_max_packet_size         => 8192,
      g_use_meta_fifo           => false,
      g_use_tid                 => g_use_tid,
      g_use_tuser               => g_use_tuser,
      g_use_tdest               => g_use_tdest,
      g_async_fifo              => false
    )
    port map(
      i_axis_wclk     => i_clk,
      i_axis_wreset   => i_reset,
      i_w00_axis      => logic_to_buffer_axis,
      o_w00_axis      => buffer_axis_to_logic,
      o_meta_fifo_ovf => open,
      o_data_fifo_ovf => o_data_fifo_ovf,
      i_axis_cclk     => i_clk,
      i_axis_creset   => i_reset,
      o_c00_axis      => buff_out_axis,
      i_c00_axis      => i_controller_axis,
      o_out_fifo_ovf  => o_out_fifo_ovf,
      o_data_fifo_uf  => o_data_fifo_uf,
      o_meta_fifo_uf  => open,
      i_read_packet   => '1'
    );
else generate
  buff_out_axis         <= logic_to_buffer_axis;
  buffer_axis_to_logic  <= i_controller_axis;
  o_out_fifo_ovf        <= '0';
  o_data_fifo_uf        <= '0';
  o_data_fifo_ovf       <= '0';
end generate buffer_gen;

assert c_controller_out_width>=c_data_out_width report "Out width is smaller than calculated log10 width, wrapping may occur" severity failure;
o_controller_axis.tdata     <= std_logic_vector(resize(unsigned(buff_out_axis.tdata),c_controller_out_width)); -- some blocks might want this to be a "real" axi size like 32-bit, so let it happen by resizing the unsigned value;
o_controller_axis.tvalid    <= buff_out_axis.tvalid;
o_controller_axis.tstart    <= buff_out_axis.tstart;
o_controller_axis.tlast     <= buff_out_axis.tlast;
o_controller_axis.tkeep     <= std_logic_vector(to_signed(-1,c_final_out_tstrb_tkeep_len));
o_controller_axis.tstrb     <= std_logic_vector(to_signed(-1,c_final_out_tstrb_tkeep_len));
o_controller_axis.tid       <= buff_out_axis.tid;
o_controller_axis.tdest     <= buff_out_axis.tdest;
o_controller_axis.tuser     <= buff_out_axis.tuser;




end architecture math_log10_axis_1_0_arch;

