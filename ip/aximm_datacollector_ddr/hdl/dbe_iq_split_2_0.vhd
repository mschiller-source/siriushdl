--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_iq_split_1_0
-- Created by: Matthew Schiller
-- Created on: June 18, 2024
-- Description: Accepts messages generated from the input_processor's dbe_message_resize
-- Splits the I and Q component into seperate messages on their own AXI Streaming busses
-- Converts to AXI streaming 512, and finally transitions to what will be the DDR4 memory clock domain

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
entity dbe_iq_split_2_0 is
  generic(
      g_out_buffsize                : integer := 1024;
      g_sample_width                : integer := 12;
      g_samples_wide                : integer := 16;
      g_reset_dly                   : integer := 2;
      g_max_packet_size             : integer := 8192
  );
  port(

      i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 625MHz
      i_dsp_reset                   : in std_logic;

      o_width_adapt_error           : out std_logic_vector(1 downto 0);
      o_wa_out_fifo_ovf             : out std_logic_vector(1 downto 0);
      o_wa_data_fifo_uf             : out std_logic_vector(1 downto 0);
      o_wa_data_fifo_ovf            : out std_logic_vector(1 downto 0);
      o_of_out_fifo_ovf             : out std_logic_vector(1 downto 0);
      -- inputs are assumed to have tstart! and are on dspclk
      i_inputmessage_axis           : in t_axi_s_c_to_w; 
      o_inputmessage_axis_tready    : out t_axi_s_w_to_c;
      
      i_axi_enabled                 : in std_logic; -- must be on when data is flowing.  no protection for messages

      -- Output data is 512bit busses on their own clock domain
      i_out_clk                     : in std_logic_vector(1 downto 0);
      i_out_clk_reset               : in std_logic_vector(1 downto 0);
      -- The widths are spelled out because GHDL does not take them from the actual when the two
      -- elements are connected one by one, and then stops with a bound check failure
      o_outputmessage_axis          : out t_array_axi_s_c_to_w(1 downto 0)(tdata(511 downto 0),tstrb(63 downto 0),tkeep(63 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0)); -- 0=I -- 512 bit streaming bus
      i_outputmessage_axis_tready   : in t_array_axi_s_w_to_c(1 downto 0);   -- 1=Q -- 512 bit streaming bus

     
      o_of_data_fifo_uf             : out std_logic_vector(1 downto 0);
      o_of_data_fifo_ovf            : out std_logic_vector(1 downto 0)

  );
end entity dbe_iq_split_2_0;

architecture dbe_iq_split_2_0_arch of dbe_iq_split_2_0 is
constant c_sample_size                  : integer := g_sample_width;
constant c_samples_wide                 : integer := g_samples_wide;
constant c_jesd_out_dlen                : integer := c_sample_size*c_samples_wide;
constant c_jesd_out_tstrb_len           : integer := integer(ceil(real(c_jesd_out_dlen)/8.0));
signal axis_in0                        : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal axis_in1                        : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal axis_in0_tready                 : t_axi_s_w_to_c;
signal axis_in1_tready                 : t_axi_s_w_to_c;
signal axis_out0                        : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal axis_out1                        : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal axis_out0_tready                 : t_axi_s_w_to_c;
signal axis_out1_tready                 : t_axi_s_w_to_c;

signal tready_int                       : std_logic;

signal d_to_bufferI                     : t_axi_s_c_to_w(tdata(511 downto 0),tstrb(63 downto 0),tkeep(63 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal d_to_bufferQ                     : t_axi_s_c_to_w(tdata(511 downto 0),tstrb(63 downto 0),tkeep(63 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal d_to_bufferI_ready               : t_axi_s_w_to_c;
signal d_to_bufferQ_ready               : t_axi_s_w_to_c;
signal d_to_outbufferI                  : t_axi_s_c_to_w(tdata(511 downto 0),tstrb(63 downto 0),tkeep(63 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal d_to_outbufferQ                  : t_axi_s_c_to_w(tdata(511 downto 0),tstrb(63 downto 0),tkeep(63 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal d_to_outbufferI_ready            : t_axi_s_w_to_c;
signal d_to_outbufferQ_ready            : t_axi_s_w_to_c;


signal dsp_reset_dly                    : std_logic_vector(g_reset_dly-1 downto 0);
signal dsp_reset                        : std_logic;
signal obuf_ovfQ                        : std_logic;
signal obuf_ovfI                        : std_logic;
signal axi_enabled_gated                : std_logic;
begin

dsp_rst_dly_proc : process (i_dsp_clk)
begin
  if rising_edge(i_dsp_clk) then
    dsp_reset_dly(dsp_reset_dly'length-1 downto 1) <= dsp_reset_dly(dsp_reset_dly'length-2 downto 0); 
    dsp_reset_dly(0) <= i_dsp_reset;
    --if i_dsp_reset='1' then
    --  dsp_reset_dly <= (others => '1');
    --end if;
  end if;
end process dsp_rst_dly_proc;
dsp_reset <= dsp_reset_dly(dsp_reset_dly'length-1);



axi_enable_protection_proc : process (i_dsp_clk)
begin
  if rising_edge(i_dsp_clk) then
    -- make the axi enable only take effect on a tlast, this will allow axi enable to change while data is flowing.
    if i_inputmessage_axis.tvalid and tready_int and i_inputmessage_axis.tlast then
      axi_enabled_gated <= i_axi_enabled;
    end if;
  end if;
end process axi_enable_protection_proc;



-- Input messages on i_input_message_axis have this header:
-- 191    - channel change_flag '0' when channel is changing '1' when channel is stable inpacket.
-- 190     - jesd_link_valid  ('1' when jesd link is valid for all cells in packet)
-- 189:160 - Samples / Packet
-- 159:152 - Transciver ID1 (Q) 0xFF when not used
-- 151:144 - FPGA channel number of starting cell in packet1(Q) 0xFF when not used
-- 143:136 - Transciver ID0 (I)
-- 135:128 - FPGA channel number of starting cell in packet0(I)
-- 127:64  - Sample Count of starting cell
-- 63:32   - SW Provided Epoch Second
-- 31:00   - StreamNumber of the first data sample in packet (could be changing mid packet bit channel_change_n is '0')
-- After the header
-- I/Q are packed like this (Assuming 12-bit samples)
--11:0 Q(0)
--23:12 I(0)
--35:24 Q(1)
--47:36 I(1)
-- <etc>
-- Since the input interface is g_samples_Wide, typically 16
-- That means the expected input bus is 384 bits wide.
tready_int <= axis_in0_tready.tready and axis_in1_tready.tready;

axis_in0.tvalid          <= i_inputmessage_axis.tvalid and tready_int and axi_enabled_gated;
axis_in1.tvalid          <= i_inputmessage_axis.tvalid and tready_int and axi_enabled_gated;
axis_in0.tstart          <= i_inputmessage_axis.tstart;
axis_in1.tstart          <= i_inputmessage_axis.tstart;
axis_in0.tlast           <= i_inputmessage_axis.tlast;
axis_in1.tlast           <= i_inputmessage_axis.tlast;
axis_in0.tkeep           <= (others => '1');
axis_in1.tkeep           <= (others => '1');
axis_in0.tstrb           <= (others => '1');
axis_in1.tstrb           <= (others => '1');
axis_in0.tid             <= (others => '0');
axis_in1.tid             <= (others => '0');
axis_in0.tuser           <= (others => '0');
axis_in1.tuser           <= (others => '0');
axis_in0.tdest           <= (others => '0');
axis_in1.tdest           <= (others => '0');

jesd_data_gen: if g_sample_width=12 generate
    gen_output_data : for idx in 0 to c_samples_wide-1 generate
    begin

        axis_in0.tdata(idx*c_sample_size+(c_sample_size-1) downto idx*c_sample_size)  <= i_inputmessage_axis.tdata(idx*c_sample_size+(c_sample_size-1) downto idx*c_sample_size) when i_inputmessage_axis.tstart='1' else -- for the start always take the lowest bits, because that's where the header is.
                                                                                            i_inputmessage_axis.tdata(2*idx*c_sample_size+(c_sample_size-1)+c_sample_size downto 2*idx*c_sample_size+c_sample_size);
        axis_in1.tdata(idx*c_sample_size+(c_sample_size-1) downto idx*c_sample_size)  <= i_inputmessage_axis.tdata(idx*c_sample_size+(c_sample_size-1) downto idx*c_sample_size) when i_inputmessage_axis.tstart='1' else -- for the start always take the lowest bits, because that's where the header is.
                                                                                            i_inputmessage_axis.tdata(2*idx*c_sample_size+(c_sample_size-1) downto 2*idx*c_sample_size);                                                                                               
    end generate gen_output_data;
end generate jesd_data_gen;
subg_data_gen: if g_sample_width=18 generate
    -- Subg data splits the header AND footer between the I/Q outputs
    gen_output_data : for idx in 0 to c_samples_wide-1 generate
    begin

        axis_in0.tdata(idx*c_sample_size+(c_sample_size-1) downto idx*c_sample_size)  <= i_inputmessage_axis.tdata(c_sample_size*c_samples_wide+idx*c_sample_size+(c_sample_size-1) downto c_sample_size*c_samples_wide+idx*c_sample_size) when i_inputmessage_axis.tstart='1' or i_inputmessage_axis.tlast='1' else -- for the start always take the lowest bits, because that's where the header is.
                                                                                            i_inputmessage_axis.tdata(2*idx*c_sample_size+(c_sample_size-1)+c_sample_size downto 2*idx*c_sample_size+c_sample_size);
        axis_in1.tdata(idx*c_sample_size+(c_sample_size-1) downto idx*c_sample_size)  <= i_inputmessage_axis.tdata(idx*c_sample_size+(c_sample_size-1) downto idx*c_sample_size)  when i_inputmessage_axis.tstart='1' or i_inputmessage_axis.tlast='1' else -- for the start always take the lowest bits, because that's where the header is.
                                                                                            i_inputmessage_axis.tdata(2*idx*c_sample_size+(c_sample_size-1) downto 2*idx*c_sample_size);                                                                                               
    end generate gen_output_data;
end generate subg_data_gen;    

o_inputmessage_axis_tready.tready <= tready_int; --output is ready if both sub-busses are ready


  buf_inst0 : entity siriushdl.axis_buffer_1_0
    generic map(
      g_data_buffsize           => 64,
      g_meta_buffsize           => 16,
      g_data_almost_full_thresh => 32,
      g_meta_almost_full_thresh => 8,
      g_axi_mode_input          => false,
      g_axi_mode_output         => True,
      g_tstart_exists           => false,
      g_packet_mode             => false,
      g_max_packet_size         => g_max_packet_size,
      g_use_meta_fifo           => true,
      g_use_tid                 => false,
      g_use_tuser               => false,
      g_use_tdest               => false,
      g_async_fifo              => false
    )
    port map(
      i_axis_wclk     => i_dsp_clk,
      i_axis_wreset   => dsp_reset,
      i_w00_axis      => axis_in0,
      o_w00_axis      => axis_in0_tready,
      o_meta_fifo_ovf => open,
      o_data_fifo_ovf => open,
      i_axis_cclk     => i_dsp_clk,
      i_axis_creset   => dsp_reset,
      o_c00_axis      => axis_out0,
      i_c00_axis      => axis_out0_tready,
      o_out_fifo_ovf  => open,
      o_data_fifo_uf  => open,
      o_meta_fifo_uf  => open,
      i_read_packet   => '1'
    );

  buf_inst1 : entity siriushdl.axis_buffer_1_0
    generic map(
      g_data_buffsize           => 64,
      g_meta_buffsize           => 16,
      g_data_almost_full_thresh => 32,
      g_meta_almost_full_thresh => 8,
      g_axi_mode_input          => false,
      g_axi_mode_output         => True,
      g_tstart_exists           => false,
      g_packet_mode             => false,
      g_max_packet_size         => g_max_packet_size,
      g_use_meta_fifo           => true,
      g_use_tid                 => false,
      g_use_tuser               => false,
      g_use_tdest               => false,
      g_async_fifo              => false
    )
    port map(
      i_axis_wclk     => i_dsp_clk,
      i_axis_wreset   => dsp_reset,
      i_w00_axis      => axis_in1,
      o_w00_axis      => axis_in1_tready,
      o_meta_fifo_ovf => open,
      o_data_fifo_ovf => open,
      i_axis_cclk     => i_dsp_clk,
      i_axis_creset   => dsp_reset,
      o_c00_axis      => axis_out1,
      i_c00_axis      => axis_out1_tready,
      o_out_fifo_ovf  => open,
      o_data_fifo_uf  => open,
      o_meta_fifo_uf  => open,
      i_read_packet   => '1'
    );


bus_resize_I : entity siriushdl.axis_width_adapter_1_0
  generic map(
    g_input_width_tdata  => c_jesd_out_dlen,
    g_output_width_tdata => 512,
    g_input_uses_tkeep   => false,
    g_use_tid            => false,
    g_use_tuser          => false,
    g_use_tdest          => false
  )
  port map(
    i_clk               => i_dsp_clk,
    i_reset             => dsp_reset,
    i_worker_axis       => axis_out0,
    o_worker_axis       => axis_out0_tready,
    o_controller_axis   => d_to_bufferI,
    i_controller_axis   => d_to_bufferI_ready,
    o_width_adapt_error => o_width_adapt_error(0),
    o_out_fifo_ovf      => o_wa_out_fifo_ovf(0),
    o_data_fifo_uf      => o_wa_data_fifo_uf(0),
    o_data_fifo_ovf     => o_wa_data_fifo_ovf(0)
  );


bus_resize_Q : entity siriushdl.axis_width_adapter_1_0
  generic map(
    g_input_width_tdata  => c_jesd_out_dlen,
    g_output_width_tdata => 512,
    g_input_uses_tkeep   => false,
    g_use_tid            => false,
    g_use_tuser          => false,
    g_use_tdest          => false
  )
  port map(
    i_clk               => i_dsp_clk,
    i_reset             => dsp_reset,
    i_worker_axis       => axis_out1,
    o_worker_axis       => axis_out1_tready,
    o_controller_axis   => d_to_bufferQ,
    i_controller_axis   => d_to_bufferQ_ready,
    o_width_adapt_error => o_width_adapt_error(1),
    o_out_fifo_ovf      => o_wa_out_fifo_ovf(1),
    o_data_fifo_uf      => o_wa_data_fifo_uf(1),
    o_data_fifo_ovf     => o_wa_data_fifo_ovf(1)
  );

cc_bufferI : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => 32,
    g_meta_buffsize           => 32,
    g_data_almost_full_thresh => 16,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => true,
    g_axi_mode_output         => True,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => g_max_packet_size,
    g_use_meta_fifo           => true,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false,
    g_async_fifo              => true
  )
  port map(
    i_axis_wclk     => i_dsp_clk,
    i_axis_wreset   => dsp_reset,
    i_w00_axis      => d_to_bufferI,
    o_w00_axis      => d_to_bufferI_ready,
    o_meta_fifo_ovf => open,
    o_data_fifo_ovf => open,
    i_axis_cclk     => i_out_clk(0),
    i_axis_creset   => i_out_clk_reset(0),
    o_c00_axis      => d_to_outbufferI,
    i_c00_axis      => d_to_outbufferI_ready,
    o_out_fifo_ovf  => open,
    o_data_fifo_uf  => open,
    o_meta_fifo_uf  => open,
    i_read_packet   => '1'
  );

cc_bufferQ : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => 32,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => 16,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => true,
    g_axi_mode_output         => True,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => g_max_packet_size,
    g_use_meta_fifo           => true,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false,
    g_async_fifo              => true
  )
  port map(
    i_axis_wclk     => i_dsp_clk,
    i_axis_wreset   => dsp_reset,
    i_w00_axis      => d_to_bufferQ,
    o_w00_axis      => d_to_bufferQ_ready,
    o_meta_fifo_ovf => open,
    o_data_fifo_ovf => open,
    i_axis_cclk     => i_out_clk(1),
    i_axis_creset   => i_out_clk_reset(1),
    o_c00_axis      => d_to_outbufferQ,
    i_c00_axis      => d_to_outbufferQ_ready,
    o_out_fifo_ovf  => open,
    o_data_fifo_uf  => open,
    o_meta_fifo_uf  => open,
    i_read_packet   => '1'
  );

  

out_bufferI : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => g_out_buffsize,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => g_out_buffsize/2,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => true,
    g_axi_mode_output         => True,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => g_max_packet_size,
    g_use_meta_fifo           => true,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk     => i_out_clk(0),
    i_axis_wreset   => i_out_clk_reset(0),
    i_w00_axis      => d_to_outbufferI,
    o_w00_axis      => d_to_outbufferI_ready,
    o_meta_fifo_ovf => open,
    o_data_fifo_ovf => obuf_ovfI,
    i_axis_cclk     => i_out_clk(0),
    i_axis_creset   => i_out_clk_reset(0),
    o_c00_axis      => o_outputmessage_axis(0),
    i_c00_axis      => i_outputmessage_axis_tready(0),
    o_out_fifo_ovf  => o_of_data_fifo_ovf(0),
    o_data_fifo_uf  => o_of_data_fifo_uf(0),
    o_meta_fifo_uf  => open,
    i_read_packet   => '1'
  );

  ovfI_error_cc : entity work.cc_pulse_sync_1_0
  port map(
    i_clkA                 => i_out_clk(0),
    i_clkA_reset           => i_out_clk_reset(0),
    i_input_pulse_clkA     => obuf_ovfI,
    o_ready_for_pulse_clkA => open,
    o_pulse_ack_clkA       => open,
    i_clkB                 => i_dsp_clk,
    i_clkB_reset           => dsp_reset,
    o_output_pulse_clkB    => o_of_out_fifo_ovf(0)
  );

  ovfQ_error_cc : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_out_clk(1),
      i_clkA_reset           => i_out_clk_reset(1),
      i_input_pulse_clkA     => obuf_ovfQ,
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_dsp_clk,
      i_clkB_reset           => dsp_reset,
      o_output_pulse_clkB    => o_of_out_fifo_ovf(1)
    );

out_bufferQ : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => g_out_buffsize,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => g_out_buffsize/2,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => true,
    g_axi_mode_output         => True,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => g_max_packet_size,
    g_use_meta_fifo           => true,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk     => i_out_clk(1),
    i_axis_wreset   => i_out_clk_reset(1),
    i_w00_axis      => d_to_outbufferQ,
    o_w00_axis      => d_to_outbufferQ_ready,
    o_meta_fifo_ovf => open,
    o_data_fifo_ovf => obuf_ovfQ,
    i_axis_cclk     => i_out_clk(1),
    i_axis_creset   => i_out_clk_reset(1),
    o_c00_axis      => o_outputmessage_axis(1),
    i_c00_axis      => i_outputmessage_axis_tready(1),
    o_out_fifo_ovf  => o_of_data_fifo_ovf(1),
    o_data_fifo_uf  => o_of_data_fifo_uf(1),
    o_meta_fifo_uf  => open,
    i_read_packet   => '1'
  );
end architecture dbe_iq_split_2_0_arch;





