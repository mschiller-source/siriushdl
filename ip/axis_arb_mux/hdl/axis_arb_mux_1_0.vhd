--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  axis_arb_mux_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: Feb 28, 2025
-- Description: Takes multiple input AXIS busses and round robin combines them into a single output AXI streaming output
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity axis_arb_mux_1_0 is
  generic(
    -- Top level Generics controlling all aspects of the block
    g_num_input_ports             : integer := 4;
    g_tdata_width                 : integer := 576;
    g_tuser_width                 : integer := 1;
    g_tid_width                   : integer := 1;
    g_tdest_width                 : integer := 1;
    g_use_tid                     : boolean := false;  -- buffer the TID signal through the buffer when true; when false TID will be set to 0 on the output o_c00_axis
    g_use_tuser                   : boolean := false;   -- when true: buffer the TUSER signal through the buffer, when false TUSER will be dropped and be set to 0 on the output o_c00_axis
    g_use_tdest                   : boolean := false;   -- when true: buffer the TDEST signal through the buffer, when false TDEST will be dropped and be set to 0 on the output o_c00_axis

    -- INput data buffer Settings
    g_inp_async_fifo              : boolean_array(g_num_input_ports-1 downto 0) := (others => true);    -- if true, use an Async FIFO to cross clock domains, the user should supply two different clocks on the read/write side.  if false be sure to set both clocks to the same clock domain.
    g_inp_data_buffsize           : natural_array(g_num_input_ports-1 downto 0) := (others => 1024);
    g_inp_meta_buffsize           : natural_array(g_num_input_ports-1 downto 0) := (others => 32);
    g_inp_data_almost_full_thresh : natural_array(g_num_input_ports-1 downto 0) := (others => 8);   -- setting this below 8 could cause problems depending on your clock rates and input/output data patterns
    g_inp_meta_almost_full_thresh : natural_array(g_num_input_ports-1 downto 0) := (others => 8);    -- setting this below 8 could cause problems depending on your clock rates and input/output data patterns

    g_inp_axi_mode_input          : boolean_array(g_num_input_ports-1 downto 0) := (others => true); --when false, Tready acts like a "wait" signal .  Tready='0' means the fifo is almost full, so please stop sending data.  However even when '0' the buffer will still accept incoming data if Tvalid='1'
                                                 -- when true Tready is used as specified by the AXIS specification
    g_inp_tstart_exists           : boolean_array(g_num_input_ports-1 downto 0) := (others => false);  -- typically AXI streaming does not have tstart, we'll create it if this is false.
                                                   -- when false the buffer is read as quickly as data becomes available
    g_inp_max_packet_size         : integer_array(g_num_input_ports-1 downto 0) := (others => 512);    -- Max packet size in packet mode.  In non packet mode, there is no max packet size.

    -- TID/TUser/Tdest are considered meta data, and assumed to only change on the first sample of a packet when g_use_meta_fifo=true; when g_use_meta_fifo=false, these fields are treated as data;
    
    -- Output Buffer settings
    g_out_async_fifo              : boolean := true;   -- if true, use an Async FIFO to cross clock domains, the user should supply two different clocks on the read/write side.  if false be sure to set both clocks to the same clock domain.
    g_out_data_buffsize           : natural := 1024;
    g_out_meta_buffsize           : natural := 32;
    g_out_data_almost_full_thresh : natural := 8;   -- setting this below 8 could cause problems depending on your clock rates and input/output data patterns
    g_out_meta_almost_full_thresh : natural := 8    -- setting this below 8 could cause problems depending on your clock rates and input/output data patterns


  );
  port(
    i_input_clk           : in std_logic_vector(g_num_input_ports-1 downto 0);
    i_input_clk_rst       : in std_logic_vector(g_num_input_ports-1 downto 0);
    i_input_axis          : in t_array_axi_s_c_to_w(g_num_input_ports-1 downto 0);
    o_input_axis_tready   : out t_array_axi_s_w_to_c(g_num_input_ports-1 downto 0);

    i_mux_clk             : in std_logic;
    i_mux_clk_rst         : in std_logic;
    o_buffer_error        : out std_logic_vector((g_num_input_ports+1)*5-1 downto 0);

    i_output_clk          : in std_logic;
    i_output_clk_rst      : in std_logic;
    o_output_axis         : out t_axi_s_c_to_w;
    i_output_axis_tready  : in t_axi_s_w_to_c
  );
end entity axis_arb_mux_1_0;

architecture axis_arb_mux_1_0_arch of axis_arb_mux_1_0 is
constant c_tusertkeep_length            : integer := integer(ceil(real(g_tdata_width)/(8.0)));--(2**(f_log2_ceil(i_w00_axis.tdata'length)-3));

signal mux_inp_axis                     : t_array_axi_s_c_to_w(g_num_input_ports-1 downto 0)(tdata(g_tdata_width-1 downto 0),tuser(g_tuser_width-1 downto 0),tid(g_tid_width-1 downto 0),tdest(g_tdest_width-1 downto 0),tstrb(c_tusertkeep_length-1 downto 0),tkeep(c_tusertkeep_length-1 downto 0));
signal mux_inp_axis_tready              : t_array_axi_s_w_to_c(g_num_input_ports-1 downto 0);
signal validated_enable                 : std_logic_vector(g_num_input_ports-1 downto 0);
signal port_grant                       : unsigned(g_num_input_ports -1 downto 0);
signal out_to_buffer_tready             : t_axi_s_w_to_c;
signal out_to_buffer                    : t_axi_s_c_to_w(tdata(g_tdata_width-1 downto 0),tuser(g_tuser_width-1 downto 0),tid(g_tid_width-1 downto 0),tdest(g_tdest_width-1 downto 0),tstrb(c_tusertkeep_length-1 downto 0),tkeep(c_tusertkeep_length-1 downto 0));

function f_max_array (din:integer_array) return integer is
variable out_var : integer; -- @suppress "The type of a variable has to be constrained in size"
begin
  out_var := din(0);
  if din'length>1 then
    for idx in 1 to (din'length-1) loop
      if din(idx)>out_var then
        out_var := din(idx);
      end if;
    end loop;
  end if;
  return out_var;
end function f_max_array;

signal fifo_out_clk_error               : std_logic_vector(2 downto 0);
signal port_idx_sig                     : integer range 0 to g_num_input_ports-1; -- @suppress "Signal port_idx_sig is never read"

begin

inp_port_gen: for inp_port_idx in 0 to (g_num_input_ports-1) generate
signal input_axis         : t_axi_s_c_to_w(tdata(g_tdata_width-1 downto 0),tuser(g_tuser_width-1 downto 0),tid(g_tid_width-1 downto 0),tdest(g_tdest_width-1 downto 0),tstrb(c_tusertkeep_length-1 downto 0),tkeep(c_tusertkeep_length-1 downto 0));
signal fifo_inp_clk_error : std_logic_vector(1 downto 0);
begin
  input_axis                    <= i_input_axis(inp_port_idx);
  inp_buffer_inst : entity work.axis_buffer_1_0
    generic map(
      g_data_buffsize           => g_inp_data_buffsize(inp_port_idx),
      g_meta_buffsize           => g_inp_meta_buffsize(inp_port_idx),
      g_data_almost_full_thresh => g_inp_data_almost_full_thresh(inp_port_idx),
      g_meta_almost_full_thresh => g_inp_meta_almost_full_thresh(inp_port_idx),
      g_axi_mode_input          => g_inp_axi_mode_input(inp_port_idx),
      g_axi_mode_output         => True,
      g_tstart_exists           => g_inp_tstart_exists(inp_port_idx),
      g_packet_mode             => false,
      g_max_packet_size         => g_inp_max_packet_size(inp_port_idx),
      g_use_meta_fifo           => true,
      g_use_tid                 => g_use_tid,
      g_use_tuser               => g_use_tuser,
      g_use_tdest               => g_use_tdest,
      g_async_fifo              => g_inp_async_fifo(inp_port_idx)
    )
    port map(
      i_axis_wclk               => i_input_clk(inp_port_idx),
      i_axis_wreset             => i_input_clk_rst(inp_port_idx),
      i_w00_axis                => input_axis,
      o_w00_axis                => o_input_axis_tready(inp_port_idx),
      o_meta_fifo_ovf           => fifo_inp_clk_error(0),
      o_data_fifo_ovf           => fifo_inp_clk_error(1),
      i_axis_cclk               => i_mux_clk,
      i_axis_creset             => i_mux_clk_rst,
      o_c00_axis                => mux_inp_axis(inp_port_idx),
      i_c00_axis                => mux_inp_axis_tready(inp_port_idx),
      o_out_fifo_ovf            => o_buffer_error(inp_port_idx*5+2),
      o_data_fifo_uf            => o_buffer_error(inp_port_idx*5+3),
      o_meta_fifo_uf            => o_buffer_error(inp_port_idx*5+4),
      i_read_packet             => '1'
    );
  
  error_cc_gen: for error_idx in 0 to fifo_inp_clk_error'length-1 generate
  begin
    cc_pulse_error_inst : entity work.cc_pulse_sync_1_0
      port map(
        i_clkA                  => i_input_clk(inp_port_idx),
        i_clkA_reset            => i_input_clk_rst(inp_port_idx),
        i_input_pulse_clkA      => fifo_inp_clk_error(error_idx),
        o_ready_for_pulse_clkA  => open,
        o_pulse_ack_clkA        => open,
        i_clkB                  => i_mux_clk,
        i_clkB_reset            => i_mux_clk_rst,
        o_output_pulse_clkB     => o_buffer_error(inp_port_idx*5+error_idx)
      );
  
  end generate error_cc_gen;

  validated_enable(inp_port_idx)            <= mux_inp_axis(inp_port_idx).tvalid and mux_inp_axis_tready(inp_port_idx).tready;
  mux_inp_axis_tready(inp_port_idx).tready  <= out_to_buffer_tready.tready and port_grant(inp_port_idx);
end generate inp_port_gen;

round_robin_proc : process (i_mux_clk)

variable port_idx   : integer range 0 to g_num_input_ports-1 := 0;
begin
  if rising_edge(i_mux_clk) then
    port_idx_sig              <= port_idx;
    out_to_buffer.tvalid      <= '0';
    if port_grant>0 then -- we've granted a port
      out_to_buffer           <= mux_inp_axis(port_idx);
      out_to_buffer.tvalid    <= validated_enable(port_idx);
      if mux_inp_axis(port_idx).tlast='1' and validated_enable(port_idx)='1' then
        -- this channel is done.
        port_grant            <= (others => '0');
        if port_idx=(g_num_input_ports-1) then -- force this to the next port so we don't try to process this channel again right away.
          port_idx            := 0;
        else
          port_idx            := port_idx+1; 
        end if;
      end if;
    else
      if mux_inp_axis(port_idx).tvalid='1' and mux_inp_axis(port_idx).tstart='1' then
        port_grant(port_idx)  <= '1';
      else
        if port_idx=(g_num_input_ports-1) then
          port_idx            := 0;
        else
          port_idx            := port_idx+1;
        end if;
      end if;
    end if;
    
    if i_mux_clk_rst='1' then
      port_idx    := 0;
      port_grant  <= (others => '0');
    end if;
  end if;
end process round_robin_proc;

out_buffer_inst : entity work.axis_buffer_1_0
  generic map(
    g_data_buffsize           => g_out_data_buffsize,
    g_meta_buffsize           => g_out_meta_buffsize,
    g_data_almost_full_thresh => g_out_data_almost_full_thresh,
    g_meta_almost_full_thresh => g_out_meta_almost_full_thresh,
    g_axi_mode_input          => false,
    g_axi_mode_output         => True,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => f_max_array(g_inp_max_packet_size),
    g_use_meta_fifo           => true,
    g_use_tid                 => g_use_tid,
    g_use_tuser               => g_use_tuser,
    g_use_tdest               => g_use_tdest,
    g_async_fifo              => g_out_async_fifo
  )
  port map(
    i_axis_wclk               => i_mux_clk,
    i_axis_wreset             => i_mux_clk_rst,
    i_w00_axis                => out_to_buffer,
    o_w00_axis                => out_to_buffer_tready,
    o_meta_fifo_ovf           => o_buffer_error(g_num_input_ports*5),
    o_data_fifo_ovf           => o_buffer_error(g_num_input_ports*5+1),
    i_axis_cclk               => i_output_clk,
    i_axis_creset             => i_output_clk_rst,
    o_c00_axis                => o_output_axis,
    i_c00_axis                => i_output_axis_tready,
    o_out_fifo_ovf            => fifo_out_clk_error(0),
    o_data_fifo_uf            => fifo_out_clk_error(1),
    o_meta_fifo_uf            => fifo_out_clk_error(2),
    i_read_packet             => '1'
  );

  outerror_cc_gen: for error_idx in 0 to fifo_out_clk_error'length-1 generate
  begin
    cc_pulse_error_inst : entity work.cc_pulse_sync_1_0
      port map(
        i_clkA                  => i_output_clk,
        i_clkA_reset            => i_output_clk_rst,
        i_input_pulse_clkA      => fifo_out_clk_error(error_idx),
        o_ready_for_pulse_clkA  => open,
        o_pulse_ack_clkA        => open,
        i_clkB                  => i_mux_clk,
        i_clkB_reset            => i_mux_clk_rst,
        o_output_pulse_clkB     => o_buffer_error(g_num_input_ports*5+error_idx+2)
      );
  
  end generate outerror_cc_gen;

end architecture axis_arb_mux_1_0_arch;

