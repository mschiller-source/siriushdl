--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_generator_scheduler_cocotb_1_0
-- Created by: Matthew Schiller
-- Created on: Jan 2, 2025
-- Description: Wraps the scheduler for processing with cocotb
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;


entity dbe_subband_generator_scheduler_cocotb_1_0 is
  port(
      aximm_reset          : in std_logic;
      aximm_awvalid        : in    std_logic;
      aximm_awready        : out   std_logic;
      aximm_awaddr         : in    std_logic_vector(12 downto 0);
      aximm_awprot         : in    std_logic_vector(2 downto 0);
      aximm_wvalid         : in    std_logic;
      aximm_wready         : out   std_logic;
      aximm_wdata          : in    std_logic_vector(31 downto 0);
      aximm_wstrb          : in    std_logic_vector(3 downto 0);
      aximm_bvalid         : out   std_logic;
      aximm_bready         : in    std_logic;
      aximm_bresp          : out   std_logic_vector(1 downto 0);
      aximm_arvalid        : in    std_logic;
      aximm_arready        : out   std_logic;
      aximm_araddr         : in    std_logic_vector(12 downto 0);
      aximm_arprot         : in    std_logic_vector(2 downto 0);
      aximm_rvalid         : out   std_logic;
      aximm_rready         : in    std_logic;
      aximm_rdata          : out   std_logic_vector(31 downto 0);
      aximm_rresp          : out   std_logic_vector(1 downto 0);

      --dspclk domain
      input_message_tvalid          : in std_logic;
      input_message_tdata           : in std_logic_vector(575 downto 0);
      input_message_tstrb           : in std_logic_vector(71 downto 0);
      input_message_tkeep           : in std_logic_vector(71 downto 0);
      --input_message_tstart          : in std_logic; generated internally
      input_message_tlast           : in std_logic;
      input_message_tid             : in std_logic_vector(0 downto 0);
      input_message_tdest           : in std_logic_vector(0 downto 0);
      input_message_tuser           : in std_logic_vector(0 downto 0);
      input_message_tready          : out std_logic;

      --dspclk domain
      output_messageA_tvalid         : out std_logic;
      output_messageA_tdata          : out std_logic_vector(575 downto 0);
      output_messageA_tstrb          : out std_logic_vector(71 downto 0);
      output_messageA_tkeep          : out std_logic_vector(71 downto 0);
      --output_message_tstart         : out std_logic;
      output_messageA_tlast          : out std_logic;
      output_messageA_tid            : out std_logic_vector(0 downto 0);
      output_messageA_tdest          : out std_logic_vector(0 downto 0);
      output_messageA_tuser          : out std_logic_vector(0 downto 0);
      output_messageA_tready         : in std_logic;

      output_messageB_tvalid         : out std_logic;
      output_messageB_tdata          : out std_logic_vector(575 downto 0);
      output_messageB_tstrb          : out std_logic_vector(71 downto 0);
      output_messageB_tkeep          : out std_logic_vector(71 downto 0);
      --output_message_tstart         : out std_logic;
      output_messageB_tlast          : out std_logic;
      output_messageB_tid            : out std_logic_vector(0 downto 0);
      output_messageB_tdest          : out std_logic_vector(0 downto 0);
      output_messageB_tuser          : out std_logic_vector(0 downto 0);
      output_messageB_tready         : in std_logic;

      output_messageC_tvalid         : out std_logic;
      output_messageC_tdata          : out std_logic_vector(575 downto 0);
      output_messageC_tstrb          : out std_logic_vector(71 downto 0);
      output_messageC_tkeep          : out std_logic_vector(71 downto 0);
      --output_message_tstart         : out std_logic;
      output_messageC_tlast          : out std_logic;
      output_messageC_tid            : out std_logic_vector(0 downto 0);
      output_messageC_tdest          : out std_logic_vector(0 downto 0);
      output_messageC_tuser          : out std_logic_vector(0 downto 0);
      output_messageC_tready         : in std_logic;

      output_messageD_tvalid         : out std_logic;
      output_messageD_tdata          : out std_logic_vector(575 downto 0);
      output_messageD_tstrb          : out std_logic_vector(71 downto 0);
      output_messageD_tkeep          : out std_logic_vector(71 downto 0);
      --output_message_tstart         : out std_logic;
      output_messageD_tlast          : out std_logic;
      output_messageD_tid            : out std_logic_vector(0 downto 0);
      output_messageD_tdest          : out std_logic_vector(0 downto 0);
      output_messageD_tuser          : out std_logic_vector(0 downto 0);
      output_messageD_tready         : in std_logic


  );
end entity dbe_subband_generator_scheduler_cocotb_1_0;

architecture dbe_subband_generator_scheduler_cocotb_1_0_arch of dbe_subband_generator_scheduler_cocotb_1_0 is
constant c_num_iffts                          : integer := 4;
signal dsp_clk                                : std_logic;
signal dsp_reset                              : std_logic;
signal aximm_clk                              : std_logic;
signal test_done                              : std_logic := '0';  -- @suppress "Signal test_done is never written"

signal input_message_tstart                   : std_logic := '1';
signal input_message_tready_int               : std_logic;
signal outA_tstart                            : std_logic; -- @suppress "Signal outA_tstart is never read"
signal outB_tstart                            : std_logic; -- @suppress "Signal outB_tstart is never read"
signal outC_tstart                            : std_logic; -- @suppress "Signal outC_tstart is never read"
signal outD_tstart                            : std_logic; -- @suppress "Signal outD_tstart is never read"
constant c_message_data_width                 : integer := 2*g_samples_wide*g_bits_per_sample;
constant c_message_tstrb_length               : integer := c_message_data_width/8;





siganl outmessageA_tready                     : t_axi_s_w_to_c;
siganl outmessageB_tready                     : t_axi_s_w_to_c;
siganl outmessageC_tready                     : t_axi_s_w_to_c;
siganl outmessageD_tready                     : t_axi_s_w_to_c;
signal outmessageA                            : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal outmessageB                            : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal outmessageC                            : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));
signal outmessageD                            : t_axi_s_c_to_w(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0));



signal SubbandGenScheduleTimestamp_Timestamp  : std_logic_vector(59 downto 0);
signal SubbandGenScheduleTimestamp_BankID     : std_logic_vector(3 downto 0);
signal SubbandGenScheduleTimestamp_wr         : std_logic_vector(1 downto 0);
signal SubbandConfigRam_address               : std_logic_vector(11 downto 2);
signal SubbandConfigRam_readdata              : std_logic_vector(31 downto 0);
signal SubbandConfigRam_writedata             : std_logic_vector(31 downto 0);
signal SubbandConfigRam_byteenable            : std_logic_vector(3 downto 0);
signal SubbandConfigRam_read                  : std_logic;
signal SubbandConfigRam_write                 : std_logic;
signal SubbandConfigRam_readdatavalid         : std_logic;
signal SubbandConfigRam_waitrequest           : std_logic;
signal reset_aximm_c_to_w                     : t_axi_mm_lite32_c_to_w;
signal reset_aximm_w_to_c                     : t_axi_mm_lite32_w_to_c;
signal error                                  : std_logic_vector((4*c_num_iffts) downto 0);

begin
  dsp_clk_gen : process
  begin
    dsp_clk <= '0';
    wait for 714.29 ps;  --700MHz clock 
    dsp_clk <= '1';
    wait for 714.29 ps;
    if test_done='1' then
      wait;
    end if;
  end process dsp_clk_gen;

  aximm_clk_gen : process
  begin
    aximm_clk <= '0';
    wait for 5 ns;
    aximm_clk <= '1';
    wait for 5 ns;
    if test_done='1' then
      wait;
    end if;
  end process aximm_clk_gen;

  input_message_tready <= input_message_tready_int;
  inp_message_start_gen : process (dsp_clk)
  begin
    if rising_edge(dsp_clk) then
      if input_message_tvalid='1' and input_message_tready_int='1' then
        input_message_tstart <= '0';
        if input_message_tlast='1' then
          input_message_tstart <= '1';
        end if;
      end if;
    end if;
  end process inp_message_start_gen;

reset_gen : entity work.aximm_reset_1_0
  generic map(
    g_pipereset         => (others => 4),
    g_num_reset_outputs => 1
  )
  port map(
    i_aximm_clk    => aximm_clk,
    i_aximm_reset  => aximm_reset,
    i_aximm_c_to_w => reset_aximm_c_to_w,
    o_aximm_w_to_c => reset_aximm_w_to_c,
    i_reset_clk(0) => dsp_clk,
    o_reset(0)     => dsp_reset
  );

cheby_inst : entity work.dbe_subband_generator_cheby_1_0
  port map(
    aclk                                        => aximm_clk,
    areset_n                                    => not(aximm_reset),
    awvalid                                     => aximm_awvalid,
    awready                                     => aximm_awready,
    awaddr                                      => aximm_awaddr(aximm_awaddr'length-1 downto 2),
    awprot                                      => aximm_awprot,
    wvalid                                      => aximm_wvalid,
    wready                                      => aximm_wready,
    wdata                                       => aximm_wdata,
    wstrb                                       => aximm_wstrb,
    bvalid                                      => aximm_bvalid,
    bready                                      => aximm_bready,
    bresp                                       => aximm_bresp,
    arvalid                                     => aximm_arvalid,
    arready                                     => aximm_arready,
    araddr                                      => aximm_araddr(aximm_araddr'length-1 downto 2),
    arprot                                      => aximm_arprot,
    rvalid                                      => aximm_rvalid,
    rready                                      => aximm_rready,
    rdata                                       => aximm_rdata,
    rresp                                       => aximm_rresp,
    DBESubbandGenResetGen_awvalid_o             => reset_aximm_c_to_w.awvalid,
    DBESubbandGenResetGen_awready_i             => reset_aximm_w_to_c.awready,
    unsigned(DBESubbandGenResetGen_awaddr_o)    => reset_aximm_c_to_w.awaddr(2 downto 2),
    DBESubbandGenResetGen_awprot_o              => reset_aximm_c_to_w.awprot,
    DBESubbandGenResetGen_wvalid_o              => reset_aximm_c_to_w.wvalid,
    DBESubbandGenResetGen_wready_i              => reset_aximm_w_to_c.wready,
    DBESubbandGenResetGen_wdata_o               => reset_aximm_c_to_w.wdata,
    DBESubbandGenResetGen_wstrb_o               => reset_aximm_c_to_w.wstrb,
    DBESubbandGenResetGen_bvalid_i              => reset_aximm_w_to_c.bvalid,
    DBESubbandGenResetGen_bready_o              => reset_aximm_c_to_w.bready,
    DBESubbandGenResetGen_bresp_i               => reset_aximm_w_to_c.bresp,
    DBESubbandGenResetGen_arvalid_o             => reset_aximm_c_to_w.arvalid,
    DBESubbandGenResetGen_arready_i             => reset_aximm_w_to_c.arready,
    unsigned(DBESubbandGenResetGen_araddr_o)    => reset_aximm_c_to_w.araddr(2 downto 2),
    DBESubbandGenResetGen_arprot_o              => reset_aximm_c_to_w.arprot,
    DBESubbandGenResetGen_rvalid_i              => reset_aximm_w_to_c.rvalid,
    DBESubbandGenResetGen_rready_o              => reset_aximm_c_to_w.rready,
    DBESubbandGenResetGen_rdata_i               => reset_aximm_w_to_c.rdata,
    DBESubbandGenResetGen_rresp_i               => reset_aximm_w_to_c.rresp,

    SubbandGenScheduleTimestamp_Timestamp_o     => SubbandGenScheduleTimestamp_Timestamp,
    SubbandGenScheduleTimestamp_BankID_o        => SubbandGenScheduleTimestamp_BankID,
    SubbandGenScheduleTimestamp_wr_o            => SubbandGenScheduleTimestamp_wr,
    SubbandConfigRam_address_o                  => SubbandConfigRam_address,
    SubbandConfigRam_readdata_i                 => SubbandConfigRam_readdata,
    SubbandConfigRam_writedata_o                => SubbandConfigRam_writedata,
    SubbandConfigRam_byteenable_o               => SubbandConfigRam_byteenable,
    SubbandConfigRam_read_o                     => SubbandConfigRam_read,
    SubbandConfigRam_write_o                    => SubbandConfigRam_write,
    SubbandConfigRam_readdatavalid_i            => SubbandConfigRam_readdatavalid,
    SubbandConfigRam_waitrequest_i              => SubbandConfigRam_waitrequest
  );

check_error : process(aximm_clk)

begin
  if rising_edge(aximm_clk) then
    if aximm_reset='0' then
      assert unsigned(error)=0 report" Unexpected Error Asserted 0x" & to_hstring(error) severity failure;
    end if;
  end if;
end process check_error;

dbe_subband_scheduler_1_0_inst : entity work.dbe_subband_generator_scheduler_1_0
  generic map(
    g_samples_wide                    => 16,
    g_bits_per_sample                 => 18,
    g_num_ifft_blocks                 => c_num_iffts
  )
  port map(
    i_aximm_clock                     => aximm_clk,
    i_aximm_reset                     => aximm_reset,
    i_schedule_timestamp_axireg       => SubbandGenScheduleTimestamp_Timestamp,
    i_schedule_bankid_axireg          => SubbandGenScheduleTimestamp_BankID(1 downto 0),
    i_new_bank_timestamp_axireg       => SubbandGenScheduleTimestamp_wr(1),
    o_error                           => error,
    i_subbandconfig_ram_address       => SubbandConfigRam_address,
    o_subbandconfig_ram_readdata      => SubbandConfigRam_readdata,
    i_subbandconfig_ram_writedata     => SubbandConfigRam_writedata,
    i_subbandconfig_ram_byteenable    => SubbandConfigRam_byteenable,
    i_subbandconfig_ram_read          => SubbandConfigRam_read,
    i_subbandconfig_ram_write         => SubbandConfigRam_write,
    o_subbandconfig_ram_readdatavalid => SubbandConfigRam_readdatavalid,
    o_subbandconfig_ram_waitrequest   => SubbandConfigRam_waitrequest,
    i_dsp_clk                         => dsp_clk,
    i_dsp_reset                       => dsp_reset,
    i_inputmessage_axis.tvalid        => input_message_tvalid,
    i_inputmessage_axis.tdata         => input_message_tdata,
    i_inputmessage_axis.tdest         => input_message_tdest,
    i_inputmessage_axis.tid           => input_message_tid,
    i_inputmessage_axis.tkeep         => input_message_tkeep,
    i_inputmessage_axis.tlast         => input_message_tlast,
    i_inputmessage_axis.tstart        => input_message_tstart,
    i_inputmessage_axis.tstrb         => input_message_tstrb,
    i_inputmessage_axis.tuser         => input_message_tuser,
    o_inputmessage_axis_tready.tready => input_message_tready_int,
    i_live_overflow_flag              => '0', -- these aren't simulated yet, but "should work"
    i_live_sample_lost                => '0',
    o_outmessage_axis(0)              => outmessageA,
    o_outmessage_axis(1)              => outmessageB,
    o_outmessage_axis(2)              => outmessageC,
    o_outmessage_axis(3)              => outmessageD,
    i_outmessage_axis_tready(0)       => outmessageA_tready,
    i_outmessage_axis_tready(1)       => outmessageB_tready,
    i_outmessage_axis_tready(2)       => outmessageC_tready,
    i_outmessage_axis_tready(3)       => outmessageD_tready

  );

  output_messageA_tvalid  <= outmessageA.tvalid;
  output_messageA_tdata   <= outmessageA.tdata;
  output_messageA_tdest   <= outmessageA.tdest;
  output_messageA_tid     <= outmessageA.tid;
  output_messageA_tkeep   <= outmessageA.tkeep;
  output_messageA_tlast   <= outmessageA.tlast;
  outA_tstart             <= outmessageA.tstart;
  output_messageA_tstrb   <= outmessageA.tstrb;
  output_messageA_tuser   <= outmessageA.tuser;

  output_messageB_tvalid  <= outmessageB.tvalid;
  output_messageB_tdata   <= outmessageB.tdata;
  output_messageB_tdest   <= outmessageB.tdest;
  output_messageB_tid     <= outmessageB.tid;
  output_messageB_tkeep   <= outmessageB.tkeep;
  output_messageB_tlast   <= outmessageB.tlast;
  outB_tstart             <= outmessageB.tstart;
  output_messageB_tstrb   <= outmessageB.tstrb;
  output_messageB_tuser   <= outmessageB.tuser;

  output_messageC_tvalid  <= outmessageC.tvalid;
  output_messageC_tdata   <= outmessageC.tdata;
  output_messageC_tdest   <= outmessageC.tdest;
  output_messageC_tid     <= outmessageC.tid;
  output_messageC_tkeep   <= outmessageC.tkeep;
  output_messageC_tlast   <= outmessageC.tlast;
  outC_tstart             <= outmessageC.tstart;
  output_messageC_tstrb   <= outmessageC.tstrb;
  output_messageC_tuser   <= outmessageC.tuser;

  output_messageD_tvalid  <= outmessageD.tvalid;
  output_messageD_tdata   <= outmessageD.tdata;
  output_messageD_tdest   <= outmessageD.tdest;
  output_messageD_tid     <= outmessageD.tid;
  output_messageD_tkeep   <= outmessageD.tkeep;
  output_messageD_tlast   <= outmessageD.tlast;
  outD_tstart             <= outmessageD.tstart;
  output_messageD_tstrb   <= outmessageD.tstrb;
  output_messageD_tuser   <= outmessageD.tuser;
  outmessageA_tready.tready <= output_messageA_tready;
  outmessageB_tready.tready <= output_messageB_tready;
  outmessageC_tready.tready <= output_messageC_tready;
  outmessageD_tready.tready <= output_messageD_tready;

end architecture dbe_subband_generator_scheduler_cocotb_1_0_arch;

