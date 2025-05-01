--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Implements a signed/unsigned real multiplier.
-- I.e. (a+bj) * (c+dj) where the imaginary coefficients b = d = 0.
-- Intended for Intel AGILEX DSPs only.
-- Implements a max of 27 x 27 multiply. 
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.all;

entity math_mult_2_0 is
  generic (
    g_unsigned                : boolean; -- Set to true for unsigned or 
    g_inputA_width            : integer range 1 to 27;
    g_inputB_width            : integer range 1 to 27;  
    g_pipe_width              : natural := 1
  );
  port(
    i_clk                     : in  std_logic;
    
    i_dataA_signed            : in  signed(g_inputA_width-1 downto 0);  --aka "a" in (a+bj) * (c+dj)
    i_dataB_signed            : in  signed(g_inputB_width-1 downto 0);  --aka "c" in (a+bj) * (c+dj)
    i_dataA_unsigned          : in  unsigned(g_inputA_width-1 downto 0);  --aka "a" in (a+bj) * (c+dj)
    i_dataB_unsigned          : in  unsigned(g_inputB_width-1 downto 0);  --aka "c" in (a+bj) * (c+dj)
    i_data_valid              : in  std_logic;
    i_pipe                    : in  std_logic_vector(g_pipe_width-1 downto 0) := (others => '0');
        
    o_data_signed             : out signed(g_inputA_width+g_inputB_width-1 downto 0);
    o_data_unsigned           : out unsigned(g_inputA_width+g_inputB_width-1 downto 0);
    o_data_valid              : out std_logic;
    o_pipe                    : out std_logic_vector(g_pipe_width-1 downto 0)
  );
end entity math_mult_2_0;

architecture math_mult_2_0_arch of math_mult_2_0 is
begin

agilex_signed_gen: if g_unsigned=false generate
  constant c_agilex_pipe_delay: integer := 4;
  constant c_agilex_max_width : integer := 27;
  signal pipe_d               : slv_array(c_agilex_pipe_delay-1 downto 0)(g_pipe_width downto 0);
  signal ar                   : signed(c_agilex_max_width-1 downto 0); 
  signal br                   : signed(c_agilex_max_width-1 downto 0); 


  signal ar_d                 : signed (c_agilex_max_width-1 downto 0) ;
  signal br_d                 : signed (c_agilex_max_width-1 downto 0) ;

  signal ar_dd                : signed (c_agilex_max_width-1 downto 0) ;
  signal br_dd			          : signed (c_agilex_max_width-1 downto 0) ;
  signal ar_ddd               : signed (c_agilex_max_width-1 downto 0) ;
  signal br_ddd			          : signed (c_agilex_max_width-1 downto 0) ;

  signal mult_in	            : signed (c_agilex_max_width+c_agilex_max_width-1 downto 0) ;

  signal pr     			        : signed (c_agilex_max_width+c_agilex_max_width-1 downto 0) ;

  attribute keep              : string;
  attribute keep of ar        : signal is "true";
  attribute keep of br        : signal is "true";
  begin
    ar                      <= resize(i_dataA_signed,ar'length);
    br                      <= resize(i_dataB_signed,br'length);
    --Inputs are registered AREG=BREG=1
    cmplmult_input_regs_versal : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        pipe_d(0)                         <= i_pipe & i_data_valid;
        pipe_d(pipe_d'length-1 downto 1)  <= pipe_d(pipe_d'length-2 downto 0);
        ar_d                              <= ar; 
        br_d                              <= br; 
      end if;
    end process cmplmult_input_regs_versal;

    --Fully Pipelined ADREG=1
    adder_stage12 : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        ar_dd                             <= ar_d;
        br_dd                             <= br_d;
        ar_ddd                            <= ar_dd;
        br_ddd                            <= br_dd;
      end if;     
    end process adder_stage12;


    --Common factor (ar-ai)*bi, shared for calculations of real & imaginary final
    --products
    mult_in                               <= ar_ddd * br_ddd;


    --Multiplier output is registered MREG=1
    mult_stage : process(i_clk)
    begin
      if i_clk'event and i_clk ='1' then
        pr                                <= mult_in;
      end if;
    end process mult_stage;


    o_data_signed                         <= pr(o_data_signed'length-1 downto 0);
    o_pipe                                <= pipe_d(c_agilex_pipe_delay-1)(g_pipe_width downto 1);
    o_data_valid                          <= pipe_d(c_agilex_pipe_delay-1)(0);
end generate agilex_signed_gen;

agilex_unsigned_gen: if g_unsigned=true generate
  constant c_agilex_pipe_delay: integer := 4;
  constant c_agilex_max_width : integer := 18;
  signal pipe_d               : slv_array(c_agilex_pipe_delay-1 downto 0)(g_pipe_width downto 0);
  signal ar                   : unsigned(c_agilex_max_width-1 downto 0); 
  signal br                   : unsigned(c_agilex_max_width-1 downto 0); 

  signal ar_d                 : unsigned(c_agilex_max_width-1 downto 0) ;
  signal br_d                 : unsigned(c_agilex_max_width-1 downto 0) ;

  signal ar_dd                : unsigned(c_agilex_max_width-1 downto 0) ;
  signal br_dd			          : unsigned(c_agilex_max_width-1 downto 0) ;
  signal ar_ddd               : unsigned(c_agilex_max_width-1 downto 0) ;
  signal br_ddd			          : unsigned(c_agilex_max_width-1 downto 0) ;

  signal mult_in	            : unsigned(c_agilex_max_width+c_agilex_max_width-1 downto 0) ;

  signal pr     			        : unsigned(c_agilex_max_width+c_agilex_max_width-1 downto 0) ;

  attribute keep              : string;
  attribute keep of ar        : signal is "true";
  attribute keep of br        : signal is "true";
  begin
    ar                      <= resize(i_dataA_unsigned,ar'length);
    br                      <= resize(i_dataB_unsigned,br'length);
    --Inputs are registered AREG=BREG=1
    cmplmult_input_regs_versal : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        pipe_d(0)                         <= i_pipe & i_data_valid;
        pipe_d(pipe_d'length-1 downto 1)  <= pipe_d(pipe_d'length-2 downto 0);
        ar_d                              <= ar; 
        br_d                              <= br; 
      end if;
    end process cmplmult_input_regs_versal;

    --Fully Pipelined ADREG=1
    adder_stage12 : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        ar_dd                             <= ar_d;
        br_dd                             <= br_d;
        ar_ddd                            <= ar_dd;
        br_ddd                            <= br_dd;
      end if;     
    end process adder_stage12;

    --product
    mult_in                               <= ar_ddd * br_ddd;

    --Multiplier output is registered MREG=1
    mult_stage : process(i_clk)
    begin
      if i_clk'event and i_clk ='1' then
        pr                                <= mult_in;
      end if;
    end process mult_stage;


    o_data_unsigned                       <= pr(o_data_unsigned'length-1 downto 0);
    o_pipe                                <= pipe_d(c_agilex_pipe_delay-1)(g_pipe_width downto 1);
    o_data_valid                          <= pipe_d(c_agilex_pipe_delay-1)(0);
end generate agilex_unsigned_gen;

end architecture math_mult_2_0_arch;
