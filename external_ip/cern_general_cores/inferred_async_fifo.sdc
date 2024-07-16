set srcA_ff [get_keepers -no_duplicates {afifo_cc_block.wcb.gray[*]*}]
#set srcB_ff [get_keepers -no_duplicates {afifo_cc_block.wcb.bin[*]*}]
set srcC_ff [get_keepers -no_duplicates {afifo_cc_block.rcb.gray[*]*}]
#set srcD_ff [get_keepers -no_duplicates {afifo_cc_block.rcb.bin[*]*}]


set dstA_ff [get_keepers -no_duplicates {afifo_cc_block.wcb_d1[*]*}]
set dstB_ff [get_keepers -no_duplicates {afifo_cc_block.rcb_d1[*]*}]

#because this is a gray code, we need very little constraint here

set_false_path -from $srcA_ff -to $dstA_ff
#set_false_path -from $srcB_ff -to $dstA_ff
set_false_path -from $srcC_ff -to $dstB_ff
#set_false_path -from $srcD_ff -to $dstB_ff

set ack_delay_multiplier 0.8
set ack_max_skew 0.8

#set_data_delay -from $srcC_ff -to $dstB_ff -get_value_from_clock_period dst_clock_period -value_multiplier $ack_delay_multiplier
set_max_skew -from $srcC_ff -to $dstB_ff -get_skew_value_from_clock_period min_clock_period -skew_value_multiplier $ack_max_skew

#set_data_delay -from $srcD_ff -to $dstB_ff -get_value_from_clock_period dst_clock_period -value_multiplier $ack_delay_multiplier
#set_max_skew -from $srcD_ff -to $dstB_ff -get_skew_value_from_clock_period min_clock_period -skew_value_multiplier $ack_max_skew

#set_data_delay -from $srcA_ff -to $dstA_ff -get_value_from_clock_period dst_clock_period -value_multiplier $ack_delay_multiplier
set_max_skew -from $srcA_ff -to $dstA_ff -get_skew_value_from_clock_period min_clock_period -skew_value_multiplier $ack_max_skew

#set_data_delay -from $srcB_ff -to $dstA_ff -get_value_from_clock_period dst_clock_period -value_multiplier $ack_delay_multiplier
#set_max_skew -from $srcB_ff -to $dstA_ff -get_skew_value_from_clock_period min_clock_period -skew_value_multiplier $ack_max_skew

set_net_delay -max -get_value_from_clock_period dst_clock_period -value_multiplier $ack_delay_multiplier -from $srcA_ff -to $dstA_ff
#set_net_delay -max -get_value_from_clock_period dst_clock_period -value_multiplier $ack_delay_multiplier -from $srcB_ff -to $dstA_ff
set_net_delay -max -get_value_from_clock_period dst_clock_period -value_multiplier $ack_delay_multiplier -from $srcC_ff -to $dstB_ff
#set_net_delay -max -get_value_from_clock_period dst_clock_period -value_multiplier $ack_delay_multiplier -from $srcD_ff -to $dstB_ff