--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  dbe_subband_generator_ifft_processor_cocotb_1_0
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
use siriushdl.pkg_sirius_avl_def.all;
use siriushdl.dbe_subband_generator_cheby_1_0_consts_pkg.all;

entity dbe_subband_generator_ifft_processor_cocotb_1_0 is
  port(
      aximm_reset          : in std_logic;
      aximm_awvalid        : in    std_logic;
      aximm_awready        : out   std_logic;
      aximm_awaddr         : in    std_logic_vector(18 downto 0);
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
      aximm_araddr         : in    std_logic_vector(18 downto 0);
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
      output_message_tvalid         : out std_logic;
      output_message_tdata          : out std_logic_vector(575 downto 0);
      output_message_tstrb          : out std_logic_vector(71 downto 0);
      output_message_tkeep          : out std_logic_vector(71 downto 0);
      --output_message_tstart         : out std_logic;
      output_message_tlast          : out std_logic;
      output_message_tid            : out std_logic_vector(0 downto 0);
      output_message_tdest          : out std_logic_vector(0 downto 0);
      output_message_tuser          : out std_logic_vector(0 downto 0);
      output_message_tready         : in std_logic

  );
end entity dbe_subband_generator_ifft_processor_cocotb_1_0;

architecture dbe_subband_generator_ifft_processor_cocotb_1_0_arch of dbe_subband_generator_ifft_processor_cocotb_1_0 is
signal dsp_clk                                : std_logic;
signal dsp_reset                              : std_logic;
signal aximm_clk                              : std_logic;
signal test_done                              : std_logic := '0';  -- @suppress "Signal test_done is never written"

signal input_message_tstart                   : std_logic := '1';
signal input_message_tready_int               : std_logic;
signal out_tstart                             : std_logic; -- @suppress "Signal out_tstart is never read"
constant c_message_data_width                 : integer := 576;
constant c_message_tstrb_length               : integer := c_message_data_width/8;


signal outmessage                             : t_array_axi_s_c_to_w(0 downto 0)(tdata(c_message_data_width-1 downto 0),tstrb(c_message_tstrb_length-1 downto 0),tkeep(c_message_tstrb_length-1 downto 0),tid(0 downto 0),tuser(0 downto 0),tdest(0 downto 0)); 
signal outmessage_ready                       : t_array_axi_s_w_to_c(0 downto 0);



signal SubbandGenScheduleTimestamp_Timestamp  : std_logic_vector(59 downto 0); -- @suppress "Signal SubbandGenScheduleTimestamp_Timestamp is never read"
signal SubbandGenScheduleTimestamp_BankID     : std_logic_vector(3 downto 0); -- @suppress "Signal SubbandGenScheduleTimestamp_BankID is never read"
signal SubbandGenScheduleTimestamp_wr         : std_logic_vector(1 downto 0); -- @suppress "Signal SubbandGenScheduleTimestamp_wr is never read"
signal subconfigram_avl_c_to_w                : t_avl_mm_c_to_w := c_t_avl_mm_c_to_w_init; -- @suppress "Signal subconfigram_avl_c_to_w is never read"
signal subconfigram_avl_w_to_c                : t_avl_mm_w_to_c := c_t_avl_mm_w_to_c_init; -- @suppress "Signal subconfigram_avl_w_to_c is never written"


signal reset_aximm_c_to_w                     : t_axi_mm_lite32_c_to_w;
signal reset_aximm_w_to_c                     : t_axi_mm_lite32_w_to_c;
signal error                                  : std_logic_vector(95 downto 0);


signal ifftprocessI_avl_c_to_w                : t_array_avl_mm_c_to_w(3 downto 0) := (others => c_t_avl_mm_c_to_w_init);
signal ifftprocessI_avl_w_to_c                : t_array_avl_mm_w_to_c(3 downto 0) := (others => c_t_avl_mm_w_to_c_init);
signal ifftprocessQ_avl_c_to_w                : t_array_avl_mm_c_to_w(3 downto 0) := (others => c_t_avl_mm_c_to_w_init);
signal ifftprocessQ_avl_w_to_c                : t_array_avl_mm_w_to_c(3 downto 0) := (others => c_t_avl_mm_w_to_c_init);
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
    unsigned(SubbandConfigRam_address_o)        => subconfigram_avl_c_to_w.address(f_log2_ceil(c_DBE_SUBBAND_GENERATOR_SUBBANDCONFIGRAM_SIZE)-1 downto 2),
    SubbandConfigRam_readdata_i                 => subconfigram_avl_w_to_c.readdata,
    SubbandConfigRam_writedata_o                => subconfigram_avl_c_to_w.writedata,
    SubbandConfigRam_byteenable_o               => subconfigram_avl_c_to_w.byteenable,
    SubbandConfigRam_read_o                     => subconfigram_avl_c_to_w.avl_read,
    SubbandConfigRam_write_o                    => subconfigram_avl_c_to_w.avl_write,
    SubbandConfigRam_readdatavalid_i            => subconfigram_avl_w_to_c.readdatavalid,
    SubbandConfigRam_waitrequest_i              => subconfigram_avl_w_to_c.waitrequest,
    unsigned(IFFTProcessor0I_address_o)         => ifftprocessI_avl_c_to_w(0).address(f_log2_ceil(c_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR0I_SIZE)-1 downto 2),
    IFFTProcessor0I_readdata_i                  => ifftprocessI_avl_w_to_c(0).readdata,
    IFFTProcessor0I_writedata_o                 => ifftprocessI_avl_c_to_w(0).writedata,
    IFFTProcessor0I_byteenable_o                => ifftprocessI_avl_c_to_w(0).byteenable,
    IFFTProcessor0I_read_o                      => ifftprocessI_avl_c_to_w(0).avl_read,
    IFFTProcessor0I_write_o                     => ifftprocessI_avl_c_to_w(0).avl_write,
    IFFTProcessor0I_readdatavalid_i             => ifftprocessI_avl_w_to_c(0).readdatavalid,
    IFFTProcessor0I_waitrequest_i               => ifftprocessI_avl_w_to_c(0).waitrequest,
    unsigned(IFFTProcessor1I_address_o)         => ifftprocessI_avl_c_to_w(1).address(f_log2_ceil(c_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR1I_SIZE)-1 downto 2),
    IFFTProcessor1I_readdata_i                  => ifftprocessI_avl_w_to_c(1).readdata,
    IFFTProcessor1I_writedata_o                 => ifftprocessI_avl_c_to_w(1).writedata,
    IFFTProcessor1I_byteenable_o                => ifftprocessI_avl_c_to_w(1).byteenable,
    IFFTProcessor1I_read_o                      => ifftprocessI_avl_c_to_w(1).avl_read,
    IFFTProcessor1I_write_o                     => ifftprocessI_avl_c_to_w(1).avl_write,
    IFFTProcessor1I_readdatavalid_i             => ifftprocessI_avl_w_to_c(1).readdatavalid,
    IFFTProcessor1I_waitrequest_i               => ifftprocessI_avl_w_to_c(1).waitrequest,
    unsigned(IFFTProcessor2I_address_o)         => ifftprocessI_avl_c_to_w(2).address(f_log2_ceil(c_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR2I_SIZE)-1 downto 2),
    IFFTProcessor2I_readdata_i                  => ifftprocessI_avl_w_to_c(2).readdata,
    IFFTProcessor2I_writedata_o                 => ifftprocessI_avl_c_to_w(2).writedata,
    IFFTProcessor2I_byteenable_o                => ifftprocessI_avl_c_to_w(2).byteenable,
    IFFTProcessor2I_read_o                      => ifftprocessI_avl_c_to_w(2).avl_read,
    IFFTProcessor2I_write_o                     => ifftprocessI_avl_c_to_w(2).avl_write,
    IFFTProcessor2I_readdatavalid_i             => ifftprocessI_avl_w_to_c(2).readdatavalid,
    IFFTProcessor2I_waitrequest_i               => ifftprocessI_avl_w_to_c(2).waitrequest,
    unsigned(IFFTProcessor3I_address_o)         => ifftprocessI_avl_c_to_w(3).address(f_log2_ceil(c_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR3I_SIZE)-1 downto 2),
    IFFTProcessor3I_readdata_i                  => ifftprocessI_avl_w_to_c(3).readdata,
    IFFTProcessor3I_writedata_o                 => ifftprocessI_avl_c_to_w(3).writedata,
    IFFTProcessor3I_byteenable_o                => ifftprocessI_avl_c_to_w(3).byteenable,
    IFFTProcessor3I_read_o                      => ifftprocessI_avl_c_to_w(3).avl_read,
    IFFTProcessor3I_write_o                     => ifftprocessI_avl_c_to_w(3).avl_write,
    IFFTProcessor3I_readdatavalid_i             => ifftprocessI_avl_w_to_c(3).readdatavalid,
    IFFTProcessor3I_waitrequest_i               => ifftprocessI_avl_w_to_c(3).waitrequest,
    unsigned(IFFTProcessor0Q_address_o)         => ifftprocessQ_avl_c_to_w(0).address(f_log2_ceil(c_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR0I_SIZE)-1 downto 2),
    IFFTProcessor0Q_readdata_i                  => ifftprocessQ_avl_w_to_c(0).readdata,
    IFFTProcessor0Q_writedata_o                 => ifftprocessQ_avl_c_to_w(0).writedata,
    IFFTProcessor0Q_byteenable_o                => ifftprocessQ_avl_c_to_w(0).byteenable,
    IFFTProcessor0Q_read_o                      => ifftprocessQ_avl_c_to_w(0).avl_read,
    IFFTProcessor0Q_write_o                     => ifftprocessQ_avl_c_to_w(0).avl_write,
    IFFTProcessor0Q_readdatavalid_i             => ifftprocessQ_avl_w_to_c(0).readdatavalid,
    IFFTProcessor0Q_waitrequest_i               => ifftprocessQ_avl_w_to_c(0).waitrequest,
    unsigned(IFFTProcessor1Q_address_o)         => ifftprocessQ_avl_c_to_w(1).address(f_log2_ceil(c_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR1I_SIZE)-1 downto 2),
    IFFTProcessor1Q_readdata_i                  => ifftprocessQ_avl_w_to_c(1).readdata,
    IFFTProcessor1Q_writedata_o                 => ifftprocessQ_avl_c_to_w(1).writedata,
    IFFTProcessor1Q_byteenable_o                => ifftprocessQ_avl_c_to_w(1).byteenable,
    IFFTProcessor1Q_read_o                      => ifftprocessQ_avl_c_to_w(1).avl_read,
    IFFTProcessor1Q_write_o                     => ifftprocessQ_avl_c_to_w(1).avl_write,
    IFFTProcessor1Q_readdatavalid_i             => ifftprocessQ_avl_w_to_c(1).readdatavalid,
    IFFTProcessor1Q_waitrequest_i               => ifftprocessQ_avl_w_to_c(1).waitrequest,
    unsigned(IFFTProcessor2Q_address_o)         => ifftprocessQ_avl_c_to_w(2).address(f_log2_ceil(c_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR2I_SIZE)-1 downto 2),
    IFFTProcessor2Q_readdata_i                  => ifftprocessQ_avl_w_to_c(2).readdata,
    IFFTProcessor2Q_writedata_o                 => ifftprocessQ_avl_c_to_w(2).writedata,
    IFFTProcessor2Q_byteenable_o                => ifftprocessQ_avl_c_to_w(2).byteenable,
    IFFTProcessor2Q_read_o                      => ifftprocessQ_avl_c_to_w(2).avl_read,
    IFFTProcessor2Q_write_o                     => ifftprocessQ_avl_c_to_w(2).avl_write,
    IFFTProcessor2Q_readdatavalid_i             => ifftprocessQ_avl_w_to_c(2).readdatavalid,
    IFFTProcessor2Q_waitrequest_i               => ifftprocessQ_avl_w_to_c(2).waitrequest,
    unsigned(IFFTProcessor3Q_address_o)         => ifftprocessQ_avl_c_to_w(3).address(f_log2_ceil(c_DBE_SUBBAND_GENERATOR_IFFTPROCESSOR3I_SIZE)-1 downto 2),
    IFFTProcessor3Q_readdata_i                  => ifftprocessQ_avl_w_to_c(3).readdata,
    IFFTProcessor3Q_writedata_o                 => ifftprocessQ_avl_c_to_w(3).writedata,
    IFFTProcessor3Q_byteenable_o                => ifftprocessQ_avl_c_to_w(3).byteenable,
    IFFTProcessor3Q_read_o                      => ifftprocessQ_avl_c_to_w(3).avl_read,
    IFFTProcessor3Q_write_o                     => ifftprocessQ_avl_c_to_w(3).avl_write,
    IFFTProcessor3Q_readdatavalid_i             => ifftprocessQ_avl_w_to_c(3).readdatavalid,
    IFFTProcessor3Q_waitrequest_i               => ifftprocessQ_avl_w_to_c(3).waitrequest
  );

check_error : process(aximm_clk)

begin
  if rising_edge(aximm_clk) then
    if aximm_reset='0' then
      assert unsigned(error)=0 report" Unexpected Error Asserted 0x" & to_hstring(error) severity failure;
    end if;
  end if;
end process check_error;

dbe_subband_scheduler_1_0_inst : entity siriushdl.dbe_subband_generator_ifft_processor_1_0
  generic map(
    g_samples_wide                    => 16,
    g_ifft_size                       => 512,
    g_bits_per_sample                 => 18
  )
  port map(
    i_aximm_clk                       => aximm_clk,
    i_aximm_reset                     => aximm_reset,
    o_error                           => error(31 downto 0),
    o_fft_error                       => error(63 downto 32),
    o_fft_ovf_error                   => error(95 downto 64),
    i_ifftprocI_avl_c_to_w            => ifftprocessI_avl_c_to_w(0),
    o_ifftprocI_avl_w_to_c            => ifftprocessI_avl_w_to_c(0),
    i_ifftprocQ_avl_c_to_w            => ifftprocessQ_avl_c_to_w(0),
    o_ifftprocQ_avl_w_to_c            => ifftprocessQ_avl_w_to_c(0),
    --i_subbandconfig_ram_address       => std_logic_vector(subconfigram_avl_c_to_w.address(f_log2_ceil(c_DBE_SUBBAND_GENERATOR_SUBBANDCONFIGRAM_SIZE)-1 downto 2)),
    --#o_subbandconfig_ram_readdata      => subconfigram_avl_w_to_c.readdata,
    --#i_subbandconfig_ram_writedata     => subconfigram_avl_c_to_w.writedata,
    --i_subbandconfig_ram_byteenable    => subconfigram_avl_c_to_w.byteenable,
    --i_subbandconfig_ram_read          => subconfigram_avl_c_to_w.avl_read,
    --i_subbandconfig_ram_write         => subconfigram_avl_c_to_w.avl_write,
    --o_subbandconfig_ram_readdatavalid => subconfigram_avl_w_to_c.readdatavalid,
    --o_subbandconfig_ram_waitrequest   => subconfigram_avl_w_to_c.waitrequest,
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

    o_outmessage_axis                 => outmessage(0),
    i_outmessage_axis_tready          => outmessage_ready(0)

  );

  output_message_tvalid  <= outmessage(0).tvalid;
  output_message_tdata   <= outmessage(0).tdata;
  output_message_tdest   <= outmessage(0).tdest;
  output_message_tid     <= outmessage(0).tid;
  output_message_tkeep   <= outmessage(0).tkeep;
  output_message_tlast   <= outmessage(0).tlast;
  out_tstart             <= outmessage(0).tstart;
  output_message_tstrb   <= outmessage(0).tstrb;
  output_message_tuser   <= outmessage(0).tuser;

  outmessage_ready(0).tready <= output_message_tready;


end architecture dbe_subband_generator_ifft_processor_cocotb_1_0_arch;

