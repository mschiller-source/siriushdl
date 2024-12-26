puts "Getting Destination registers"
set dst_ff [get_cells -compatibility_mode *gc_sync_reg_block.sync0[*]]
foreach_in_collection cell $dst_ff {
  set name [get_cell_info -name $cell]
  puts "Destination FF $name "
}

set_false_path -to $dst_ff
set_data_delay -to $dst_ff -get_value_from_clock_period min_clock_period -value_multiplier 0.9

# because we are doing this in mass, not on an entity, this may overconstrain.
#set_max_skew -to $dst_ff -get_skew_value_from_clock_period min_clock_period -skew_value_multiplier 0.8

# set the false path for notiming mode
set_false_path -to [get_cells -compatibility_mode *gc_sync_reg_blocknotiming.sync0[*]]