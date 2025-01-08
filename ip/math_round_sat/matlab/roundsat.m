%Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA.
function [rounded_data] = roundsat(data,signed,integerbits,fractionalbits,g_do_round,g_do_saturation)
%ROUNDSAT Implement Fixed bit rounding/saturation
%   Uses Round nearest even technique
% Note: Signed numbers are used when signed=1, so:
% Total_bit_width = 1 + integer_bits + fractionalbits
% so if you want S10.7 (18 bit) would be called
% with 10 and 7.
% if not signed, total bitwidth = 10+7 in this example
% note input and output are in floating point with the relevant precision
% changed on the output.

if nargin<4
    g_do_round = true;
    g_do_saturation = true;
end

% call ourselves 2x times if we get complex data
if (integerbits==0 && fractionalbits==0)
    rounded_data = data;
    warning('Treating Data as Float')
    return;
end
if ~isreal(data)
    rounded_data = complex(roundsat(real(data),signed,integerbits,fractionalbits,g_do_round,g_do_saturation),roundsat(imag(data),signed,integerbits,fractionalbits,g_do_round,g_do_saturation));
end

if g_do_round
    scaled_fractional = data*2^(fractionalbits);
    rounded_data = zeros(size(scaled_fractional));
    for idx=1:size(scaled_fractional,1)
        rounded_data(idx,:) = round2even(scaled_fractional(idx,:));
    end
else
    rounded_data = floor(data*2^(fractionalbits)); % convert floating point to fixed precision.
end
t_bits = integerbits+fractionalbits;
if signed==1
    sat_increment = 2^(t_bits+1);
    c_max_positive = (2^t_bits)-1;
    c_max_negative = -(2^t_bits);
else
    sat_increment = 2^(t_bits);
    c_max_positive = (2^t_bits)-1;
    c_max_negative = 0;
end
idx_negative = find(rounded_data<c_max_negative);
while length(idx_negative)>0
    if g_do_saturation
        warning('Saturating Negative values!')
        rounded_data(idx_negative) = c_max_negative;
    else
        warning('Rolling Over Negative Values!')
        rounded_data(idx_negative) = rounded_data(idx_negative) + sat_increment;
    end
    idx_negative = find(rounded_data<c_max_negative);
end
idx_positive = find(rounded_data>c_max_positive);
while length(idx_positive)>0
    if g_do_saturation
        warning('Saturating Positive values!')
        rounded_data(idx_positive) = c_max_positive;
    else
        warning('Rolling Over Positive Values!')
        rounded_data(idx_positive) = rounded_data(idx_positive) - sat_increment;
    end
    idx_positive = find(rounded_data>c_max_positive);
end


rounded_data = rounded_data ./2.^(fractionalbits);

end

