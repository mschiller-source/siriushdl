--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_generator_overlap_buffer_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: Dec 30, 2024
-- Description: Implements a circular buffer that is samplecount and packet aware
-- Incoming packetized, timestampped data is written into a circular buffer
-- Headers from incoming data (which is likely smaller packet size than outgoing data)
-- are written into a seperate header circular buffer
-- The read side will select a timestamp to start on, based on external AXI registers
-- Begin reading from that point in time, and packetize output data
-- A programmable overlap will occur where outgoing packets overlap each other in time
-- This is done to allos this block to be used for overlap and save algorithm for linear convolution calculation

-- Input and output data are packetized with the following header
-- Input/Output messages have this header:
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
-- The input/output interface is complex with I/Q inputs.   It is typically 2*g_samples_wide*g_bits_per_sample bits wide.
-- Where g_samples_wide is typically 16 (to accomondate high sample rates)m and g_bits_per_sample = 12 (For a 12-bit ADC)
-- That means the typical input bus is 384 bits wide.



--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use work.dbe_subband_generator_pkg_1_0.all;

entity dbe_subband_generator_overlap_buffer_1_0 is
  generic(
    g_check_headers               : boolean := false;
    g_samples_wide                : integer range 8 to 32 := 16;
    g_bits_per_sample             : integer range 8 to 16 := 12;
    g_out_buffsize                : integer := 32;
    g_circular_buffer_depth_log2  : integer range 10 to 12 := 11   --Buffer is 2**g_circular_buffer_depth_log2 (typically 1024) deep, which can contain 2**g_circular_buffer_depth_log2*g_samples_wide samples
    

  );
  port(
    i_aximm_clock                 : in std_logic;
    i_aximm_reset                 : in std_logic;
    -- Control Registers Used only on the read side of the circular buffer.
    i_packet_size                 : in unsigned(g_circular_buffer_depth_log2-1 downto 0);
    i_packet_samples_acked        : in unsigned(g_circular_buffer_depth_log2-1 downto 0);
    i_first_packet_sample_num     : in unsigned(63-f_log2_ceil(g_samples_wide) downto 0); -- exact on the first packet, in later writes to cmd fifo ONLY the scale schedule will apply and only approximately at the recommended time.

    i_scale_schedule              : in std_logic_vector(15 downto 0); -- ScaleSchedule to pass along to the FFT block.
    i_new_config                  : in std_logic;
    o_cmd_fifo_err                : out std_logic_vector(1 downto 0);


    i_dsp550_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 650MHz
    i_dsp550_reset                   : in std_logic;

    -- inputs are assumed to have tstart! and are on dspclk
    i_inputmessage_axis           : in t_axi_s_c_to_w; 
    o_inputmessage_axis_tready    : out t_axi_s_w_to_c;


    i_dsp625_clk                  : in std_logic;
    i_dsp625_reset                : in std_logic;
    -- error bits to AXI Registers
    o_stream_write_error          : out std_logic;
    o_of_error                    : out std_logic_vector(4 downto 0);
    
    o_header_error                : out std_logic;
    o_buffer_error                : out std_logic;

    -- inputs are assumed to have tstart! and are on dspclk
    o_outmessage_axis             : out t_axi_s_c_to_w; 
    i_outmessage_axis_tready      : in t_axi_s_w_to_c

  );
end entity dbe_subband_generator_overlap_buffer_1_0;

architecture dbe_subband_generator_overlap_buffer_1_0_arch of dbe_subband_generator_overlap_buffer_1_0 is
constant c_message_data_width           : integer := 2*g_samples_wide*g_bits_per_sample;
constant c_message_tstrb_length         : integer := integer(ceil(real(c_message_data_width)/8.0));
constant c_sample_width_log2            : integer := f_log2_ceil(g_samples_wide);
signal axis_in                          : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));

constant c_header_data_depth_log2       : integer := 6;

signal header_data_to_write             : std_logic_vector(c_dbe_subg_header_width-1 downto 0);
signal header_read_data                 : std_logic_vector(c_dbe_subg_header_width-1 downto 0);
signal dbe_subg_header_to_write         : t_dbe_subg_hdr;
signal header_read_data_subg_hdr        : t_dbe_subg_hdr;
signal header_write_address             : unsigned(c_header_data_depth_log2-1 downto 0);
signal header_read_address              : unsigned(c_header_data_depth_log2-1 downto 0);
signal header_write_enable              : std_logic;
signal allow_next_sample_checks         : std_logic;
signal validate_next_sample             : std_logic;
signal write_sample_address             : unsigned(g_circular_buffer_depth_log2-1 downto 0);
signal next_sample_to_write_temp        : unsigned(63 downto 0);
signal next_sample_to_write             : unsigned(63 downto 0);
--signal next_sample_to_write_d1          : unsigned(63 downto 0);
--signal next_sample_to_write_d2          : unsigned(63 downto 0);
signal next_sample_to_write_d3          : unsigned(63 downto 0);

signal stream_write_error               : std_logic;
signal stream_write_error_d1            : std_logic;
--signal stream_write_error_d2            : std_logic;
--signal stream_write_error_d3            : std_logic;

signal data_to_write                    : std_logic_vector(c_message_data_width+c_header_data_depth_log2-1 downto 0);
signal data_to_write_enable             : std_logic;

signal data_read_address                : unsigned(g_circular_buffer_depth_log2-1 downto 0);
signal data_read_data                   : std_logic_vector(c_message_data_width+c_header_data_depth_log2-1 downto 0);
signal sample_data                      : std_logic_vector(c_message_data_width-1 downto 0);
signal sample_header_addr               : unsigned(c_header_data_depth_log2-1 downto 0);


-- Read Side signals
constant c_sample_num_length            : integer := (64-c_sample_width_log2);
constant c_packet_size_length           : integer := (i_packet_samples_acked'length);
constant c_scale_sched_length           : integer := i_scale_schedule'length;
signal first_packet_st_thresh           : unsigned(63-c_sample_width_log2 downto 0);
--signal first_packet_sample_num          : unsigned(63-c_sample_width_log2 downto 0);
--signal last_packet_sample_num           : unsigned(63-c_sample_width_log2 downto 0);
signal next_packet_start                : unsigned(63-c_sample_width_log2 downto 0);
signal cur_packet_start                 : unsigned(63-c_sample_width_log2 downto 0);
signal cur_packet_end                   : unsigned(63-c_sample_width_log2 downto 0);
signal packet_samples_acked             : unsigned(i_packet_samples_acked'length-1 downto 0);
signal packet_size                      : unsigned(i_packet_samples_acked'length-1 downto 0);
signal packet_size_m1                   : unsigned(i_packet_samples_acked'length-1 downto 0);

signal cmd_fifo_wr_data                 : std_logic_vector(c_scale_sched_length+c_sample_num_length+2*c_packet_size_length-1 downto 0);
signal cmd_fifo_uf_dspclk               : std_logic;
signal cmd_fifo_rd_data                 : std_logic_vector(c_scale_sched_length+c_sample_num_length+2*c_packet_size_length-1 downto 0);
signal cmd_read_valid                   : std_logic;
signal cmd_read_valid_d1                : std_logic;
signal cmd_read_valid_d2                : std_logic;
signal cmd_fifo_empty                   : std_logic;
signal cmd_fifo_read                    : std_logic;
signal init_cmd_fifo_read               : std_logic;
signal init_cmd_fifo_valid              : std_logic;
signal scale_schedule                   : std_logic_vector(c_scale_sched_length-1 downto 0);

signal packet_rdy                       : std_logic;
--signal next_packet_end                  : unsigned(63-c_sample_width_log2 downto 0);
signal cur_packet_end_m1                : unsigned(63-c_sample_width_log2 downto 0);
signal cap_header                       : std_logic_vector(3 downto 0);
signal header_end_address               : unsigned(c_header_data_depth_log2-1 downto 0);
signal temp_header                      : t_dbe_subg_hdr;
signal header_error                     : std_logic;
signal buf_error                        : std_logic;
type t_read_state is (idle,wait_for_cmd,wait_for_data,read_header_end_of_packet_addr,read_header_start_of_packet_addr,read_header_start,read_header_cont,make_header_wait,make_header,read_data,update_counter,check_state);

signal read_state                       : t_read_state;
signal d_to_buffer                      : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal d_to_buffer_ready                : t_axi_s_w_to_c;
constant c_ram_pipeline                 : integer := 4;
signal send_header                      : std_logic_vector(c_ram_pipeline-1 downto 0);
signal send_last                        : std_logic_vector(c_ram_pipeline-1 downto 0);
signal send_valid                       : std_logic_vector(c_ram_pipeline-1 downto 0);
signal header_error_d1                  : std_logic;
signal header_error_d2                  : std_logic;
signal next_scale_schedule              : std_logic_vector(c_scale_sched_length-1 downto 0);
signal next_scale_start                 : unsigned(63-c_sample_width_log2 downto 0);
signal next_scale_start_valid           : std_logic;

signal send_trailer                     : std_logic;
signal buf_error_d1                     : std_logic;
signal buf_error_d2                     : std_logic;
signal buf_count                        : signed(63 downto 0) := (others => '0');
signal init_header                      : std_logic_vector(3 downto 0);
signal delay_sr                         : std_logic_vector(3 downto 0);
signal next_sample_update               : std_logic;
signal sample_number_dsp625             : unsigned((c_dbe_subg_hdr_sampnum_msb - c_dbe_subg_hdr_sampnum_lsb) downto 0);
begin
assert c_message_data_width>=c_dbe_subg_header_width report "Must have c_dbe_subg_header_width wide inputs! check g_samples_wide and g_bits_per_sample" severity FAILURE;
assert (g_samples_wide=8 or g_samples_wide=16 or g_samples_wide=32) report "Sample width must by 8, 16, or 32" severity FAILURE;

-- We don't support Tready on the input
-- if this block doesn't keep up, it'll overlap, and we'll detect that with the timestamps being in consistent on the read side.


write_buffer_proc : process(i_dsp550_clk)
-- This is a really straight forward write logic.
-- The incoming sample count in the incoming header IS the data write address 
-- (well we slice it to become a word address, since each word has g_samples_wide samples, 
--  and limit the total circular buffer depth to some number of location programmed by g_circular_buffer_depth_log2)
-- in parallel the headers are written to their own buffer.
-- To help the read size out every data sample is tagged with the correponding header location.
-- This will allow the read side to find all the corresponding headers to form an output header.

variable dbe_subg_header_in             : t_dbe_subg_hdr;
begin
  if rising_edge(i_dsp550_clk) then
    axis_in                             <= i_inputmessage_axis;
    o_inputmessage_axis_tready.tready   <= '1';

    if data_to_write_enable='1' then
      write_sample_address              <= write_sample_address + 1;
    end if;
    header_write_enable                 <= '0';
    data_to_write_enable                <= '0';
    validate_next_sample                <= '0';
    data_to_write                       <= std_logic_vector(header_write_address) & axis_in.tdata;

    -- The values for this should be come valid 2 cycles after the header, so packets must be >4 words long to ensure everything is happy.
    if validate_next_sample='1' then
      if next_sample_to_write_temp/=dbe_subg_header_to_write.sample_number then
        stream_write_error            <= '1';
      else
        stream_write_error            <= '0';
      end if;
    end if;
    stream_write_error_d1               <= stream_write_error;
    --stream_write_error_d2               <= stream_write_error_d1;
    --stream_write_error_d3               <= stream_write_error_d2;
    --o_stream_write_error                <= stream_write_error_d3;
    next_sample_to_write_temp           <= dbe_subg_header_to_write.sample_number + dbe_subg_header_to_write.samp_per_pckt;
    next_sample_update                  <= '0';
    if axis_in.tvalid='1' then
      if axis_in.tstart='1' then
        header_write_address            <= header_write_address + 1;
        dbe_subg_header_in              := slv_to_subg_hdr(axis_in.tdata(c_dbe_subg_header_width-1 downto 0));
        dbe_subg_header_to_write        <= dbe_subg_header_in;
        header_write_enable             <= '1';
        write_sample_address            <= dbe_subg_header_in.sample_number(c_sample_width_log2+g_circular_buffer_depth_log2-1 downto c_sample_width_log2);
        validate_next_sample            <= allow_next_sample_checks;
      else 
        -- it's just some data
        data_to_write_enable            <= '1';
      end if;
      if axis_in.tlast='1' then
        next_sample_to_write            <= next_sample_to_write_temp;
        next_sample_update              <= '1';
        allow_next_sample_checks        <= '1';
        assert (dbe_subg_header_to_write.samp_per_pckt)>(3*g_samples_wide) report "Input Packets must be at least 3 word long or the write logic breaks" severity FAILURE;
      end if;
    end if;
    --next_sample_to_write_d1             <= next_sample_to_write;
    --next_sample_to_write_d2             <= next_sample_to_write_d1;
    --next_sample_to_write_d3             <= next_sample_to_write_d2;
    if i_dsp550_reset='1' then
      header_write_address              <= (others => '1');
      allow_next_sample_checks          <= '0';
      stream_write_error                <= '0';
    end if;
  end if;
end process write_buffer_proc;

next_samp_cc : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 3,
    g_extra_pipe_regs         => 0,
    g_data_width              => next_sample_to_write'length
  )
  port map(
    i_clkA            => i_dsp550_clk,
    i_reset_clkA      => i_dsp550_reset,
    i_data_clkA       => std_logic_vector(next_sample_to_write),
    i_data_valid_clkA => next_sample_update,
    o_data_ready_clkA => open,
    o_data_ack_clkA   => open,
    i_clkB            => i_dsp625_clk,
    i_reset_clkB      => i_dsp625_reset,
    unsigned(o_data)  => next_sample_to_write_d3,
    o_data_valid      => open
  );


st_wr_err_cc : entity work.cc_pulse_sync_1_0
  port map(
    i_clkA                 => i_dsp550_clk,
    i_clkA_reset           => i_dsp550_reset,
    i_input_pulse_clkA     => stream_write_error_d1,
    o_ready_for_pulse_clkA => open,
    o_pulse_ack_clkA       => open,
    i_clkB                 => i_dsp625_clk,
    i_clkB_reset           => i_dsp625_reset,
    o_output_pulse_clkB    => o_stream_write_error
  );


sam_num_cc : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 3,
    g_extra_pipe_regs         => 0,
    g_data_width              => dbe_subg_header_to_write.sample_number'length
  )
  port map(
    i_clkA            => i_dsp550_clk,
    i_reset_clkA      => i_dsp550_reset,
    i_data_clkA       => std_logic_vector(dbe_subg_header_to_write.sample_number),
    i_data_valid_clkA => header_write_enable,
    o_data_ready_clkA => open,
    o_data_ack_clkA   => open,
    i_clkB            => i_dsp625_clk,
    i_reset_clkB      => i_dsp625_reset,
    unsigned(o_data)  => sample_number_dsp625,
    o_data_valid      => open
  );



header_data_to_write            <= subg_hdr_to_slv(dbe_subg_header_to_write);
header_circular_buffer_inst : entity siriushdl.dual_port_memory_1_0
  generic map(
    g_data_width               => c_dbe_subg_hdr_channel_change_flag+1,  --we deliberately don't include the params in the upper 192 bits.
    g_size                     => 2**c_header_data_depth_log2,
    g_reg_inputs_clka          => true,
    g_reg_outputs_clka         => true,
    g_reg_inputs_clkb          => true,
    g_reg_outputs_clkb         => true,
    g_with_byte_enable         => false,
    g_addr_conflict_resolution => "dont_care",
    g_init_file                => "",
    g_dual_clock               => true,
    g_fail_if_file_not_found   => false
  )
  port map(
    i_clkA                   => i_dsp550_clk,
    i_resetA                 => i_dsp550_reset,
    i_byte_write_enable_clkA => (others => '1'),
    i_write_enable_clkA      => header_write_enable,
    i_address_clkA           => header_write_address,
    i_wr_data_clkA           => header_data_to_write(c_dbe_subg_hdr_channel_change_flag downto 0),
    o_rd_data_clkA           => open,
    i_clkB                   => i_dsp625_clk,
    i_resetB                 => i_dsp625_reset,
    i_byte_write_enable_clkB => (others => '0'),
    i_write_enable_clkB      => '0',
    i_address_clkB           => header_read_address,
    i_wr_data_clkB           => (others => '0'),
    o_rd_data_clkB           => header_read_data(c_dbe_subg_hdr_channel_change_flag downto 0)
  );
  header_read_data(header_read_data'length-1 downto c_dbe_subg_hdr_channel_change_flag+1) <= (others => '0');
header_read_data_subg_hdr <= slv_to_subg_hdr(header_read_data);

data_circular_buffer_inst : entity siriushdl.dual_port_memory_1_0
generic map(
  g_data_width               => data_to_write'length,
  g_size                     => 2**g_circular_buffer_depth_log2,
  g_reg_inputs_clka          => true,
  g_reg_outputs_clka         => true,
  g_reg_inputs_clkb          => true,
  g_reg_outputs_clkb         => true,
  g_with_byte_enable         => false,
  g_addr_conflict_resolution => "dont_care",
  g_init_file                => "",
  g_dual_clock               => true,
  g_fail_if_file_not_found   => false
)
port map(
  i_clkA                   => i_dsp550_clk,
  i_resetA                 => i_dsp550_reset,
  i_byte_write_enable_clkA => (others => '1'),
  i_write_enable_clkA      => data_to_write_enable,
  i_address_clkA           => write_sample_address,
  i_wr_data_clkA           => data_to_write,
  o_rd_data_clkA           => open,
  i_clkB                   => i_dsp625_clk,
  i_resetB                 => i_dsp625_reset,
  i_byte_write_enable_clkB => (others => '0'),
  i_write_enable_clkB      => '0',
  i_address_clkB           => data_read_address,
  i_wr_data_clkB           => (others => '0'),
  o_rd_data_clkB           => data_read_data
);
sample_data         <= data_read_data(c_message_data_width-1 downto 0);
sample_header_addr  <= unsigned(data_read_data(data_read_data'length-1 downto c_message_data_width));


cmd_fifo_wr_data <= i_scale_schedule & std_logic_vector(i_first_packet_sample_num) & std_logic_vector(i_packet_size) & std_logic_vector(i_packet_samples_acked);
cmd_fifo_inst : entity work.fifo_async_1_0
  generic map(
    g_data_width             => cmd_fifo_wr_data'length,
    g_pipe_width             => 1,
    g_size                   => 32,
    g_show_ahead             => false,
    g_almost_empty_threshold => 8,
    g_almost_full_threshold  => 8
  )
  port map(
    i_wrclk               => i_aximm_clock,
    i_wrreset             => i_aximm_reset,
    i_wr_data             => cmd_fifo_wr_data,
    i_wren                => i_new_config,
    o_full_wrclk          => open,
    o_almost_full_wrclk   => open,
    o_count_wrclk         => open,
    o_fifo_overflow_wrclk => o_cmd_fifo_err(0),
    i_rdclk               => i_dsp625_clk,
    i_rdreset             => i_dsp625_reset,
    i_rden                => cmd_fifo_read,
    i_rd_pipe(0)          => init_cmd_fifo_read,
    o_rd_data             => cmd_fifo_rd_data,
    o_rddata_valid        => cmd_read_valid,
    o_rd_pipe(0)          => init_cmd_fifo_valid,
    o_empty_rdclk         => cmd_fifo_empty,
    o_almost_empty_rdclk  => open,
    o_count_rdclk         => open,
    o_fifo_underflow      => cmd_fifo_uf_dspclk
  );

uf_clock_cross_inst : entity work.cc_pulse_sync_1_0
  port map(
    i_clkA                 => i_dsp625_clk,
    i_clkA_reset           => i_dsp625_reset,
    i_input_pulse_clkA     => cmd_fifo_uf_dspclk,
    o_ready_for_pulse_clkA => open,
    o_pulse_ack_clkA       => open,
    i_clkB                 => i_aximm_clock,
    i_clkB_reset           => i_aximm_reset,
    o_output_pulse_clkB    => o_cmd_fifo_err(1)
  );




read_buffer_proc : process(i_dsp625_clk)
-- The Read buffer process implements a circular buffer read side
-- The following is assumed to be true as handled by the write side:
-- 1) next_sample_to_write_d3 is updated after the entire input packet is written, there for (next_sample_to_write_d3-1) is in the buffer
-- 2) The Buffer is large enough to contain i_packet_size (output packet size) + input_packet_size samples.  Eg typically 13212 Samples for the typical 5120 sample input packet and 8192 Output packet
-- 3) Data is written indexed by it's sample number, so direct addressing is possible to find a sample
-- 4) Output data departs faster than input data, even when accounting for the overlap. eg the clock is at least (i_packet_size/i_packet_samples_acked) greater than needed for input sample rate
--           Eg for 8GSPS and 5120 Samples/packet the Efficiecy is 320/321 so with 16wide and 8GSPS, a clock of 501.5625Mhz is needed, however with overlap a minimum of 571.276 is needed (1 header)
--       This is critical, because the buffer will quickly loop and start to overwrite data.  We need to start reading very quickly (<1000 clocks) when the target data is available and output data from there on, must keep up with input data
-- 5) Clock is fast enough to ensure #4, eg ~650MHz to allow for overlaps in frequency not just time.

-- Based on typical generics the circular buffer will typically be ~13500 samples full.

-- The read state machine therefore will:
-- A) wait until the Next_sample_write_d3>(i_first_packet_sample_num+i_packet_size)
-- B) Read the headers for all the packets that are being used to form an output packet
-- C) Generate an output packet header
-- D) Read/Generate output data
-- E) Verify that we are still adequately fair ahead of the write side
variable tmp_fp_sample_num  : unsigned(c_sample_num_length-1 downto 0);
variable tmp_packet_size    : unsigned(c_packet_size_length-1 downto 0);

begin
  if rising_edge(i_dsp625_clk) then
    buf_error_d1              <= buf_error;
    buf_error_d2              <= buf_error_d1;
    header_error_d1           <= header_error;
    header_error_d2           <= header_error_d1;
    o_header_error            <= header_error_d2;
    o_buffer_error            <= buf_error_d2;
    cmd_read_valid_d1         <= cmd_read_valid;
    cmd_read_valid_d2         <= cmd_read_valid_d1;
    if cmd_read_valid ='1' then
      if init_cmd_fifo_valid='1' then
        tmp_packet_size         := unsigned(cmd_fifo_rd_data((2*c_packet_size_length)-1 downto c_packet_size_length));
        packet_size             <= tmp_packet_size; -- units are g_samples_wide
        packet_size_m1          <= unsigned(cmd_fifo_rd_data((2*c_packet_size_length)-1 downto c_packet_size_length))-1; -- units are g_samples_wide
        packet_samples_acked    <= unsigned(cmd_fifo_rd_data(c_packet_size_length-1 downto 0)); -- units are g_samples_wide
        tmp_fp_sample_num       := unsigned(cmd_fifo_rd_data(cmd_fifo_rd_data'length-(scale_schedule'length+1) downto cmd_fifo_rd_data'length-scale_schedule'length-c_sample_num_length));
        first_packet_st_thresh  <= tmp_fp_sample_num + tmp_packet_size;
        cur_packet_start        <= tmp_fp_sample_num;
        --last_packet_sample_num  <= unsigned(cmd_fifo_rd_data(cmd_fifo_rd_data'length-c_sample_num_length-25 downto cmd_fifo_rd_data'length-24-2*c_sample_num_length));
        scale_schedule          <= cmd_fifo_rd_data(cmd_fifo_rd_data'length-1 downto cmd_fifo_rd_data'length-scale_schedule'length);
      else
        next_scale_schedule     <= cmd_fifo_rd_data(cmd_fifo_rd_data'length-1 downto cmd_fifo_rd_data'length-scale_schedule'length);
        next_scale_start        <= unsigned(cmd_fifo_rd_data(cmd_fifo_rd_data'length-(scale_schedule'length+1) downto cmd_fifo_rd_data'length-scale_schedule'length-c_sample_num_length));
        next_scale_start_valid  <= '1';
      end if;
    end if;

    if next_sample_to_write_d3(63 downto c_sample_width_log2) > next_packet_start then
      packet_rdy              <= '1';
    else
      packet_rdy              <= '0';
    end if;
    
    
    cur_packet_end            <= cur_packet_start + packet_size_m1;
    --next_packet_end           <= next_packet_start + packet_size_m1;
    cur_packet_end_m1         <= cur_packet_end - 1;
    cap_header                <= cap_header(2 downto 0) & '0';
    init_header               <= init_header(2 downto 0) & '0';
    delay_sr                  <= delay_sr(2 downto 0) & '0';
    if cap_header(3)='1' then
      if init_header(3)='1' then
        temp_header                     <= header_read_data_subg_hdr;
        header_error                    <= '0';
      else
        temp_header.channel_change_flag <= temp_header.channel_change_flag and header_read_data_subg_hdr.channel_change_flag;
        temp_header.jesd_link_valid     <= temp_header.jesd_link_valid and header_read_data_subg_hdr.jesd_link_valid;
        -- in theory we should check the other flags are the same but I don't know we can afford the logic at this speed
        if g_check_headers then
          if temp_header.epoch /= header_read_data_subg_hdr.epoch then
            header_error                <= '1';
          end if;
          if temp_header.fpga_chn0 /= header_read_data_subg_hdr.fpga_chn0 then
            header_error                <= '1';
          end if;
          if temp_header.fpga_chn1 /= header_read_data_subg_hdr.fpga_chn1 then
            header_error                <= '1';
          end if;
          if temp_header.txcvr_id0 /= header_read_data_subg_hdr.txcvr_id0 then
            header_error                <= '1';
          end if;
          if temp_header.stream_number /= header_read_data_subg_hdr.stream_number then
            header_error                <= '1';
          end if;
        end if;
      end if;
    end if; 


    send_header               <= send_header(send_header'length-2 downto 0) & '0';
    send_last                 <= send_last(send_last'length-2 downto 0) & '0';
    send_valid                <= send_valid(send_valid'length-2 downto 0) & '0';
    cmd_fifo_read             <= '0';
    init_cmd_fifo_read        <= '0';
    buf_count                 <= signed(resize(sample_number_dsp625,64)) - signed(resize(cur_packet_start*g_samples_wide,64));
    case read_state is
      when idle =>
        if cmd_fifo_empty='0' then
          cmd_fifo_read       <='1';
          init_cmd_fifo_read  <= '1';
          read_state          <= wait_for_cmd;
        end if;
      when wait_for_cmd =>
        if cmd_read_valid_d1='1' then
          next_packet_start   <= first_packet_st_thresh;
        end if;
        if cmd_read_valid_d2='1' then         
          read_state          <= wait_for_data;
        end if;
      when wait_for_data =>
        if packet_rdy='1' then
          read_state          <= read_header_end_of_packet_addr;
          data_read_address   <= cur_packet_end(g_circular_buffer_depth_log2-1 downto 0);
          delay_sr            <= "0001";
        end if;
      when read_header_end_of_packet_addr =>
        if delay_sr(3)='1' then
          header_end_address  <= sample_header_addr;
          read_state          <= read_header_start_of_packet_addr;
          data_read_address   <= cur_packet_start(g_circular_buffer_depth_log2-1 downto 0);
          delay_sr            <= "0001";
        end if;
      when read_header_start_of_packet_addr =>
        if delay_sr(3)='1' then
          header_read_address   <= sample_header_addr;
          cap_header(0)         <= '1';
          init_header(0)        <= '1';
          read_state            <= read_header_start;
        end if;
      when read_header_start =>
        --if cap_header(3)='1' then
        --temp_header           <= header_read_data_subg_hdr;
        if header_read_address/=header_end_address then
          read_state          <= read_header_cont;
          cap_header(0)       <= '1';
          header_read_address <= header_read_address + 1;
        else
          read_state          <= make_header_wait;
        end if;
        --end if;
      when read_header_cont =>
        --if cap_header(3)='1' then
        -- we may need to read more than one header to
        if header_read_address=header_end_address then
          read_state            <= make_header_wait;
        else
          -- more headers needed
          cap_header(0)         <= '1';
          header_read_address   <= header_read_address + 1;
          read_state            <= read_header_cont;
        end if;

        --end if;
      when make_header_wait =>
        if cap_header="0000" then
          read_state            <= make_header;
        end if;          
      when make_header =>
        if buf_count>=((2**g_circular_buffer_depth_log2)*g_samples_wide) or buf_count<signed(resize(packet_size,packet_size'length+1)*g_samples_wide) then
          buf_error                       <= '1';
        end if;

        temp_header.samp_per_pckt         <= (others => '0');
        temp_header.sample_number         <= (others => '0');
        temp_header.samp_per_pckt(temp_header.samp_per_pckt'length-1 downto f_log2_ceil(g_samples_wide)) <= resize(packet_size,temp_header.samp_per_pckt'length-f_log2_ceil(g_samples_wide));
        temp_header.sample_number(temp_header.sample_number'length-1 downto f_log2_ceil(g_samples_wide)) <= cur_packet_start;
        temp_header.fft_scale_schedule    <= scale_schedule;
        temp_header.ifft_scale_schedule   <= (others => '0');
        if d_to_buffer_ready.tready='1' then
          send_header(0)                    <= '1';
          data_read_address                 <= cur_packet_start(g_circular_buffer_depth_log2-1 downto 0);
          send_valid(0)                     <= '1';
          read_state                        <= read_data;
          if next_scale_start_valid='0' and cmd_fifo_empty='0' then
            cmd_fifo_read                     <= '1';
          end if;
        end if;
      when read_data =>
        if d_to_buffer_ready.tready='1' then
          if data_read_address=cur_packet_end_m1(g_circular_buffer_depth_log2-1 downto 0) then
            send_last(0)                    <= '1';
            read_state                      <= update_counter;
          end if;
          data_read_address                 <= data_read_address + 1;
          send_valid(0)                     <= '1';
        end if;
      when update_counter =>
        -- this packet is DONE (or will be after the pipeline) so let's configure
        -- for the next packet
        next_packet_start                   <= next_packet_start + packet_samples_acked;
        cur_packet_start                    <= cur_packet_start + packet_samples_acked;
        read_state                          <= check_state;
      when check_state =>
        read_state                          <= wait_for_data;
        if cur_packet_start>=next_scale_start and next_scale_start_valid='1' then
          scale_schedule                    <= next_scale_schedule;
          next_scale_start_valid            <= '0';
        end if;
    end case;
    
    d_to_buffer.tstart                                      <= '0';
    d_to_buffer.tvalid                                      <= '0';
    d_to_buffer.tlast                                       <= '0';
    d_to_buffer.tid                                         <= (others => '0');
    d_to_buffer.tdest                                       <= (others => '0');
    d_to_buffer.tkeep                                       <= (others => '1');
    d_to_buffer.tstrb                                       <= (others => '1');
    d_to_buffer.tuser                                       <= (others => '0');
    if send_trailer='1' then
      -- generate a trailer word
      d_to_buffer.tdata                                     <= (others => '0');
      d_to_buffer.tlast                                     <= '1';
      d_to_buffer.tvalid                                    <= '1';
      send_trailer                                          <= '0';
    elsif send_header(send_header'length-2)='1' then
      d_to_buffer.tdata                                     <= (others => '0');
      d_to_buffer.tdata(c_dbe_subg_header_width-1 downto 0) <= subg_hdr_to_slv(temp_header);
      d_to_buffer.tstart                                    <= '1';
      d_to_buffer.tvalid                                    <= '1';
    elsif send_valid(send_valid'length-1)='1' then
      d_to_buffer.tvalid                                    <= '1';
      d_to_buffer.tdata                                     <= sample_data;
      if send_last(send_last'length-1)='1' then
        send_trailer                                        <= '1';
        --d_to_buffer.tlast                                   <= '1';
      end if;
    end if;

    


    if i_dsp625_reset='1' then
      read_state                                            <= idle;
      d_to_buffer.tvalid                                    <= '0';
      packet_rdy                                            <= '0';
      cmd_read_valid_d1                                     <= '0';
      next_scale_start_valid                                <= '0';
      send_trailer                                          <= '0';
      header_error                                          <= '0';
      buf_error                                             <= '0';

    end if;


  end if;
end process read_buffer_proc;


out_axi_buffer_inst : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => g_out_buffsize,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => g_out_buffsize/2,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => false,
    g_axi_mode_output         => True,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => 2**(g_circular_buffer_depth_log2-1),
    g_use_meta_fifo           => true,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk               => i_dsp625_clk,
    i_axis_wreset             => i_dsp625_reset,
    i_w00_axis                => d_to_buffer,
    o_w00_axis                => d_to_buffer_ready,
    o_meta_fifo_ovf           => o_of_error(0),
    o_data_fifo_ovf           => o_of_error(1),
    i_axis_cclk               => i_dsp625_clk,
    i_axis_creset             => i_dsp625_reset,
    o_c00_axis                => o_outmessage_axis,
    i_c00_axis                => i_outmessage_axis_tready,
    o_out_fifo_ovf            => o_of_error(2),
    o_data_fifo_uf            => o_of_error(3),
    o_meta_fifo_uf            => o_of_error(4),
    i_read_packet             => '1'
  );




end architecture dbe_subband_generator_overlap_buffer_1_0_arch;

