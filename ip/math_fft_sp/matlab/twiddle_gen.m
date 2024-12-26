%Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA.
function [twiddle] = twiddle_gen(fftsize,g_twiddle_width,g_do_rounding,g_do_saturation)
%TWIDDLE_GEN Summary of this function goes here
%   Detailed explanation goes here

currentFile = mfilename( 'fullpath' );
[pathstr,~,~] = fileparts( currentFile );
oldpath = addpath(fullfile(pathstr,'..','..','math_round_sat','matlab'));

twiddle = exp(1i.*(-2*pi).*[0:fftsize-1]./(2*fftsize)) ;
twiddle = roundsat(twiddle,1,1,g_twiddle_width-2,g_do_rounding,g_do_saturation);
% Restore the path.
path(oldpath)
end

