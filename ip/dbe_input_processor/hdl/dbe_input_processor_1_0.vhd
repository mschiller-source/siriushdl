--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_input_processor_1_0
-- Created by: Matthew Schiller
-- Created on: Jan 19, 2024
-- Description: Wrapper to combine multiple JESD Input Processor and implement the channel mux
-- AXI-mm-Lite registers are also implemented in this block to monitor the JESD Input Processors
-- For the prototype this block will implement just two jesd_input_processors
-- But long term additional processors will be supported to scale up the full DBE implementation expected to be as many as (5).

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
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


entity dbe_input_processor_1_0 is
  generic (
      g_jesd_input_mux_cnt          : integer range 1 to 16 := 2;  -- number of electronically switched inputs/input processor, 
      g_input_processor_cnt         : integer range 2 to 10 := 2 ;  -- in the ngVLA application how many input processors, must be even.
      g_out_buff_size               : integer := 1024; -- should be >=2x the g_max_packet_size, but the units are g_output_Samples_wide, so this programs 16,384 samples of storage with default genertics.
      g_output_packet_size          : integer range 5 to 8:= 7;  -- Packet sizes are always a 2^g_output_packet_size multiple of input_samples_wide 5= 32, 6=64, etc and can't exceed 1/2 the size of the buffer.
      g_1pps_error_threshold        : integer := 4; -- if there is more than 4 cycles of error, assume the 1pps is broken and assert an error output;
      g_sample_cnt_width            : integer := 48;
      g_input_samples_wide          : integer := 40;
      g_sample_width                : integer := 12;
      g_output_samples_wide         : integer := 16

  );
  port(
      -- This block doesn't use the phy clock directly, but we do provide a phy reset signal output synced to the other
      i_phy_clk                     : in std_logic_vector(1 downto 0);
      i_jesd_status                 : in std_logic_vector(31 downto 0); -- bits 15 downto 8 and 31 downto 24 are on phyclk 1, bits 23 downto 16 and bit 7 downto 0 are on phy clk 0
      o_phy_reset                   : out std_logic_vector(1 downto 0);

      -- no defined clock
      i_pps_no_clock                : in std_logic;
      -- i_j204_rx_clk clock domain!
			i_j204_rx_clk                 : in  std_logic;             -- 200MHz "Frame" Clock (8GSPS) or 175MHz (7GSPS)
      --i_j204_rx_rst                 : in  std_logic;             -- 
      -- note this block will work best if the RxLink and RxFrame clk are the same we don't support seperate clocks for avst and cmd
      -- That should be possible if the JESD core is operating in the mode that has those the same frequency
			

      
      o_jesd_reset                  : out std_logic;
      o_jesd_pllreset               : out std_logic;
			i_j204c_rx_avst_data          : in  slv_array((g_jesd_input_mux_cnt*g_input_processor_cnt)-1 downto 0)((g_input_samples_wide*g_sample_width)-1 downto 0);                     
      -- ADC12SJ5200RF JMODE 30 uses a 240/256 format with "tail bits"
      -- Therefore this is a full 64/66 frame across eight lanes.
      -- 12.375Gbps data x 8 lanes = 99Gbit/sec *64/66 = 96gbit/sec
      -- Note it's assumed that this has the oldest sample in the lowest bits.  eg 11:0 = the oldest sample.
			i_j204c_rx_avst_valid         : in  std_logic_vector((g_jesd_input_mux_cnt*g_input_processor_cnt)-1 downto 0);                                          -- valid
			o_j204c_rx_avst_ready         : out std_logic_vector((g_jesd_input_mux_cnt*g_input_processor_cnt)-1 downto 0);             -- ready
      i_j204c_link_ready            : in  std_logic_vector((g_jesd_input_mux_cnt*g_input_processor_cnt)-1 downto 0);
			i_j204c_rx_cmd_data           : in  slv_array((g_jesd_input_mux_cnt*g_input_processor_cnt)-1 downto 0)(23 downto 0);                      -- CMD data comes in once every MultiBlock -- @suppress "Unused port: i_j204c_rx_cmd_data is not used in siriushdl.jesd_input_processor_1_0(jesd_input_processor_1_0_arch)"
			i_j204c_rx_cmd_valid          : in  std_logic_vector((g_jesd_input_mux_cnt*g_input_processor_cnt)-1 downto 0);                                          -- valid
			o_j204c_rx_cmd_ready          : out std_logic_vector((g_jesd_input_mux_cnt*g_input_processor_cnt)-1 downto 0);             -- ready
      o_validated_pps               : out std_logic_vector((g_input_processor_cnt)-1 downto 0);

      i_aximm_clk                   : in    std_logic;
      i_aximm_reset                 : in    std_logic; -- positive asserted reset!
      i_aximm_c_to_w                : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
      o_aximm_w_to_c                : out   t_axi_mm_lite32_w_to_c;
    

      i_dsp_clk                     : in std_logic; -- dspclock > 500MHz (8GSPS) or >437.5 (7GSPS)  nominally 625MHz
      i_dsp_clk_div3                : in std_logic;
      o_dsp_reset                   : out std_logic;
      o_dsp_axis                    : out t_array_axi_s_c_to_w((g_input_processor_cnt/2)-1 downto 0); 
      i_dsp_axis_tready             : in t_array_axi_s_w_to_c((g_input_processor_cnt/2)-1 downto 0)


  );
end entity dbe_input_processor_1_0;

architecture dbe_input_processor_1_0_arch of dbe_input_processor_1_0 is
constant c_jesd_out_dlen          : integer := g_output_samples_wide*(g_sample_width);
constant c_jesd_out_tstrb_len     : integer := integer(ceil(real(c_jesd_out_dlen)/8.0));


signal jesd_axis                    : t_array_axi_s_c_to_w(g_input_processor_cnt-1 downto 0)(tdata((c_jesd_out_dlen)-1 downto 0),tstrb(c_jesd_out_tstrb_len-1 downto 0),tkeep(c_jesd_out_tstrb_len-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal jesd_axis_tready             : t_array_axi_s_w_to_c(g_input_processor_cnt-1 downto 0);

signal jesd_aximm_c_to_w            : t_array_axi_mm_lite32_c_to_w(9 downto 0) := (others => c_t_axi_mm_lite32_c_to_w_init);
signal jesd_aximm_w_to_c            : t_array_axi_mm_lite32_w_to_c(9 downto 0) := (others => c_t_axi_mm_lite32_w_to_c_init);
signal jesd_mux_control_aximm       : slv_array(9 downto 0)(7 downto 0)        := (others => (others => '0'));
signal jesd_mux_control_wr_aximm    : std_logic_vector(9 downto 0);
signal jesd_mux_control_j204_clk    : slv_array(9 downto 0)(3 downto 0)        := (others => (others => '0'));

signal muxed_rx_avst_data           : slv_array(g_input_processor_cnt-1 downto 0)((g_input_samples_wide*g_sample_width)-1 downto 0);     
signal muxed_rx_avst_valid          : std_logic_vector((g_input_processor_cnt)-1 downto 0); 
signal muxed_cmd_data               : slv_array((g_input_processor_cnt)-1 downto 0)(23 downto 0);
signal muxed_cmd_valid              : std_logic_vector((g_input_processor_cnt)-1 downto 0);
signal muxed_link_valid             : std_logic_vector((g_input_processor_cnt)-1 downto 0);


signal new_message_length           : std_logic_vector(4 downto 0);
signal message_length               : slv_array(4 downto 0)(31 downto 0);
signal input_mapping                : slv_array(4 downto 0)(31 downto 0);
signal new_input_mapping            : std_logic_vector(4 downto 0); 
signal resize_errors                : slv_array(4 downto 0)(31 downto 0) := (others => (others => '0'));

signal j204_rx_rst                  : std_logic;
signal dsp_reset                    : std_logic;
signal dsp_reset_p3                 : std_logic;
signal dsp_reset_p2                 : std_logic;
signal dsp_reset_p1                 : std_logic;
signal reset_aximm_c_to_w           : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal reset_aximm_w_to_c           : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;
signal jesd_status_aximm            : std_logic_vector(31 downto 0);
signal jesd_statusA_cc_ready        : std_logic;
signal jesd_statusB_cc_ready        : std_logic;

signal phy_reset                    : std_logic_vector(1 downto 0);
signal start_channel_pair           : std_logic_vector(g_input_processor_cnt-1 downto 0);
signal start_channel_local          : std_logic_vector(g_input_processor_cnt-1 downto 0);
begin
  assert (g_input_processor_cnt mod 2)=0 report "jesd inputs must be even!" severity failure;
  o_j204c_rx_avst_ready <= (others => '1'); -- no ready support!
  o_j204c_rx_cmd_ready  <= (others => '1'); -- no ready support!



  o_dsp_reset <= dsp_reset;
  jesd_input_gen : for channelidx in 0 to g_input_processor_cnt-1 generate
  begin
    mux_control_cc_inst : entity siriushdl.cc_bus_ack_sync_1_0
      generic map(
        g_delay_valid_clkb_cycles => 2,
        g_extra_pipe_regs         => 0,
        g_data_width              => 4
      )
      port map(
        i_clkA            => i_aximm_clk,
        i_reset_clkA      => i_aximm_reset,
        i_data_clkA       => jesd_mux_control_aximm(channelidx)(3 downto 0), -- grab only 4 bits, not the full 8.
        i_data_valid_clkA => jesd_mux_control_wr_aximm(channelidx),
        o_data_ready_clkA => open,
        o_data_ack_clkA   => open,
        i_clkB            => i_j204_rx_clk,
        i_reset_clkB      => j204_rx_rst,
        o_data            => jesd_mux_control_j204_clk(channelidx),
        o_data_valid      => open
      );
    mux_data_proc : process (i_j204_rx_clk)
    variable temp_rx_avst_data : slv_array(g_jesd_input_mux_cnt-1 downto 0)((g_input_samples_wide*g_sample_width)-1 downto 0);
    variable temp_cmd_data     : slv_array((g_jesd_input_mux_cnt)-1 downto 0)(23 downto 0);
    variable temp_valid        : std_logic_vector(g_jesd_input_mux_cnt-1 downto 0);
    begin
      if rising_edge(i_j204_rx_clk) then
        --for channelidx in 0 to g_input_processor_cnt-1 loop
          temp_rx_avst_data               := i_j204c_rx_avst_data(channelidx*g_jesd_input_mux_cnt+(g_jesd_input_mux_cnt-1) downto channelidx*g_jesd_input_mux_cnt);
          muxed_rx_avst_data(channelidx)  <= temp_rx_avst_data(to_integer(unsigned(jesd_mux_control_j204_clk(channelidx))));
          temp_valid                      := i_j204c_rx_avst_valid(channelidx*g_jesd_input_mux_cnt+(g_jesd_input_mux_cnt-1) downto channelidx*g_jesd_input_mux_cnt);
          muxed_rx_avst_valid(channelidx) <= temp_valid(to_integer(unsigned(jesd_mux_control_j204_clk(channelidx))));
          temp_cmd_data                   := i_j204c_rx_cmd_data(channelidx*g_jesd_input_mux_cnt+(g_jesd_input_mux_cnt-1) downto channelidx*g_jesd_input_mux_cnt);
          muxed_cmd_data(channelidx)      <= temp_cmd_data(to_integer(unsigned(jesd_mux_control_j204_clk(channelidx))));
          temp_valid                      := i_j204c_rx_cmd_valid(channelidx*g_jesd_input_mux_cnt+(g_jesd_input_mux_cnt-1) downto channelidx*g_jesd_input_mux_cnt);
          muxed_cmd_valid(channelidx)     <= temp_valid(to_integer(unsigned(jesd_mux_control_j204_clk(channelidx))));
          temp_valid                      := i_j204c_link_ready(channelidx*g_jesd_input_mux_cnt+(g_jesd_input_mux_cnt-1) downto channelidx*g_jesd_input_mux_cnt);
          muxed_link_valid(channelidx)    <= temp_valid(to_integer(unsigned(jesd_mux_control_j204_clk(channelidx))));
        --end loop;
      end if;
    end process mux_data_proc;

    jesd_input_inst : entity work.jesd_input_processor_with_aximm_1_0
      generic map(
        g_out_buff_size        => g_out_buff_size,
        g_output_packet_size   => g_output_packet_size,
        g_sample_cnt_width     => g_sample_cnt_width,
        g_1pps_error_threshold => g_1pps_error_threshold,
        g_transceiver_id       => channelidx,
        g_input_samples_wide   => g_input_samples_wide,
        g_sample_width         => g_sample_width,
        g_output_samples_wide  => g_output_samples_wide
      )
      port map(
        i_aximm_clk           => i_aximm_clk,
        i_aximm_reset         => i_aximm_reset,
        i_aximm_c_to_w        => jesd_aximm_c_to_w(channelidx),
        o_aximm_w_to_c        => jesd_aximm_w_to_c(channelidx),
        o_startchannel_local  => start_channel_local(channelidx),
        i_startchannel_pair   => start_channel_pair(channelidx),
        i_j204_rx_rst         => j204_rx_rst,
        i_j204_rx_clk         => i_j204_rx_clk,
        i_j204c_rx_avst_data  => muxed_rx_avst_data(channelidx),
        i_j204c_rx_avst_valid => muxed_rx_avst_valid(channelidx),
        o_j204c_rx_avst_ready => open,
        i_j204c_link_ready    => muxed_link_valid(channelidx),
        i_j204c_rx_cmd_data   => muxed_cmd_data(channelidx),
        i_j204c_rx_cmd_valid  => muxed_cmd_valid(channelidx),
        o_j204c_rx_cmd_ready  => open,
        o_validated_pps       => o_validated_pps(channelidx),
        i_pps_no_clock        => i_pps_no_clock,
        i_output_clk          => i_dsp_clk,
        i_output_clk_div3     => i_dsp_clk_div3,
        i_out_reset           => dsp_reset,
        o_jesd_axis           => jesd_axis(channelidx),
        i_jesd_axis           => jesd_axis_tready(channelidx)
      );
    

  end generate jesd_input_gen;
dbe_message_resize_gen : for channelidx in 0 to (g_input_processor_cnt/2)-1 generate
start_channel_pair(channelidx*2) <= start_channel_local(channelidx*2) and start_channel_local(channelidx*2+1);
start_channel_pair(channelidx*2+1) <= start_channel_local(channelidx*2) and start_channel_local(channelidx*2+1);
  iq_resize_inst : entity work.dbe_message_resize_1_0
    generic map(
      g_samples_wide              => g_output_samples_wide,
      g_input_data_fifo_depth     => 1024,
      g_inputheader_length        => 2*g_input_samples_wide/g_output_samples_wide,
      g_sample_width              => g_sample_width
    )
    port map(
      i_aximm_clk                 => i_aximm_clk,
      i_aximm_reset               => i_aximm_reset,
      i_input_mapping             => input_mapping(channelidx)(1 downto 0),
      i_new_input_mapping         => new_input_mapping(channelidx),
      i_message_length            => unsigned(message_length(channelidx)),
      i_new_message_length        => new_message_length(channelidx),
      o_error                     => resize_errors(channelidx)(15 downto 0),
      i_dsp_clk_div3              => i_dsp_clk_div3,
      i_dsp_reset_div3            => dsp_reset,
      i_dsp_clk                   => i_dsp_clk,
      i_dsp_reset                 => dsp_reset,

      
      i_inputmessage_axis         => jesd_axis(2*channelidx+1 downto 2*channelidx),
      o_inputmessage_axis_tready  => jesd_axis_tready(2*channelidx+1 downto 2*channelidx),
      o_outputmessage_axis        => o_dsp_axis(channelidx),
      i_outputmessage_axis_tready => i_dsp_axis_tready(channelidx)
    );
  
end generate dbe_message_resize_gen;

reset_gen : entity siriushdl.aximm_reset_1_0
  generic map(
    g_pipereset         => (others => 0),
    g_num_reset_outputs => 6
  )
  port map(
    i_aximm_clk    => i_aximm_clk,
    i_aximm_reset  => i_aximm_reset,
    i_aximm_c_to_w => reset_aximm_c_to_w,
    o_aximm_w_to_c => reset_aximm_w_to_c,
    i_reset_clk(0) => i_j204_rx_clk,
    i_reset_clk(1) => i_dsp_clk,
    i_reset_clk(2) => i_aximm_clk,
    i_reset_clk(3) => i_j204_rx_clk,
    i_reset_clk(5 downto 4) => i_phy_clk,
    o_reset(0)     => j204_rx_rst,
    o_reset(1)     => dsp_reset_p3,
    o_reset(2)     => o_jesd_pllreset,
    o_reset(3)     => o_jesd_reset,
    o_reset(5 downto 4)     => phy_reset
  );
o_phy_reset <= phy_reset;
reg_reset_delay : process (i_dsp_clk)
begin
  if rising_edge(i_dsp_clk) then
    dsp_reset_p2 <= dsp_reset_p3;
    dsp_reset_p1 <= dsp_reset_p2;
    dsp_reset    <= dsp_reset_p1;
  end if;
end process reg_reset_delay;

jesd_status_ccA : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => 16
  )
  port map(
    i_clkA                    => i_phy_clk(0),
    i_reset_clkA              => phy_reset(0),
    i_data_clkA(07 downto 00) => std_logic_vector(i_jesd_status(07 downto 00)),
    i_data_clkA(15 downto 08) => std_logic_vector(i_jesd_status(23 downto 16)),
    i_data_valid_clkA         => jesd_statusA_cc_ready,
    o_data_ready_clkA         => jesd_statusA_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data(07 downto 00)      => jesd_status_aximm(07 downto 00),
    o_data(15 downto 08)      => jesd_status_aximm(23 downto 16),
    o_data_valid              => open
  );

jesd_status_ccB : entity work.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => 16
  )
  port map(
    i_clkA                    => i_phy_clk(1),
    i_reset_clkA              => phy_reset(1),
    i_data_clkA(07 downto 00) => std_logic_vector(i_jesd_status(15 downto 08)),
    i_data_clkA(15 downto 08) => std_logic_vector(i_jesd_status(31 downto 24)),
    i_data_valid_clkA         => jesd_statusB_cc_ready,
    o_data_ready_clkA         => jesd_statusB_cc_ready,
    o_data_ack_clkA           => open,
    i_clkB                    => i_aximm_clk,
    i_reset_clkB              => i_aximm_reset,
    o_data(07 downto 00)      => jesd_status_aximm(15 downto 08),
    o_data(15 downto 08)      => jesd_status_aximm(31 downto 24),
    o_data_valid              => open
  );


jesd_axi_mm_inst : entity work.dbe_input_processor_cheby_1_0
  port map(
    aclk                                                          => i_aximm_clk,
    areset_n                                                      => not(i_aximm_reset),
    awvalid                                                       => i_aximm_c_to_w.awvalid,
    awready                                                       => o_aximm_w_to_c.awready,
    awaddr                                                        => std_logic_vector(i_aximm_c_to_w.awaddr(10 downto 2)),
    awprot                                                        => i_aximm_c_to_w.awprot,
    wvalid                                                        => i_aximm_c_to_w.wvalid,
    wready                                                        => o_aximm_w_to_c.wready,
    wdata                                                         => i_aximm_c_to_w.wdata,
    wstrb                                                         => i_aximm_c_to_w.wstrb,
    bvalid                                                        => o_aximm_w_to_c.bvalid,
    bready                                                        => i_aximm_c_to_w.bready,
    bresp                                                         => o_aximm_w_to_c.bresp,
    arvalid                                                       => i_aximm_c_to_w.arvalid,
    arready                                                       => o_aximm_w_to_c.arready,
    araddr                                                        => std_logic_vector(i_aximm_c_to_w.araddr(10 downto 2)),
    arprot                                                        => i_aximm_c_to_w.arprot,
    rvalid                                                        => o_aximm_w_to_c.rvalid,
    rready                                                        => i_aximm_c_to_w.rready,
    rdata                                                         => o_aximm_w_to_c.rdata,
    rresp                                                         => o_aximm_w_to_c.rresp,
    DBEInputResetGen_awvalid_o                                    => reset_aximm_c_to_w.awvalid,
    DBEInputResetGen_awready_i                                    => reset_aximm_w_to_c.awready,
    unsigned(DBEInputResetGen_awaddr_o)                           => reset_aximm_c_to_w.awaddr(2 downto 2),
    DBEInputResetGen_awprot_o                                     => reset_aximm_c_to_w.awprot,
    DBEInputResetGen_wvalid_o                                     => reset_aximm_c_to_w.wvalid,
    DBEInputResetGen_wready_i                                     => reset_aximm_w_to_c.wready,
    DBEInputResetGen_wdata_o                                      => reset_aximm_c_to_w.wdata,
    DBEInputResetGen_wstrb_o                                      => reset_aximm_c_to_w.wstrb,
    DBEInputResetGen_bvalid_i                                     => reset_aximm_w_to_c.bvalid,
    DBEInputResetGen_bready_o                                     => reset_aximm_c_to_w.bready,
    DBEInputResetGen_bresp_i                                      => reset_aximm_w_to_c.bresp,
    DBEInputResetGen_arvalid_o                                    => reset_aximm_c_to_w.arvalid,
    DBEInputResetGen_arready_i                                    => reset_aximm_w_to_c.arready,
    unsigned(DBEInputResetGen_araddr_o)                           => reset_aximm_c_to_w.araddr(2 downto 2),
    DBEInputResetGen_arprot_o                                     => reset_aximm_c_to_w.arprot,
    DBEInputResetGen_rvalid_i                                     => reset_aximm_w_to_c.rvalid,
    DBEInputResetGen_rready_o                                     => reset_aximm_c_to_w.rready,
    DBEInputResetGen_rdata_i                                      => reset_aximm_w_to_c.rdata,
    DBEInputResetGen_rresp_i                                      => reset_aximm_w_to_c.rresp,
    JESDStatus_i                                                  => jesd_status_aximm,
    iq_message_resizer_0_MessageSize_o                            => message_length(0),
    iq_message_resizer_0_MessageSize_wr_o                         => new_message_length(0),
    iq_message_resizer_0_InputMapping_o                           => input_mapping(0),
    iq_message_resizer_0_InputMapping_wr_o                        => new_input_mapping(0),
    iq_message_resizer_0_ResizeErrors_i                           => resize_errors(0),
    iq_message_resizer_1_MessageSize_o                            => message_length(1),
    iq_message_resizer_1_MessageSize_wr_o                         => new_message_length(1),
    iq_message_resizer_1_InputMapping_o                           => input_mapping(1),
    iq_message_resizer_1_InputMapping_wr_o                        => new_input_mapping(1),
    iq_message_resizer_1_ResizeErrors_i                           => resize_errors(1),
    iq_message_resizer_2_MessageSize_o                            => message_length(2),
    iq_message_resizer_2_MessageSize_wr_o                         => new_message_length(2),
    iq_message_resizer_2_InputMapping_o                           => input_mapping(2),
    iq_message_resizer_2_InputMapping_wr_o                        => new_input_mapping(2),
    iq_message_resizer_2_ResizeErrors_i                           => resize_errors(2),
    iq_message_resizer_3_MessageSize_o                            => message_length(3),
    iq_message_resizer_3_MessageSize_wr_o                         => new_message_length(3),
    iq_message_resizer_3_InputMapping_o                           => input_mapping(3),
    iq_message_resizer_3_InputMapping_wr_o                        => new_input_mapping(3),
    iq_message_resizer_3_ResizeErrors_i                           => resize_errors(3),
    iq_message_resizer_4_MessageSize_o                            => message_length(4),
    iq_message_resizer_4_MessageSize_wr_o                         => new_message_length(4),
    iq_message_resizer_4_InputMapping_o                           => input_mapping(4),
    iq_message_resizer_4_InputMapping_wr_o                        => new_input_mapping(4),
    iq_message_resizer_4_ResizeErrors_i                           => resize_errors(4),
    jesd_input_channels_0_MuxControl_o                            => jesd_mux_control_aximm(0),
    jesd_input_channels_0_MuxControl_wr_o                         => jesd_mux_control_wr_aximm(0),

    jesd_input_channels_0_jesd_input_processor_awvalid_o          => jesd_aximm_c_to_w(0).awvalid,
    jesd_input_channels_0_jesd_input_processor_awready_i          => jesd_aximm_w_to_c(0).awready,
    unsigned(jesd_input_channels_0_jesd_input_processor_awaddr_o) => jesd_aximm_c_to_w(0).awaddr(5 downto 2),
    jesd_input_channels_0_jesd_input_processor_awprot_o           => jesd_aximm_c_to_w(0).awprot,
    jesd_input_channels_0_jesd_input_processor_wvalid_o           => jesd_aximm_c_to_w(0).wvalid,
    jesd_input_channels_0_jesd_input_processor_wready_i           => jesd_aximm_w_to_c(0).wready,
    jesd_input_channels_0_jesd_input_processor_wdata_o            => jesd_aximm_c_to_w(0).wdata,
    jesd_input_channels_0_jesd_input_processor_wstrb_o            => jesd_aximm_c_to_w(0).wstrb,
    jesd_input_channels_0_jesd_input_processor_bvalid_i           => jesd_aximm_w_to_c(0).bvalid,
    jesd_input_channels_0_jesd_input_processor_bready_o           => jesd_aximm_c_to_w(0).bready,
    jesd_input_channels_0_jesd_input_processor_bresp_i            => jesd_aximm_w_to_c(0).bresp,
    jesd_input_channels_0_jesd_input_processor_arvalid_o          => jesd_aximm_c_to_w(0).arvalid,
    jesd_input_channels_0_jesd_input_processor_arready_i          => jesd_aximm_w_to_c(0).arready,
    unsigned(jesd_input_channels_0_jesd_input_processor_araddr_o) => jesd_aximm_c_to_w(0).araddr(5 downto 2),
    jesd_input_channels_0_jesd_input_processor_arprot_o           => jesd_aximm_c_to_w(0).arprot,
    jesd_input_channels_0_jesd_input_processor_rvalid_i           => jesd_aximm_w_to_c(0).rvalid,
    jesd_input_channels_0_jesd_input_processor_rready_o           => jesd_aximm_c_to_w(0).rready,
    jesd_input_channels_0_jesd_input_processor_rdata_i            => jesd_aximm_w_to_c(0).rdata,
    jesd_input_channels_0_jesd_input_processor_rresp_i            => jesd_aximm_w_to_c(0).rresp,
    
    jesd_input_channels_1_MuxControl_o                            => jesd_mux_control_aximm(1),
    jesd_input_channels_1_MuxControl_wr_o                         => jesd_mux_control_wr_aximm(1),
    jesd_input_channels_1_jesd_input_processor_awvalid_o          => jesd_aximm_c_to_w(1).awvalid,
    jesd_input_channels_1_jesd_input_processor_awready_i          => jesd_aximm_w_to_c(1).awready,
    unsigned(jesd_input_channels_1_jesd_input_processor_awaddr_o) => jesd_aximm_c_to_w(1).awaddr(5 downto 2),
    jesd_input_channels_1_jesd_input_processor_awprot_o           => jesd_aximm_c_to_w(1).awprot,
    jesd_input_channels_1_jesd_input_processor_wvalid_o           => jesd_aximm_c_to_w(1).wvalid,
    jesd_input_channels_1_jesd_input_processor_wready_i           => jesd_aximm_w_to_c(1).wready,
    jesd_input_channels_1_jesd_input_processor_wdata_o            => jesd_aximm_c_to_w(1).wdata,
    jesd_input_channels_1_jesd_input_processor_wstrb_o            => jesd_aximm_c_to_w(1).wstrb,
    jesd_input_channels_1_jesd_input_processor_bvalid_i           => jesd_aximm_w_to_c(1).bvalid,
    jesd_input_channels_1_jesd_input_processor_bready_o           => jesd_aximm_c_to_w(1).bready,
    jesd_input_channels_1_jesd_input_processor_bresp_i            => jesd_aximm_w_to_c(1).bresp,
    jesd_input_channels_1_jesd_input_processor_arvalid_o          => jesd_aximm_c_to_w(1).arvalid,
    jesd_input_channels_1_jesd_input_processor_arready_i          => jesd_aximm_w_to_c(1).arready,
    unsigned(jesd_input_channels_1_jesd_input_processor_araddr_o) => jesd_aximm_c_to_w(1).araddr(5 downto 2),
    jesd_input_channels_1_jesd_input_processor_arprot_o           => jesd_aximm_c_to_w(1).arprot,
    jesd_input_channels_1_jesd_input_processor_rvalid_i           => jesd_aximm_w_to_c(1).rvalid,
    jesd_input_channels_1_jesd_input_processor_rready_o           => jesd_aximm_c_to_w(1).rready,
    jesd_input_channels_1_jesd_input_processor_rdata_i            => jesd_aximm_w_to_c(1).rdata,
    jesd_input_channels_1_jesd_input_processor_rresp_i            => jesd_aximm_w_to_c(1).rresp,

    jesd_input_channels_2_MuxControl_o                            => jesd_mux_control_aximm(2),
    jesd_input_channels_2_MuxControl_wr_o                         => jesd_mux_control_wr_aximm(2),
    jesd_input_channels_2_jesd_input_processor_awvalid_o          => jesd_aximm_c_to_w(2).awvalid,
    jesd_input_channels_2_jesd_input_processor_awready_i          => jesd_aximm_w_to_c(2).awready,
    unsigned(jesd_input_channels_2_jesd_input_processor_awaddr_o) => jesd_aximm_c_to_w(2).awaddr(5 downto 2),
    jesd_input_channels_2_jesd_input_processor_awprot_o           => jesd_aximm_c_to_w(2).awprot,
    jesd_input_channels_2_jesd_input_processor_wvalid_o           => jesd_aximm_c_to_w(2).wvalid,
    jesd_input_channels_2_jesd_input_processor_wready_i           => jesd_aximm_w_to_c(2).wready,
    jesd_input_channels_2_jesd_input_processor_wdata_o            => jesd_aximm_c_to_w(2).wdata,
    jesd_input_channels_2_jesd_input_processor_wstrb_o            => jesd_aximm_c_to_w(2).wstrb,
    jesd_input_channels_2_jesd_input_processor_bvalid_i           => jesd_aximm_w_to_c(2).bvalid,
    jesd_input_channels_2_jesd_input_processor_bready_o           => jesd_aximm_c_to_w(2).bready,
    jesd_input_channels_2_jesd_input_processor_bresp_i            => jesd_aximm_w_to_c(2).bresp,
    jesd_input_channels_2_jesd_input_processor_arvalid_o          => jesd_aximm_c_to_w(2).arvalid,
    jesd_input_channels_2_jesd_input_processor_arready_i          => jesd_aximm_w_to_c(2).arready,
    unsigned(jesd_input_channels_2_jesd_input_processor_araddr_o) => jesd_aximm_c_to_w(2).araddr(5 downto 2),
    jesd_input_channels_2_jesd_input_processor_arprot_o           => jesd_aximm_c_to_w(2).arprot,
    jesd_input_channels_2_jesd_input_processor_rvalid_i           => jesd_aximm_w_to_c(2).rvalid,
    jesd_input_channels_2_jesd_input_processor_rready_o           => jesd_aximm_c_to_w(2).rready,
    jesd_input_channels_2_jesd_input_processor_rdata_i            => jesd_aximm_w_to_c(2).rdata,
    jesd_input_channels_2_jesd_input_processor_rresp_i            => jesd_aximm_w_to_c(2).rresp,

    jesd_input_channels_3_MuxControl_o                            => jesd_mux_control_aximm(3),
    jesd_input_channels_3_MuxControl_wr_o                         => jesd_mux_control_wr_aximm(3),
    jesd_input_channels_3_jesd_input_processor_awvalid_o          => jesd_aximm_c_to_w(3).awvalid,
    jesd_input_channels_3_jesd_input_processor_awready_i          => jesd_aximm_w_to_c(3).awready,
    unsigned(jesd_input_channels_3_jesd_input_processor_awaddr_o) => jesd_aximm_c_to_w(3).awaddr(5 downto 2),
    jesd_input_channels_3_jesd_input_processor_awprot_o           => jesd_aximm_c_to_w(3).awprot,
    jesd_input_channels_3_jesd_input_processor_wvalid_o           => jesd_aximm_c_to_w(3).wvalid,
    jesd_input_channels_3_jesd_input_processor_wready_i           => jesd_aximm_w_to_c(3).wready,
    jesd_input_channels_3_jesd_input_processor_wdata_o            => jesd_aximm_c_to_w(3).wdata,
    jesd_input_channels_3_jesd_input_processor_wstrb_o            => jesd_aximm_c_to_w(3).wstrb,
    jesd_input_channels_3_jesd_input_processor_bvalid_i           => jesd_aximm_w_to_c(3).bvalid,
    jesd_input_channels_3_jesd_input_processor_bready_o           => jesd_aximm_c_to_w(3).bready,
    jesd_input_channels_3_jesd_input_processor_bresp_i            => jesd_aximm_w_to_c(3).bresp,
    jesd_input_channels_3_jesd_input_processor_arvalid_o          => jesd_aximm_c_to_w(3).arvalid,
    jesd_input_channels_3_jesd_input_processor_arready_i          => jesd_aximm_w_to_c(3).arready,
    unsigned(jesd_input_channels_3_jesd_input_processor_araddr_o) => jesd_aximm_c_to_w(3).araddr(5 downto 2),
    jesd_input_channels_3_jesd_input_processor_arprot_o           => jesd_aximm_c_to_w(3).arprot,
    jesd_input_channels_3_jesd_input_processor_rvalid_i           => jesd_aximm_w_to_c(3).rvalid,
    jesd_input_channels_3_jesd_input_processor_rready_o           => jesd_aximm_c_to_w(3).rready,
    jesd_input_channels_3_jesd_input_processor_rdata_i            => jesd_aximm_w_to_c(3).rdata,
    jesd_input_channels_3_jesd_input_processor_rresp_i            => jesd_aximm_w_to_c(3).rresp,

    jesd_input_channels_4_MuxControl_o                            => jesd_mux_control_aximm(4),
    jesd_input_channels_4_MuxControl_wr_o                         => jesd_mux_control_wr_aximm(4),
    jesd_input_channels_4_jesd_input_processor_awvalid_o          => jesd_aximm_c_to_w(4).awvalid,
    jesd_input_channels_4_jesd_input_processor_awready_i          => jesd_aximm_w_to_c(4).awready,
    unsigned(jesd_input_channels_4_jesd_input_processor_awaddr_o) => jesd_aximm_c_to_w(4).awaddr(5 downto 2),
    jesd_input_channels_4_jesd_input_processor_awprot_o           => jesd_aximm_c_to_w(4).awprot,
    jesd_input_channels_4_jesd_input_processor_wvalid_o           => jesd_aximm_c_to_w(4).wvalid,
    jesd_input_channels_4_jesd_input_processor_wready_i           => jesd_aximm_w_to_c(4).wready,
    jesd_input_channels_4_jesd_input_processor_wdata_o            => jesd_aximm_c_to_w(4).wdata,
    jesd_input_channels_4_jesd_input_processor_wstrb_o            => jesd_aximm_c_to_w(4).wstrb,
    jesd_input_channels_4_jesd_input_processor_bvalid_i           => jesd_aximm_w_to_c(4).bvalid,
    jesd_input_channels_4_jesd_input_processor_bready_o           => jesd_aximm_c_to_w(4).bready,
    jesd_input_channels_4_jesd_input_processor_bresp_i            => jesd_aximm_w_to_c(4).bresp,
    jesd_input_channels_4_jesd_input_processor_arvalid_o          => jesd_aximm_c_to_w(4).arvalid,
    jesd_input_channels_4_jesd_input_processor_arready_i          => jesd_aximm_w_to_c(4).arready,
    unsigned(jesd_input_channels_4_jesd_input_processor_araddr_o) => jesd_aximm_c_to_w(4).araddr(5 downto 2),
    jesd_input_channels_4_jesd_input_processor_arprot_o           => jesd_aximm_c_to_w(4).arprot,
    jesd_input_channels_4_jesd_input_processor_rvalid_i           => jesd_aximm_w_to_c(4).rvalid,
    jesd_input_channels_4_jesd_input_processor_rready_o           => jesd_aximm_c_to_w(4).rready,
    jesd_input_channels_4_jesd_input_processor_rdata_i            => jesd_aximm_w_to_c(4).rdata,
    jesd_input_channels_4_jesd_input_processor_rresp_i            => jesd_aximm_w_to_c(4).rresp,

    jesd_input_channels_5_MuxControl_o                            => jesd_mux_control_aximm(5),
    jesd_input_channels_5_MuxControl_wr_o                         => jesd_mux_control_wr_aximm(5),
    jesd_input_channels_5_jesd_input_processor_awvalid_o          => jesd_aximm_c_to_w(5).awvalid,
    jesd_input_channels_5_jesd_input_processor_awready_i          => jesd_aximm_w_to_c(5).awready,
    unsigned(jesd_input_channels_5_jesd_input_processor_awaddr_o) => jesd_aximm_c_to_w(5).awaddr(5 downto 2),
    jesd_input_channels_5_jesd_input_processor_awprot_o           => jesd_aximm_c_to_w(5).awprot,
    jesd_input_channels_5_jesd_input_processor_wvalid_o           => jesd_aximm_c_to_w(5).wvalid,
    jesd_input_channels_5_jesd_input_processor_wready_i           => jesd_aximm_w_to_c(5).wready,
    jesd_input_channels_5_jesd_input_processor_wdata_o            => jesd_aximm_c_to_w(5).wdata,
    jesd_input_channels_5_jesd_input_processor_wstrb_o            => jesd_aximm_c_to_w(5).wstrb,
    jesd_input_channels_5_jesd_input_processor_bvalid_i           => jesd_aximm_w_to_c(5).bvalid,
    jesd_input_channels_5_jesd_input_processor_bready_o           => jesd_aximm_c_to_w(5).bready,
    jesd_input_channels_5_jesd_input_processor_bresp_i            => jesd_aximm_w_to_c(5).bresp,
    jesd_input_channels_5_jesd_input_processor_arvalid_o          => jesd_aximm_c_to_w(5).arvalid,
    jesd_input_channels_5_jesd_input_processor_arready_i          => jesd_aximm_w_to_c(5).arready,
    unsigned(jesd_input_channels_5_jesd_input_processor_araddr_o) => jesd_aximm_c_to_w(5).araddr(5 downto 2),
    jesd_input_channels_5_jesd_input_processor_arprot_o           => jesd_aximm_c_to_w(5).arprot,
    jesd_input_channels_5_jesd_input_processor_rvalid_i           => jesd_aximm_w_to_c(5).rvalid,
    jesd_input_channels_5_jesd_input_processor_rready_o           => jesd_aximm_c_to_w(5).rready,
    jesd_input_channels_5_jesd_input_processor_rdata_i            => jesd_aximm_w_to_c(5).rdata,
    jesd_input_channels_5_jesd_input_processor_rresp_i            => jesd_aximm_w_to_c(5).rresp,

    jesd_input_channels_6_MuxControl_o                            => jesd_mux_control_aximm(6),
    jesd_input_channels_6_MuxControl_wr_o                         => jesd_mux_control_wr_aximm(6),
    jesd_input_channels_6_jesd_input_processor_awvalid_o          => jesd_aximm_c_to_w(6).awvalid,
    jesd_input_channels_6_jesd_input_processor_awready_i          => jesd_aximm_w_to_c(6).awready,
    unsigned(jesd_input_channels_6_jesd_input_processor_awaddr_o) => jesd_aximm_c_to_w(6).awaddr(5 downto 2),
    jesd_input_channels_6_jesd_input_processor_awprot_o           => jesd_aximm_c_to_w(6).awprot,
    jesd_input_channels_6_jesd_input_processor_wvalid_o           => jesd_aximm_c_to_w(6).wvalid,
    jesd_input_channels_6_jesd_input_processor_wready_i           => jesd_aximm_w_to_c(6).wready,
    jesd_input_channels_6_jesd_input_processor_wdata_o            => jesd_aximm_c_to_w(6).wdata,
    jesd_input_channels_6_jesd_input_processor_wstrb_o            => jesd_aximm_c_to_w(6).wstrb,
    jesd_input_channels_6_jesd_input_processor_bvalid_i           => jesd_aximm_w_to_c(6).bvalid,
    jesd_input_channels_6_jesd_input_processor_bready_o           => jesd_aximm_c_to_w(6).bready,
    jesd_input_channels_6_jesd_input_processor_bresp_i            => jesd_aximm_w_to_c(6).bresp,
    jesd_input_channels_6_jesd_input_processor_arvalid_o          => jesd_aximm_c_to_w(6).arvalid,
    jesd_input_channels_6_jesd_input_processor_arready_i          => jesd_aximm_w_to_c(6).arready,
    unsigned(jesd_input_channels_6_jesd_input_processor_araddr_o) => jesd_aximm_c_to_w(6).araddr(5 downto 2),
    jesd_input_channels_6_jesd_input_processor_arprot_o           => jesd_aximm_c_to_w(6).arprot,
    jesd_input_channels_6_jesd_input_processor_rvalid_i           => jesd_aximm_w_to_c(6).rvalid,
    jesd_input_channels_6_jesd_input_processor_rready_o           => jesd_aximm_c_to_w(6).rready,
    jesd_input_channels_6_jesd_input_processor_rdata_i            => jesd_aximm_w_to_c(6).rdata,
    jesd_input_channels_6_jesd_input_processor_rresp_i            => jesd_aximm_w_to_c(6).rresp,

    jesd_input_channels_7_MuxControl_o                            => jesd_mux_control_aximm(7),
    jesd_input_channels_7_MuxControl_wr_o                         => jesd_mux_control_wr_aximm(7),
    jesd_input_channels_7_jesd_input_processor_awvalid_o          => jesd_aximm_c_to_w(7).awvalid,
    jesd_input_channels_7_jesd_input_processor_awready_i          => jesd_aximm_w_to_c(7).awready,
    unsigned(jesd_input_channels_7_jesd_input_processor_awaddr_o) => jesd_aximm_c_to_w(7).awaddr(5 downto 2),
    jesd_input_channels_7_jesd_input_processor_awprot_o           => jesd_aximm_c_to_w(7).awprot,
    jesd_input_channels_7_jesd_input_processor_wvalid_o           => jesd_aximm_c_to_w(7).wvalid,
    jesd_input_channels_7_jesd_input_processor_wready_i           => jesd_aximm_w_to_c(7).wready,
    jesd_input_channels_7_jesd_input_processor_wdata_o            => jesd_aximm_c_to_w(7).wdata,
    jesd_input_channels_7_jesd_input_processor_wstrb_o            => jesd_aximm_c_to_w(7).wstrb,
    jesd_input_channels_7_jesd_input_processor_bvalid_i           => jesd_aximm_w_to_c(7).bvalid,
    jesd_input_channels_7_jesd_input_processor_bready_o           => jesd_aximm_c_to_w(7).bready,
    jesd_input_channels_7_jesd_input_processor_bresp_i            => jesd_aximm_w_to_c(7).bresp,
    jesd_input_channels_7_jesd_input_processor_arvalid_o          => jesd_aximm_c_to_w(7).arvalid,
    jesd_input_channels_7_jesd_input_processor_arready_i          => jesd_aximm_w_to_c(7).arready,
    unsigned(jesd_input_channels_7_jesd_input_processor_araddr_o) => jesd_aximm_c_to_w(7).araddr(5 downto 2),
    jesd_input_channels_7_jesd_input_processor_arprot_o           => jesd_aximm_c_to_w(7).arprot,
    jesd_input_channels_7_jesd_input_processor_rvalid_i           => jesd_aximm_w_to_c(7).rvalid,
    jesd_input_channels_7_jesd_input_processor_rready_o           => jesd_aximm_c_to_w(7).rready,
    jesd_input_channels_7_jesd_input_processor_rdata_i            => jesd_aximm_w_to_c(7).rdata,
    jesd_input_channels_7_jesd_input_processor_rresp_i            => jesd_aximm_w_to_c(7).rresp,

    jesd_input_channels_8_MuxControl_o                            => jesd_mux_control_aximm(8),
    jesd_input_channels_8_MuxControl_wr_o                         => jesd_mux_control_wr_aximm(8),
    jesd_input_channels_8_jesd_input_processor_awvalid_o          => jesd_aximm_c_to_w(7).awvalid,
    jesd_input_channels_8_jesd_input_processor_awready_i          => jesd_aximm_w_to_c(7).awready,
    unsigned(jesd_input_channels_8_jesd_input_processor_awaddr_o) => jesd_aximm_c_to_w(7).awaddr(5 downto 2),
    jesd_input_channels_8_jesd_input_processor_awprot_o           => jesd_aximm_c_to_w(7).awprot,
    jesd_input_channels_8_jesd_input_processor_wvalid_o           => jesd_aximm_c_to_w(7).wvalid,
    jesd_input_channels_8_jesd_input_processor_wready_i           => jesd_aximm_w_to_c(7).wready,
    jesd_input_channels_8_jesd_input_processor_wdata_o            => jesd_aximm_c_to_w(7).wdata,
    jesd_input_channels_8_jesd_input_processor_wstrb_o            => jesd_aximm_c_to_w(7).wstrb,
    jesd_input_channels_8_jesd_input_processor_bvalid_i           => jesd_aximm_w_to_c(7).bvalid,
    jesd_input_channels_8_jesd_input_processor_bready_o           => jesd_aximm_c_to_w(7).bready,
    jesd_input_channels_8_jesd_input_processor_bresp_i            => jesd_aximm_w_to_c(7).bresp,
    jesd_input_channels_8_jesd_input_processor_arvalid_o          => jesd_aximm_c_to_w(7).arvalid,
    jesd_input_channels_8_jesd_input_processor_arready_i          => jesd_aximm_w_to_c(7).arready,
    unsigned(jesd_input_channels_8_jesd_input_processor_araddr_o) => jesd_aximm_c_to_w(7).araddr(5 downto 2),
    jesd_input_channels_8_jesd_input_processor_arprot_o           => jesd_aximm_c_to_w(7).arprot,
    jesd_input_channels_8_jesd_input_processor_rvalid_i           => jesd_aximm_w_to_c(7).rvalid,
    jesd_input_channels_8_jesd_input_processor_rready_o           => jesd_aximm_c_to_w(7).rready,
    jesd_input_channels_8_jesd_input_processor_rdata_i            => jesd_aximm_w_to_c(7).rdata,
    jesd_input_channels_8_jesd_input_processor_rresp_i            => jesd_aximm_w_to_c(7).rresp,

    jesd_input_channels_9_MuxControl_o                            => jesd_mux_control_aximm(9),
    jesd_input_channels_9_MuxControl_wr_o                         => jesd_mux_control_wr_aximm(9),
    jesd_input_channels_9_jesd_input_processor_awvalid_o          => jesd_aximm_c_to_w(9).awvalid,
    jesd_input_channels_9_jesd_input_processor_awready_i          => jesd_aximm_w_to_c(9).awready,
    unsigned(jesd_input_channels_9_jesd_input_processor_awaddr_o) => jesd_aximm_c_to_w(9).awaddr(5 downto 2),
    jesd_input_channels_9_jesd_input_processor_awprot_o           => jesd_aximm_c_to_w(9).awprot,
    jesd_input_channels_9_jesd_input_processor_wvalid_o           => jesd_aximm_c_to_w(9).wvalid,
    jesd_input_channels_9_jesd_input_processor_wready_i           => jesd_aximm_w_to_c(9).wready,
    jesd_input_channels_9_jesd_input_processor_wdata_o            => jesd_aximm_c_to_w(9).wdata,
    jesd_input_channels_9_jesd_input_processor_wstrb_o            => jesd_aximm_c_to_w(9).wstrb,
    jesd_input_channels_9_jesd_input_processor_bvalid_i           => jesd_aximm_w_to_c(9).bvalid,
    jesd_input_channels_9_jesd_input_processor_bready_o           => jesd_aximm_c_to_w(9).bready,
    jesd_input_channels_9_jesd_input_processor_bresp_i            => jesd_aximm_w_to_c(9).bresp,
    jesd_input_channels_9_jesd_input_processor_arvalid_o          => jesd_aximm_c_to_w(9).arvalid,
    jesd_input_channels_9_jesd_input_processor_arready_i          => jesd_aximm_w_to_c(9).arready,
    unsigned(jesd_input_channels_9_jesd_input_processor_araddr_o) => jesd_aximm_c_to_w(9).araddr(5 downto 2),
    jesd_input_channels_9_jesd_input_processor_arprot_o           => jesd_aximm_c_to_w(9).arprot,
    jesd_input_channels_9_jesd_input_processor_rvalid_i           => jesd_aximm_w_to_c(9).rvalid,
    jesd_input_channels_9_jesd_input_processor_rready_o           => jesd_aximm_c_to_w(9).rready,
    jesd_input_channels_9_jesd_input_processor_rdata_i            => jesd_aximm_w_to_c(9).rdata,
    jesd_input_channels_9_jesd_input_processor_rresp_i            => jesd_aximm_w_to_c(9).rresp

  );
end architecture dbe_input_processor_1_0_arch;
