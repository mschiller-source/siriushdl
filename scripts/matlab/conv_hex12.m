function [so] = conv_hex12(data)
    if data<0
        data = data + 2^12;
    end
    so = dec2hex(data,3);
end