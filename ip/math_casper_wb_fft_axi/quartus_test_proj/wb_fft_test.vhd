--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   wb_fft_test.vhd
-- Wraps the X_casper_wb_fft_axi to allow building of test builds.
-- will likely overmap the fpga I/O
--------------------------------------------------------------------------------
-- Copyright NRAO 12/7/2023
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


library siriushdl;
use siriushdl.pkg_sirius_def.all;
use siriushdl.pkg_sirius_axi_def.all;
use ieee.math_real.all;

entity wb_fft_test is
  Port
  (
    i_ref_clk                   : in std_logic;
    i_in_reset                  : in std_logic;
    -- Input TUSER definition
    -- TUser 63:00 = Timestamp
    -- Tuser 95:64 = Scale Schedule (gain inside FFT)
    -- Tuser >=96  = User generated (will be captured at the start of the packet)
    --i_fft_data_in               : in std_logic_vector(383 downto 0)
    --i_fft_axis_in               : in t_axi_s_c_to_w;  -- axis worker in from the controller block
    --o_fft_axis_in               : out t_axi_s_w_to_c; -- Tready out to the controller block
    i_data_enable               : in std_logic;
    -- Errors on i_in_clk
    o_meta_fifo_overflow        : out std_logic;
    o_meta_fifo_underflow       : out std_logic;
    o_fft_input_size_unexpected : out std_logic;
    o_ovflw                     : out std_logic_vector(31 downto 0) := (others => '0');
    o_meta_fifo_ovf             : out std_logic;  -- Meta fifo overflow flag  on i_in_clk
    o_data_fifo_ovf             : out std_logic;  -- Data fifo overflow flag  on i_in_clk

    --i_out_clk                   : in std_logic;
    --i_out_reset                 : in std_logic;

    -- Output TUSER definition
    -- TUser 63:00 = Timestamp
    -- Tuser 95:64 = FFT Cell Count
    -- Tuser >=96 = User generated (will be captured at the start of the packet) 
    --o_fft_axis_out              : out t_axi_s_c_to_w;
    --i_fft_axis_out              : in t_axi_s_w_to_c;
    o_out_gt_lfsr               : out std_logic_vector(31 downto 0);
    o_out_tlast                 : out std_logic;
    o_out_tvalid                : out std_logic;
    o_out_tstamp                : out std_logic_vector(47 downto 0);
    o_out_tcount                : out std_logic_vector(15 downto 0);

    -- Errors on i_out_clk
    o_out_fifo_ovf              : out std_logic;   -- Out fifo overflow flag  on i_out_clk
    o_data_fifo_uf              : out std_logic;   -- Data fifo underflow on i_out_clk
    o_meta_fifo_uf              : out std_logic   -- Meta fifo underflow on i_out_clk



  );
end wb_fft_test;


architecture wb_fft_test_arch of wb_fft_test is
constant c_input_width                  : integer := 12;
constant c_output_width                 : integer := 18;
constant c_wb_factor                    : integer := 16;
constant c_in_data_width                : integer := c_input_width*2*c_wb_factor;
constant c_in_tstrb_tkeep_length        : integer := integer(ceil(real(c_in_data_width)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....
constant c_out_data_width               : integer := c_output_width*2*c_wb_factor;
constant c_out_tstrb_tkeep_length       : integer := integer(ceil(real(c_out_data_width)/8.0)); -- this might not be correct if c_data_length isn't a multiple of 8... think before changing c_data_length....

signal lfsr_vector                      : slv_array((c_wb_factor*2)-1 downto 0)(17 downto 0);
signal lfsr_vector_d1                   : slv_array((c_wb_factor*2)-1 downto 0)(17 downto 0);
signal lfsr_vector_d2                   : slv_array((c_wb_factor*2)-1 downto 0)(17 downto 0);
signal lfsr_vector_d3                   : slv_array((c_wb_factor*2)-1 downto 0)(17 downto 0);
signal lfsr_vector_d4                   : slv_array((c_wb_factor*2)-1 downto 0)(17 downto 0);
signal lfsr_vector_d5                   : slv_array((c_wb_factor*2)-1 downto 0)(17 downto 0);
signal lfsr_vector_d6                   : slv_array((c_wb_factor*2)-1 downto 0)(17 downto 0);




signal fft_axis_in                      : t_axi_s_c_to_w(tdata(c_in_data_width-1 downto 0),tstrb(c_in_tstrb_tkeep_length-1 downto 0),tkeep(c_in_tstrb_tkeep_length-1 downto 0),tid(0 downto 0),tuser(95 downto 0),tdest(0 downto 0));
signal cell_count                       : unsigned(15 downto 0);
signal sample_count                     : unsigned(47 downto 0);
signal fft_axis_in_tready               : t_axi_s_w_to_c;
signal fft_axis_out_tready              : t_axi_s_w_to_c;
signal fft_axis_out                     : t_axi_s_c_to_w(tdata(c_out_data_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(0 downto 0),tuser(95 downto 0),tdest(0 downto 0));
signal fft_axis_out_d1                  : t_axi_s_c_to_w(tdata(c_out_data_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(0 downto 0),tuser(95 downto 0),tdest(0 downto 0));
signal fft_axis_out_d2                  : t_axi_s_c_to_w(tdata(c_out_data_width-1 downto 0),tstrb(c_out_tstrb_tkeep_length-1 downto 0),tkeep(c_out_tstrb_tkeep_length-1 downto 0),tid(0 downto 0),tuser(95 downto 0),tdest(0 downto 0));

component agilex_reset_release is -- @suppress "Component declaration 'agilex_reset_release' has none or multiple matching entity declarations"
	port (
		ninit_done : out std_logic   -- ninit_done
	);
end component agilex_reset_release;
component clk_pll is -- @suppress "Component declaration 'clk_pll' has none or multiple matching entity declarations"
	port (
		refclk   : in  std_logic := 'X'; -- clk
		locked   : out std_logic;        -- export
		rst      : in  std_logic := 'X'; -- reset
		outclk_0 : out std_logic         -- clk
	);
end component clk_pll;	
signal reset_sr 	: unsigned(15 downto 0);
signal reset_sr_d1: unsigned(15 downto 0);
signal reset_sr_d2: unsigned(15 downto 0);

signal int_reset 	: std_logic;
signal int_reset_p1: std_logic;
signal int_reset_p2: std_logic;
signal dsp_clk		: std_logic;
signal pll_reset  : std_logic;
signal ninit_done : std_logic;
signal pll_locked : std_logic;
signal pll_locked_d2 : std_logic;
signal pll_locked_d1 : std_logic;
signal out_gt_lfsr    : std_logic_vector(31 downto 0);
signal out_gt_lfsr_d1 : std_logic_vector(31 downto 0);
signal out_gt_lfsr_d2 : std_logic_vector(31 downto 0);

begin

-- use an LFSR to generate synthetic input data.
lfsr_generate : process (dsp_clk)
variable lfsr_temp : std_logic_vector(17 downto 0);
variable data_temp : std_logic_vector(c_output_width-1 downto 0);
variable start_bitin  : integer range 0 to c_in_data_width;
variable start_bitout : integer range 0 to c_out_data_width;
begin
  if rising_edge(dsp_clk) then
    for idx in 0 to (c_wb_factor*2)-1 loop
      lfsr_temp := lfsr_vector(idx);
      lfsr_vector(idx) <= (lfsr_temp(17) xor lfsr_temp(10)) & lfsr_temp(lfsr_temp'length-1 downto 1); -- calc teh next 18-bit term.
    end loop;
    lfsr_vector_d1 <= lfsr_vector;
    lfsr_vector_d2 <= lfsr_vector_d1;
    lfsr_vector_d3 <= lfsr_vector_d2;
    lfsr_vector_d4 <= lfsr_vector_d3;
    lfsr_vector_d5 <= lfsr_vector_d4;
    lfsr_vector_d6 <= lfsr_vector_d5;

    if fft_axis_in_tready.tready='1' and i_data_enable='1' then
      sample_count        <= sample_count+1;
      start_bitin         := 0;
      for idx in 0 to (c_wb_factor*2)-1 loop
        fft_axis_in.tdata(start_bitin+c_input_width-1 downto start_bitin) <= lfsr_vector_d3(idx)(c_input_width-1 downto 0);
        start_bitin       := start_bitin+c_input_width;
      end loop;
      fft_axis_in.tuser   <= x"CCCCCCCC" & X"0000" & std_logic_vector(sample_count);
      if cell_count=8191 then
        fft_axis_in.tlast <= '1';
        cell_count        <= to_unsigned(0,16);
      else
        cell_count        <= cell_count + 1;
      end if;
    end if;
    fft_axis_in.tvalid    <= i_data_enable;

    -- check output data equal?
    fft_axis_out_d1 <= fft_axis_out;
    fft_axis_out_d2 <= fft_axis_out_d1;
    o_out_tvalid    <= fft_axis_out_d2.tvalid;
    o_out_tlast     <= fft_axis_out_d2.tlast;
    o_out_tcount    <= fft_axis_out_d2.tuser(79 downto 64);
    o_out_tstamp    <= fft_axis_out_d2.tuser(47 downto 0);
    if fft_axis_out.tvalid='1' then

      start_bitout         := 0;
      for idx in 0 to (c_wb_factor*2)-1 loop
        data_temp   			:= fft_axis_out.tdata(start_bitout+c_output_width-1 downto start_bitout);
        start_bitout   		:= start_bitout+c_output_width;
        if resize(unsigned(lfsr_vector_d6(idx)),c_output_width)>unsigned(data_temp) then
          out_gt_lfsr(idx) <= '1';
        else
          out_gt_lfsr(idx) <= '0';
        end if;
      end loop;
    end if;
    out_gt_lfsr_d1 <= out_gt_lfsr;
    out_gt_lfsr_d2 <= out_gt_lfsr_d1;
    o_out_gt_lfsr  <= out_gt_lfsr_d2;
    if int_reset='1' then
      for idx in 0 to (c_wb_factor*2)-1 loop
        lfsr_vector(idx)  <= std_logic_vector(to_unsigned(idx+53,18));
      end loop;
      cell_count          <= to_unsigned(0,16);
      fft_axis_in.tvalid  <= '0';
      fft_axis_in.tlast   <= '0';
      fft_axis_in.tid     <= "0";
      fft_axis_in.tdest   <= "0";
      sample_count        <= to_unsigned(0,48);
      fft_axis_in.tuser   <= (others => '0');
      fft_axis_in.tdata   <= (others => '0');
      fft_axis_in.tkeep   <= (others => '1');
      fft_axis_in.tstrb   <= (others => '1');
		  fft_axis_in.tstart  <= '0';
    end if;
  end if;
end process lfsr_generate;

reset_gen : process(dsp_clk,pll_locked)
begin
	if rising_edge(dsp_clk) then
		reset_sr <= reset_sr(reset_sr'length-2 downto 0) & "0";
    reset_sr_d1 <= reset_sr;
    reset_sr_d2 <= reset_sr_d1;
    pll_locked_d1 <= pll_locked;
    pll_locked_d2 <= pll_locked_d1;
		if reset_sr_d1=to_unsigned(0,reset_sr'length) then
			int_reset_p2 <= '0';
		else
			int_reset_p2 <= '1';
		end if;
    int_reset_p1 <= int_reset_p2;
    int_reset    <= int_reset_p1;
    if pll_locked_d2='0' then
      reset_sr <= (others => '1');
      int_reset_p2 <= '0';
    end if;
	end if;
end process;


	reset_release_inst : component agilex_reset_release
		port map (
			ninit_done => ninit_done  -- ninit_done.ninit_done
		);

	pll_reset <= '1' when ninit_done='0' or i_in_reset='1' else '0';
	clkgen : component clk_pll
		port map (
			refclk   => i_ref_clk,   --  refclk.clk
			locked   => pll_locked,   --  locked.export
			rst      => pll_reset,      --   reset.reset
			outclk_0 => dsp_clk  -- outclk0.clk
		);


fft_block : entity siriushdl.math_casper_wb_fft_axi_1_0
  generic map(
    g_do_fft                  => true,
    g_do_dif                  => true,
    g_input_has_tstart        => false,
    g_bitrevoutput            => true,
    g_use_fftshift            => false,
    g_use_seperate            => false,
    g_input_msb_order         => true,
    g_output_msb_order        => true,
    g_wb_factor               => c_wb_factor,
    g_fft_size                => 8192,
    g_input_width             => c_input_width,
    g_output_width            => c_output_width,
    g_meta_fifo_depth         => 16,
    g_data_buffsize           => 1024,
    g_data_almost_full_thresh => 768,
    g_async_fifo              => false,
    g_use_tid                 => false,
    g_use_tdest               => false,
    g_use_tuser               => true,
    g_fft_cell_to_capture_ts  => 0
  )
  port map(
    i_in_clk                    => dsp_clk,
    i_in_reset                  => int_reset,
    i_fft_axis_in               => fft_axis_in,
    o_fft_axis_in               => fft_axis_in_tready,
    o_meta_fifo_overflow        => o_meta_fifo_overflow,
    o_meta_fifo_underflow       => o_meta_fifo_underflow,
    o_fft_input_size_unexpected => o_fft_input_size_unexpected,
    o_ovflw                     => o_ovflw,
    o_meta_fifo_ovf             => o_meta_fifo_ovf,
    o_data_fifo_ovf             => o_data_fifo_ovf,
    i_out_clk                   => dsp_clk,
    i_out_reset                 => int_reset,
    o_fft_axis_out              => fft_axis_out,
    i_fft_axis_out              => fft_axis_out_tready,
    o_out_fifo_ovf              => o_out_fifo_ovf,
    o_data_fifo_uf              => o_data_fifo_uf,
    o_meta_fifo_uf              => o_meta_fifo_uf
  );
fft_axis_out_tready.tready <= '1';

end architecture wb_fft_test_arch;