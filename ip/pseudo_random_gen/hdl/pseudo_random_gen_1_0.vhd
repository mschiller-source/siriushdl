--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
--------------------------------------------------------------------------------
-- Pseudo-Random Number Generator (PRNG) via LFSR
--
-- 1. Specify a primitive polynomial via g_poly.
--
--    - g_poly is an unconstrained std_logic_vector. Both range types (downto/to) are supported.
--      However, be careful that the g_poly generic has an explicit range associated with it such that
--      the terms of the poly are accurately interpretted.
--
--    - The exponent of the terms in the polynomial should match the bit in the SLV.
--      Note that all primitive polynomials have an x^0 term (i.e. g_poly(0)='1').
--      This x^0 term has no impact on the XOR tree so is unused in the code below but
--      maintained for ease of polynomial representation.
--
--      E.g. The primitive polynomial x^7 + x^1 + 1 should be represented by std_logic_vector(7 downto 0) := x"83"
--
--    - The degree of the polynomial dictates the length of the pseudo-random sequence.
--      The PRNG can run for 2**poly_degree - 1 enabled cycles (i.e. i_rand_req='1') before the sequence of numbers repeats.
--      (see Sequence Length and Uniqueness Considerations for more details)
-- 
--    - The number of terms in the polynomial have an impact on the over-all size of the XOR tree.
--      Some terms may cancel each other depending on the number of output bits and feedback
--      but in general more terms in the polynomial requires a larger feedback network.
--
-- 2. Specify an initial state via g_init_state.
--
--    - g_init_state should have a length 1 less than g_poly
--
--    - g_init_state should be a value other than all 0's unless
--      the i_load_config and i_load_state ports are used to load an initial state.
--      If an random number request is made with an all 0's LFSR state, an error is produced.
--
-- 2. Specify the number of output bits via g_output_bits
--
--    - This dictates how many iterations the XOR tree must run before producing the next LFSR state
--      The larger the number of output bits, the larger the XOR tree becomes.
--
--    - The degree of the polynomial is the limit of the number of requested output bits since
--      the x^0 is not a part of the LFSR state.
--
--      E.g. The primitive polynomial x^7 + x^1 + 1 can only produce 7 output bits even though
--           it is represented by 8 bits via the g_poly generic.
--
-- 3. If an initial state of all 0's was loaded via g_init-state, load a state via i_load_state and i_state before operating the PRNG.
--    A state of all 0's is illegal and should not be loaded.
--    If an random number request is made with an all 0's LFSR state, an error is produced.
--
-- 4. Request a pseudo-random number via i_rand_req.
--    o_rand_valid asserts when o_rand contains a new pseudo-random number and o_next_state is ready.
--    o_rand_valid will assert on the clock cycle following i_rand_req='1'.
--
--    It is not possible to request a random number while also loading a state.
--    The first random number will be drawn from the loaded state.
--
-- Sequence Length and Uniqueness Considerations:
--
--    - If g_output_bits < poly_degree, numbers will appear more than once per sequence but the sequence in which they appear
--      will not repeat for 2**poly_degree -1 enabled cycles.
--
--      E.g The sequence of x^3 + x^1 + 1 with 3 output bits is: 7, 2, 3, 5, 1, 6, 4
--          The sequence of x^3 + x^1 + 1 with 2 output bits is: 3, 1, 0, 3, 2, 2, 1
--          In both examples, the sequence repeats after 7 numbers.
--
--    - A single LFSR with equivalent state-space has a longer sequence length with fewer design constraints
--      compared to multiple smaller LFSRs (a bit from each) aggregated together with equivalent state-space.
--
--      E.g. x^3 + x^1 + 1 has a sequence length of 7;
--           x^5 + x^2 + 1 has a sequence length of 31;
--           Since 7 and 31 aren't multiples of each other, when a single output bit from each is combined
--           to produce 2 output bits their combined sequence length is 217.
--
--           An equivalent LFSR (in terms of LFSR state-space) has 8 bits and can generate 2 output bits as well.
--           The 8-bit LFSR (from an 8th degree polynomial) has a sequence length of 255.
--
--           As the degree of the equivalent single polynomial increases, the improvment
--           in sequence length compared to the equivalent aggregated smaller polynomials increases.
--
-- Uniformity Considerations:
--
--    - Polynomial degree coupled with g_output_bits should be considered in the context of the application.
--      Specifically, primitive polynomials are guaranteed to reach every LFSR state between 1 and 2^poly_degree-1 but NOT 0.
--      The relationship between the polynomial degree and number of output bits dictates the uniformity of binning of output numbers.
--      
--    - When g_output_bits < poly_degree-1, 0 is a possible output but NOT as frequently as other numbers.
--      
--    - When g_output_bits = poly_degree-1, 0 is NOT an achievable output value.
--
--    - The bin for each number except 0 will contain 2**(poly_degree - g_output_bits) instances if the LFSR is run for the full sequence length (2**poly_degree - 1).
--      The bin for 0 will contain 2**(poly_degree - g_output_bits) - 1 instances if the LFSR is run for the full sequence length (2**poly_degree - 1).
--
--    - A single LFSR with equivalent state-space used to output multiple bits at a time has optimal uniformity with fewer design constraints
--      compared to multiple smaller LFSRs (a bit from each) aggregated together with equivalent state-space.
--
--      E.g. Consider a 2-bit output comprised of aggregating x^3 + x^1 + 1 and x^5 + x^2 + 1 (a single bit from each).
--           This aggregate LFSR has a combined sequence length of 217;
--           Over the course of the 217 length sequence, the binning isn't uniform across the outputs:
--              3: 64
--              2: 48
--              1: 60
--              0: 45
--
--           An 8-bit LFSR (from an 8th degree polynomial) has a sequence length of 255.
--           Over the course of the 255 length sequence, output bits 3, 2, and 1 occur 64 times and 0 occurs 63
--
-- Multiple Client Considerations:
--
--    Multiple clients can share the same PRNG while guaranteeing uniformity of numbers for each client.
--    If multiple clients used the same PRNG without loading a state, a client is not guaranteed to have a uniform distribution of output numbers.
--    However, by saving the o_next_state output and loading it for the client's stent of PRNG control, the client guarantees uniformity of its
--    outputs regardless of the other clients' usage.
--
--------------------------------------------------------------------------------
-- Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------
library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

library siriushdl;
  use siriushdl.pkg_sirius_def.f_normalize_slv_range_downto;

entity pseudo_random_gen_1_0 is
  generic (
    g_poly        : std_logic_vector;
    g_init_state  : std_logic_vector;
    g_output_bits : natural
  );
  port (
    -- Clock+Reset
    i_clk            : in  std_logic;
    i_srst           : in  std_logic;

    -- Config IF
    i_load_state     : in  std_logic;
    i_state          : in  std_logic_vector(g_poly'high-1 downto 0);

    -- Random IF
    i_rand_req       : in  std_logic;
    o_rand_valid     : out std_logic;
    o_rand           : out std_logic_vector(g_output_bits-1 downto 0);
    o_next_state     : out std_logic_vector(g_poly'high-1 downto 0);

    -- Status
    o_lfsr_state_err : out std_logic
  );
end entity;

architecture rtl of pseudo_random_gen_1_0 is
  --------------------------------------------
  --------------------------------------------
  -- Functions
  --------------------------------------------
  --------------------------------------------

  --------------------------------------------
  --------------------------------------------
  -- Constants
  --------------------------------------------
  --------------------------------------------
  constant c_poly_norm       : std_logic_vector(g_poly'high downto 0)   := f_normalize_slv_range_downto(g_poly);
  constant c_init_state_norm : std_logic_vector(g_poly'high-1 downto 0) := f_normalize_slv_range_downto(g_init_state);

  --------------------------------------------
  --------------------------------------------
  -- Signals
  --------------------------------------------
  --------------------------------------------
    -- Trim the x^0 term defined in g_poly and c_poly_norm for the LFSR state
  signal lfsr_state : std_logic_vector(c_poly_norm'high downto c_poly_norm'low+1);
begin
  
  -- Process Description:
  --  - Runs the LFSR
  --  - Manages config IF via i_load_state and i_state
  --  - Manages random IF via i_rand_req
  --  - Advances LFSR multiple bits at a time
  p_lfsr : process(i_clk)
    procedure reset is
    begin
      lfsr_state    <= c_init_state_norm;
      o_rand_valid  <= '0';
      o_rand        <= (others=>'0');
      o_next_state  <= (others=>'0');
    end procedure;
    variable v_next_lfsr_state : std_logic_vector(lfsr_state'range);
    variable v_xor_tree        : std_logic;
  begin
    if(i_clk'event and i_clk='1') then
      if(i_srst='1') then -- @suppress "Incomplete reset branch: missing synchronous reset for register 'o_lfsr_state_err'"
        reset;
      else
        if(i_load_state='1') then
          lfsr_state <= i_state;
        else
          o_rand_valid <= '0'; -- DEFAULT
          o_lfsr_state_err <= '0'; -- DEFAULT
          if(i_rand_req='1') then
            -- Generate new LFSR states in accordance with the number requested via g_output_bits
            v_next_lfsr_state := lfsr_state;
            for output_bit in g_output_bits-1 downto 0 loop
              -- Compute the next LSBit via the XOR tree specified by the poly
              v_xor_tree := '0';
              for tap in 1 to c_poly_norm'high loop
                iF(c_poly_norm(tap)='1') then
                  v_xor_tree := v_xor_tree xor v_next_lfsr_state(tap);
                end if;
              end loop;
              
              -- Add the bit to the LSBit of the next state
              v_next_lfsr_state :=  v_next_lfsr_state(c_poly_norm'high-1 downto 1) & v_xor_tree;
            end loop;

            -- After the feedback in the XOR tree is computed, update the LFSR state
            lfsr_state <= v_next_lfsr_state;
            o_rand_valid <= '1';
            o_rand       <= lfsr_state(g_output_bits downto 1);
            o_next_state <= v_next_lfsr_state;

            if(lfsr_state=std_logic_vector(to_unsigned(0,lfsr_state'length))) then
              report "pseudo_random_gen_1_0.vhd: Current LFSR state set to all 0's which is an illegal state." severity failure;
              o_lfsr_state_err <= '1';
            end if;
          end if;
        end if;
      end if;
    end if;
  end process;
  
end architecture;