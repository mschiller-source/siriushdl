%Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA.
function [stage_out] = fft_stage(stage_in,fft_size_log2,g_twiddle_width,g_do_rounding,g_do_saturation,g_output_width,g_bits_to_round_off,g_do_dif)
%FFT_STAGE Summary of this function goes here
%   Detailed explanation goes here

if g_do_dif
    % in DIF FFT we need to split into two halve the stage_in data based on
    % the current FFTsize
    % First reshape stage_in into fftsize X N
    if fft_size_log2==0
        stage_out=stage_in;
        return
    end
    
    data = reshape(stage_in,2^fft_size_log2,length(stage_in)/(2^fft_size_log2));
    xa  = data(1:2^(fft_size_log2-1),:);
    xb = data(1+2^(fft_size_log2-1):end,:);
    [twiddle] = twiddle_gen(2^(fft_size_log2-1),g_twiddle_width,1,1).';
    twiddle = repmat(twiddle,1,size(xa,2));
    [ya,yb] = fft_butterfly(xa,xb,twiddle,g_do_rounding,g_do_saturation,g_output_width,g_bits_to_round_off,g_do_dif);
    stage_out = zeros(size(data));
    stage_out(1:2^(fft_size_log2-1),:) = ya;
    stage_out(1+2^(fft_size_log2-1):end,:) = yb;
else
    if fft_size_log2==0
        stage_out=stage_in;
        return
    end
    data = reshape(stage_in,2^fft_size_log2,length(stage_in)/(2^fft_size_log2));
    xa  = data(1:2^(fft_size_log2-1),:);
    xb = data(1+2^(fft_size_log2-1):end,:);
    [twiddle] = twiddle_gen(2^(fft_size_log2-1),g_twiddle_width,1,1).';
    twiddle = repmat(twiddle,1,size(xa,2));
    [ya,yb] = fft_butterfly(xa,xb,twiddle,g_do_rounding,g_do_saturation,g_output_width,g_bits_to_round_off,g_do_dif);
    stage_out = zeros(size(data));
    stage_out(1:2^(fft_size_log2-1),:) = ya;
    stage_out(1+2^(fft_size_log2-1):end,:) = yb;

end
stage_out = reshape(stage_out,1,size(stage_out,1)*size(stage_out,2));

