


load('sg_fftin.mat')
% Find the test vhdl data in the transmit data, since we don't start
% packetizing immediately.
% vhdl_cdata = vhdl_cdata(80000:end);
sidx=strfind(data_transmit,vhdl_cdata(1:100));
data_transmit = data_transmit(sidx:end);

data_sim_buf = [];
startidx = 0;
for packidx = 1:(length(data_transmit)/6144)
    data_sim_buf = [data_sim_buf data_transmit(startidx+1:startidx+8192)];
    startidx = startidx+6144;
end


for length_to_test=1:length(vhdl_cdata)
    if ~isequal(data_sim_buf(1:length_to_test),vhdl_cdata(1:length_to_test))
        fprintf('Error found at %d\n',length_to_test)
        exp_i = int32(real(data_sim_buf(length_to_test)));
        exp_q = int32(imag(data_sim_buf(length_to_test)));
        rec_i = int32(real(vhdl_cdata(length_to_test)));
        req_q = int32(imag(vhdl_cdata(length_to_test)));
        fprintf('Expected real %d + j %d received %d + j %d \n',exp_i,exp_q,rec_i,req_q);
        fprintf('Expected 0x%s%s Received 0x%s%s\n',conv_hex12(exp_i),conv_hex12(exp_q),conv_hex12(rec_i),conv_hex12(req_q))
        break
    end
    if mod(length_to_test,100)==0
        fprintf('First %d samples correct!\n',length_to_test);
    end
end
if length_to_test<length(vhdl_cdata)
    startidx = floor((length_to_test-1)/16)*16-127;
    fprintf('Expected data:\n')
    for widx=startidx:16:length_to_test+16
        fprintf('Widx %d 0x',widx-1)
        for pidx=15:-1:0
            sample_i = real(data_sim_buf(widx+pidx));
            sample_q = imag(data_sim_buf(widx+pidx));
            fprintf('%s%s',conv_hex12(sample_i),conv_hex12(sample_q))
            if pidx==0
                fprintf('\n')
            end
        end
    end
    fprintf('\n\n\nReceived data:\n')
    for widx=startidx:16:length_to_test+16
        fprintf('Widx %d 0x',widx-1)
        for pidx=15:-1:0
            sample_i = real(vhdl_cdata(widx+pidx));
            sample_q = imag(vhdl_cdata(widx+pidx));
            fprintf('%s%s',conv_hex12(sample_i),conv_hex12(sample_q))
            if pidx==0
                fprintf('\n')
            end
        end
    end
end