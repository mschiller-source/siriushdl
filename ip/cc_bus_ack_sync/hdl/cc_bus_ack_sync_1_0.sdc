#--------------------------------------------------------------------------------
#-- NRAO ngVLA
#-- SiriusHDL Library
#--------------------------------------------------------------------------------
#--
#-- Unit name:  cc_bus_ack_sync_1_0
#-- Created by: Matthew Schiller
#-- Created on: September 27, 2023
#-- Description: Intel Constraints for cc_bus_ack_Sync_1_0 block
#
#--------------------------------------------------------------------------------
#-- Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA
#--------------------------------------------------------------------------------
set srcA_ff [get_keepers -no_duplicates {*cc_bus_ack_block.latched_data_clkA[*]*}]
set srcB_ff [get_keepers -no_duplicates {*cc_bus_ack_block.return_ack*}]
set srcC_ff [get_keepers -no_duplicates {cc_bus_ack_block.reset_hold_clkB*}]

set dstA_ff [get_keepers -no_duplicates {*cc_bus_ack_block.latched_data_clkB_p1[*]*}]
set dstB_ff [get_keepers -no_duplicates {*cc_bus_ack_block.return_ack_clkA_p1*}]
set dstC_ff [get_keepers -no_duplicates {*cc_bus_ack_block.reset_hold_clkA_p1*}]

#because this is a gray code, we need very little constraint here

set_false_path -from $srcA_ff -to $dstA_ff
set_false_path -from $srcB_ff -to $dstB_ff
set_false_path -from $srcC_ff -to $dstC_ff

set ack_delay_multiplier 0.8
set ack_max_skew 0.8

#set_data_delay -from $srcA_ff -to $dstA_ff -get_value_from_clock_period dst_clock_period -value_multiplier $ack_delay_multiplier
set_max_skew -from $srcA_ff -to $dstA_ff -get_skew_value_from_clock_period min_clock_period -skew_value_multiplier $ack_max_skew
#set_data_delay -from $srcB_ff -to $dstB_ff -get_value_from_clock_period dst_clock_period -value_multiplier $ack_delay_multiplier
set_max_skew -from $srcB_ff -to $dstB_ff -get_skew_value_from_clock_period min_clock_period -skew_value_multiplier $ack_max_skew

set_net_delay -max -get_value_from_clock_period dst_clock_period -value_multiplier $ack_delay_multiplier -from $srcA_ff -to $dstA_ff
set_net_delay -max -get_value_from_clock_period dst_clock_period -value_multiplier $ack_delay_multiplier -from $srcB_ff -to $dstB_ff