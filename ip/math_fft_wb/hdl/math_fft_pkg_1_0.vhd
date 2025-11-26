--------------------------------------------------------------------------------
-- NRAO ngVLA
-- SiriusHDL Library
-- 
--------------------------------------------------------------------------------
--
-- Unit name:   math_fft_sp_pkg_1_0 (Submodule of math_fft_sp)
-- Created by: Matthew Schiller
-- Created on: Jan 6, 2023
-- Description: Defines types, functions, and constants used in the FFT block
--

--------------------------------------------------------------------------------
-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library siriushdl;
use siriushdl.pkg_sirius_def.all;
use ieee.math_real.all;
use ieee.fixed_float_types.all;
use ieee.fixed_pkg.all;
use std.textio.all;

package math_fft_pkg_1_0 is

function gen_twiddle_factor(k: integer; fftsize: integer; constant twiddle_width : integer; constant do_ifft : boolean; constant gen_real : boolean) return signed;
function gen_twiddle_factor_rom(fftsize: integer; romidx : integer; skip_interval : integer; constant twiddle_width : integer; constant do_ifft : boolean) return signed_array;
function gen_twiddle_factor_rom_2ch(fftsize: integer; romidx : integer; skip_interval : integer; constant twiddle_width : integer; constant do_ifft : boolean) return signed_array;
-- FFT shift swaps right and left half of bin axis to shift zero-frequency component to center of spectrum
function fft_shift(bin : std_logic_vector) return std_logic_vector;
function fft_shift(bin, w : natural) return natural;
FUNCTION flip(a : STD_LOGIC_VECTOR) RETURN STD_LOGIC_VECTOR; -- bit flip a vector, map a[h:0] to [0:h]
FUNCTION flip(a : unsigned) RETURN unsigned; -- bit flip a vector, map a[h:0] to [0:h]
FUNCTION flip(a, w : NATURAL) RETURN NATURAL; -- bit flip a vector, map a[h:0] to [0:h], h = w-1
FUNCTION flip(a : integer_vector) RETURN integer_vector;

function gen_terminal_idxA(fftsize: integer; butterflyidx: integer; num_data_buses : integer) return integer;
function gen_terminal_idxB(fftsize: integer; butterflyidx: integer; num_data_buses : integer) return integer;


procedure save_signed_array(constant filename : string;constant samples_to_save : integer; signal clk : std_logic; signal dataI : signed_array; signal dataQ : signed_array; signal data_valid : std_logic);

end package math_fft_pkg_1_0;

package body math_fft_pkg_1_0 is

function gen_twiddle_factor(k: integer; fftsize: integer; constant twiddle_width : integer; constant do_ifft : boolean; constant gen_real : boolean) return signed is
-- When g_gen_real = true, returns the real component (eg uses cos)
-- when g_gen_real = false, returns the imag component (eg uses sin)
-- When g_do_ifft = false:
--    Output will be twiddle factor = e^((-2*pi*j*k)/fftsize)
-- When g_do_ifft = true
--    Output will be twiddle factor = e^((2*pi*j*k)/fftsize)  [basically just the conjugation of the other case]
variable k_mod          : integer;
variable twiddle_sfixed : sfixed(twiddle_width-1 downto 0);  --S0.17 for twiddle_width=18
variable twiddle_signed : signed(twiddle_width-1 downto 0);
variable twiddle_factor : real;  
begin
  assert k<fftsize report "Assuming that we are generating coefficients in a scenario that repeats, eg terminal cases of a parallel FFT, taking modulo" severity note;
  k_mod := k mod fftsize;
  
  if gen_real then
    --report "k = " & integer'image(k) & " fftsize = " & integer'image(fftsize) severity note;
    if do_ifft then
      --ifft real
      twiddle_factor := real((2**(twiddle_width-1))-1)*cos(2.0*MATH_PI*real(k_mod)/real(2*fftsize));
    else
      --fft Real
      twiddle_factor := real((2**(twiddle_width-1))-1)*cos(-2.0*MATH_PI*real(k_mod)/real(2*fftsize));
    end if;
  else
    if do_ifft then
      --ifft imag
      twiddle_factor := real((2**(twiddle_width-1))-1)*sin(2.0*MATH_PI*real(k_mod)/real(2*fftsize));
    else
      --fft Real
      twiddle_factor := real((2**(twiddle_width-1))-1)*sin(-2.0*MATH_PI*real(k_mod)/real(2*fftsize));
    end if;
  end if;
  twiddle_sfixed := to_sfixed(twiddle_factor,twiddle_sfixed);
  twiddle_signed := signed(to_slv(twiddle_sfixed));
  return twiddle_signed;
end function gen_twiddle_factor;

function gen_twiddle_factor_rom(fftsize: integer; romidx : integer; skip_interval : integer; constant twiddle_width : integer; constant do_ifft : boolean) return signed_array is
  -- I and Q are packed into the twiddle rom.  Q is the upper word and I is the lower word.   Therefore the final rom
  -- will be rom <= Q & I.
  -- The Skip Interval allows the twiddle factors to be divided up into multiple roms, since the fft_sp operates on parallel data
  -- This allows seperate roms to be generated for seperate parallel paths.
  variable twiddle_rom  : signed_array((fftsize/skip_interval)-1 downto 0)((2*twiddle_width)-1 downto 0);
  variable tempI        : signed(twiddle_width-1 downto 0);
  variable tempQ        : signed(twiddle_width-1 downto 0);
begin
  --report "FFTsize = " & integer'image(fftsize) severity note;
  --report "romidx = " & integer'image(romidx) severity note;
  --report "Skip interval = " & integer'image(skip_interval) severity note;
  --report "Twiddle width = " & integer'image(twiddle_width) severity note;  
  assert skip_interval<=fftsize report "Can't generate a twiddle rom when skip interval is larger than fftsize" severity failure;
  assert (fftsize mod skip_interval)=0 report "Can't generate a Twiddle rom when fftsize mod skip_interval is not 0" severity failure;
  for bidx in 0 to ((fftsize/skip_interval)-1) loop
    -- so for example if this is romidx 0 and we need 16 parallel paths
    -- we'd typically be generating twiddle factors for 0, 16, 32, 48, 64, etc.
    -- Buf if rom idx = 4 we'd get 4,20,36,52,68 etc.
    tempI := gen_twiddle_factor(romidx+bidx*skip_interval,fftsize,twiddle_width,do_ifft,TRUE);
    tempQ := gen_twiddle_factor(romidx+bidx*skip_interval,fftsize,twiddle_width,do_ifft,FALSE);
    twiddle_rom(bidx)    := tempI & tempQ;
  end loop;
  return twiddle_rom;
end function gen_twiddle_factor_rom;

function gen_twiddle_factor_rom_2ch(fftsize: integer; romidx : integer; skip_interval : integer; constant twiddle_width : integer; constant do_ifft : boolean) return signed_array is
  -- I and Q are packed into the twiddle rom.  Q is the upper word and I is the lower word.   Therefore the final rom
  -- will be rom <= Q & I.
  -- The Skip Interval allows the twiddle factors to be divided up into multiple roms, since the fft_sp operates on parallel data
  -- This allows seperate roms to be generated for seperate parallel paths.
  variable twiddle_rom  : signed_array((2*fftsize/skip_interval)-1 downto 0)((2*twiddle_width)-1 downto 0);
  variable tempI        : signed(twiddle_width-1 downto 0);
  variable tempQ        : signed(twiddle_width-1 downto 0);
begin
  --report "FFTsize = " & integer'image(fftsize) severity note;
  --report "romidx = " & integer'image(romidx) severity note;
  --report "Skip interval = " & integer'image(skip_interval) severity note;
  --report "Twiddle width = " & integer'image(twiddle_width) severity note;  
  assert skip_interval<=fftsize report "Can't generate a twiddle rom when skip interval is larger than fftsize" severity failure;
  assert (fftsize mod skip_interval)=0 report "Can't generate a Twiddle rom when fftsize mod skip_interval is not 0" severity failure;
  for bidx in 0 to ((fftsize/skip_interval)-1) loop
    -- so for example if this is romidx 0 and we need 16 parallel paths
    -- we'd typically be generating twiddle factors for 0, 16, 32, 48, 64, etc.
    -- Buf if rom idx = 4 we'd get 4,20,36,52,68 etc.
    tempI := gen_twiddle_factor(romidx+bidx*skip_interval,fftsize,twiddle_width,do_ifft,TRUE);
    tempQ := gen_twiddle_factor(romidx+bidx*skip_interval,fftsize,twiddle_width,do_ifft,FALSE);
    twiddle_rom(bidx)    := tempI & tempQ;
    tempI := gen_twiddle_factor(romidx+1+bidx*skip_interval,fftsize,twiddle_width,do_ifft,TRUE);
    tempQ := gen_twiddle_factor(romidx+1+bidx*skip_interval,fftsize,twiddle_width,do_ifft,FALSE);
    twiddle_rom(bidx+(fftsize/skip_interval))  := tempI & tempQ;    
  end loop;
  return twiddle_rom;
end function gen_twiddle_factor_rom_2ch;


function fft_shift(bin : std_logic_vector) return std_logic_vector is
  constant c_w   : natural                            := bin'length;
  variable v_bin : std_logic_vector(c_w - 1 downto 0) := bin;
begin
  v_bin := bin;
  return not v_bin(c_w - 1) & v_bin(c_w - 2 downto 0); -- invert MSbit for fft_shift
end;

function fft_shift(bin, w : natural) return natural is
begin
  return to_integer(unsigned((fft_shift(std_logic_vector(to_unsigned(bin, w))))));
end;

FUNCTION flip(a : STD_LOGIC_VECTOR) RETURN STD_LOGIC_VECTOR IS
		VARIABLE v_a : STD_LOGIC_VECTOR(a'LENGTH - 1 DOWNTO 0) := a;
		VARIABLE v_b : STD_LOGIC_VECTOR(a'LENGTH - 1 DOWNTO 0);
	BEGIN
    v_a := a;
		FOR I IN v_a'RANGE LOOP
			v_b(a'LENGTH - 1 - I) := v_a(I);
		END LOOP;
		RETURN v_b;
	END;

FUNCTION flip(a : unsigned) RETURN unsigned IS
		VARIABLE v_a : unsigned(a'LENGTH - 1 DOWNTO 0) := a;
		VARIABLE v_b : unsigned(a'LENGTH - 1 DOWNTO 0);
	BEGIN
    v_a := a;
		FOR I IN v_a'RANGE LOOP
			v_b(a'LENGTH - 1 - I) := v_a(I);
		END LOOP;
		RETURN v_b;
	END;

	FUNCTION flip(a, w : NATURAL) RETURN NATURAL IS
	BEGIN
		RETURN to_integer(unsigned(flip(std_logic_vector(to_unsigned(a, w)))));
	END;


	FUNCTION flip(a : integer_vector) RETURN integer_vector IS
		VARIABLE v_a : integer_vector(a'LENGTH - 1 DOWNTO 0) := a;
		VARIABLE v_b : integer_vector(a'LENGTH - 1 DOWNTO 0);
	BEGIN
    v_a := a;
		FOR I IN v_a'RANGE LOOP
			v_b(a'LENGTH - 1 - I) := v_a(I);
		END LOOP;
		RETURN v_b;
	END;

function gen_terminal_idxA(fftsize: integer; butterflyidx: integer; num_data_buses : integer) return integer is
variable mapping        : integer_array((num_data_buses/2)-1 downto 0);
variable fftsize_cnt    : integer;
variable last_fft_start : integer;

begin
-- examples fftsize=16 databuses=16
---       00 01 02 03 04 05 06 07
-- mapping 00 01 02 03 04 05 06 07
-- FFTsize=8 databuses =16
-- mapping 00 01 02 03 08 09 10 11
-- FFTsize=4 databuses =16
-- mapping 00 01 04 05 08 09 12 13
  
  last_fft_start  := 0;
  fftsize_cnt     := 0;
  for idx in 1 to num_data_buses/2 loop 
    mapping(idx-1)  := last_fft_start + fftsize_cnt;
    fftsize_cnt     := fftsize_cnt + 1;
    if fftsize_cnt = (fftsize/2) then
      last_fft_start  := last_fft_start + fftsize;
      fftsize_cnt     := 0;
    end if;
  end loop;
  --report "Gen Terminal A: FFTsize = " & integer'image(fftsize) & " ButterflyIdx = " & Integer'image(butterflyidx) & " NumBusses = " & integer'image(num_data_buses) & " mapping = " & integer'image(mapping(butterflyidx)) severity note;
  return mapping(butterflyidx);
end function gen_terminal_idxA;

function gen_terminal_idxB(fftsize: integer; butterflyidx: integer; num_data_buses : integer) return integer is

variable mapping        : integer_array((num_data_buses/2)-1 downto 0);
variable fftsize_cnt    : integer;
variable last_fft_start : integer;
begin
-- examples fftsize=16 databuses=16
---       00 01 02 03 04 05 06 07
-- return 08 09 10 11 12 13 14 15
-- FFTsize=8 databuses =16
-- return 04 05 06 07 12 13 14 15
-- FFTsize=4 databuses =16
-- return 02 03 06 07 10 11 14 15
  last_fft_start  := fftsize/2;
  fftsize_cnt     := 0;
  for idx in 1 to num_data_buses/2 loop 
    mapping(idx-1)  := last_fft_start + fftsize_cnt;
    fftsize_cnt     := fftsize_cnt + 1;
    if fftsize_cnt = (fftsize/2) then
      last_fft_start  := last_fft_start + fftsize;
      fftsize_cnt     := 0;
    end if;
  end loop;
  --report "Gen Terminal B: FFTsize = " & integer'image(fftsize) & " ButterflyIdx = " & Integer'image(butterflyidx) & " NumBusses = " & integer'image(num_data_buses) & " mapping = " & integer'image(mapping(butterflyidx)) severity note;
  return mapping(butterflyidx);
end function gen_terminal_idxB;    


procedure save_signed_array(constant filename : string;constant samples_to_save : integer ; signal clk : std_logic; signal dataI : signed_array; signal dataQ : signed_array; signal data_valid : std_logic) IS
  variable line_var           : line;
  variable temp_number        : integer;
  file text_file              : text;
  variable data_to_save       : integer;
  begin
    report "Saving " & integer'image(samples_to_save)  & " samples to: " & filename severity note; 
    file_open(text_file,filename,WRITE_MODE);
    data_to_save := samples_to_save/dataI'length;
    for sampidx in 1 to data_to_save loop
        wait until falling_edge(clk) and data_valid='1';
        for busidx in 0 to dataI'length-1 loop
          temp_number     := to_integer(dataI(busidx));
          write(line_var,temp_number);
          writeline(text_file,line_var);
          temp_number     := to_integer(dataQ(busidx));
          write(line_var,temp_number);
          writeline(text_file,line_var);
        end loop;
    end loop;
    report "Done Saving data to: " & filename severity note; 
    file_close(text_file);
  end procedure save_signed_array;

end package body math_fft_pkg_1_0;