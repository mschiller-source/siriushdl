--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   dsp_nci_spec_analyzer_1_0
-- Created by: Matthew Schiller
-- Created on: October 24, 2023
-- Description: Accepts a streaming AXI packet with complex I/Q data
-- 1) Calculates X^2 to generate a power magnitude
-- 2) Applies a spectrum function to data with history data
-- ==> Functions supported: NCI (sum magnitudes for a power of 2 input FFT frames), finds the minimum over N packets, finds the maximum over N packets
-- ==> Configurable N (number of packets to operate over)
-- 
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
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
use siriushdl.dsp_nci_spec_analyzer_cheby_1_0_consts_pkg.all;

entity dsp_nci_spec_analyzer_1_0 is
  generic (
    g_is_xilinx                 : boolean := false;
    g_wb_factor                 : integer range 1 to 65536 := 16;
    g_accum_width               : integer := 52;  
    g_max_cells                 : integer := 8192;  -- typically set to the FFTsize.
    g_engine_buffer_depth       : integer := 1024;  -- typically set to 2*FFTSize/g_wb_factor

    g_use_tid                   : boolean := false;
    g_use_tuser                 : boolean := false;
    g_use_tdest                 : boolean := false

    );
  
  port(
    i_clk                       : in std_logic;

    i_datain_axis               : in t_axi_s_c_to_w;    -- Tstart must exist!  Tdata Input width is assumed to be even, and that I is Upper half and Q is Lower half.  Eg Typical is I=31:16 and Q=15:00.
    o_datain_tready             : out t_axi_s_w_to_c;   
    
    i_clk_div3                  : in std_logic;

    o_speca_out                 : out t_axi_s_c_to_w;
    i_speca_tready              : in t_axi_s_w_to_c;


    i_aximm_clk             : in    std_logic;
    i_aximm_reset           : in    std_logic; -- positive asserted reset!
    i_aximm_c_to_w          : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
    o_aximm_w_to_c          : out   t_axi_mm_lite32_w_to_c
    
         
  );
end entity dsp_nci_spec_analyzer_1_0;

architecture dsp_nci_spec_analyzer_1_0_arch of dsp_nci_spec_analyzer_1_0 is
signal nci_reset                          : std_logic;
constant c_iq_data_input_length           : integer := i_datain_axis.tdata'length/g_wb_factor;
constant c_iq_tstrb_tkeep_length          : integer := integer(ceil(real(c_iq_data_input_length)/8.0)); 
constant c_engoutA_tstrb_tkeep_length     : integer := integer(ceil(real(g_accum_width)/8.0)); 


--type t_axi_s_c_to_w_arrayengin  is array(natural range <>)    of t_axi_s_c_to_w(tdata(c_iq_data_input_length-1 downto 0),tstrb(c_iq_tstrb_tkeep_length-1 downto 0),tkeep(c_iq_tstrb_tkeep_length-1 downto 0),tid(i_datain_axis.tid'length-1 downto 0),tuser(i_datain_axis.tuser'length-1 downto 0),tdest(i_datain_axis.tdest'length-1 downto 0));
--type t_axi_s_c_to_w_arrayengout is array(natural range <>)    of t_axi_s_c_to_w(tdata(g_accum_width-1 downto 0),tstrb(c_engoutA_tstrb_tkeep_length-1 downto 0),tkeep(c_engoutA_tstrb_tkeep_length-1 downto 0),tid(i_datain_axis.tid'length-1 downto 0),tuser(i_datain_axis.tuser'length-1 downto 0),tdest(i_datain_axis.tdest'length-1 downto 0));
--type t_axi_s_w_to_c_array       is array (natural range <>)   of t_axi_s_w_to_c;
signal nci_engine_in_axis       : t_array_axi_s_c_to_w(g_wb_factor-1 downto 0)(tdata(c_iq_data_input_length-1 downto 0),tstrb(c_iq_tstrb_tkeep_length-1 downto 0),tkeep(c_iq_tstrb_tkeep_length-1 downto 0),tid(i_datain_axis.tid'length-1 downto 0),tuser(i_datain_axis.tuser'length-1 downto 0),tdest(i_datain_axis.tdest'length-1 downto 0));
signal nci_engine_out_axisArr   : t_array_axi_s_c_to_w(g_wb_factor-1 downto 0)(tdata(g_accum_width-1 downto 0),tstrb(c_engoutA_tstrb_tkeep_length-1 downto 0),tkeep(c_engoutA_tstrb_tkeep_length-1 downto 0),tid(i_datain_axis.tid'length-1 downto 0),tuser(i_datain_axis.tuser'length-1 downto 0),tdest(i_datain_axis.tdest'length-1 downto 0));



signal worker_axis              : t_axi_s_c_to_w(tdata(i_datain_axis.tdata'length-1 downto 0),tstrb(i_datain_axis.tstrb'length-1 downto 0),tkeep(i_datain_axis.tkeep'length-1 downto 0),tid(i_datain_axis.tid'length-1 downto 0),tuser(i_datain_axis.tuser'length-1 downto 0),tdest(i_datain_axis.tdest'length-1 downto 0));
signal tready_out               : t_axi_s_w_to_c;
signal tready_to_engine         : t_array_axi_s_w_to_c(g_wb_factor-1 downto 0);
signal tready_slv               : std_logic_vector(g_wb_factor-1 downto 0);
signal tvalid_validated         : std_logic;
signal engine_error             : std_logic_vector(g_wb_factor*8-1 downto 0);
--signal log10_error              : std_logic_vector(2 downto 0);

signal function_select          : unsigned(3 downto 0);
signal frames_per_output        : unsigned(31 downto 0);
signal settings_updated         : std_logic;


signal axis_to_log10            : t_axi_s_c_to_w(tdata(g_accum_width-1 downto 0),tstrb(c_engoutA_tstrb_tkeep_length-1 downto 0),tkeep(c_engoutA_tstrb_tkeep_length-1 downto 0),tid(i_datain_axis.tid'length-1 downto 0),tuser(i_datain_axis.tuser'length-1 downto 0),tdest(i_datain_axis.tdest'length-1 downto 0));
signal tready_from_log10        : t_axi_s_w_to_c;

constant c_log10_fractional_bits          : integer := 8;
constant c_log10_residual_bits            : integer := 10;
constant c_log10_act_width                : integer := f_log2_ceil(g_accum_width)+3+c_log10_fractional_bits;
constant c_log10_data_out_width           : integer := 32;  
constant c_log10_tstrb_tkeep_length       : integer := integer(ceil(real(c_log10_data_out_width)/8.0)); 

signal log10_axis_out                     : t_axi_s_c_to_w(tdata(c_log10_data_out_width-1 downto 0),tstrb(c_log10_tstrb_tkeep_length-1 downto 0),tkeep(c_log10_tstrb_tkeep_length-1 downto 0),tid(i_datain_axis.tid'length-1 downto 0),tuser(i_datain_axis.tuser'length-1 downto 0),tdest(i_datain_axis.tdest'length-1 downto 0));

signal tready_to_log10                    : t_axi_s_w_to_c;

signal axis_out_tready                    : t_axi_s_w_to_c;
signal sw_out_tready                      : t_axi_s_w_to_c;

signal axis_buff_error                    : std_logic_vector(9 downto 0);
signal log10_offset_axis                  : t_axi_s_c_to_w(tdata(c_log10_data_out_width-1 downto 0),tstrb(c_log10_tstrb_tkeep_length-1 downto 0),tkeep(c_log10_tstrb_tkeep_length-1 downto 0),tid(i_datain_axis.tid'length-1 downto 0),tuser(i_datain_axis.tuser'length-1 downto 0),tdest(i_datain_axis.tdest'length-1 downto 0));
signal log10_offset_axismm                : t_axi_s_c_to_w(tdata(c_log10_data_out_width-1 downto 0),tstrb(c_log10_tstrb_tkeep_length-1 downto 0),tkeep(c_log10_tstrb_tkeep_length-1 downto 0),tid(i_datain_axis.tid'length-1 downto 0),tuser(i_datain_axis.tuser'length-1 downto 0),tdest(i_datain_axis.tdest'length-1 downto 0));

signal offset                             : signed(31 downto 0);

signal swdata_axis                        : t_axi_s_c_to_w(tdata(c_log10_data_out_width-1 downto 0),tstrb(c_log10_tstrb_tkeep_length-1 downto 0),tkeep(c_log10_tstrb_tkeep_length-1 downto 0),tid(i_datain_axis.tid'length-1 downto 0),tuser(i_datain_axis.tuser'length-1 downto 0),tdest(i_datain_axis.tdest'length-1 downto 0));
signal swdata_axis_tready                 : t_axi_s_w_to_c;

--signal aximm_reset                        : std_logic;
signal buf_aximm_c_to_w                   : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal buf_aximm_w_to_c                   : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;

signal nci_mode_axi_clk                   : std_logic_vector(63 downto 0);
signal nci_mode_fpga_clk                  : std_logic_vector(63 downto 0);
signal nci_mode_update_axi_clk            : std_logic;
signal offset_axi_clk                     : std_logic_vector(31 downto 0);
signal offset_update_axi_clk              : std_logic;
signal engine_errors_axi_clk              : std_logic_vector(127 downto 0) := (others => '0');
signal outbuffererrors_axi_clk            : std_logic_vector(31 downto 0) := (others => '0');
signal aximm_enable                       : std_logic;
signal axis_enable                        : std_logic;
signal speca_out                          : t_axi_s_c_to_w(tdata(31 downto 0),tstrb(3 downto 0),tkeep(3 downto 0),tid(i_datain_axis.tid'length-1 downto 0),tuser(i_datain_axis.tuser'length-1 downto 0),tdest(i_datain_axis.tdest'length-1 downto 0));
begin
assert (c_log10_act_width+2) < c_log10_data_out_width report " Not enough room left in output data to implement log10 adjust" severity failure;

start_insert_inst : entity siriushdl.axis_start_packet_generator_1_0
  generic map(
    g_mask_until_tlast => false 
  )
  port map(
    i_axis_clk   => i_clk,
    i_axis_reset => nci_reset,
    i_w00_axis   => i_datain_axis,
    o_w00_axis   => o_datain_tready,
    o_c00_axis   => worker_axis,
    i_c00_axis   => tready_out
  );



tready_out.tready <= and(tready_slv);
tvalid_validated  <= tready_out.tready and worker_axis.tvalid;

engine_generate : for idx in 0 to g_wb_factor-1 generate
  signal tready_temp : t_axi_s_w_to_c;
begin
  tready_slv(idx)                   <= tready_temp.tready;
  nci_engine_in_axis(idx).tdata     <= worker_axis.tdata(c_iq_data_input_length*idx+(c_iq_data_input_length-1) downto c_iq_data_input_length*idx); -- slice into indivudal axi busses
  nci_engine_in_axis(idx).tvalid    <= worker_axis.tvalid;
  nci_engine_in_axis(idx).tstrb     <= (others => '1');
  nci_engine_in_axis(idx).tkeep     <= (others => '1');
  nci_engine_in_axis(idx).tid       <= worker_axis.tid;
  nci_engine_in_axis(idx).tuser     <= worker_axis.tuser;
  nci_engine_in_axis(idx).tdest     <= worker_axis.tdest;
  nci_engine_in_axis(idx).tlast     <= worker_axis.tlast;
  nci_engine_in_axis(idx).tstart    <= worker_axis.tstart;

  engine_error(idx*8+6)             <= '0';
  engine_error(idx*8+7)             <= '0';
  nci_engine : entity siriushdl.dsp_nci_spec_analyzer_engine_1_0
    generic map(
      g_is_xilinx              => g_is_xilinx,
      g_accum_width            => g_accum_width,
      g_max_cells              => g_max_cells/g_wb_factor,
      g_use_external_tvalidate => True,
      g_out_buffer_depth       => g_engine_buffer_depth,
      g_use_tid                => g_use_tid,
      g_use_tuser              => g_use_tuser,
      g_use_tdest              => g_use_tdest
    )
    port map(
      i_clk                   => i_clk,
      i_clk_div3              => i_clk_div3,
      i_reset                 => nci_reset,
      i_worker_axis           => nci_engine_in_axis(idx),
      i_tvalid_validated      => tvalid_validated,
      o_worker_axis           => tready_temp,
      o_controller_axis       => nci_engine_out_axisArr(idx),
      i_controller_axis       => tready_to_engine(idx),
      i_function_select       => function_select,
      i_packets_per_output    => frames_per_output,
      i_updated_config        => settings_updated,
      o_meta_fifo_ovf         => engine_error(idx*8),
      o_meta_fifo_uf          => engine_error(idx*8+1),
      o_data_fifo_ovf         => engine_error(idx*8+2),
      o_out_fifo_ovf          => engine_error(idx*8+3),
      o_data_fifo_uf          => engine_error(idx*8+4),
      o_packet_too_long_error => engine_error(idx*8+5)
    );

end generate engine_generate;

par_to_ser_proc : process (i_clk_div3)
-- this is a strict round robin mux,  we must get data from channel N to move to channel N+1
-- data is muxed intra packet so the packets get longer.
variable cur_channel : integer range 0 to g_wb_factor-1 := 0;
variable process_error : boolean := false;
begin
  if rising_edge(i_clk_div3) then
    for idx in 0 to g_wb_factor-1 loop
      tready_to_engine(idx).tready        <= '0'; -- we aren't ready for data on most channels
    end loop;
    tready_to_engine(cur_channel).tready  <= tready_from_log10.tready;
    axis_to_log10.tvalid                  <= '0'; -- be sure we only get valid data when we can accept it;
    axis_to_log10.tkeep                   <= (others => '1');
    axis_to_log10.tstrb                   <= (others => '1');
    axis_to_log10.tstart                  <= '0';
    axis_to_log10.tlast                   <= '0';
    if tready_to_engine(cur_channel).tready='1' and nci_engine_out_axisArr(cur_channel).tvalid='1' then
      -- we are getting data from cur_channel
      axis_to_log10.tvalid                <= '1';
      tready_to_engine(cur_channel).tready<= '0'; -- remove the enable from cur channel as we just got data from there
      axis_to_log10.tdata                 <= nci_engine_out_axisArr(cur_channel).tdata;
      if cur_channel=0 then
        if g_use_tuser then
          axis_to_log10.tuser             <= nci_engine_out_axisArr(0).tuser;
        end if;
        if g_use_tid then
          axis_to_log10.tid               <= nci_engine_out_axisArr(0).tid;
        end if;
        if g_use_tdest then
          axis_to_log10.tdest             <= nci_engine_out_axisArr(0).tdest;
        end if;
        axis_to_log10.tstart              <= nci_engine_out_axisArr(0).tstart;
      end if;
      if cur_channel=g_wb_factor-1 then
        axis_to_log10.tlast               <= nci_engine_out_axisArr(g_wb_factor-1).tlast; -- only the last channel can have a tlast
        cur_channel := 0;
      else
        cur_channel := cur_channel + 1;
      end if;
      tready_to_engine(cur_channel).tready<= tready_from_log10.tready;  -- prepare for the next round
    end if;
    if nci_reset then
      process_error         := true;
      cur_channel           := 0;
      axis_to_log10.tvalid  <= '0';
      for idx in 0 to g_wb_factor-1 loop
        tready_to_engine(idx).tready        <= '0'; -- we aren't ready for data on most channels
      end loop;
    end if;
    if nci_reset='0' and process_error then
      assert unsigned(engine_error)=0 report "Engine Error 0x" & to_hstring(engine_error) severity failure;
      assert unsigned(axis_buff_error)=0 report "Axi Buffer Error 0x" & to_hstring(axis_buff_error) severity failure;
    end if;
  end if;
end process par_to_ser_proc;

log10_inst : entity siriushdl.math_log10_axis_1_0
  generic map(
    g_use_tid             => g_use_tid,
    g_use_tuser           => g_use_tuser,
    g_use_tdest           => g_use_tdest,
    g_use_axi_buffer      => false,
    g_tstart_exists       => true,
    g_validate_tvalid     => false,
    g_out_fractional_bits => c_log10_fractional_bits,
    g_residual_bits       => c_log10_residual_bits,
    g_output_multiply     => 10 -- always 10log10 because we are using x^2 data.
  )
  port map(
    i_clk                 => i_clk_div3,
    i_reset               => nci_reset,
    i_worker_axis         => axis_to_log10,
    o_worker_axis         => tready_from_log10,
    o_controller_axis     => log10_axis_out,
    i_controller_axis     => tready_to_log10,
    o_data_fifo_ovf       => open, -- the buffer is disabled, so no errors
    o_out_fifo_ovf        => open,
    o_data_fifo_uf        => open
  );

tready_to_log10.tready <= axis_out_tready.tready and sw_out_tready.tready;  -- we are using these as waits!

offset_addr_proc : process(i_clk_div3)
begin
  if rising_edge(i_clk_div3) then
    log10_offset_axis       <= log10_axis_out;
    log10_offset_axismm     <= log10_axis_out;
    log10_offset_axis.tvalid <= log10_axis_out.tvalid and axis_enable;
    log10_offset_axismm.tvalid <= log10_axis_out.tvalid and aximm_enable;
    log10_offset_axis.tdata <= std_logic_vector(signed(log10_axis_out.tdata) + offset(31 downto 0)); -- only use the relevant bits + 1
    log10_offset_axismm.tdata <= std_logic_vector(signed(log10_axis_out.tdata) + offset(31 downto 0));
  end if;
end process offset_addr_proc;



axis_out_buffer : entity siriushdl.axis_buffer_1_0
  generic map(
    g_data_buffsize           => g_max_cells,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => 32,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => false,
    g_axi_mode_output         => True,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => g_max_cells,
    g_use_meta_fifo           => true,
    g_use_tid                 => g_use_tid,
    g_use_tuser               => g_use_tuser,
    g_use_tdest               => g_use_tdest,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk               => i_clk_div3,
    i_axis_wreset             => nci_reset,
    i_w00_axis                => log10_offset_axis,
    o_w00_axis                => axis_out_tready,
    o_meta_fifo_ovf           => axis_buff_error(0),
    o_data_fifo_ovf           => axis_buff_error(1),
    i_axis_cclk               => i_clk_div3,
    i_axis_creset             => nci_reset,
    o_c00_axis                => speca_out,
    i_c00_axis                => i_speca_tready,
    o_out_fifo_ovf            => axis_buff_error(2),
    o_data_fifo_uf            => axis_buff_error(3),
    o_meta_fifo_uf            => axis_buff_error(4),
    i_read_packet             => '1'
  );
o_speca_out <= speca_out;
sw_out_buffer : entity siriushdl.axis_buffer_1_0  -- this buffer is only to convert back to real axi..  The AXI SW buffer is expected to be the primary buffer
  generic map(
    g_data_buffsize           => 128,
    g_meta_buffsize           => 16,
    g_data_almost_full_thresh => 96,
    g_meta_almost_full_thresh => 8,
    g_axi_mode_input          => false,
    g_axi_mode_output         => True,
    g_tstart_exists           => true,
    g_packet_mode             => false,
    g_max_packet_size         => g_max_cells,
    g_use_meta_fifo           => true,
    g_use_tid                 => g_use_tid,
    g_use_tuser               => g_use_tuser,
    g_use_tdest               => g_use_tdest,
    g_async_fifo              => false
  )
  port map(
    i_axis_wclk               => i_clk_div3,
    i_axis_wreset             => nci_reset,
    i_w00_axis                => log10_offset_axismm,
    o_w00_axis                => sw_out_tready,
    o_meta_fifo_ovf           => axis_buff_error(5),
    o_data_fifo_ovf           => axis_buff_error(6),
    i_axis_cclk               => i_clk_div3,
    i_axis_creset             => nci_reset,
    o_c00_axis                => swdata_axis,
    i_c00_axis                => swdata_axis_tready,
    o_out_fifo_ovf            => axis_buff_error(7),
    o_data_fifo_uf            => axis_buff_error(8),
    o_meta_fifo_uf            => axis_buff_error(9),
    i_read_packet             => '1'
  );


sw_buffer_inst : entity siriushdl.aximm_fifo_fpga_to_sw_1_0
  generic map(
    g_fifo_depth                      => g_max_cells,
    g_extend_unsigned                 => true,
    g_prevent_fifo_writes_until_tlast => false,
    g_use_async_fifo                  => true
  )
  port map(
    i_fpga_clk     => i_clk_div3,
    i_worker_axis  => swdata_axis,
    o_worker_axis  => swdata_axis_tready,
    i_aximm_clk    => i_aximm_clk,
    i_aximm_reset  => i_aximm_reset,
    i_aximm_c_to_w => buf_aximm_c_to_w,
    o_aximm_w_to_c => buf_aximm_w_to_c,
    o_worker_reset => nci_reset,
    o_aximm_reset  => open
  );

--buf_aximm_c_to_w.awaddr(1 downto 0)   <= (others => '0');
--buf_aximm_c_to_w.awaddr(31 downto 4)  <= (others => '0');
--buf_aximm_c_to_w.araddr(1 downto 0)   <= (others => '0');
--buf_aximm_c_to_w.araddr(31 downto 4)  <= (others => '0');

aximm_interface_inst : entity siriushdl.dsp_nci_spec_analyzer_cheby_1_0
  port map(
    aclk                             => i_aximm_clk,
    areset_n                         => not(i_aximm_reset),
    awvalid                          => i_aximm_c_to_w.awvalid,
    awready                          => o_aximm_w_to_c.awready,
    awaddr                           => std_logic_vector(i_aximm_c_to_w.awaddr(5 downto 2)),
    awprot                           => i_aximm_c_to_w.awprot,
    wvalid                           => i_aximm_c_to_w.wvalid,
    wready                           => o_aximm_w_to_c.wready,
    wdata                            => i_aximm_c_to_w.wdata,
    wstrb                            => i_aximm_c_to_w.wstrb,
    bvalid                           => o_aximm_w_to_c.bvalid,
    bready                           => i_aximm_c_to_w.bready,
    bresp                            => o_aximm_w_to_c.bresp,
    arvalid                          => i_aximm_c_to_w.arvalid,
    arready                          => o_aximm_w_to_c.arready,
    araddr                           => std_logic_vector(i_aximm_c_to_w.araddr(5 downto 2)),
    arprot                           => i_aximm_c_to_w.arprot,
    rvalid                           => o_aximm_w_to_c.rvalid,
    rready                           => i_aximm_c_to_w.rready,
    rdata                            => o_aximm_w_to_c.rdata,
    rresp                            => o_aximm_w_to_c.rresp,
    nci_mode_o                       => nci_mode_axi_clk(31 downto 0),
    nci_mode_wr_o                    => nci_mode_update_axi_clk,
    fft_frames_per_output_o          => nci_mode_axi_clk(63 downto 32),
    fft_frames_per_output_wr_o       => open,
    offset_o                         => offset_axi_clk,
    offset_wr_o                      => offset_update_axi_clk,
    engine_errors_0_engine_errorN_i  => engine_errors_axi_clk(31 downto 0),
    engine_errors_1_engine_errorN_i  => engine_errors_axi_clk(63 downto 32),
    engine_errors_2_engine_errorN_i  => engine_errors_axi_clk(95 downto 64),
    engine_errors_3_engine_errorN_i  => engine_errors_axi_clk(127 downto 96),
    outbuffererrors_i                => outbuffererrors_axi_clk(31 downto 0),
    nci_data_fifo_awvalid_o          => buf_aximm_c_to_w.awvalid,
    nci_data_fifo_awready_i          => buf_aximm_w_to_c.awready,
    unsigned(nci_data_fifo_awaddr_o) => buf_aximm_c_to_w.awaddr(4 downto 2),
    nci_data_fifo_awprot_o           => buf_aximm_c_to_w.awprot,
    nci_data_fifo_wvalid_o           => buf_aximm_c_to_w.wvalid,
    nci_data_fifo_wready_i           => buf_aximm_w_to_c.wready,
    nci_data_fifo_wdata_o            => buf_aximm_c_to_w.wdata,
    nci_data_fifo_wstrb_o            => buf_aximm_c_to_w.wstrb,
    nci_data_fifo_bvalid_i           => buf_aximm_w_to_c.bvalid,
    nci_data_fifo_bready_o           => buf_aximm_c_to_w.bready,
    nci_data_fifo_bresp_i            => buf_aximm_w_to_c.bresp,
    nci_data_fifo_arvalid_o          => buf_aximm_c_to_w.arvalid,
    nci_data_fifo_arready_i          => buf_aximm_w_to_c.arready,
    unsigned(nci_data_fifo_araddr_o) => buf_aximm_c_to_w.araddr(4 downto 2),
    nci_data_fifo_arprot_o           => buf_aximm_c_to_w.arprot,
    nci_data_fifo_rvalid_i           => buf_aximm_w_to_c.rvalid,
    nci_data_fifo_rready_o           => buf_aximm_c_to_w.rready,
    nci_data_fifo_rdata_i            => buf_aximm_w_to_c.rdata,
    nci_data_fifo_rresp_i            => buf_aximm_w_to_c.rresp
  );


cc_offset_inst : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => offset'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => offset_axi_clk,
    i_data_valid_clkA         => offset_update_axi_clk,
    o_data_ready_clkA         => open,
    o_data_ack_clkA           => open,
    i_clkB                    => i_clk_div3,
    i_reset_clkB              => nci_reset,
    signed(o_data)            => offset,
    o_data_valid              => open
  );

cc_ncifunction_inst : entity siriushdl.cc_bus_ack_sync_1_0
  generic map(
    g_delay_valid_clkb_cycles => 2,
    g_extra_pipe_regs         => 0,
    g_data_width              => nci_mode_axi_clk'length
  )
  port map(
    i_clkA                    => i_aximm_clk,
    i_reset_clkA              => i_aximm_reset,
    i_data_clkA               => nci_mode_axi_clk,
    i_data_valid_clkA         => nci_mode_update_axi_clk,
    o_data_ready_clkA         => open,
    o_data_ack_clkA           => open,
    i_clkB                    => i_clk_div3,
    i_reset_clkB              => nci_reset,
    o_data                    => nci_mode_fpga_clk,
    o_data_valid              => settings_updated
  );
  function_select     <= unsigned(nci_mode_fpga_clk(3+c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_FUNCTION_SELECT_OFFSET downto c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_FUNCTION_SELECT_OFFSET));
  frames_per_output   <= unsigned(nci_mode_fpga_clk(63 downto 32));
  aximm_enable        <= nci_mode_fpga_clk(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_AXIMM_ENABLE_OFFSET);
  axis_enable         <= nci_mode_fpga_clk(c_DSP_NCI_SPEC_ANALYZER_NCI_MODE_AXIS_ENABLE_OFFSET);
axis_buffer_error_cc_gen : for idx in 0 to axis_buff_error'length-1 generate
  buffer_error_cc : entity siriushdl.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_clk,
      i_clkA_reset           => nci_reset,
      i_input_pulse_clkA     => axis_buff_error(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => outbuffererrors_axi_clk(idx)
    );
end generate axis_buffer_error_cc_gen;
engine_error_cc_gen : for idx in 0 to engine_error'length-1 generate
  eng_error_cc : entity siriushdl.cc_pulse_sync_1_0
    port map(
      i_clkA                 => i_clk,
      i_clkA_reset           => nci_reset,
      i_input_pulse_clkA     => engine_error(idx),
      o_ready_for_pulse_clkA => open,
      o_pulse_ack_clkA       => open,
      i_clkB                 => i_aximm_clk,
      i_clkB_reset           => i_aximm_reset,
      o_output_pulse_clkB    => engine_errors_axi_clk(idx)
    );
end generate engine_error_cc_gen;

  
end architecture dsp_nci_spec_analyzer_1_0_arch;