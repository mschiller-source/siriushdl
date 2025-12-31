--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   dsp_nci_spec_analyzer_engine_1_0
-- Created by: Matthew Schiller
-- Created on: October 24, 2023
-- Description: Accepts a streaming AXI packet with complex I/Q data
-- 1) Calculates X^2 to generate a power magnitude
-- 2) Applies a spectrum function to data with history data
-- ==> Functions supported: NCI (sum magnitudes for a power of 2 input FFT frames), finds the minimum over N packets, finds the maximum over N packets
-- ==> Configurable N (number of packets to operate over)
-- 3) Outputs data as an AXI stream.
-- 
--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library cern_general_cores;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use ieee.fixed_pkg.all;
use ieee.fixed_float_types.all;
use ieee.math_real.all;
use siriushdl.pkg_sirius_axi_def.all;

entity dsp_nci_spec_analyzer_engine_1_0 is
  generic (
    g_is_xilinx                 : boolean := false;
    g_accum_width               : integer := 52;
    g_max_cells                 : integer := 8192;
    g_use_external_tvalidate    : boolean := true;
    g_out_buffer_depth          : integer := 1024; -- if buffer is 0, the output will not be true AXI, but instead a streaming interface and a "wait" type interface on tready.
    g_use_tid                   : boolean := false;
    g_use_tuser                 : boolean := false;
    g_use_tdest                 : boolean := false

    );
  
  port(
    i_clk                       : in std_logic;
    i_clk_div3                  : in std_logic;
    i_reset                     : in std_logic;

    i_worker_axis               : in t_axi_s_c_to_w;    -- Tstart must exist!  Tdata Input width is assumed to be even, and that I is Upper half and Q is Lower half.  Eg Typical is I=31:16 and Q=15:00.
    i_tvalid_validated          : in std_logic;         -- externally we'll do i_worker_axis.tvalid and or_reduce(o_worker_axis.tready), to sure that the input to these blocks stay's in lock step with each other, when g_use_external_tvalidate=true
    o_worker_axis               : out t_axi_s_w_to_c;   
    

      -- Controller [master] output port (to workers [slaves])
    o_controller_axis           : out t_axi_s_c_to_w;
    i_controller_axis           : in t_axi_s_w_to_c;


    i_function_select           : in unsigned(3 downto 0);
    i_packets_per_output        : in unsigned(31 downto 0);  -- 0 disables the NCI block
    i_updated_config            : in std_logic;

    o_meta_fifo_ovf             : out std_logic;
    o_meta_fifo_uf              : out std_logic;
    o_data_fifo_ovf             : out std_logic;
    o_out_fifo_ovf              : out std_logic;
    o_data_fifo_uf              : out std_logic;
    o_packet_too_long_error     : out std_logic

  );
end entity dsp_nci_spec_analyzer_engine_1_0;

architecture dsp_nci_spec_analyzer_engine_1_0_arch of dsp_nci_spec_analyzer_engine_1_0 is
signal validated_tvalid       : std_logic;
signal tready_int             : std_logic;
constant c_out_tstrb_tkeep_length       : integer := integer(ceil(real(g_accum_width)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length.... 
signal buff_axis_to_logic     : t_axi_s_w_to_c;
signal logic_to_buffer_axis   : t_axi_s_c_to_w(tdata(g_accum_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(i_worker_axis.tid'length-1 downto 0),tuser(i_worker_axis.tuser'length-1 downto 0),tdest(i_worker_axis.tdest'length-1 downto 0));
signal logic_to_buffer_axis_d1: t_axi_s_c_to_w(tdata(g_accum_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(i_worker_axis.tid'length-1 downto 0),tuser(i_worker_axis.tuser'length-1 downto 0),tdest(i_worker_axis.tdest'length-1 downto 0));

signal data_to_multI          : signed((i_worker_axis.tdata'length/2)-1 downto 0);
signal data_to_multQ          : signed((i_worker_axis.tdata'length/2)-1 downto 0);

constant c_pipe_tstart_idx    : integer := 0;
constant c_pipe_tlast_idx     : integer := 1;
constant c_pipe_tuser_ridx    : integer := c_pipe_tlast_idx+1;
constant c_pipe_tuser_lidx    : integer := c_pipe_tuser_ridx + i_worker_axis.tuser'length-1;
constant c_pipe_tid_ridx      : integer := c_pipe_tuser_lidx+1;
constant c_pipe_tid_lidx      : integer := c_pipe_tid_ridx + i_worker_axis.tid'length-1;
constant c_pipe_tdest_ridx    : integer := c_pipe_tid_lidx+1;
constant c_pipe_tdest_lidx    : integer := c_pipe_tdest_ridx + i_worker_axis.tdest'length-1;
signal data_to_mult_pipe      : std_logic_vector(c_pipe_tdest_lidx downto 0);
signal data_from_mult_pipe    : std_logic_vector(c_pipe_tdest_lidx downto 0);
signal data_from_mult_valid   : std_logic;
signal data_from_mult         : signed(data_to_multI'length*2 downto 0);
signal data_from_mult_unsigned: unsigned(data_from_mult'length-2 downto 0);

constant c_ram_byte_enable    : std_logic_vector((g_accum_width+7)/8-1 downto 0)  := (others => '1');
constant c_ram_data_zeros     : std_logic_vector(g_accum_width-1 downto 0)        := (others => '0');


signal ram_rd_address         : unsigned(f_log2_ceil(g_max_cells)-1 downto 0) := (others => '0');
signal ram_wr_address         : unsigned(f_log2_ceil(g_max_cells)-1 downto 0) := (others => '0');
signal ram_write_enable       : std_logic;
signal ram_wr_address_d1      : unsigned(f_log2_ceil(g_max_cells)-1 downto 0) := (others => '0');
signal ram_write_enable_d1    : std_logic;
signal ram_read_data          : unsigned(g_accum_width-1 downto 0);
signal ram_read_data_d5       : unsigned(g_accum_width-1 downto 0);
signaL ram_read_data_d6       : unsigned(g_accum_width-1 downto 0);
signal cur_target_frame_cnt   : integer range 0 to 2147483647;
signal cur_target_frame_cnt_d2: integer range 0 to 2147483647;
signal cur_func               : integer range 0 to 15;
signal cur_func_d2            : integer range 0 to 15;
signal cur_func_d3            : integer range 0 to 15;
signal cur_func_d4            : integer range 0 to 15;
signal cur_func_d5            : integer range 0 to 15;
signal cur_func_d6            : integer range 0 to 15;

signal latched_update_config  : std_logic;
signal use_ram_data           : std_logic;
signal use_ram_data_d4        : std_logic;
signal use_ram_data_d5        : std_logic;
signal use_ram_data_d6        : std_logic;
signal output_data_to_axi     : std_logic;
signal output_data_to_axi_d4  : std_logic;
signal reset_frame_cnt        : std_logic;
signal frame_cnt              : integer range 0 to 2147483647;
signal validated_tvalid_d1    : std_logic;
signal tstart_d1              : std_logic;
signal output_data_to_axi_d5  : std_logic;
signal output_data_to_axi_d6  : std_logic;
signal reset_dsp_clk          : std_logic;
begin

-- Generate a reset on the dsp clock
data_double_reg : entity cern_general_cores.gc_sync_register
  generic map(
    g_no_timing => FALSE,
    g_width   => 1
  ) 
  port map(
    clk_i     => i_clk,
    rst_n_a_i => '1', -- don't reset these
    d_i(0)    => i_reset,
    q_o(0)    => reset_dsp_clk
  ) ;



validated_tvalid <= i_tvalid_validated when g_use_external_tvalidate else (i_worker_axis.tvalid and tready_int );
o_worker_axis.tready <= tready_int;
tready_int <= buff_axis_to_logic.tready; -- this bypasses a few stages of logic, but the buffer is set to be "non" axi mode, so that should be fine.


 
data_to_multI                                                       <= signed(i_worker_axis.tdata(i_worker_axis.tdata'length-1 downto i_worker_axis.tdata'length/2));
data_to_multQ                                                       <= signed(i_worker_axis.tdata((i_worker_axis.tdata'length/2)-1 downto 0));
data_to_mult_pipe(c_pipe_tstart_idx)                                <= i_worker_axis.tstart;
data_to_mult_pipe(c_pipe_tlast_idx)                                 <= i_worker_axis.tlast;
data_to_mult_pipe(c_pipe_tuser_lidx downto c_pipe_tuser_ridx)       <= i_worker_axis.tuser;
data_to_mult_pipe(c_pipe_tid_ridx downto c_pipe_tid_lidx)           <= i_worker_axis.tid;
data_to_mult_pipe(c_pipe_tdest_ridx downto c_pipe_tdest_lidx)       <= i_worker_axis.tdest;

-- Find the complex magnitude by multiplying A * conj(A)
complex_mult_inst : entity siriushdl.math_complex_mult_1_0
  generic map(
    g_is_xilinx    => g_is_xilinx,
    g_inputA_width => data_to_multI'length,
    g_inputB_width => data_to_multQ'length,
    g_conjB        => True,
    g_pipe_width   => data_to_mult_pipe'length
  )
  port map(
    i_clk        => i_clk,
    i_dataA_real => data_to_multI,
    i_dataA_imag => data_to_multQ,
    i_dataB_real => data_to_multI,
    i_dataB_imag => data_to_multQ,
    i_data_valid => validated_tvalid,
    i_pipe       => data_to_mult_pipe,
    o_data_real  => data_from_mult,
    o_data_imag  => open,  -- if complex conj worked right, the imaginiary should always be zero.
    o_data_valid => data_from_mult_valid,
    o_pipe       => data_from_mult_pipe
  );
data_from_mult_unsigned <= unsigned(std_logic_vector(data_from_mult(data_from_mult'length-2 downto 0))); -- chop off the top bit that shouldn't be needed as sign is always positive.

-- While the Complex Mult is processing in the pipeline line we want to read the previous data from the ram
-- we may or may not use that data, depending on mode of operation
read_ram_proc : process(i_clk)
begin
  if rising_edge(i_clk) then
    if validated_tvalid='1' then
      if i_worker_axis.tstart='1' then
        ram_rd_address                <= to_unsigned(0,ram_rd_address'length); -- address pipe delay is 1 compared to the input
        o_packet_too_long_error       <= '0';
      else
        ram_rd_address                <= ram_rd_address + 1;
      end if;
      if ram_rd_address=g_max_cells-1 then
        if i_worker_axis.tlast='0' and i_worker_axis.tstart='0' then
          o_packet_too_long_error     <= '1';
        end if;
      end if;
    end if;
    if reset_dsp_clk='1' then
      o_packet_too_long_error         <= '0';
    end if;
  end if;
end process read_ram_proc;


ram_inst : entity siriushdl.dual_port_memory_1_0
  generic map(
    g_data_width               => g_accum_width,
    g_size                     => g_max_cells,
    g_reg_inputs_clka          => True,
    g_reg_outputs_clka         => True,
    g_reg_inputs_clkb          => True,
    g_reg_outputs_clkb         => True,
    g_with_byte_enable         => False,
    g_addr_conflict_resolution => "read_first", -- we are using in simple dual port mode so this shouldn't matter
    g_init_file                => "",
    g_dual_clock               => False,
    g_fail_if_file_not_found   => False
  )
  port map(
    i_clkA                   => i_clk,
    i_resetA                 => reset_dsp_clk,
    i_byte_write_enable_clkA => c_ram_byte_enable,   --use portA as read port
    i_write_enable_clkA      => '0',
    i_address_clkA           => ram_rd_address,  -- ram pipe delay is 3 cycles
    i_wr_data_clkA           => c_ram_data_zeros,
    unsigned(o_rd_data_clkA) => ram_read_data,
    i_clkB                   => i_clk,
    i_resetB                 => reset_dsp_clk,
    i_byte_write_enable_clkB => c_ram_byte_enable, -- use portB as write port
    i_write_enable_clkB      => ram_write_enable_d1,
    i_address_clkB           => ram_wr_address_d1,
    i_wr_data_clkB           => logic_to_buffer_axis_d1.tdata,
    o_rd_data_clkB           => open
  );

specfunction_proc : process (i_clk)


begin
  if rising_edge(i_clk) then
    if i_updated_config='1'  and latched_update_config='0' then
      latched_update_config   <= '1';
    end if;

    -- in phase 0 we prep some signals
    reset_frame_cnt           <= '0';
    
    if validated_tvalid='1' and i_worker_axis.tstart='1' then
      -- it's the start of a new frame, we need to decide if we are using the current ram data to calculate an output or not.
      if latched_update_config='1' then
        cur_target_frame_cnt  <= to_integer(i_packets_per_output(30 downto 0));
        cur_func              <= to_integer(i_function_select);
        reset_frame_cnt       <= '1';
        latched_update_config <= '0';
      end if;
    end if;

    validated_tvalid_d1       <= validated_tvalid;
    tstart_d1                 <= i_worker_axis.tstart;
    cur_target_frame_cnt_d2   <= cur_target_frame_cnt;
    cur_func_d2               <= cur_func;
    if validated_tvalid_d1='1' and tstart_d1='1' then
      if reset_frame_cnt='1' then
        frame_cnt             <= 1;
      elsif frame_cnt=cur_target_frame_cnt then
        frame_cnt             <= 1;
      else
        frame_cnt             <= frame_cnt+1;
      end if;
    end if;

    -- Phase 2: Calculate flags!
    cur_func_d3               <= cur_func_d2;
    if frame_cnt=1 then
      use_ram_data            <= '0';
    else
      use_ram_data            <= '1';
    end if;
    if frame_cnt=cur_target_frame_cnt_d2 and cur_target_frame_cnt_d2/=0 then
      output_data_to_axi      <= '1';
    else
      output_data_to_axi      <= '0';
    end if;

    --phase 3:
    -- The multiplier is pipe delay 4, so we need one more cycle of delay here
    cur_func_d4               <= cur_func_d3;
    cur_func_d5               <= cur_func_d4;
    cur_func_d6               <= cur_func_d5;
    use_ram_data_d4           <= use_ram_data;
    use_ram_data_d5           <= use_ram_data_d4;
    use_ram_data_d6           <= use_ram_data_d5;
    ram_read_data_d5          <= ram_read_data;
    ram_read_data_d6          <= ram_read_data_d5;
    output_data_to_axi_d4     <= output_data_to_axi;
    output_data_to_axi_d5     <= output_data_to_axi_d4;
    output_data_to_axi_d6     <= output_data_to_axi_d5;

    --phase 4:
    -- Here we can start implementing the actual function
    logic_to_buffer_axis.tvalid     <= output_data_to_axi_d6 and data_from_mult_valid;
    logic_to_buffer_axis.tstart     <= data_from_mult_pipe(c_pipe_tstart_idx);
    logic_to_buffer_axis.tlast      <= data_from_mult_pipe(c_pipe_tlast_idx);
    logic_to_buffer_axis.tuser      <= data_from_mult_pipe(c_pipe_tuser_lidx downto c_pipe_tuser_ridx);
    logic_to_buffer_axis.tid        <= data_from_mult_pipe(c_pipe_tid_lidx downto c_pipe_tid_ridx);
    logic_to_buffer_axis.tdest      <= data_from_mult_pipe(c_pipe_tdest_lidx downto c_pipe_tdest_ridx);
    if data_from_mult_valid='1' then
      if data_from_mult_pipe(c_pipe_tstart_idx)='1' then
        ram_wr_address              <= to_unsigned(0,ram_wr_address'length);
      else
        ram_wr_address              <= ram_wr_address + 1;
      end if;
    end if;
    ram_write_enable                <= data_from_mult_valid;
    case cur_func_d6 is
      when 0 => -- Decimate Just pass the data out every N packets.
        logic_to_buffer_axis.tdata  <= std_logic_vector(resize(data_from_mult_unsigned,g_accum_width));
        ram_write_enable            <= '0'; -- don't bother writing
      when 1 => --Implement NCI
        if use_ram_data_d6='1' then
          logic_to_buffer_axis.tdata<= std_logic_vector(data_from_mult_unsigned+ram_read_data_d6);
        else
          logic_to_buffer_axis.tdata<= std_logic_vector(resize(data_from_mult_unsigned,g_accum_width));
        end if;
      when 2 => -- implement maximum;
        if use_ram_data_d6='1' then
          logic_to_buffer_axis.tdata <= (others => '0');
          logic_to_buffer_axis.tdata(data_from_mult_unsigned'length-1 downto 0) <= std_logic_vector(maximum(data_from_mult_unsigned,unsigned(ram_read_data_d6(data_from_mult_unsigned'length-1 downto 0))));
        else
          logic_to_buffer_axis.tdata<= std_logic_vector(resize(data_from_mult_unsigned,g_accum_width));
        end if;
      when 3 =>
        if use_ram_data_d6='1' then
          logic_to_buffer_axis.tdata <= (others => '0');
          logic_to_buffer_axis.tdata(data_from_mult_unsigned'length-1 downto 0) <= std_logic_vector(minimum(data_from_mult_unsigned,unsigned(ram_read_data_d6(data_from_mult_unsigned'length-1 downto 0))));
        else
          logic_to_buffer_axis.tdata<= std_logic_vector(resize(data_from_mult_unsigned,g_accum_width));
        end if;      
      when others =>
        report "Unexpected function" severity failure;
        null;
    end case;

    -- phase 5... Pipeline stuff so Quartus can do it's timing magic.
    logic_to_buffer_axis_d1 <= logic_to_buffer_axis;
    ram_write_enable_d1     <= ram_write_enable;
    ram_wr_address_d1       <= ram_wr_address;
    if reset_dsp_clk='1' then
      latched_update_config       <= '0';
      logic_to_buffer_axis.tvalid <= '0';
      ram_write_enable_d1         <= '0';
      ram_write_enable            <= '0';
      output_data_to_axi          <= '0';
      reset_frame_cnt             <= '1';
    end if;

  end if;
end process specfunction_proc;      


      
axis_buffer_gen : if g_out_buffer_depth>0 generate
  axis_buffer_inst : entity siriushdl.axis_buffer_1_0
    generic map(
      g_data_buffsize           => g_out_buffer_depth,
      g_meta_buffsize           => 16,
      g_data_almost_full_thresh => 16,
      g_meta_almost_full_thresh => 8,
      g_axi_mode_input          => false,
      g_axi_mode_output         => True,
      g_tstart_exists           => true,
      g_packet_mode             => false,
      g_max_packet_size         => 16384,
      g_use_meta_fifo           => true,
      g_use_tid                 => g_use_tid,
      g_use_tuser               => g_use_tuser,
      g_use_tdest               => g_use_tdest,
      g_async_fifo              => true
    )
    port map(
      i_axis_wclk     => i_clk,
      i_axis_wreset   => reset_dsp_clk,
      i_w00_axis      => logic_to_buffer_axis_d1,
      o_w00_axis      => buff_axis_to_logic,
      o_meta_fifo_ovf => o_meta_fifo_ovf,
      o_data_fifo_ovf => o_data_fifo_ovf,
      i_axis_cclk     => i_clk_div3,
      i_axis_creset   => i_reset,
      o_c00_axis      => o_controller_axis,
      i_c00_axis      => i_controller_axis,
      o_out_fifo_ovf  => o_out_fifo_ovf,
      o_data_fifo_uf  => o_data_fifo_uf,
      o_meta_fifo_uf  => o_meta_fifo_uf,
      i_read_packet   => '1'
    );
else generate
  assert false report "Must have non zero buffer" severity failure;
  o_meta_fifo_ovf <= '0';
  o_data_fifo_ovf <= '0';
  o_out_fifo_ovf  <= '0';
  o_data_fifo_uf  <= '0';
  o_meta_fifo_uf  <= '0';
  buff_axis_to_logic  <= i_controller_axis;
  o_controller_axis   <= logic_to_buffer_axis_d1;
end generate;

end architecture dsp_nci_spec_analyzer_engine_1_0_arch;