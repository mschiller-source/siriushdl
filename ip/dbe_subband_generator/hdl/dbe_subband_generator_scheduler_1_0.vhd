--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_scheduler_1_0.vhd
-- Created by: Matthew Schiller
-- Created on: Jan 6, 2025
-- Description: Accepts FFT data from FFT, and create messages for IFFT processors,
-- This block manages software buffers that allow the subband configuration to be updated and modified
-- It then schedules Subbands to be processed by IFFT blocks (downstream)


--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC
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

entity dbe_subband_generator_scheduler_1_0 is
  generic(
    g_samples_wide                    : integer range 8 to 32 := 16;
    g_bits_per_sample                 : integer range 8 to 24 := 18;
    g_num_ifft_blocks                 : integer range 1 to 4  := 4

  );
  port(
    i_aximm_clock                     : in std_logic;
    i_aximm_reset                     : in std_logic;

    -- Scheduler Timestamp/Bank inputs come from registers to control which bank we are using the ram
    i_schedule_timestamp_axireg       : in  std_logic_vector(59 downto 0);
    i_schedule_bankid_axireg          : in  std_logic_vector(1 downto 0);
    i_new_bank_timestamp_axireg       : in  std_logic;

    -- errors to higher level
    o_error                           : out std_logic_vector((4*g_num_ifft_blocks) downto 0);

    -- Scale Schedule Config RAM Interface from AXI (converted to Avalon for interface simplicity by the cheby block at the higher level)
    i_subbandconfig_ram_address       : in  std_logic_vector(11 downto 2);  
    o_subbandconfig_ram_readdata      : out std_logic_vector(31 downto 0);
    i_subbandconfig_ram_writedata     : in  std_logic_vector(31 downto 0);
    i_subbandconfig_ram_byteenable    : in  std_logic_vector(3 downto 0);  -- @suppress "Unused port: i_subbandconfig_ram_byteenable is not used in siriushdl.dbe_subband_generator_scheduler_1_0(dbe_subband_generator_scheduler_1_0_arch)"
    i_subbandconfig_ram_read          : in  std_logic;
    i_subbandconfig_ram_write         : in  std_logic;
    o_subbandconfig_ram_readdatavalid : out std_logic;
    o_subbandconfig_ram_waitrequest   : out std_logic;



    i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 650MHz
    i_dsp_reset                   : in std_logic;

    -- inputs are assumed to have tstart! and are on dspclk
    -- Data arrives "wide" and is assumed to packed in this order:
    --    575  540 539  501       71   36   35   00
    -- W0 S15--S15 S14--S14  ... S01--S01  S00--S00
    -- W1 S31--S31 S30--S30  ... S17--S17  S16--S16
    --
    -- Depending on the programmed start cell, this block may need to shift things for output data
    -- Eg if the starting cell is S01 for an IFFT outputs will need to be repacked:
    --    575  540 539  501       71   36   35   00
    -- W0 S16--S16 S15--S15  ... S02--S02  S01--S01
    -- W1 S32--S32 S31--S31  ... S18--S18  S17--S17


    i_inputmessage_axis           : in t_axi_s_c_to_w; 
    o_inputmessage_axis_tready    : out t_axi_s_w_to_c;
    i_live_overflow_flag          : in std_logic;
    i_live_sample_lost            : in std_logic;
    -- Outputs to IFFT Blocks
    o_outmessage_axis             : out t_array_axi_s_c_to_w(g_num_ifft_blocks-1 downto 0); 
    i_outmessage_axis_tready      : in t_array_axi_s_w_to_c(g_num_ifft_blocks-1 downto 0)

  );
end entity dbe_subband_generator_scheduler_1_0;

architecture dbe_subband_generator_scheduler_1_0_arch of dbe_subband_generator_scheduler_1_0 is


constant c_scheduler_ram_32bit_words  : integer := 1024;

signal scheduler_ram                  : slv_array(c_scheduler_ram_32bit_words-1 downto 0)(31 downto 0);
signal avalon_address_unsigned        : unsigned(9 downto 0);
signal avalon_address_int             : integer range 0 to 1023;
signal avalon_writedata               : std_logic_vector(31 downto 0);
signal avalon_write_enable            : std_logic;
signal avalon_readdata                : std_logic_vector(31 downto 0);
signal avalon_read_req                : std_logic;
signal avalon_readdata_valid          : std_logic;


-- Scheduler ram read signals on the DSP Clock Domain
signal scheduler_address_int          : integer range 0 to 1023;
signal scheduler_address_int_d1       : integer range 0 to 7;
signal scheduler_address              : unsigned(9 downto 0);
signal scheduler_read_req             : std_logic;
signal scheduler_read_req_d1          : std_logic;
signal scheduler_read_data            : std_logic_vector(31 downto 0);
signal scheduler_read_data_slv        : std_logic_vector(255 downto 0);
signal scheduler_read_data_valid      : std_logic;
signal scheduler_read_data_slv_valid  : std_logic;



signal tstamp_fifo_wr_data            : std_logic_vector(i_schedule_timestamp_axireg'length+i_schedule_bankid_axireg'length-1 downto 0);
signal tstamp_fifo_rd_data            : std_logic_vector(i_schedule_timestamp_axireg'length+i_schedule_bankid_axireg'length-1 downto 0);
signal ack_timestamp                  : std_logic;
signal tstamp_fifo_empty              : std_logic;
signal tstamp_fifo_rd_data_bankID     : unsigned(3 downto 0);
signal tstamp_fifo_rd_data_Tstamp     : unsigned(63 downto 0);


signal validated_tvalid               : std_logic;
signal tready_out_int                 : std_logic;
signal fifo_ready                     : std_logic_vector(g_num_ifft_blocks-1 downto 0);

constant c_samples_wide_log2          : integer := f_log2_ceil(g_samples_wide);
constant c_message_data_width         : integer := 2*g_samples_wide*g_bits_per_sample;
constant c_message_tstrb_length       : integer := integer(ceil(real(c_message_data_width)/8.0));

signal message_in                     : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal cur_msg_hdr                    : t_dbe_subg_hdr;
signal cur_msg_hdr_valid              : std_logic;
signal cur_sample_count               : unsigned(63 downto 0);
signal sample_in_fft                  : unsigned(15 downto 0);
signal time_stamp_reached : std_logic;
signal time_stamp_reached_d1 : std_logic;
signal message_in_d1                  : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal sample_in_fft_d1               : unsigned(15 downto 0);
signal old_time_stamp_valid           : std_logic;
signal cur_bank                       : unsigned(3 downto 0);
signal timestamp_valid                : std_logic;

signal message_in_d2                  : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal sample_in_fft_d2               : unsigned(15 downto 0);
signal message_in_d3                  : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal message_in_d4                  : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal message_in_d5                  : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));

signal sample_in_fft_d3               : unsigned(15 downto 0);
signal sample_in_fft_d4               : unsigned(15 downto 0);
signal sample_in_fft_d5               : unsigned(15 downto 0);
--signal cur_bank_d3                    : unsigned(3 downto 0);

type t_timestamp_init_sm  is (idle,check_init_time_pre,check_init_time,process_packet);
signal timestamp_init_sm              : t_timestamp_init_sm;

signal config_req                     : std_logic_vector(g_num_ifft_blocks-1 downto 0);
signal config_ack                     : std_logic_vector(g_num_ifft_blocks-1 downto 0);
signal config_valid                   : std_logic_vector(g_num_ifft_blocks-1 downto 0);
signal config_address                 : unsigned_array(g_num_ifft_blocks-1 downto 0)(2 downto 0);

signal subband_parse_error            : std_logic_vector(g_num_ifft_blocks-1 downto 0);
signal ofifo_err                      : std_logic_vector(3*g_num_ifft_blocks-1 downto 0);
signal trailer_fft                    : std_logic_vector(1 downto 0); -- the fft trailer arrives seperately so we can get the best approximation of what the packet trailer would've had

begin


sub_parse_error_cc_gen : for idx in subband_parse_error'length-1 downto 0 generate
begin
  sbe_cc_pulse_sync_1_0_inst : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_dsp_clk,
      i_clkA_reset           => i_dsp_reset,
      i_input_pulse_clkA     => subband_parse_error(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clock,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => o_error(idx)
    );
end generate;
ofifo_error_cc_gen : for idx in ofifo_err'length-1 downto 0 generate
begin
  fiferr_cc_pulse_sync_1_0_inst : entity work.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_dsp_clk,
      i_clkA_reset           => i_dsp_reset,
      i_input_pulse_clkA     => ofifo_err(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clock,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => o_error(idx+g_num_ifft_blocks)
    );
end generate;

avalon_address_int              <= to_integer(avalon_address_unsigned);
o_subbandconfig_ram_waitrequest <= '0';
scheduler_ram_axi_clock : process (i_aximm_clock)
begin
  if rising_edge(i_aximm_clock) then
    avalon_address_unsigned                                         <= unsigned(i_subbandconfig_ram_address);
    avalon_read_req                                                 <= i_subbandconfig_ram_read;
    avalon_writedata                                                <= i_subbandconfig_ram_writedata;
    avalon_write_enable                                             <= i_subbandconfig_ram_write;
    if avalon_write_enable='1' then
      scheduler_ram(avalon_address_int)                             <= avalon_writedata;
    end if;
    avalon_readdata                                                 <= scheduler_ram(avalon_address_int);
    avalon_readdata_valid                                           <= avalon_read_req;
    o_subbandconfig_ram_readdata                                    <= avalon_readdata;
    o_subbandconfig_ram_readdatavalid                               <= avalon_readdata_valid;
  end if;
end process scheduler_ram_axi_clock;

-- on the DSP clock side we read 256Bit words!
scheduler_ram_dsp_clock : process (i_dsp_clk)
begin
  if rising_edge(i_dsp_clk) then
    scheduler_address_int                                 <= to_integer(scheduler_address);
    scheduler_read_req_d1                                 <= scheduler_read_req;

    scheduler_read_data                                   <= scheduler_ram(scheduler_address_int);
    scheduler_address_int_d1                              <= scheduler_address_int mod 8;
    scheduler_read_data_valid                             <= scheduler_read_req_d1; 

    scheduler_read_data_slv_valid                         <= '0';
    -- parallelise it based on the address
    if scheduler_read_data_valid='1' then
      scheduler_read_data_slv(scheduler_address_int_d1*32+31 downto scheduler_address_int_d1*32)  <= scheduler_read_data;
      if scheduler_address_int_d1=7 then
        scheduler_read_data_slv_valid                     <= '1';
      end if;
    end if;
  end if;
end process scheduler_ram_dsp_clock;




tstamp_fifo_wr_data           <= i_schedule_bankid_axireg & i_schedule_timestamp_axireg;
timestamp_fifo_inst : entity siriushdl.fifo_async_1_0
  generic map(
    g_data_width              => i_schedule_bankid_axireg'length + i_schedule_timestamp_axireg'length,
    g_pipe_width              => 1,
    g_size                    => 32,
    g_show_ahead              => true,
    g_almost_empty_threshold  => 8,
    g_almost_full_threshold   => 8
  )
  port map(
    i_wrclk                   => i_aximm_clock,
    i_wrreset                 => i_aximm_reset,
    i_wr_data                 => tstamp_fifo_wr_data,
    i_wren                    => i_new_bank_timestamp_axireg,
    o_full_wrclk              => open,
    o_almost_full_wrclk       => open,
    o_count_wrclk             => open,
    o_fifo_overflow_wrclk     => o_error(o_error'length-1),
    i_rdclk                   => i_dsp_clk,
    i_rdreset                 => i_dsp_reset,
    i_rden                    => ack_timestamp,
    i_rd_pipe                 => "0",
    o_rd_data                 => tstamp_fifo_rd_data,
    o_rddata_valid            => open,
    o_rd_pipe                 => open,
    o_empty_rdclk             => tstamp_fifo_empty,
    o_almost_empty_rdclk      => open,
    o_count_rdclk             => open,
    o_fifo_underflow          => open
  );
  tstamp_fifo_rd_data_bankID(3 downto 2)  <= "00";
  tstamp_fifo_rd_data_bankID(1 downto 0)  <= unsigned(tstamp_fifo_rd_data(tstamp_fifo_rd_data'length-1 downto i_schedule_timestamp_axireg'length));
  tstamp_fifo_rd_data_Tstamp  <= unsigned(tstamp_fifo_rd_data(i_schedule_timestamp_axireg'length-1 downto 0)) & to_unsigned(0,4);

  validated_tvalid                  <= i_inputmessage_axis.tvalid and tready_out_int;
  o_inputmessage_axis_tready.tready <= tready_out_int;

assert c_message_data_width>=c_dbe_subg_header_width report "The configured Input bus width, must be longer than the headers" severity failure;

timestampinit_proc : process (i_dsp_clk)
variable config_grant : unsigned(g_num_ifft_blocks-1 downto 0);
variable cur_msg_hdrv : t_dbe_subg_hdr;

begin
  if rising_edge(i_dsp_clk) then
    tready_out_int    <= and(fifo_ready);
    if i_live_sample_lost='1' then
      trailer_fft(1)  <= '1';
    end if;
    if i_live_overflow_flag='1' then
      trailer_fft(0)  <= '1';
    end if;
    message_in        <= i_inputmessage_axis;
    message_in.tvalid <= validated_tvalid; -- replace tvalid with validated tvalid because from here we aren't AXI complaint.
    if message_in.tvalid='1' and message_in.tstart='1' then
      cur_msg_hdrv      := slv_to_subg_hdr(message_in.tdata(c_dbe_subg_header_width-1 downto 0));
      cur_msg_hdr       <= cur_msg_hdrv;
      cur_msg_hdr_valid <= '1';
      cur_sample_count  <= cur_msg_hdrv.sample_number;
      sample_in_fft     <= to_unsigned(0,sample_in_fft'length);
      trailer_fft       <= i_live_sample_lost & i_live_overflow_flag; -- wipre history every fft start.
    end if;
    
    message_in_d1         <= message_in;
    sample_in_fft_d1      <= sample_in_fft;
    
    if message_in.tvalid='1' and message_in.tstart='0' then
      sample_in_fft     <= sample_in_fft + g_samples_wide;
    end if;

    message_in_d2         <= message_in_d1;
    sample_in_fft_d2      <= sample_in_fft_d1;

    message_in_d3         <= message_in_d2;
    --message_in_d3.tvalid  <= message_in_d2.tvalid and timestamp_valid;
    sample_in_fft_d3      <= sample_in_fft_d2;
    --cur_bank_d3           <= cur_bank;
    message_in_d4         <= message_in_d3;
    sample_in_fft_d4      <= sample_in_fft_d3;
    message_in_d5         <= message_in_d4;
    sample_in_fft_d5      <= sample_in_fft_d4;
    message_in_d5.tvalid  <= message_in_d4.tvalid and timestamp_valid;

    if cur_sample_count>=tstamp_fifo_rd_data_Tstamp then
      time_stamp_reached <= '1';
    else
      time_stamp_reached <= '0';
    end if;
    time_stamp_reached_d1 <= time_stamp_reached;
    ack_timestamp         <= '0';
    case timestamp_init_sm is
      when idle =>
        tready_out_int  <= '1';
        -- In the idle state we don't know what the current time is, and there fore also don't know what the current bankid is
        -- There fore we don't process incoming FFT data and drop it on the floor until we are correctly configured
        if  cur_msg_hdr_valid='1' then
          --We know what time it is!
          timestamp_init_sm   <= check_init_time_pre;
        end if;
      when check_init_time_pre =>
        timestamp_init_sm     <= check_init_time;
      when check_init_time =>
        -- upon entering this state we may have not yet received at command from software
        -- if this is the case we drop data until we do.
        if old_time_stamp_valid='0' then -- no command yet from software
          if tstamp_fifo_empty='0' then
            -- the first command has arrived
            if time_stamp_reached_d1='1' then --- wait until the timestamp is valid.
              timestamp_valid         <= '1';  
              cur_bank                <= tstamp_fifo_rd_data_bankID; -- latch the bankid in.
              timestamp_init_sm       <= process_packet;
              ack_timestamp           <= '1';
              old_time_stamp_valid    <= '1'; -- set a flag that can proceed processing packets
            end if;
          end if;
        else
          --if old timestamp is valid we will continue processing data regardless of the timestamp reached.
          -- but if timestamp reached occurs we update the cur_bank
          -- This should result in a clean break on output packets using new bankid.
          timestamp_valid             <= '1';
          timestamp_init_sm           <= process_packet;
          if tstamp_fifo_empty='0' and time_stamp_reached_d1='1' then
            cur_bank                  <= tstamp_fifo_rd_data_bankID;
            ack_timestamp             <= '1';
          end if;
        end if;
      when process_packet =>
        if message_in.tvalid='1' and message_in.tlast='1' then
          -- at this point two things could be happening
          -- we could've not received another command at all
          -- or another command could be pending in the timestamp fifo
          -- either way, since the overlap buffer jumps back in time, the current timestamp is invalid so we're going to let it go.
          cur_msg_hdr_valid       <= '0';
          timestamp_init_sm       <= idle; -- and go back to idle.
        end if;
    end case;

    -- We need to arbitrate between sub-band header generators.
    -- What should happen is at the start of each FFT packet they quickly read the headers they need for the current packet
    -- because the subbands only partially overlap starts will occur seperated by 224 cells or at least 14 clocks.
    -- This should mean that we can make the arbitor pretty stupid, as long as we "start" each state machine based on the sample_in_fft counter
    scheduler_read_req            <= '0';
    config_ack                    <= (others => '0');
    config_valid                  <= (others => '0');
    for idx in 0 to g_num_ifft_blocks-1 loop
      if config_grant(idx)='1' then
        -- read all the words before dropping the grant
        if scheduler_address(2 downto 0)/="111" then
          scheduler_address       <= scheduler_address + 1;
          scheduler_read_req      <= '1';
        else
          -- last read is complete, return data and drop config_grant.
          if scheduler_read_data_slv_valid='1' then
            config_valid(idx)     <= '1';
            config_grant(idx)     := '0';
          end if;
        end if;
      end if;
      if config_req(idx)='1' then
        if config_grant=0 then
          config_grant(idx)       := '1';
          config_ack(idx)         <= '1';
          scheduler_address       <= cur_bank(1 downto 0) & to_unsigned(idx,2) & config_address(idx) & "000";
          scheduler_read_req      <= '1';
        end if;
      end if;

    end loop;

    if i_dsp_reset then
      timestamp_init_sm           <= idle;
      cur_msg_hdr_valid           <= '0';
      cur_sample_count            <= (others => '0');
      sample_in_fft               <= (others => '0');
      time_stamp_reached          <= '0';
      time_stamp_reached_d1       <= '0';
      old_time_stamp_valid        <= '0';
      timestamp_valid             <= '0';
      config_grant                := (others => '0');
    end if;
  end if;
end process timestampinit_proc;


-- The Subband IFFT Message generators are created here in a loop over each generator
-- Steps:
-- Statemachine triggers on sample_in_fft-10 (which should give plenty of time to read and form the header word)
-- Read the configuration information from subband config ram
-- Combine with the captured header, cur_msg_hdr,
-- Output the header word to the downstream IFFT
-- wait until exactly the correct sample_in_fft
-- Pass IFFTsize data downstream (As configured in the subband config)
-- Generate a last flag
-- Read the next config
-- repeat the process
-- Pass data to an AXI buffer to become a legal AXI interface again

ifft_message_gen : for ifft_idx in 0 to g_num_ifft_blocks-1 generate


signal cur_config       : t_dbe_subg_config;
signal next_config      : t_dbe_subg_config;

signal subband_start    : unsigned(15 downto 0);
--signal subband_start_m1 : unsigned(15 downto 0);
signal subband_end_p1   : unsigned(15 downto 0);
signal subband_end      : unsigned(15 downto 0);
signal subband_end_pck  : unsigned(15 downto 0);
signal ifft_size        : unsigned(15 downto 0);
signal wait_for_config  : std_logic_vector(2 downto 0);
signal data_to_buffer   : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal db_tready        : t_axi_s_w_to_c;
signal wait_for_config_next : std_logic;
signal next_config_valid: std_logic;
signal header_tempsig   : t_dbe_subg_hdr; -- @suppress "Signal header_tempsig is never read"
type t_packet_header_sm is (idle,wait_for_init_config,check_config,process_header,process_data,wait_for_next);
signal packet_header_sm : t_packet_header_sm;
signal send_trailer     : std_logic;
signal temp_out         : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal tready_temp_in   : t_axi_s_w_to_c;
begin
  fifo_ready(ifft_idx)  <= db_tready.tready;

  ifft_message_proc : process (i_dsp_clk)
  variable header_temp : t_dbe_subg_hdr;
  variable subband_startV     : unsigned(15 downto 0);
  variable subband_endV       : unsigned(15 downto 0);
  variable stored_tdata       : std_logic_vector((2*c_message_data_width)-1 downto 0);
  variable int_offset         : integer range 0 to g_samples_wide-1;
  begin
    if rising_edge(i_dsp_clk) then
      -- This logic to start the pipeline ASSUMES that no subbands exist at the zero cell.
      -- We must have enough time to read the initial configs, before any subbands start
      -- The way this logic if situated with priority logic IFFT0 should get it's config first, while the others trickle in from there.
      -- So software should always make IFFT zero have the lowest frequency subband
      -- After the initial config, reads should space out as we'll trigger a new read when the previous packet start has occured

      if config_ack(ifft_idx)='1' then
        config_req(ifft_idx)      <= '0';
      end if;
      wait_for_config             <= wait_for_config(wait_for_config'length-2 downto 0) & '0';

      -- calculate necessary values in a pipeline.
      ifft_size                   <= (others => '0');
      ifft_size(to_integer(cur_config.ifft_size)) <= '1';  -- convert to 2** by setting '1' to the appropriate bit.
      if ifft_size=1 then
        subband_startV            := resize(cur_config.subband_center_idx,subband_start'length);
        subband_endV              := resize(cur_config.subband_center_idx,subband_start'length);
      else
        -- since the center frequency is listed
        -- IFFTsize=2 and center_freq was 1024 this becomes:
        -- start = 1023
        -- end = 1024
        --
        -- If center freq was 1024, and IFFTsize=4, this would be
        -- start = 1022
        -- end   = 1025
        -- and finally IFFTsize=512 (typical) this would be
        -- start = 768
        -- end   = 1279
        subband_startV            := resize(cur_config.subband_center_idx,subband_start'length)-(ifft_size/2);
        subband_end_p1            <= resize(cur_config.subband_center_idx,subband_start'length)+((ifft_size/2));
        subband_endV              := subband_end_p1-1;
      end if;
      -- These are the true start/end freqs (inconclusive on both sides)
      subband_start               <= subband_startV;
      subband_end                 <= subband_endV;
      if subband_start(c_samples_wide_log2-1 downto 0)=0 then
        subband_end_pck           <= subband_end_p1;
      else
        subband_end_pck           <= subband_end; -- it spills into the next cell grab somemore => 
      end if;


      -- But here's the gotcha, we need to operate on packet boundaries
      -- so we generate a packet start that is the cycle before we truely start
      --subband_start_m1            <= subband_start-g_samples_wide;
      if message_in_d5.tvalid='1' then
        
        -- note if subband_start(3 downto 0)>"0000", then we pass through some of the current word instead of introducing a pipe delay here. to get access to the missing words not in the current word.
        stored_tdata              := message_in_d5.tdata & stored_tdata(stored_tdata'length-1 downto c_message_data_width);
        -- chose bits to pass based on the int_offset (lsbits of subband_start)
        data_to_buffer.tdata      <= stored_tdata((((int_offset+g_samples_wide)*(2*g_bits_per_sample))-1) downto int_offset*(2*g_bits_per_sample));     
      end if; 
      int_offset                := to_integer(subband_start(c_samples_wide_log2-1 downto 0));

      --form tdata
      
      if message_in_d5.tvalid='1' and message_in_d5.tstart='1' then
        data_to_buffer.tkeep        <= message_in_d5.tkeep;
        data_to_buffer.tdest        <= message_in_d5.tdest;
        data_to_buffer.tstrb        <= message_in_d5.tstrb;
        data_to_buffer.tid          <= message_in_d5.tid;
        data_to_buffer.tuser        <= message_in_d5.tuser;
      end if;
      data_to_buffer.tvalid       <= '0';
      data_to_buffer.tstart       <= '0';
      data_to_buffer.tlast        <= '0';
      if data_to_buffer.tstart='1' and data_to_buffer.tvalid='1' then
        -- we should read the next config
        if config_address(ifft_idx)/="111" then
          config_address(ifft_idx)  <= config_address(ifft_idx)+1;
          config_req(ifft_idx)      <= '1';
          wait_for_config_next      <= '1';
        end if;
      end if;
      if wait_for_config_next='1' then
        if config_valid(ifft_idx)='1' then
          wait_for_config_next      <= '0';
          next_config               <= slv_to_subg_cfg(scheduler_read_data_slv);
          next_config_valid         <= '1';
        end if;
      end if;
      
      case packet_header_sm is
        when idle =>
          -- We have no valid configs, wait for a config!
          if message_in_d4.tvalid='1' and message_in_d4.tstart='1' and timestamp_valid='1' then
            config_address(ifft_idx)  <= (others => '0');
            config_req(ifft_idx)      <= '1';
            packet_header_sm          <= wait_for_init_config;
            next_config_valid         <= '0';
          end if;
        when wait_for_init_config =>
          if config_valid(ifft_idx)='1' then
            -- at start up we don't use the next config and jump directly into the cur_config
            wait_for_config(0)        <= '1';
            cur_config                <= slv_to_subg_cfg(scheduler_read_data_slv);
            packet_header_sm          <= check_config;
          end if;
        when check_config =>
          if wait_for_config(wait_for_config'length-1)='1' then
            if cur_config.subband_enable='0' then
              -- this subband is disabled, we'll assume that all future subbands are also disabled and there fore go back to idle
              packet_header_sm        <= idle;
            else
              -- This is a valid subband! YAY  set to process header state
              packet_header_sm        <= process_header;
            end if;
          end if;
        when process_header =>
          if sample_in_fft_d5(sample_in_fft_d5'length-1 downto c_samples_wide_log2)>subband_start(subband_start'length-1 downto c_samples_wide_log2)  then
            --RED Alert Can't process subband did not get values intime.
            subband_parse_error(ifft_idx)  <= '1';
            packet_header_sm          <= idle; -- we just aren't going to process anything more...
          end if;
          -- form the message header as a combination of the FFT header, and the Config messages
          header_temp                     := cur_msg_hdr;
          header_temp.stream_number       := header_temp.stream_number(31 downto 12) & cur_config.stream_number;
          header_temp.FinalGain           := cur_config.FinalGain;
          header_temp.ethquantize         := cur_config.ethquantize;
          header_temp.ifft_scale_schedule := std_logic_vector(resize(unsigned(cur_config.ifft_scale_schedule),header_temp.ifft_scale_schedule'length));
          header_temp.nco_dither          := cur_config.nco_dither(header_temp.nco_dither'length-1 downto 0);
          header_temp.nco_freq            := cur_config.nco_freq;
          header_temp.nco_phase           := cur_config.nco_phase;
          header_temp.post_ifft_gain      := cur_config.post_ifft_gain;
          header_temp.samp_per_pckt       := resize(ifft_size,header_temp.samp_per_pckt'length);
          header_temp.subband_center_idx  := cur_config.subband_center_idx;
          header_temp.subband_overlap     := cur_config.subband_overlap;
          header_temp.postifft_dec        := cur_config.postifft_dec;
          header_temp.ifft_size           := cur_config.ifft_size;
          header_tempsig                                                      <= header_temp;
          data_to_buffer.tdata                                                <= (others => '0');
          data_to_buffer.tdata(c_dbe_subg_header_width-1 downto 0)            <= subg_hdr_to_slv(header_temp);
          data_to_buffer.tstart                                               <= '1';
          
          if sample_in_fft_d5(sample_in_fft_d5'length-1 downto c_samples_wide_log2)=subband_start(subband_start'length-1 downto c_samples_wide_log2) and message_in_d5.tvalid='1' then
            data_to_buffer.tvalid                                             <= '1';
            packet_header_sm                                                  <= process_data;
          end if;
        when process_data =>
          if message_in_d5.tvalid='1' and sample_in_fft_d5(sample_in_fft_d5'length-1 downto c_samples_wide_log2)=subband_end_pck(subband_end'length-1 downto c_samples_wide_log2) then
            --data_to_buffer.tlast                                              <= '1';
            send_trailer                                                      <= '1';
            if next_config_valid='1' then
              cur_config                                                      <= next_config;
              next_config_valid                                               <= '0';
              wait_for_config(0)                                              <= '1';
              packet_header_sm                                                <= check_config;
            else
              packet_header_sm                                                <= wait_for_next;
            end if;
          end if;
          data_to_buffer.tvalid                                               <= message_in_d5.tvalid;
        when wait_for_next =>
          if next_config_valid='1' then
            cur_config                                                      <= next_config;
            next_config_valid                                               <= '0';
            wait_for_config(0)                                              <= '1';
            packet_header_sm                                                <= check_config;
          end if;            
      end case;
      if send_trailer='1' then
        data_to_buffer.tdata                                                <= (others => '0');

        -- Note this block doesn't forward incoming message tailers, but uses the "live" output from the FFT block to approximate the FFT state
        data_to_buffer.tdata(c_dbe_subg_ftr_fft_sampleloss downto c_dbe_subg_ftr_fft_mathoverflow) <= trailer_fft;
        data_to_buffer.tlast                                                <= '1';
        data_to_buffer.tvalid                                               <= '1';
        send_trailer                                                        <= '0';
      end if;
      if i_dsp_reset='1' then
        packet_header_sm                                                    <= idle;
        next_config_valid                                                   <= '0';
        config_req(ifft_idx)                                                <= '0';
        subband_parse_error(ifft_idx)                                       <= '0';
        wait_for_config                                                     <= (others => '0');
        wait_for_config_next                                                <= '0';
      end if;

    end if;
  end process ifft_message_proc;
          
  axi_sb_out_to_ifft_buffer_inst : entity work.axis_buffer_1_0
    generic map(
      g_data_buffsize           => 32,
      g_meta_buffsize           => 8,
      g_data_almost_full_thresh => 16,
      g_meta_almost_full_thresh => 4,
      g_axi_mode_input          => false,
      g_axi_mode_output         => True,
      g_tstart_exists           => true,
      g_packet_mode             => false,
      g_max_packet_size         => 1024,
      g_use_meta_fifo           => false,
      g_use_tid                 => false,
      g_use_tuser               => false,
      g_use_tdest               => false,
      g_async_fifo              => false
    )
    port map(
      i_axis_wclk     => i_dsp_clk,
      i_axis_wreset   => i_dsp_reset,
      i_w00_axis      => data_to_buffer,
      o_w00_axis      => db_tready,
      o_meta_fifo_ovf => open,
      o_data_fifo_ovf => ofifo_err(3*ifft_idx),
      i_axis_cclk     => i_dsp_clk,
      i_axis_creset   => i_dsp_reset,
      o_c00_axis      => temp_out,
      i_c00_axis      => tready_temp_in,
      o_out_fifo_ovf  => ofifo_err(3*ifft_idx+1),
      o_data_fifo_uf  => ofifo_err(3*ifft_idx+2),
      o_meta_fifo_uf  => open,
      i_read_packet   => '1'
    );
    tready_temp_in <= i_outmessage_axis_tready(ifft_idx);
    o_outmessage_axis(ifft_idx) <= temp_out;
end generate;





end architecture dbe_subband_generator_scheduler_1_0_arch;

