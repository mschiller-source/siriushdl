puts "Getting Destination registers"
set dst_ff [get_cells -compatibility_mode *gc_sync_block.sync0]
foreach_in_collection cell $dst_ff {
  set name [get_cell_info -name $cell]
  puts "Destination FF $name "
}

set_false_path -to $dst_ff
set_data_delay -to $dst_ff -get_value_from_clock_period dst_clock_period -value_multiplier 1.9

#Shouldn't need skew constraint for this since not a bus
#set_max_skew -to $dst_ff -get_skew_value_from_clock_period src_clock_period -skew_value_multiplier 0.8