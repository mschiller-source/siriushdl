--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Implements a signed/unsigned real multiplier with add.
-- I.e. (a+bj) * (c+dj) + (e+fj) where the imaginary coefficients b = d = f = 0.
-- Intended for Intel AGILEX DSPs only.
-- Implements an 18 x 18 multiply with 36 bit add. 
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.all;

entity math_mult_add_1_0 is
  generic (
    g_unsigned                : boolean; -- Set to true for unsigned or 
    g_inputA_width            : natural range 1 to 18;
    g_inputB_width            : natural range 1 to 18;
    g_inputC_width            : natural range 1 to 36;
    g_output_width            : natural range 3 to 37;
    g_pipe_width              : natural := 1
  );
  port(
    i_clk                     : in  std_logic;
    
    i_dataA_signed            : in  signed(g_inputA_width-1 downto 0);  --aka "a" in (a+bj) * (c+dj) + (e+fj)
    i_dataB_signed            : in  signed(g_inputB_width-1 downto 0);  --aka "c" in (a+bj) * (c+dj) + (e+fj)
    i_dataC_signed            : in  signed(g_inputC_width-1 downto 0);  --aka "e" in (a+bj) * (c+dj) + (e+fj)
    i_dataA_unsigned          : in  unsigned(g_inputA_width-1 downto 0);  --aka "a" in (a+bj) * (c+dj) + (e+fj)
    i_dataB_unsigned          : in  unsigned(g_inputB_width-1 downto 0);  --aka "c" in (a+bj) * (c+dj) + (e+fj)
    i_dataC_unsigned          : in  unsigned(g_inputC_width-1 downto 0);  --aka "e" in (a+bj) * (c+dj) + (e+fj)
    i_data_valid              : in  std_logic;
    i_pipe                    : in  std_logic_vector(g_pipe_width-1 downto 0) := (others => '0');
        
    o_data_signed             : out signed(g_output_width-1 downto 0);
    o_data_unsigned           : out unsigned(g_output_width-1 downto 0);
    o_data_valid              : out std_logic;
    o_pipe                    : out std_logic_vector(g_pipe_width-1 downto 0)
  );
end entity math_mult_add_1_0;

architecture math_mult_add_1_0_arch of math_mult_add_1_0 is
begin

agilex_signed_gen: if g_unsigned=false generate
  constant c_agilex_pipe_delay: integer := 4;
  constant c_agilex_max_mult_width : integer := 18;
  constant c_agilex_max_add_width  : integer := 36;
  signal pipe_d               : slv_array(c_agilex_pipe_delay-1 downto 0)(g_pipe_width downto 0);
  signal ar                   : signed(c_agilex_max_mult_width-1 downto 0); 
  signal br                   : signed(c_agilex_max_mult_width-1 downto 0); 
  signal cr                   : signed(c_agilex_max_add_width-1 downto 0); 

  signal ar_d                 : signed(c_agilex_max_mult_width-1 downto 0) ;
  signal br_d                 : signed(c_agilex_max_mult_width-1 downto 0) ;
  signal cr_d                 : signed(c_agilex_max_add_width-1 downto 0) ;

  signal ar_dd                : signed(c_agilex_max_mult_width-1 downto 0) ;
  signal br_dd			          : signed(c_agilex_max_mult_width-1 downto 0) ;
  signal cr_dd                : signed(c_agilex_max_add_width-1 downto 0) ;

  signal ar_ddd               : signed(c_agilex_max_mult_width-1 downto 0) ;
  signal br_ddd			          : signed(c_agilex_max_mult_width-1 downto 0) ;
  signal cr_ddd               : signed(c_agilex_max_add_width-1 downto 0) ;

  signal mult_in	            : signed(c_agilex_max_mult_width+c_agilex_max_mult_width-1 downto 0) ;
  signal add_in	              : signed(c_agilex_max_mult_width+c_agilex_max_mult_width downto 0) ;

  signal pr     			        : signed(c_agilex_max_mult_width+c_agilex_max_mult_width downto 0) ;

  attribute keep              : string;
  attribute keep of ar        : signal is "true";
  attribute keep of br        : signal is "true";
  attribute keep of cr        : signal is "true";
  begin
    ar                      <= resize(i_dataA_signed,ar'length);
    br                      <= resize(i_dataB_signed,br'length);
    cr                      <= resize(i_dataC_signed,cr'length);
    --Inputs are registered AREG=BREG=1
    cmplmult_input_regs_versal : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        pipe_d(0)                         <= i_pipe & i_data_valid;
        pipe_d(pipe_d'length-1 downto 1)  <= pipe_d(pipe_d'length-2 downto 0);
        ar_d                              <= ar; 
        br_d                              <= br; 
        cr_d                              <= cr; 
      end if;
    end process cmplmult_input_regs_versal;

    --Fully Pipelined ADREG=1
    adder_stage12 : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        ar_dd                             <= ar_d;
        br_dd                             <= br_d;
        cr_dd                             <= cr_d;

        ar_ddd                            <= ar_dd;
        br_ddd                            <= br_dd;
        cr_ddd                            <= cr_dd;
      end if;     
    end process adder_stage12;


    --products
    mult_in                               <= ar_ddd * br_ddd;
    add_in                                <= resize(mult_in,add_in'length) + resize(cr_ddd,add_in'length);


    --Multiplier output is registered MREG=1
    mult_stage : process(i_clk)
    begin
      if i_clk'event and i_clk ='1' then
        pr                                <= add_in;
      end if;
    end process mult_stage;


    o_data_signed                         <= pr(o_data_signed'length-1 downto 0);
    o_pipe                                <= pipe_d(c_agilex_pipe_delay-1)(g_pipe_width downto 1);
    o_data_valid                          <= pipe_d(c_agilex_pipe_delay-1)(0);
end generate agilex_signed_gen;

agilex_unsigned_gen: if g_unsigned=true generate
  constant c_agilex_pipe_delay: integer := 4;
  constant c_agilex_max_mult_width : integer := 18;
  constant c_agilex_max_add_width  : integer := 36;
  signal pipe_d               : slv_array(c_agilex_pipe_delay-1 downto 0)(g_pipe_width downto 0);
  signal ar                   : unsigned(c_agilex_max_mult_width-1 downto 0); 
  signal br                   : unsigned(c_agilex_max_mult_width-1 downto 0); 
  signal cr                   : unsigned(c_agilex_max_add_width-1 downto 0); 


  signal ar_d                 : unsigned(c_agilex_max_mult_width-1 downto 0) ;
  signal br_d                 : unsigned(c_agilex_max_mult_width-1 downto 0) ;
  signal cr_d                 : unsigned(c_agilex_max_add_width-1 downto 0) ;

  signal ar_dd                : unsigned(c_agilex_max_mult_width-1 downto 0) ;
  signal br_dd			          : unsigned(c_agilex_max_mult_width-1 downto 0) ;
  signal cr_dd                : unsigned(c_agilex_max_add_width-1 downto 0) ;

  signal ar_ddd               : unsigned(c_agilex_max_mult_width-1 downto 0) ;
  signal br_ddd			          : unsigned(c_agilex_max_mult_width-1 downto 0) ;
  signal cr_ddd               : unsigned(c_agilex_max_add_width-1 downto 0) ;

  signal mult_in	            : unsigned(c_agilex_max_mult_width+c_agilex_max_mult_width-1 downto 0) ;
  signal add_in	              : unsigned(c_agilex_max_mult_width+c_agilex_max_mult_width downto 0) ;

  signal pr     			        : unsigned(c_agilex_max_mult_width+c_agilex_max_mult_width downto 0) ;

  attribute keep              : string;
  attribute keep of ar        : signal is "true";
  attribute keep of br        : signal is "true";
  attribute keep of cr        : signal is "true";
  begin
    ar                      <= resize(i_dataA_unsigned,ar'length);
    br                      <= resize(i_dataB_unsigned,br'length);
    cr                      <= resize(i_dataC_unsigned,cr'length);
    --Inputs are registered AREG=BREG=1
    cmplmult_input_regs_versal : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        pipe_d(0)                         <= i_pipe & i_data_valid;
        pipe_d(pipe_d'length-1 downto 1)  <= pipe_d(pipe_d'length-2 downto 0);
        ar_d                              <= ar; 
        br_d                              <= br; 
        cr_d                              <= cr; 
      end if;
    end process cmplmult_input_regs_versal;

    --Fully Pipelined ADREG=1
    adder_stage12 : process(i_clk)
    begin
      if i_clk'event and i_clk = '1' then
        ar_dd                             <= ar_d;
        br_dd                             <= br_d;
        cr_dd                             <= cr_d;

        ar_ddd                            <= ar_dd;
        br_ddd                            <= br_dd;
        cr_ddd                            <= cr_dd;
      end if;     
    end process adder_stage12;


    --products
    mult_in                               <= ar_ddd * br_ddd;
    add_in                                <= resize(mult_in,add_in'length) + resize(cr_ddd,add_in'length);


    --Multiplier output is registered MREG=1
    mult_stage : process(i_clk)
    begin
      if i_clk'event and i_clk ='1' then
        pr                                <= add_in;
      end if;
    end process mult_stage;


    o_data_unsigned                       <= pr(o_data_unsigned'length-1 downto 0);
    o_pipe                                <= pipe_d(c_agilex_pipe_delay-1)(g_pipe_width downto 1);
    o_data_valid                          <= pipe_d(c_agilex_pipe_delay-1)(0);
end generate agilex_unsigned_gen;

end architecture math_mult_add_1_0_arch;