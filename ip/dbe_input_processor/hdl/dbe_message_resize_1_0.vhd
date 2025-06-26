--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_message_resize_1_0
-- Created by: Matthew Schiller
-- Created on: Feb 14, 2024
-- Description: Resizes messages to a Register-defined (via port)
-- Message size, can optionally line up two messages to allow I/Q data to be multiplexed
-- Recreates Headers for the output message from the available input messages
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use IEEE.math_real.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
entity dbe_message_resize_1_0 is
  generic (
      g_samples_wide                : integer := 16;
      g_input_data_fifo_depth       : integer := 1024; -- units are "g_samples_wide", eg 1024*16 = 16384 samples.  We assume this is larger than either the input message size OR the output message size.
      g_inputheader_length          : integer := 5; -- only word 0 bits 191 downto 0 are captured the remaining header words are discarded because they are unused, this block res
      g_sample_width                : integer := 12
  );
  port(
      i_aximm_clk                   : in std_logic;
      i_aximm_reset                 : in std_logic;
      i_input_mapping               : in std_logic_vector(1 downto 0);      -- "00" => input0 maps to output real, input1 goes no where, imaginary part = 0x0
                                                                            -- "01" => input0 maps to output real, input1 maps to output imag, 
                                                                            -- "10" => input1 maps to output real, input0 goes no where, imaginary part = 0x0
                                                                            -- "11" => input0 maps to output0 imag, input1 maps to output0 real
      i_new_input_mapping           : in std_logic;
      i_message_length              : in unsigned(31 downto 0);             -- units are samples can not exceed g_input_data_fifo_depth*g_samples_wide
      i_new_message_length          : in std_logic;


      i_dsp_clk_div3                : in std_logic;
      i_dsp_reset_div3              : in std_logic;

      o_error                       : out std_logic_vector(15 downto 0) := (others => '0');

      i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 625MHz
      i_dsp_reset                   : in std_logic;



      -- inputs are assumed to have tstart! and are on dspclk
      i_inputmessage_axis           : in t_array_axi_s_c_to_w(1 downto 0); 
      o_inputmessage_axis_tready    : out t_array_axi_s_w_to_c(1 downto 0);
      o_outputmessage_axis          : out t_axi_s_c_to_w; 
      i_outputmessage_axis_tready   : in t_axi_s_w_to_c

  );
end entity dbe_message_resize_1_0;
architecture dbe_message_resize_1_0_arch of dbe_message_resize_1_0 is
signal validated_tvalid           : std_logic_vector(1 downto 0);
constant c_jesd_in_dlen           : integer := g_samples_wide*(g_sample_width);
constant c_jesd_in_tstrb_len     : integer := integer(ceil(real(c_jesd_in_dlen)/8.0));
signal inputmessage_axis          : t_array_axi_s_c_to_w(1 downto 0)(tdata((c_jesd_in_dlen)-1 downto 0),tstrb(c_jesd_in_tstrb_len-1 downto 0),tkeep(c_jesd_in_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
--constant c_jesd_in_tstrb_len      : integer := integer(ceil(real(c_jesd_in_dlen)/8.0));
constant c_jesd_out_dlen          : integer := 2*g_samples_wide*(g_sample_width);
constant c_jesd_out_tstrb_len     : integer := integer(ceil(real(c_jesd_out_dlen)/8.0));
signal error_dspclk               : std_logic_vector(15 downto 0) := (others => '0');
signal input_mapping              : std_logic_vector(1 downto 0);
signal input_mapping_div3         : std_logic_vector(1 downto 0);
signal input_mapping_p1           : std_logic_vector(1 downto 0);
signal input_mapping_p2           : std_logic_vector(1 downto 0);
signal message_length             : unsigned(31 downto 0);
signal message_length_div3        : unsigned(31 downto 0);
signal message_length_p1          : unsigned(31 downto 0);
signal message_length_p2          : unsigned(31 downto 0);
signal tready_int                 : std_logic;
signal data_fifo_wren             : std_logic_vector(1 downto 0);
signal data_to_fifo               : slv_array(1 downto 0)(c_jesd_in_dlen-1 downto 0);
signal meta_write_data            : std_logic_vector(191 downto 0);
signal meta_write_data_d1         : std_logic_vector(191 downto 0);
signal meta_fifo_wren             : std_logic;
signal meta_fifo_wren_d1          : std_logic;

signal data_fifo_almost_full      : std_logic_vector(1 downto 0);
signal meta_fifo_almost_full      : std_logic;
signal data_fifo_rden             : std_logic;
signal data_from_fifo             : slv_array(1 downto 0)(c_jesd_in_dlen-1 downto 0);
signal data_from_fifo_valid       : std_logic_vector(1 downto 0);
signal data_fifo_empty            : std_logic_vector(1 downto 0);
signal data_fifo_almost_empty     : std_logic_vector(1 downto 0);
signal meta_fifo_rden             : std_logic;
signal meta_read_data             : std_logic_vector(191 downto 0);
signal meta_read_data_valid       : std_logic;
signal meta_fifo_empty            : std_logic;
--signal meta_fifo_almost_empty     : std_logic_vector(1 downto 0);
signal axis_to_prebuf             : t_axi_s_c_to_w(tdata(c_jesd_out_dlen-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal axis_to_prebuf_tready      : t_axi_s_w_to_c;
type t_packet_sm is (idle,init_message_header,cont_message_headerA,cont_message_headerB,idle_messageA,idle_messageB,choose_mode,read_data_fast,read_data_slow,delay_to_idleA,delay_to_idleB,delay_to_idleC);
signal packet_sm                  : t_packet_sm;
signal tlast_from_fifo            : std_logic_vector(1 downto 0);
signal tlast_to_fifo              : std_logic;
signal sample_counter             : unsigned(31 downto 0);
begin
o_inputmessage_axis_tready(0).tready <= tready_int;
o_inputmessage_axis_tready(1).tready <= tready_int;

reg_inputs_proc : process (i_dsp_clk)
begin
  if rising_edge(i_dsp_clk) then
    tready_int      <= not(or(data_fifo_almost_full)) and not(meta_fifo_almost_full);
    validated_tvalid(0) <= i_inputmessage_axis(0).tvalid and tready_int;
    validated_tvalid(1) <= i_inputmessage_axis(1).tvalid and tready_int;
    inputmessage_axis   <= i_inputmessage_axis;
  end if;
end process;

-- implement clock crossing to help with instatiation
error_cc_gen : for idx in 0 to error_dspclk'length-1 generate
  error_cc_inst : entity siriushdl.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_dsp_clk,
      i_clkA_reset           => i_dsp_reset,
      i_input_pulse_clkA     => error_dspclk(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => o_error(idx)
    );
end generate;



inp_map_cc : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 2,
    g_data_width              => i_input_mapping'length
  )
  port map(
    i_clkA            => i_aximm_clk,
    i_reset_clkA      => i_aximm_reset,
    i_data_clkA       => i_input_mapping,
    i_data_valid_clkA => i_new_input_mapping,
    o_data_ready_clkA => open,
    o_data_ack_clkA   => open,
    i_clkB            => i_dsp_clk_div3,
    i_reset_clkB      => i_dsp_reset_div3,
    o_data            => input_mapping_div3,
    o_data_valid      => open
  );
msize_cc : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 2,
    g_data_width              => i_message_length'length
  )
  port map(
    i_clkA            => i_aximm_clk,
    i_reset_clkA      => i_aximm_reset,
    i_data_clkA       => std_logic_vector(i_message_length),
    i_data_valid_clkA => i_new_message_length,
    o_data_ready_clkA => open,
    o_data_ack_clkA   => open,
    i_clkB            => i_dsp_clk_div3,
    i_reset_clkB      => i_dsp_reset_div3,
    unsigned(o_data)  => message_length_div3,
    o_data_valid      => open
  );

reg_to_dsp_clk : process (i_dsp_clk)
begin
  if rising_edge(i_dsp_clk) then
    input_mapping_p2  <= input_mapping_div3;
    input_mapping_p1  <= input_mapping_p2;
    input_mapping     <= input_mapping_p1;
    message_length_p2 <= message_length_div3;
    message_length_p1 <= message_length_p2;
    message_length    <= message_length_p1;
  end if;
end process reg_to_dsp_clk; 


-- The two input streams might not be synchronized with each other, but a huge assumption this block
-- makes is that while they might be offset in time by a few cycles, the packets aren't fundamentally 
-- using a different epoch timestamp if they arrive in this block to be combined
--
-- Therefore this block assumes that either input 0 or input 1 may arrive first, but the other input will
-- arrive before the next packet from the first channel.
-- That is packet starts will either happen:
-- 1) at the exact same time
-- 2) I0 than I1 than I0 again
-- 3) I1 than I0 than I1 again.
-- To verify that we initially parse out the header and verify the header is identical for both packets
-- The header is combined between the two packets and flows to a meta fifo for the read side.
-- W0 =>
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
-- W4 downto 1  are 0 and will be stripped by this block.

assert c_jesd_in_dlen>=192 report "Data width too small for the dbe_message_resize block implementation" severity failure;

packet_header_strip_proc : process (i_dsp_clk)
variable captured_header        : slv_array(1 downto 0)(191 downto 0);
variable test_slv               : std_logic_vector(c_jesd_in_dlen-1 downto 0);
variable header_cnt             : unsigned_array(1 downto 0)(f_log2_ceil(g_inputheader_length) downto 0);
variable captured_header_valid  : std_logic_vector(1 downto 0);
begin
  if rising_edge(i_dsp_clk) then
    data_fifo_wren                                <= (others => '0');
    meta_fifo_wren                                <= '0';
    for inputidx in 0 to 1 loop
      data_to_fifo(inputidx)                      <= inputmessage_axis(inputidx).tdata;
    end loop;
    if inputmessage_axis(0).tstart='0' and inputmessage_axis(1).tstart='0' and captured_header_valid="11" then
      -- we'll consume the header as soon as we aren't at the start of a message and both have a captured header
      if captured_header(0)(189 downto 160) /= captured_header(1)(189 downto 160) then
        -- samples in packet must match!
        error_dspclk(1)                                <= '1';
      end if;
      if captured_header(0)(127 downto 64) /= captured_header(1)(127 downto 64) then
        -- the sample count from the epoch must match!
        error_dspclk(2)                                <= '1';
      end if;
      if captured_header(0)(63 downto 32) /= captured_header(1)(63 downto 32) then
        error_dspclk(3)                                <= '1';
      end if;
      -- we trust input0 values when forming the input meta data,
      meta_fifo_wren                              <= '1';
      captured_header_valid                       := "00";
      case input_mapping is
        when "00" =>
        -- "Real" Mode
        -- input0 maps to output real, input1 goes no where, imaginary part = 0x0
          meta_write_data                         <= captured_header(0);
          meta_write_data(159 downto 144)         <= (others => '1'); -- we aren't using imaginary fields, so set this to '1';
          --meta_write_data(1)                      <= captured_header(1);
          --meta_write_data(1)(159 downto 144)      <= (others => '1'); -- we aren't using imaginary fields, so set this to '1';
        when "01" =>
          -- "Complex Mode"
          -- input0 maps to output0 real, input1 maps to output0 imag, output1 real/imag = 0x0
          meta_write_data                         <= captured_header(0); -- trust 0
          -- if either inputs shows invalid the output is invalid
          meta_write_data(191)                    <= captured_header(0)(191) and captured_header(1)(191); -- channel changing field
          meta_write_data(190)                    <= captured_header(0)(190) and captured_header(1)(190); -- jesd_link_valid field
          meta_write_data(159 downto 144)         <= captured_header(1)(143 downto 128); -- we are using input1 as the imaginary data, so cross the streams on the tID/channelnumber
          --meta_write_data(1)                      <= captured_header(1);
          --meta_write_data(1)(191)                 <= captured_header(0)(191) and captured_header(1)(191); -- channel changing field
          --meta_write_data(1)(190)                 <= captured_header(0)(190) and captured_header(1)(190); -- jesd_link_valid field
          --meta_write_data(1)(159 downto 128)      <= (others => '1'); -- we aren't using Any fields in this message, so both I and Q values to invalid.
        when "10" => 
           -- "10" => input1 maps to output real, input0 goes no where, imaginary part = 0x0
          meta_write_data                         <= captured_header(1); 
          meta_write_data(159 downto 144)         <= (others => '1'); -- we aren't using imaginary fields, so set this to '1';
          --meta_write_data(1)                      <= captured_header(1);
          --meta_write_data(1)(159 downto 144)      <= captured_header(1)(143 downto 128); -- we are using the imagninary fields, so map that appropriately
          --meta_write_data(1)(143 downto 128)      <= (others => '1'); -- we aren't using real fields, so set this to '1';
        when others => --"11" 
          -- "Complex Swapped Mode"
          -- "11" => input0 maps to output0 imag, input1 maps to output0 real
          meta_write_data                         <= captured_header(1); -- trust 1, as it's in the real output.
          -- if either inputs shows invalid the output is invalid
          meta_write_data(191)                    <= captured_header(0)(191) and captured_header(1)(191); -- channel changing field
          meta_write_data(190)                    <= captured_header(0)(190) and captured_header(1)(190); -- jesd_link_valid field
          meta_write_data(159 downto 144)         <= captured_header(0)(143 downto 128); -- grab the fields for Q
          meta_write_data(143 downto 128)         <= captured_header(1)(143 downto 128); -- we are using input1 as the imaginary data, so cross the streams on the tID/channelnumber
          --meta_write_data(1)                      <= captured_header(1);
          --meta_write_data(1)(191)                 <= captured_header(0)(191) and captured_header(1)(191); -- channel changing field
          --meta_write_data(1)(190)                 <= captured_header(0)(190) and captured_header(1)(190); -- jesd_link_valid field
          --meta_write_data(1)(159 downto 128)      <= (others => '1'); -- we aren't using Any fields in this message, so both I and Q values to invalid.
      end case;
    end if;
    meta_write_data_d1 <= meta_write_data;
    meta_fifo_wren_d1 <= meta_fifo_wren;
    --if tready_int then
      for inputidx in 0 to 1 loop
        if validated_tvalid(inputidx)='1' then
          if header_cnt(inputidx)>=g_inputheader_length then
            data_fifo_wren(inputidx)              <= '1';
          else
            header_cnt(inputidx)                  := header_cnt(inputidx) + 1;
          end if;
          
          if inputmessage_axis(inputidx).tstart='1' then
            if captured_header_valid(inputidx)='1' then
              error_dspclk(0)                          <= '1';
            end if;
            test_slv                              := inputmessage_axis(inputidx).tdata;
            captured_header(inputidx)             := test_slv(191 downto 0);
            header_cnt(inputidx)                  := to_unsigned(1,header_cnt(inputidx)'length);
            captured_header_valid(inputidx)       := '1';
            data_fifo_wren(inputidx)              <= '0';
          end if;
        end if;

      end loop;
    --end if;
    if i_dsp_reset='1' then
      error_dspclk(3 downto 0)                         <= (others => '0');
      captured_header_valid                       := "00";
      header_cnt                                  := (others => (others => '0'));
      data_fifo_wren                              <= "00";
      meta_fifo_wren                              <= '0';
    end if;
  end if;
end process packet_header_strip_proc;

-- Throw everything into the fifos,
-- Meta data goes into the meta fifo
-- data into the data fifo.
input_fifo_gen : for idx in 0 to 1 generate
  data_fifo_inst : entity siriushdl.fifo_sync_1_0
    generic map(
      g_data_width              => c_jesd_in_dlen,
      g_pipe_width              => 1,
      g_size                    => g_input_data_fifo_depth,
      g_show_ahead              => false,
      g_almost_empty_threshold  => 8,
      g_almost_full_threshold   => g_input_data_fifo_depth-8
    )
    port map(
      i_clk                     => i_dsp_clk,
      i_reset                   => i_dsp_reset,
      i_wr_data                 => data_to_fifo(idx),
      i_wren                    => data_fifo_wren(idx),
      i_rden                    => data_fifo_rden,
      i_rd_pipe(0)              => tlast_to_fifo,
      o_rd_data                 => data_from_fifo(idx),
      o_rddata_valid            => data_from_fifo_valid(idx),
      o_rd_pipe(0)              => tlast_from_fifo(idx),
      o_empty                   => data_fifo_empty(idx),
      o_full                    => open,
      o_almost_empty            => data_fifo_almost_empty(idx),
      o_almost_full             => data_fifo_almost_full(idx),
      o_count                   => open,
      o_fifo_overflow           => error_dspclk(idx*2+4),
      o_fifo_underflow          => error_dspclk(idx*2+5)
    );

end generate input_fifo_gen;
  meta_fifo_inst : entity siriushdl.fifo_sync_1_0
    generic map(
      g_data_width              => 192,
      g_pipe_width              => 1,
      g_size                    => 32,
      g_show_ahead              => false,
      g_almost_empty_threshold  => 8,
      g_almost_full_threshold   => 32-8
    )
    port map(
      i_clk                     => i_dsp_clk,
      i_reset                   => i_dsp_reset,
      i_wr_data                 => meta_write_data_d1,
      i_wren                    => meta_fifo_wren_d1,
      i_rden                    => meta_fifo_rden,
      i_rd_pipe                 => "0",
      o_rd_data                 => meta_read_data,
      o_rddata_valid            => meta_read_data_valid,
      o_rd_pipe                 => open,
      o_empty                   => meta_fifo_empty,
      o_full                    => open,
      o_almost_empty            => open, --meta_fifo_almost_empty(idx),
      o_almost_full             => meta_fifo_almost_full,
      o_count                   => open,
      o_fifo_overflow           => error_dspclk(8),
      o_fifo_underflow          => error_dspclk(9)
    );  
-- Now we need to regenerate a message.  This will differ from the input message in a few key ways
-- 1) The output message will be a software programmed size
-- 2) The header will be dropped to a fixed 1 word header 
-- The Complexity is the header would ideally indicate if any sample in the message was channel changing or invalid
-- However to implement that we need store input data until the headers arrive for all the input messages that contribute to an output, which put limits on our max message size vs fifo sizes.

read_sm_proc : process (i_dsp_clk)
variable temp_out_header    : std_logic_vector(191 downto 0);
--variable last_header        : std_logic_vector(191 downto 0);
variable header_sample_cnt  : unsigned(31 downto 0);
variable temp_word          : std_logic_vector(2*g_sample_width-1 downto 0);
begin
  if rising_edge(i_dsp_clk) then
    axis_to_prebuf.tvalid                     <= '0';
    axis_to_prebuf.tstart                     <= '0';
    axis_to_prebuf.tlast                      <= '0';
    axis_to_prebuf.tdest                      <= (others => '0');
    axis_to_prebuf.tid                        <= (others => '0');
    axis_to_prebuf.tuser                      <= (others => '0');
    axis_to_prebuf.tkeep                      <= (others => '1');
    axis_to_prebuf.tstrb                      <= (others => '1');
    if data_from_fifo_valid="11" then
      axis_to_prebuf.tvalid                   <= '1';

      axis_to_prebuf.tlast                    <= tlast_from_fifo(0) or tlast_from_fifo(1);

      case input_mapping is
        when "00" =>
          -- "Real" Mode
          --  input0 maps to output0 real, input1 maps to output1 real, imaginary parts = 0x0
          for sidx in 0 to g_samples_wide-1 loop
            temp_word(g_sample_width-1 downto 0)                                                                  := (others => '0'); -- Imaginary word is 0
            temp_word(temp_word'length-1 downto g_sample_width)                                                   := data_from_fifo(0)(sidx*g_sample_width+(g_sample_width-1) downto sidx*g_sample_width); -- Real Word
            axis_to_prebuf.tdata(sidx*(2*g_sample_width)+((2*g_sample_width)-1) downto sidx*(2*g_sample_width))   <= temp_word;
          end loop;
        when "01" =>
          -- input0 maps to output real, input1 maps to output imag, 
          for sidx in 0 to g_samples_wide-1 loop
            temp_word(g_sample_width-1 downto 0)                                                                  := data_from_fifo(0)(sidx*g_sample_width+(g_sample_width-1) downto sidx*g_sample_width);-- Imaginary word 
            temp_word(temp_word'length-1 downto g_sample_width)                                                   := data_from_fifo(1)(sidx*g_sample_width+(g_sample_width-1) downto sidx*g_sample_width);-- Real Word
            axis_to_prebuf.tdata(sidx*(2*g_sample_width)+((2*g_sample_width)-1) downto sidx*(2*g_sample_width))   <= temp_word;
          end loop;
        when "10" => 
          -- input1 maps to output real, input0 goes no where, imaginary part = 0x0  
          for sidx in 0 to g_samples_wide-1 loop
            temp_word(g_sample_width-1 downto 0)                                                                  := (others => '0'); -- Imaginary word is 0
            temp_word(temp_word'length-1 downto g_sample_width)                                                   := data_from_fifo(1)(sidx*g_sample_width+(g_sample_width-1) downto sidx*g_sample_width); -- Real Word
            axis_to_prebuf.tdata(sidx*(2*g_sample_width)+((2*g_sample_width)-1) downto sidx*(2*g_sample_width))   <= temp_word;
          end loop;
        when others =>
          -- "Complex Swapped Mode"
          -- input0 maps to output0 imag, input1 maps to output0 real
          for sidx in 0 to g_samples_wide-1 loop
            temp_word(g_sample_width-1 downto 0)                                                                  := data_from_fifo(1)(sidx*g_sample_width+(g_sample_width-1) downto sidx*g_sample_width);-- Imaginary word 
            temp_word(temp_word'length-1 downto g_sample_width)                                                   := data_from_fifo(0)(sidx*g_sample_width+(g_sample_width-1) downto sidx*g_sample_width);-- Real Word
            axis_to_prebuf.tdata(sidx*(2*g_sample_width)+((2*g_sample_width)-1) downto sidx*(2*g_sample_width))   <= temp_word;
          end loop;
      end case;
    end if;

    tlast_to_fifo                             <= '0';
    meta_fifo_rden                            <= '0';
    data_fifo_rden                            <= '0';
    case packet_sm is
      when idle =>
        
        if header_sample_cnt = 0 then
          -- we aren't in the middle of an output message we need to read the meta fifo enough to form and output message header
          if meta_fifo_empty='0' then -- meta fifo are ready
            meta_fifo_rden                    <= '1';
            --report "In Idle State, going to init header_sample_cnt=0x" & to_hstring(header_sample_cnt) severity note; 
            packet_sm                         <= init_message_header;
          end if;
        else
          --report "In Idle State header_sample_cnt=0x" & to_hstring(header_sample_cnt) severity note; 
          --temp_out_header                     := last_header;
          --temp_out_header(189 downto 160)     := std_logic_vector(message_length(29 downto 0));
          -- update the sample count to correspond with this message.
          temp_out_header(127 downto 64)      := std_logic_vector(unsigned(temp_out_header(127 downto 64)) + message_length);
          --temp_out_header(127 downto 64)      := temp_out_header(127 downto 64);
          packet_sm                           <= cont_message_headerA;
        end if;
      when init_message_header =>
        if meta_read_data_valid='1' then
          --last_header                         := meta_read_data;
          temp_out_header                     := meta_read_data;
          temp_out_header(189 downto 160)     := std_logic_vector(message_length(29 downto 0));
          header_sample_cnt                   := header_sample_cnt + unsigned(meta_read_data(189 downto 160));
          --report "In init_message_header State header_sample_cnt=0x" & to_hstring(header_sample_cnt) severity note; 
          packet_sm                           <= cont_message_headerA;
        end if;
      when cont_message_headerA =>
        -- we may need to read more headers to get sufficient header infomation
        if header_sample_cnt<message_length then
          if meta_fifo_empty='0' then
            -- we need another message header!
            meta_fifo_rden                    <= '1';
            packet_sm                         <= cont_message_headerB;
          end if;
        else
          -- we have enough headers prep header_sample_cnt for the next message.
          header_sample_cnt                   := header_sample_cnt-message_length;
          --report "In cont_message_headerA State header_sample_cnt=0x" & to_hstring(header_sample_cnt) severity note; 
          packet_sm                           <= idle_messageA;
          sample_counter                      <= to_unsigned(g_samples_wide,sample_counter'length);
          -- send the header!
          --for outidx in 0 to 1 loop
            axis_to_prebuf.tdata      <= (others => '0');
            axis_to_prebuf.tdata(191 downto 00) <= temp_out_header;
            axis_to_prebuf.tvalid     <= '1';
            axis_to_prebuf.tstart     <= '1';
          --end loop;
        end if;
      when cont_message_headerB =>
        if meta_read_data_valid='1' then
          --last_header                         := meta_read_data;  -- always capture message
          header_sample_cnt                   := header_sample_cnt + unsigned(meta_read_data(189 downto 160));
          --report "In cont_message_headerB State header_sample_cnt=0x" & to_hstring(header_sample_cnt) severity note; 
          -- capture flags from the next message, but mostly trust the initial value of temp_out_header
          temp_out_header(191)                := temp_out_header(191) and meta_read_data(191);
          temp_out_header(190)                := temp_out_header(190) and meta_read_data(190);
          temp_out_header(191)                := temp_out_header(191) and meta_read_data(191);
          temp_out_header(190)                := temp_out_header(190) and meta_read_data(190);
          packet_sm                           <= cont_message_headerA; -- go back to see if we need more headers
        end if;
      when idle_messageA =>
        packet_sm                             <= idle_messageB;
      when idle_messageB =>
        packet_sm                             <= choose_mode;
      when choose_mode =>
        -- decide if we should generate fast or slow.
        if data_fifo_almost_empty="00" and data_fifo_empty="00" and axis_to_prebuf_tready.tready='1' then
          packet_sm                           <= read_data_fast;
        elsif data_fifo_empty="00" and axis_to_prebuf_tready.tready='1'  then
          packet_sm                           <= read_data_slow;
        end if;
        -- wait here if no data or not ready!
      when read_data_fast =>
        if data_fifo_almost_empty/="00" or axis_to_prebuf_tready.tready='0' then
          -- we can't read fast right now!
          packet_sm                           <= read_data_slow;
        else
          if sample_counter>=message_length then
            packet_sm                         <= delay_to_idleA;
            tlast_to_fifo                     <= '1';
          end if;  
          sample_counter                      <= sample_counter + g_samples_wide;
          data_fifo_rden                      <= '1';
        end if;
      when read_data_slow =>
        if data_fifo_empty="00" and axis_to_prebuf_tready.tready='1' then
          packet_sm                             <= idle_messageA;
          if sample_counter>=message_length then
            packet_sm                           <= delay_to_idleA;
            tlast_to_fifo                       <= '1';
          end if;  
          sample_counter                        <= sample_counter + g_samples_wide;
          data_fifo_rden                        <= '1';
        end if; 
      when delay_to_idleA =>
        packet_sm                               <= delay_to_idleB;
      when delay_to_idleB =>
        packet_sm                               <= delay_to_idleC;
      when delay_to_idleC =>
        packet_sm                               <= idle;
          
    end case;

    if i_dsp_reset='1' then
      packet_sm                                 <= idle;
      data_fifo_rden                            <= '0';
      meta_fifo_rden                            <= '0';
      header_sample_cnt                         := to_unsigned(0,header_sample_cnt'length);
    end if;


  end if;
end process read_sm_proc;

pre_buffer : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => 64,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => 16,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => false,
    g_axi_mode_output         => True,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => 512,
    g_use_meta_fifo           => false,
    g_use_tid                 => false,
    g_use_tuser               => false,
    g_use_tdest               => false,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk               => i_dsp_clk,
    i_axis_wreset             => i_dsp_reset,
    i_w00_axis                => axis_to_prebuf,
    o_w00_axis                => axis_to_prebuf_tready, 
    o_meta_fifo_ovf           => error_dspclk(10), 
    o_data_fifo_ovf           => error_dspclk(11), 
    i_axis_cclk               => i_dsp_clk,
    i_axis_creset             => i_dsp_reset,
    o_c00_axis                => o_outputmessage_axis,
    i_c00_axis                => i_outputmessage_axis_tready,
    o_out_fifo_ovf            => error_dspclk(12), 
    o_data_fifo_uf            => error_dspclk(13), 
    o_meta_fifo_uf            => error_dspclk(14),
    i_read_packet             => '1'
  );






end architecture dbe_message_resize_1_0_arch;