--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_fft_stage_1_0 (Submodule of math_fft_wb)
-- Created by: Matthew Schiller
-- Created on: October 16, 2025
-- Description: Implements a DIF Pipeline FFT stage using a quad port input ram and optionally 2x input busses
-- When operating with 2x busses it's assumed that the previous stage is providing data and therefore addressing will be based on
-- the previous fft stage, eg If this is stage 7, the current FFT is 128.  The previous stage would be a 256 FFT
-- Data is assumed to arrive in the following order:
-- DatainA - 000 001 002 003 .. 127
-- DatainB - 128 129 130 131 .. 255
-- 
-- Out of the Quad port ram we'll read in the following fashion
-- Data_from_ramA -- 000 001 ... 063 128 129 .. 191
-- Data_fram_ramB -- 064 065 ... 127 192 192 .. 255

-- In parallel with data from ram, the twiddle rom will be read

-- The resulting data will be presented to the butterfly, and the resulting data will be presented to the output

-- Since this block assumes that multiple parallel paths are executing groups of 2 channels will share a twiddle memory by generateing a larger size memory.
-- Channel 0 coefficients and channel 1 coefficients will thus both be in the memory (upper/lower half), this increases the number of stages that will target blockram and therefore decreases register usage.

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use siriushdl.math_fft_pkg_1_0.all;
use siriushdl.dbe_subband_generator_pkg_1_0.all;
entity math_fft_stage_1_0 is
    generic (
        g_is_xilinx               : boolean := false; -- When true= a Xilinx (versal) is targeted, when false = an Intel AgileX is targeted
        g_buf_size                : integer := 0;    -- The buffer can be larger than the minimum required, note the buffer will never be smaller than the 2**(g_stage_num+2)
        g_stage_num               : integer := 8;     -- Indicates the size of the input data to this block
        g_scale_sched_bit         : integer := 8;
        g_fft_size                : integer := 14;    -- g_fft_size is the full fft size including a potential down stream parallel stage -- @suppress "Unused generic: g_fft_size is not used in siriushdl.math_fft_stage_1_0(math_fft_stage_1_0_arch)"
                                                      -- Therefore when g_wb_factor=16 and g_fft_size=14, this block will create 1 stage of a 512 FFT and g_stage_num should be
                                                      -- between 8 and 0
                                                      -- parallel fft is assumed to be size g_wb_factor*2, typically a 32 cell FFT, which occurs after this block. 

        g_first_stage             : boolean := false;  -- In the first stage the two input busses are treated as just a wide input bus, eg when g_wb_factor=16, bus xa is samples 0-15, and xb is samples 16-31 (instead of skipping later in the data)
        g_do_ifftshift            : boolean := false;
        g_data_in_width           : integer := 18;    -- Bit width for real/imag parts
        g_data_out_width          : integer := 18;
        g_twiddle_width           : integer := 18;    -- Twiddle factor width
        g_bits_to_round_off       : integer := 0;     -- extra shifting at compile time 
        g_do_ifft                 : boolean := false;
        g_do_rounding             : boolean := True;
        g_do_saturation           : boolean := True;

        g_wb_factor               : integer := 16      -- Number of parallel Inputs, must be even, valid values are 2,4,8,16,32.
    );
    port (
        i_clk                     : in  std_logic;
        i_reset                   : in  std_logic;

        -- This block features two inputs Xa and Xb which are seperated in time
        -- [designed to be the output of the previous stage or an external buffer]
        -- the Xa input will have data samples 0 => 2**(g_stage_num+1)-1 
        -- while the Xb input will have data samples 2**(g_stage_num+1) => 2**(g_stage_num+2)-1
        -- Therefore when g_stage_num=8, g_wb_factor=16
        -- The Xa channel will start with either partial fft results or timedomain (depending on stage)
        -- If Stagenum=8 was the first stage
        -- xa would contain time domain samples 0-8191 (arriving in 512 clocks with time domain samples 0-15,16-31, etc arriving each clock)
        -- xb would contain time domain samples 8192-16383

        i_xa_real                 : in  signed_array(g_wb_factor-1 downto 0)(g_data_in_width-1 downto 0);
        i_xa_imag                 : in  signed_array(g_wb_factor-1 downto 0)(g_data_in_width-1 downto 0);
        i_xb_real                 : in  signed_array(g_wb_factor-1 downto 0)(g_data_in_width-1 downto 0);
        i_xb_imag                 : in  signed_array(g_wb_factor-1 downto 0)(g_data_in_width-1 downto 0);

        i_data_valid              : in std_logic;
        i_data_start              : in std_logic; -- typically '1' on the first sample of the full FFT (eg timedomain sample 0), but pipelined through to down stream blocks
                                                  -- Initializes the stage counters to ensure we know where we are in the data.
        i_data_last               : in std_logic;                                          
        i_scale_sched             : in std_logic_vector(15 downto 0); --- We will pipeline this through, but only allowing it to change on samples with i_data_start='1', we'll use the top bit and allow the rest to come out the block.
        
        
        o_ya_real                 : out  signed_array(g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
        o_ya_imag                 : out  signed_array(g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
        o_yb_real                 : out  signed_array(g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
        o_yb_imag                 : out  signed_array(g_wb_factor-1 downto 0)(g_data_out_width-1 downto 0);
        o_data_valid              : out std_logic;
        o_data_start              : out std_logic;
        o_data_last               : out std_logic;
        o_scale_sched             : out std_logic_vector(15 downto 0);

        o_sample_loss             : out std_logic;
        o_math_overflow           : out std_logic
        
    );
end entity math_fft_stage_1_0;

architecture math_fft_stage_1_0_arch of math_fft_stage_1_0 is

constant c_buf_size           : integer := sel_a_b(g_stage_num<=3,7,maximum(g_buf_size,g_stage_num+3));-- when we are at a low stage, we have to write for multiple meta fifo writes to optimisze reads of the meta fifo, there fore the data buffer must be a minimum size.
signal ram_wr_addressa        : unsigned(c_buf_size-1 downto 0);
signal ram_wr_addressb        : unsigned(c_buf_size-1 downto 0);


signal wr_dataA               : std_logic_vector((g_data_in_width*g_wb_factor*2)+1 downto 0); 
signal wr_dataB               : std_logic_vector((g_data_in_width*g_wb_factor*2)+1 downto 0); 


signal data_wren              : std_logic;


signal meta_fifo_wren         : std_logic;
constant c_meta_width         : integer := c_buf_size-g_stage_num-1; --sel_a_b(g_first_stage,c_buf_size-g_stage_num-1,c_buf_size-g_stage_num);

signal cur_scale_schedule_in  : std_logic_vector(15 downto 0);


signal meta_fifo_wrdata       : std_logic_vector(c_meta_width-1 downto 0);
signal meta_fifo_wrdata_with_scalesched : std_logic_vector(c_meta_width+15 downto 0);

signal meta_fifo_read         : std_logic;
signal meta_fifo_rdata        : std_logic_vector(c_meta_width-1 downto 0);
signal meta_fifo_rdata_with_scalesched : std_logic_vector(c_meta_width+15 downto 0);
signal scale_sched_post_meta_fifo : std_logic_vector(15 downto 0);
signal meta_fifo_rdata_valid  : std_logic;
signal meta_fifo_empty        : std_logic;
signal rd_dataA               : std_logic_vector((g_data_in_width*g_wb_factor*2)+1 downto 0); 
signal rd_dataB               : std_logic_vector((g_data_in_width*g_wb_factor*2)+1 downto 0);
--signal scale_enable_to_bf     : std_logic;
signal butterfly_pipe_in      : std_logic_vector(1+16 downto 0);

signal read_buf_valid         : std_logic;
signal twiddleI               : signed_array(g_wb_factor-1 downto 0)(g_twiddle_width-1 downto 0);
signal twiddleQ               : signed_array(g_wb_factor-1 downto 0)(g_twiddle_width-1 downto 0);
signal twiddle_addr           : unsigned(g_stage_num-1 downto 0);
signal ram_rd_addressa        : unsigned(c_buf_size-1 downto 0);
signal ram_rd_addressb        : unsigned(c_buf_size-1 downto 0);

signal y_data_valid           : std_logic_vector(g_wb_factor-1 downto 0);
signal bf_saturated           : std_logic_vector(4*g_wb_factor-1 downto 0);
signal butterfly_pipe_out     : slv_array(g_wb_factor-1 downto 0)(1+16 downto 0);

type t_fft_stage_state is (idle,readfifo,processfftA,processfftB);
signal fft_stage_state        : t_fft_stage_state;
signal ram_readpipe           : std_logic_vector(3 downto 0);
signal ram_scale_sched_pipe   : slv_array(3 downto 0)(15 downto 0);
constant c_meta_fifo_size     : integer := 32;
signal meta_fifo_count        : unsigned(f_log2_ceil(c_meta_fifo_size) downto 0);



begin
assert g_wb_factor=2 or g_wb_factor=4 or g_wb_factor=8 or g_wb_factor=16 or g_wb_factor=32 report "Only wb factor=2,4,8,16, or 32 are supported" severity Failure;


  packet_write_proc : process (i_clk)
  variable baseaddr  : unsigned(c_buf_size-1 downto 0);
  begin
    if rising_edge(i_clk) then
      o_sample_loss                                                                                         <= '0';
      --wr_dataA(wr_dataA'length-1)                                                                           <= i_scale_en;
      if g_do_ifftshift and g_do_ifft and g_first_stage then
        -- when FFTshifting,we need to detect the start and the end AFTER the swap
        -- so we use the baseaddr to determine if this is the start or end
        -- on writes the flags will actually be in the middle of the data
        wr_dataA(wr_dataA'length-2)                                                                           <= '0';
        wr_dataB(wr_dataB'length-1)                                                                           <= '0';   
        if baseaddr(g_stage_num downto 0) = (2**(g_stage_num)) then
          wr_dataA(wr_dataA'length-1)                                                                         <= '1'; --start
        else
          wr_dataA(wr_dataA'length-1)                                                                         <= '0';
        end if;
        if baseaddr(g_stage_num downto 0) = (2**(g_stage_num))-2 then
          wr_dataB(wr_dataB'length-2)                                                                         <= '1'; --last
        else
          wr_dataB(wr_dataB'length-2)                                                                         <= '0';
        end if;
      else
        wr_dataA(wr_dataA'length-1)                                                                           <= i_data_start;  -- we know the start flag should always correpond with the A input
        wr_dataA(wr_dataA'length-2)                                                                           <= '0';
        wr_dataB(wr_dataB'length-1)                                                                           <= '0';
        wr_dataB(wr_dataB'length-2)                                                                           <= i_data_last;   -- we know the last flag should always correpond with the B input
      end if;
      data_wren                                                                                             <= i_data_valid;
      for idx in 0 to g_wb_factor-1 loop
        wr_dataA(idx*2*g_data_in_width+(2*g_data_in_width)-1 downto idx*2*g_data_in_width+g_data_in_width)  <= std_logic_vector(i_xa_real(idx));
        wr_dataA(idx*2*g_data_in_width+(g_data_in_width)-1 downto idx*2*g_data_in_width)                    <= std_logic_vector(i_xa_imag(idx));
        wr_dataB(idx*2*g_data_in_width+(2*g_data_in_width)-1 downto idx*2*g_data_in_width+g_data_in_width)  <= std_logic_vector(i_xb_real(idx));
        wr_dataB(idx*2*g_data_in_width+(g_data_in_width)-1 downto idx*2*g_data_in_width)                    <= std_logic_vector(i_xb_imag(idx));        
      end loop;
      -- In the example of g_stage_num=8, we know data will arrive over 512 clocks, eg 0-511
      -- Because data arrived for 512-1023 simulatanously on the B bus, we need to skip to sample 1024 for the A bus at this point

      if i_data_valid='1' then
        if i_data_start='1' then
          -- This sample is the start of data which we assume is the start of the largest FFT 
          -- To ensure we do things properly we'll use that to initialize the buffer to zero, but in practice that should always be true already due to reset or the fact that the previous fft completed
          if baseaddr(g_stage_num downto 0)/=0 then
            -- we only check that we've received a partial fft properly
            -- this means it's technically possible samples were still lost, but much less likely to be an uncaught error
            -- But because the fifo isn't a multiple of the fftsize necessarily, this is really the best we can do.
            o_sample_loss                                                                                   <= '1';
          end if;
          baseaddr(g_stage_num downto 0)                                                                    := (others => '0');
          cur_scale_schedule_in                                                                             <= i_scale_sched;
        end if;
      end if;
      if g_first_stage then
        if g_do_ifftshift and g_do_ifft and g_first_stage then
          if baseaddr(g_stage_num downto 0)<(2**(g_stage_num)) then
            --write the negative frequency
            ram_wr_addressa                                                                                 <= baseaddr+(2**(g_stage_num));
            ram_wr_addressb                                                                                 <= baseaddr+1+(2**(g_stage_num));
          else
            --write the postive frequency
            ram_wr_addressa                                                                                 <= baseaddr-(2**(g_stage_num));
            ram_wr_addressb                                                                                 <= baseaddr+1-(2**(g_stage_num));
          end if;
        else
          ram_wr_addressa                                                                                   <= baseaddr;
          ram_wr_addressb                                                                                   <= baseaddr+1;
        end if;
      else
        ram_wr_addressa                                                                                     <= baseaddr;
        ram_wr_addressb                                                                                     <= baseaddr + to_unsigned(2**(g_stage_num+1), ram_wr_addressb'length);
      end if;
      meta_fifo_wren                                                                                        <= '0';
      if i_data_valid='1' then

        if g_first_stage then
          if baseaddr(g_stage_num downto 0)=0 then
            -- capture the upper address bits at the start of an fft
            meta_fifo_wrdata                                                                                <= std_logic_vector(baseaddr(baseaddr'length-1 downto baseaddr'length-c_meta_width));
          end if;
          if baseaddr(g_stage_num downto 0)=((2**(g_stage_num+1))-2) then
            -- enough data to start processing is available send the address to the read size 
            meta_fifo_wren                                                                                  <= '1';
          end if;
          baseaddr                                                                                          := baseaddr + 2;
        else
          if baseaddr(g_stage_num downto 0)=0 then
            meta_fifo_wrdata                                                                                <= std_logic_vector(baseaddr(baseaddr'length-1 downto baseaddr'length-c_meta_width));
          end if;
          if baseaddr(g_stage_num downto 0)=((2**(g_stage_num+1))-1) then
            meta_fifo_wren                                                                                  <= '1';
            baseaddr                                                                                        := baseaddr + 1 + 2**(g_stage_num+1); -- set up for the next fft in.
          else
            baseaddr                                                                                        := baseaddr + 1;
          end if;
        end if;
      end if;
      if i_reset='1' then
        ram_wr_addressa                                                                                     <= (others => '0');
        ram_wr_addressb                                                                                     <= to_unsigned(2**(g_stage_num+1), ram_wr_addressb'length);
        baseaddr                                                                                            := (others => '0');
        o_sample_loss                                                                                       <= '0';
      end if;
    end if;
  end process packet_write_proc;
  
  meta_fifo_wrdata_with_scalesched <= cur_scale_schedule_in & meta_fifo_wrdata;

  meta_fifo_inst : entity work.fifo_sync_1_0
    generic map(
      g_data_width             => meta_fifo_wrdata_with_scalesched'length,
      g_pipe_width             => 1,
      g_size                   => c_meta_fifo_size,
      g_show_ahead             => false,
      g_almost_empty_threshold => 4,
      g_almost_full_threshold  => 4
    )
    port map(
      i_clk            => i_clk,
      i_reset          => i_reset,
      i_wr_data        => meta_fifo_wrdata_with_scalesched,
      i_wren           => meta_fifo_wren,
      i_rden           => meta_fifo_read,
      i_rd_pipe        => "0",
      o_rd_data        => meta_fifo_rdata_with_scalesched,
      o_rddata_valid   => meta_fifo_rdata_valid,
      o_rd_pipe        => open,
      o_empty          => meta_fifo_empty,
      o_full           => open,
      o_almost_empty   => open,
      o_almost_full    => open,
      o_count          => meta_fifo_count,
      o_fifo_overflow  => open,
      o_fifo_underflow => open
    );
  meta_fifo_rdata <= meta_fifo_rdata_with_scalesched(c_meta_width-1 downto 0);
  scale_sched_post_meta_fifo <= meta_fifo_rdata_with_scalesched(meta_fifo_rdata_with_scalesched'length-1 downto c_meta_width);

  



rd_address_proc : process(i_clk)
variable baseaddr             : unsigned(c_buf_size-1 downto 0);
variable next_base_addr       : unsigned(c_buf_size-1 downto 0);
variable next_base_addr_valid : std_logic;
variable waiting_for_next_base: std_logic;
begin
  if rising_edge(i_clk) then
    meta_fifo_read        <= '0';
    ram_readpipe          <= ram_readpipe(ram_readpipe'length-2 downto 0) & '0';
    ram_scale_sched_pipe(ram_scale_sched_pipe'length-1 downto 1)  <= ram_scale_sched_pipe(ram_scale_sched_pipe'length-2 downto 0); -- don't drive line 0 as it's a latch below.

    if meta_fifo_rdata_valid='1' then
      next_base_addr        := (others => '0');
      next_base_addr(next_base_addr'length-1 downto next_base_addr'length-meta_fifo_rdata'length)        := unsigned(meta_fifo_rdata);
      next_base_addr_valid  := '1';
      waiting_for_next_base := '0';
    end if;

    case fft_stage_state is
      when idle =>
        -- at startup we slowly start the pipeline.
        if (meta_fifo_empty='0' and g_stage_num>2) or meta_fifo_count>=4 then
          meta_fifo_read        <= '1';
          waiting_for_next_base := '1';
          fft_stage_state       <= readfifo;
        end if;
      when readfifo =>
        if next_base_addr_valid='1' then
          baseaddr              := next_base_addr;
          next_base_addr_valid  := '0';
          if g_first_stage then
            fft_stage_state     <= processfftB;
          else
            fft_stage_state     <= processfftA;
          end if;
        end if;
        if waiting_for_next_base='0' and next_base_addr_valid='0' and meta_fifo_empty='0' then
          meta_fifo_read          <= '1';
          waiting_for_next_base   := '1';
        end if;        
      when processfftA =>
        assert g_first_stage=false report "We don't expect to use this in the first stage" severity failure;
        -- in all but the first stage, we need to process 2x output ffts as meta wren's
        -- This is a consquence of the way data arrives at subsquent stages
        ram_readpipe(0)         <= '1';
        if baseaddr(twiddle_addr'length-1 downto 0)=0 then
          ram_scale_sched_pipe(0) <= scale_sched_post_meta_fifo;
        end if;
        twiddle_addr            <= baseaddr(twiddle_addr'length-1 downto 0);
        ram_rd_addressa         <= baseaddr;
        ram_rd_addressb         <= baseaddr + 2**(g_stage_num);
        if baseaddr(g_stage_num-1 downto 0) = (2**(g_stage_num)-1) then
          -- set up for the next FFT in the series
          baseaddr              := baseaddr + 1 + 2**(g_stage_num);
          fft_stage_state       <= processfftB;
        else
          baseaddr              := baseaddr + 1;
        end if;
        if waiting_for_next_base='0' and next_base_addr_valid='0' and meta_fifo_empty='0' then
          meta_fifo_read          <= '1';
          waiting_for_next_base   := '1';
        end if;
      when processfftB =>
        ram_readpipe(0)         <= '1';
        twiddle_addr            <= baseaddr(twiddle_addr'length-1 downto 0);
        ram_rd_addressa         <= baseaddr;
        ram_rd_addressb         <= baseaddr + 2**(g_stage_num);
        if baseaddr(twiddle_addr'length-1 downto 0)=0 and g_first_stage then
          ram_scale_sched_pipe(0) <= scale_sched_post_meta_fifo;
        end if;
        if baseaddr(g_stage_num-1 downto 0) = (2**(g_stage_num)-1) then -- this run is done!
          if next_base_addr_valid='1' then
            baseaddr              := next_base_addr;
            next_base_addr_valid  := '0';
            if g_first_stage=false then
              -- go back to processFFTA
              fft_stage_state     <= processfftA;
            end if;
          else
            -- No data is available yet, we might need to add some pauses
            if waiting_for_next_base='1' then
              fft_stage_state     <= readfifo;
            else
              fft_stage_state     <= idle;
            end if;
          end if;
        else
          -- let's keep iterating through the data we've got!
          baseaddr                := baseaddr+1;
        end if;

        if waiting_for_next_base='0' and next_base_addr_valid='0' and meta_fifo_empty='0' then
          meta_fifo_read          <= '1';
          waiting_for_next_base   := '1';
        end if;

    end case;

    if i_reset='1' then
      fft_stage_state <= idle;
      next_base_addr_valid := '0';
      waiting_for_next_base := '0';
    end if;
  end if;
end process rd_address_proc;

read_buf_valid <= ram_readpipe(ram_readpipe'length-1);

  math_fft_quad_port_ram_1_0_inst : entity work.math_fft_quad_port_ram_1_0
  generic map(
    g_use_xilinx      => g_is_xilinx,
    g_data_width      => wr_dataA'length,
    g_addr_width      => c_buf_size 
  )
  port map(
    i_clk             => i_clk,
    i_read_addr_a     => ram_rd_addressa,
    i_read_addr_b     => ram_rd_addressb,
    i_write_addr_a    => ram_wr_addressa,
    i_write_addr_b    => ram_wr_addressb,
    i_data_a          => wr_dataA,
    i_data_b          => wr_dataB,
    i_we_a            => data_wren,
    i_we_b            => data_wren,
    o_q_a             => rd_dataA,
    o_q_b             => rd_dataB
  );


twiddle_gen       : for pidx in 0 to (g_wb_factor/2)-1 generate
begin
  math_fft_twiddle_rom_1_0_inst : entity work.math_fft_twiddle_rom_1_0
    generic map(
      g_twiddle_width => g_twiddle_width,
      g_do_ifft       => g_do_ifft,
      g_wb_factor     => g_wb_factor,
      g_coef_idx      => pidx,
      g_fft_size_log2 => g_stage_num
    )
    port map(
      i_clk          => i_clk,
      i_twiddle_addr => twiddle_addr,
      o_twiddleAI    => twiddleI(pidx*2),
      o_twiddleAQ    => twiddleQ(pidx*2),
      o_twiddleBI    => twiddleI(pidx*2+1),
      o_twiddleBQ    => twiddleQ(pidx*2+1)
    );
end generate twiddle_gen;

--butterfly_pipe_in(1) = tlast
--butterfly_pipe_in(0) = tstart 
butterfly_pipe_in         <= ram_scale_sched_pipe(ram_scale_sched_pipe'length-1)(15 downto 0) &(read_buf_valid and rd_dataB(rd_dataB'length-2)) & (read_buf_valid and rd_dataA(rd_dataA'length-1));
--scale_enable_to_bf        <= rd_dataA(rd_dataA'length-1);


fft_proc_generate : for pidx in 0 to g_wb_factor-1 generate
signal xa_real      : signed(g_data_in_width-1 downto 0);
signal xa_imag      : signed(g_data_in_width-1 downto 0);
signal xb_real      : signed(g_data_in_width-1 downto 0);
signal xb_imag      : signed(g_data_in_width-1 downto 0);
begin

  xa_real                 <= signed(rd_dataA(pidx*g_data_in_width*2+(2*g_data_in_width)-1 downto pidx*g_data_in_width*2+g_data_in_width));
  xa_imag                 <= signed(rd_dataA(pidx*g_data_in_width*2+(g_data_in_width)-1 downto pidx*g_data_in_width*2));
  xb_real                 <= signed(rd_dataB(pidx*g_data_in_width*2+(2*g_data_in_width)-1 downto pidx*g_data_in_width*2+g_data_in_width));
  xb_imag                 <= signed(rd_dataB(pidx*g_data_in_width*2+(g_data_in_width)-1 downto pidx*g_data_in_width*2));

  math_fft_butterfly_1_0_inst : entity work.math_fft_butterfly_1_0
    generic map(
      g_is_xilinx         => g_is_xilinx,
      g_data_width        => g_data_in_width,
      g_twiddle_width     => g_twiddle_width,
      g_altiq_format      => false,
      g_do_rounding       => g_do_rounding,
      g_do_saturation     => g_do_saturation,
      g_output_width      => g_data_out_width,
      g_bits_to_round_off => g_bits_to_round_off,
      g_pipe_width        => butterfly_pipe_in'length,
      g_do_dif            => True
    )
    port map(
      i_clk               => i_clk,
      i_reset             => i_reset,
      i_xa_real           => xa_real,
      i_xa_imag           => xa_imag,
      i_xb_real           => xb_real,
      i_xb_imag           => xb_imag,
      i_twiddleI          => twiddleI(pidx),
      i_twiddleQ          => twiddleQ(pidx),
      i_scale_en          => ram_scale_sched_pipe(ram_scale_sched_pipe'length-1)(g_scale_sched_bit),
      i_imag_real_n       => '0',
      i_data_valid        => read_buf_valid,
      i_pipe              => butterfly_pipe_in,
      o_ya_data_real      => o_ya_real(pidx),
      o_ya_data_imag      => o_ya_imag(pidx),
      o_yb_data_real      => o_yb_real(pidx),
      o_yb_data_imag      => o_yb_imag(pidx),
      o_imag_real_n       => open,
      o_data_valid        => y_data_valid(pidx),
      o_pipe              => butterfly_pipe_out(pidx),
      o_iq_sequence_error => open,
      o_saturated         => bf_saturated(pidx*4+3 downto pidx*4)
    );


end generate fft_proc_generate;

sat_out_proc : process (i_clk)
begin
  if rising_edge(i_clk) then
    o_math_overflow   <= '0';
    if unsigned(bf_saturated)>0 then
      o_math_overflow <= '1';
    end if;
  end if;
end process sat_out_proc;


o_data_valid  <= y_data_valid(0);
o_data_start  <= butterfly_pipe_out(0)(0);
o_data_last   <= butterfly_pipe_out(0)(1);
o_scale_sched <= butterfly_pipe_out(0)(17 downto 2);





end architecture math_fft_stage_1_0_arch;