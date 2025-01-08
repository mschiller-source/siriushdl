%Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA.
function [ya,yb] = fft_butterfly(xa,xb,twiddle,g_do_rounding,g_do_saturation,g_output_width,g_bits_to_round_off,g_do_dif)
%FFT_BUTTERFLY Summary of this function goes here
%   Detailed explanation goes here
% xa,xb = butterfly inputs, assumes to be pre-scaled to relevant size
% typically all integer.
% fixed-precision in floating point
% eg 3.5 3.25 3.75 would all be valid values for S3.2, but 3.4 would not be
% a valid value.
% Twiddle is assumes to be a complex value with I/Q mag betwen -1 and 1.
% Eg S1.X format
currentFile = mfilename( 'fullpath' );
[pathstr,~,~] = fileparts( currentFile );
oldpath = addpath(fullfile(pathstr,'..','..','math_round_sat','matlab'));

% note this does the processing very differently than the VHDL
% specifically in how rounding is done.
% but it should still be bit-accurate 
if g_do_dif
    ya = xa+xb;
    yb = twiddle.*(xa-xb);
    ya = ya .* 2.^(-g_bits_to_round_off);
    yb = yb .* 2.^(-g_bits_to_round_off);
    

else
    temp = xb.*twiddle;
    ya = xa + temp;
    yb = xa - temp;
    ya = ya .* 2.^(-g_bits_to_round_off);
    yb = yb .* 2.^(-g_bits_to_round_off);
end
ya=roundsat(ya,1,g_output_width-1,0,g_do_rounding,g_do_saturation);
yb=roundsat(yb,1,g_output_width-1,0,g_do_rounding,g_do_saturation);

% Restore the path.
path(oldpath)

end

