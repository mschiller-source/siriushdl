%Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA.
function [stageout] = pfft(data,fftsize_log2,g_twiddle_width,g_do_rounding,g_do_saturation,g_output_width,g_bits_to_round_off,g_do_dif)
%FFT Summary of this function goes here
%   Detailed explanation goes here

if g_do_dif
    idxlog2range = fftsize_log2:-1:1;
else
    idxlog2range = 1:fftsize_log2;
    data=bitrevorder(data);% DIT is bitrevoder in.
end
stageout = data;
stage_num = 1;
if length(g_output_width) ~= length(idxlog2range)
    error('g_output_width not long enough')
end
if length(g_bits_to_round_off) ~= length(idxlog2range)
    error('g_output_width not long enough')
end
for idxlog2=idxlog2range
   fprintf('Processing Stage %d of %d\n',stage_num,length(idxlog2range));
   stageout = fft_stage(stageout,idxlog2,g_twiddle_width,g_do_rounding,g_do_saturation,g_output_width(stage_num),g_bits_to_round_off(stage_num),g_do_dif);
   stage_num = stage_num + 1;
end
if g_do_dif
    stageout=bitrevorder(stageout);
end
end

