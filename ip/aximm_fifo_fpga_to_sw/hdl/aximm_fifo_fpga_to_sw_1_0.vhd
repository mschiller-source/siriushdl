--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:  aximm_fifo_fpga_to_sw_1_0
-- Created by: Matthew Schiller
-- Created on: Oct 10, 2023
-- Description: Creates an FPGA FIFO, that can be read from AXI4-Lite Memory Map
-- This is not intended as a high speed data transfer mechanism, but instead a fast
-- and simple data access mechanism.
-- 
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;

library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;

entity aximm_fifo_fpga_to_sw_1_0 is
  generic (
    g_fifo_depth                          : integer range 8 to 1048576 := 8192;
    g_extend_unsigned                     : boolean := true;
    g_prevent_fifo_writes_until_tlast     : boolean := true;
    g_use_async_fifo                      : boolean := true  -- when false i_fpga_clk and i_aximm_clk must be the same clock or timing errors will occur
  );
  port (
    -- Note while we have limited support for axi, this block is not a "packet" based interface per-say
    -- Software is not informed on the packet size over this interface
    -- What this block can do is wait for a tlast before allowing data into the fifo at startup, this ensures that software can synchronize to the start of the packet
    -- With this approach software can "reset" the fifo and then be relatively certain the the first word it reads is the beginning of a packet.
    -- but since tlast (or tstart) is not transferred it must already know the packet size to properly intepret the data
    -- for our Spectrum Analyzer case that's acceptable because the packet size is fixed.
    -- A wrapper could use this block to provide a packetized interface by seperately exposing a packet size for each packet to software or by stuffing the tlast into a data bit.
    i_fpga_clk              : in    std_logic; -- Reset is controlled by the AXI side.
    i_worker_axis           : in    t_axi_s_c_to_w;
    o_worker_axis           : out   t_axi_s_w_to_c;

    i_aximm_clk             : in    std_logic;
    i_aximm_reset           : in    std_logic; -- positive asserted reset!
    i_aximm_c_to_w          : in    t_axi_mm_lite32_c_to_w; -- addresses are assumed to be decoded already, ie only the least significant bits will be used.
    o_aximm_w_to_c          : out   t_axi_mm_lite32_w_to_c;

    -- Debug ports
    -- external references don't work well in GHDL/NVC so we bring these signals out for the testbench.  In theory they could also be used for synthesis if there was a need to reset logic with the fifo
    o_worker_reset          : out   std_logic;
    o_aximm_reset           : out   std_logic

  );
end aximm_fifo_fpga_to_sw_1_0;

architecture aximm_fifo_fpga_to_sw_1_0_arch of aximm_fifo_fpga_to_sw_1_0 is

-- signals on i_fpga_clk
signal fifo_wr_data             : std_logic_vector(i_worker_axis.tdata'length-1 downto 0);
signal fifo_wr_en               : std_logic;
signal tready                   : std_logic;
signal fifo_almost_full         : std_logic;
signal first_tlast_received     : std_logic;
signal fpga_clk_reset           : std_logic;
--signal fifo_full_wr_clk         : std_logic;
signal fifo_overflow_wr_clk     : std_logic;
constant c_fpga_clk_reset_ext   : integer := 16;
signal fpga_reset_count         : unsigned(f_log2_ceil(c_fpga_clk_reset_ext) downto 0);
signal fpga_clk_reset_pre       : std_logic;
signal flag_ready_fpga_clk      : std_logic;

-- signals on i_aximm_clk   
signal aximm_reset              : std_logic;
signal aximm_reset_p1           : std_logic;    
signal fifo_empty_axi_clk       : std_logic;
signal fifo_count_axi_clk       : unsigned(f_log2_ceil(g_fifo_depth) downto 0);
signal fifo_underflow_axi_clk   : std_logic;
signal fifo_overflow_axi_clk    : std_logic;
signal fifo_full_axi_clk        : std_logic;
signal fifo_rden_axi_clk        : std_logic;
signal fifo_read_data_axi_clk   : std_logic_vector(i_worker_axis.tdata'length-1 downto 0);

signal fifo_read_valid_axi_clk  : std_logic;
signal fifo_overflow_latched    : std_logic;
signal fifo_underflow_latched   : std_logic;
constant c_min_axi_reset_length : integer := 64;
constant c_min_reject_error_count : integer := 2*c_fpga_clk_reset_ext + c_min_axi_reset_length; -- this assumes the fpga_clk is faster or the same speed as the axi clock which is very likely.
signal fifo_reset_counter       : unsigned(f_log2_ceil(c_min_reject_error_count) downto 0);
signal aximm_fifo_reset_req     : std_logic;

signal fifo_count_resized       : std_logic_vector(31 downto 0);
signal flag_ready               : std_logic;

constant c_data_width_mult      : integer := i_worker_axis.tdata'length/32;
signal fifo_read_data_axi_clk_ext : std_logic_vector((32*c_data_width_mult)-1 downto 0);
signal stored_data              : unsigned((32*c_data_width_mult)-1 downto 0);
signal reg_rden_axi_clk         : std_logic;
signal reg_read_data_axi_clk    : std_logic_Vector(31 downto 0);
signal reg_read_valid_axi_clk   : std_logic;
signal read_num_sig             : unsigned(7 downto 0);
signal reset_aximm_c_to_w       : t_axi_mm_lite32_c_to_w := c_t_axi_mm_lite32_c_to_w_init;
signal reset_aximm_w_to_c       : t_axi_mm_lite32_w_to_c := c_t_axi_mm_lite32_w_to_c_init;
signal sw_fpga_reset            : std_logic;
begin
tready                <= not fifo_almost_full;
o_worker_axis.tready  <= tready when fpga_clk_reset='0' and flag_ready_fpga_clk='1' else '0';
o_worker_reset <= fpga_clk_reset;
o_aximm_reset  <= aximm_reset;

input_helper_proc : process (i_fpga_clk)
begin
  if rising_edge(i_fpga_clk) then
    fifo_wr_data    <= i_worker_axis.tdata;
    if first_tlast_received='1' then
      fifo_wr_en    <= i_worker_axis.tvalid and tready;
    else
      fifo_wr_en    <= '0';
    end if;
    if i_worker_axis.tlast='1' and i_worker_axis.tvalid='1' and tready='1' then
      first_tlast_received <= '1';
    end if;
    if fpga_clk_reset='1' then
      fifo_wr_en    <= '0'; -- force this low
      if g_prevent_fifo_writes_until_tlast then
        first_tlast_received <= '0';
      else
        first_tlast_received <= '1';
      end if;
    end if;
  end if;
end process input_helper_proc;

reset_gen : entity siriushdl.aximm_reset_1_0
  generic map(
    g_pipereset => (0=> 1, others => 0),
    g_num_reset_outputs => 1
  )
  port map(
    i_aximm_clk    => i_aximm_clk,
    i_aximm_reset  => i_aximm_reset,
    i_aximm_c_to_w => reset_aximm_c_to_w,
    o_aximm_w_to_c => reset_aximm_w_to_c,
    i_reset_clk(0) => i_aximm_clk,
    o_reset(0)     => sw_fpga_reset
  );

use_async_fifo : if g_use_async_fifo generate
begin


  fifo_async_inst : entity siriushdl.fifo_async_1_0
    generic map(
      g_data_width             => fifo_wr_data'length,
      g_pipe_width             => 1,
      g_size                   => g_fifo_depth,
      g_show_ahead             => false,
      g_almost_empty_threshold => 0,
      g_almost_full_threshold  => g_fifo_depth
    )
    port map(
      i_wrclk               => i_fpga_clk,
      i_wrreset             => fpga_clk_reset,
      i_wr_data             => fifo_wr_data,
      i_wren                => fifo_wr_en,
      o_full_wrclk          => open,
      o_almost_full_wrclk   => fifo_almost_full,
      o_count_wrclk         => open,
      o_fifo_overflow_wrclk => fifo_overflow_wr_clk,
      i_rdclk               => i_aximm_clk,
      i_rdreset             => aximm_reset,
      i_rden                => fifo_rden_axi_clk,
      i_rd_pipe(0)          => fifo_rden_axi_clk,
      o_rd_data             => fifo_read_data_axi_clk,
      o_rddata_valid        => open,
      o_rd_pipe(0)          => fifo_read_valid_axi_clk, -- we use the read pipe so reads already return, even when the fifo is underflowing.
      o_empty_rdclk         => fifo_empty_axi_clk,
      o_almost_empty_rdclk  => open,
      o_count_rdclk         => fifo_count_axi_clk,
      o_fifo_underflow      => fifo_underflow_axi_clk
    );

-- full is a "data" signal
-- but we can create it on the rdclk domain by simply thresholding the fifo count which will be easier than futzing with clock crossing blocks.

fifo_full_axi_clk <= '1' when fifo_count_axi_clk=g_fifo_depth else '0';

data_double_reg : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => FALSE,
    g_width   => 1
  ) 
  port map(
    clk_i     => i_fpga_clk,
    rst_n_a_i => '1', -- don't reset these
    d_i(0)    => aximm_reset,
    q_o(0)    => fpga_clk_reset_pre
  ) ;
flagready_double_reg : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => FALSE,
    g_width   => 1
  ) 
  port map(
    clk_i     => i_fpga_clk,
    rst_n_a_i => '1', -- don't reset these
    d_i(0)    => flag_ready,
    q_o(0)    => flag_ready_fpga_clk
  ) ;



reset_gen_proc : process (i_fpga_clk)
begin
  if rising_edge(i_fpga_clk) then
    if fpga_reset_count<c_fpga_clk_reset_ext then
      fpga_reset_count      <= fpga_reset_count + 1;
      fpga_clk_reset        <= '1';
    else
      fpga_clk_reset        <= '0';
    end if;
    if fpga_clk_reset_pre='1' then
      fpga_reset_count      <= (others => '0');
      fpga_clk_reset        <= '1';
    end if;
  end if;
end process reset_gen_proc;


--overflow is a pulsed signal and should be safe to transition as such.
fifo_overflow_cc : entity siriushdl.cc_pulse_sync_1_0
  port map(
    i_clkA                 => i_fpga_clk,
    i_clkA_reset           => fpga_clk_reset,
    i_input_pulse_clkA     => fifo_overflow_wr_clk,
    o_ready_for_pulse_clkA => open,
    o_pulse_ack_clkA       => open,
    i_clkB                 => i_aximm_clk,
    i_clkB_reset           => aximm_reset,
    o_output_pulse_clkB    => fifo_overflow_axi_clk
  );


end generate use_async_fifo;
use_sync_fifo: if g_use_async_fifo=false generate
  fpga_clk_reset  <= aximm_reset; -- drive this directly.
  flag_ready_fpga_clk <= flag_ready;
  fifo_sync_inst : entity siriushdl.fifo_sync_1_0
    generic map(
      g_data_width             => fifo_wr_data'length,
      g_pipe_width             => 1,
      g_size                   => g_fifo_depth,
      g_show_ahead             => false,
      g_almost_empty_threshold => 0,
      g_almost_full_threshold  => g_fifo_depth
    )
    port map(
      i_clk            => i_aximm_clk,
      i_reset          => aximm_reset,
      i_wr_data        => fifo_wr_data,  -- this is driven from i_fpga_clk, but if the user followed directions, the clocks are the same at the higher level.
      i_wren           => fifo_wr_en,
      i_rden           => fifo_rden_axi_clk,
      i_rd_pipe(0)     => fifo_rden_axi_clk,
      o_rd_data        => fifo_read_data_axi_clk,
      o_rddata_valid   => open,
      o_rd_pipe(0)     => fifo_read_valid_axi_clk, -- we use the read pipe so reads already return, even when the fifo is underflowing.
      o_empty          => fifo_empty_axi_clk,
      o_full           => fifo_full_axi_clk,
      o_almost_empty   => open,
      o_almost_full    => fifo_almost_full,
      o_count          => fifo_count_axi_clk,
      o_fifo_overflow  => fifo_overflow_axi_clk,
      o_fifo_underflow => fifo_underflow_axi_clk
    );
  
end generate use_sync_fifo;
fifo_read_data_axi_clk_ext <= std_logic_vector(resize(unsigned(fifo_read_data_axi_clk),32*c_data_width_mult)) when g_extend_unsigned else
                              std_logic_vector(resize(signed(fifo_read_data_axi_clk),32*c_data_width_mult));

fifo_error_read_helper_proc : process (i_aximm_clk)
variable read_num             : integer range 0 to c_data_width_mult := 0;
begin
  if rising_edge(i_aximm_clk) then
    aximm_reset                   <= aximm_reset_p1;
    if c_data_width_mult=1 then
      fifo_rden_axi_clk       <= reg_rden_axi_clk;
      reg_read_data_axi_clk   <= fifo_read_data_axi_clk_ext(31 downto 0);
      reg_read_valid_axi_clk  <= fifo_read_valid_axi_clk;
      read_num_sig            <= to_unsigned(c_data_width_mult-1,8);
    else
      if read_num = 0 then
        fifo_rden_axi_clk       <= reg_rden_axi_clk;
        reg_read_data_axi_clk   <= fifo_read_data_axi_clk_ext(fifo_read_data_axi_clk_ext'length-1 downto fifo_read_data_axi_clk_ext'length-32);
        reg_read_valid_axi_clk  <= fifo_read_valid_axi_clk;
        stored_data             <= shift_left(unsigned(fifo_read_data_axi_clk_ext),32);
        if fifo_read_valid_axi_clk='1' then
          read_num              := c_data_width_mult-1;
          read_num_sig          <= to_unsigned(c_data_width_mult-1,8);
        end if;

      else
        reg_read_valid_axi_clk    <= '0';
        if reg_rden_axi_clk='1' then
          reg_read_valid_axi_clk  <= '1';
          reg_read_data_axi_clk   <= std_logic_vector(stored_data(stored_data'length-1 downto stored_data'length-32));
          read_num                := read_num-1;
          stored_data             <= shift_left(stored_data,32);
          read_num_sig            <= read_num_sig-1;
        end if;
      end if; 
    end if;

    -- handle flags and reset
    if fifo_overflow_axi_clk='1' then
      fifo_overflow_latched     <= '1';
    end if;
    if fifo_underflow_axi_clk='1' then
      fifo_underflow_latched    <= '1';
    end if;
    if fifo_reset_counter < c_min_axi_reset_length then
      aximm_reset_p1            <= '1';
      fifo_reset_counter        <= fifo_reset_counter + 1;
      fifo_underflow_latched    <= '0';
      fifo_overflow_latched     <= '0';
    elsif fifo_reset_counter < c_min_reject_error_count then
      fifo_reset_counter        <= fifo_reset_counter + 1;
      fifo_underflow_latched    <= '0'; -- we reject errors for a bit after a reset because of the time it might take to get the write side fully out of reset.
      fifo_overflow_latched     <= '0'; 
      aximm_reset_p1            <= '0';
    else     
      aximm_reset_p1            <= '0';
      flag_ready                <= '1';
    end if;
    if i_aximm_reset='1' or aximm_fifo_reset_req='1' or sw_fpga_reset='1' then
      fifo_reset_counter        <= to_unsigned(0,fifo_reset_counter'length);
      aximm_reset_p1            <= '1';
      flag_ready                <= '0';
      read_num                  := 0;
      read_num_sig              <= to_unsigned(0,8);
    end if;
  end if;
end process fifo_error_read_helper_proc;

fifo_count_resized <= std_logic_vector(read_num_sig) & std_logic_vector(resize(fifo_count_axi_clk,24));

aximm_interface : entity siriushdl.aximm_fifo_fpga_to_sw_cheby_1_0
  port map(
    aclk                                => i_aximm_clk,
    areset_n                            => not(i_aximm_reset),
    awvalid                             => i_aximm_c_to_w.awvalid,
    awready                             => o_aximm_w_to_c.awready,
    awaddr                              => std_logic_vector(i_aximm_c_to_w.awaddr(4 downto 2)),
    awprot                              => i_aximm_c_to_w.awprot,
    wvalid                              => i_aximm_c_to_w.wvalid,
    wready                              => o_aximm_w_to_c.wready,
    wdata                               => i_aximm_c_to_w.wdata,
    wstrb                               => i_aximm_c_to_w.wstrb,
    bvalid                              => o_aximm_w_to_c.bvalid,
    bready                              => i_aximm_c_to_w.bready,
    bresp                               => o_aximm_w_to_c.bresp,
    arvalid                             => i_aximm_c_to_w.arvalid,
    arready                             => o_aximm_w_to_c.arready,
    araddr                              => std_logic_vector(i_aximm_c_to_w.araddr(4 downto 2)),
    arprot                              => i_aximm_c_to_w.arprot,
    rvalid                              => o_aximm_w_to_c.rvalid,
    rready                              => i_aximm_c_to_w.rready,
    rdata                               => o_aximm_w_to_c.rdata,
    rresp                               => o_aximm_w_to_c.rresp,
    InputReset_awvalid_o                => reset_aximm_c_to_w.awvalid,
    InputReset_awready_i                => reset_aximm_w_to_c.awready,
    unsigned(InputReset_awaddr_o)       => reset_aximm_c_to_w.awaddr(2 downto 2),
    InputReset_awprot_o                 => reset_aximm_c_to_w.awprot,
    InputReset_wvalid_o                 => reset_aximm_c_to_w.wvalid,
    InputReset_wready_i                 => reset_aximm_w_to_c.wready,
    InputReset_wdata_o                  => reset_aximm_c_to_w.wdata,
    InputReset_wstrb_o                  => reset_aximm_c_to_w.wstrb,
    InputReset_bvalid_i                 => reset_aximm_w_to_c.bvalid,
    InputReset_bready_o                 => reset_aximm_c_to_w.bready,
    InputReset_bresp_i                  => reset_aximm_w_to_c.bresp,
    InputReset_arvalid_o                => reset_aximm_c_to_w.arvalid,
    InputReset_arready_i                => reset_aximm_w_to_c.arready,
    unsigned(InputReset_araddr_o)       => reset_aximm_c_to_w.araddr(2 downto 2),
    InputReset_arprot_o                 => reset_aximm_c_to_w.arprot,
    InputReset_rvalid_i                 => reset_aximm_w_to_c.rvalid,
    InputReset_rready_o                 => reset_aximm_c_to_w.rready,
    InputReset_rdata_i                  => reset_aximm_w_to_c.rdata,
    InputReset_rresp_i                  => reset_aximm_w_to_c.rresp,
    fifo_data_i                         => reg_read_data_axi_clk,
    fifo_data_rd_o                      => reg_rden_axi_clk,
    fifo_data_rack_i                    => reg_read_valid_axi_clk,
    fifo_flags_fifo_full_i              => fifo_full_axi_clk,
    fifo_flags_fifo_full_o              => open,
    fifo_flags_fifo_empty_i             => fifo_empty_axi_clk,
    fifo_flags_fifo_empty_o             => open,
    fifo_flags_fifo_overflow_i          => fifo_overflow_latched,
    fifo_flags_fifo_overflow_o          => open,
    fifo_flags_fifo_underflow_i         => fifo_underflow_latched,
    fifo_flags_fifo_underflow_o         => open,
    fifo_flags_fifo_reset_o             => aximm_fifo_reset_req,
    fifo_size_i(31 downto 24)           => std_logic_vector(to_unsigned(c_data_width_mult,8)),
    fifo_size_i(23 downto 0)            => std_logic_vector(to_unsigned(g_fifo_depth,24)),
    fifo_count_i                        => fifo_count_resized
  );


end architecture aximm_fifo_fpga_to_sw_1_0_arch;
