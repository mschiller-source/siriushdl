#because this is a gray code, we need very little constraint here
set_false_path -from [get_keepers {*gc_async_fifo|rcb.gray[*]}] -to [get_keepers {*gc_async_fifo|rcb_d1[*]}] 
set_false_path -from [get_keepers {*gc_async_fifo|rcb.bin[*]}] -to [get_keepers {*gc_async_fifo|rcb_d1[*]}] 
set_false_path -from [get_keepers {*gc_async_fifo|wcb.bin[*]}] -to [get_keepers {*gc_async_fifo|wcb_d1[*]}]
set_false_path -from [get_keepers {*gc_async_fifo|wcb.gray[*]}] -to [get_keepers {*gc_async_fifo|wcb_d1[*]}] 


set_data_delay -from [get_keepers {*gc_async_fifo|rcb.gray[*]}] -to [get_keepers {*gc_async_fifo|rcb_d1[*]}] -get_value_from_clock_period min_clock_period -value_multiplier 1.75
set_max_skew -from [get_keepers {*gc_async_fifo|rcb.gray[*]}] -to [get_keepers {*gc_async_fifo|rcb_d1[*]}]  -get_skew_value_from_clock_period min_clock_period -skew_value_multiplier 1.2

set_data_delay -from [get_keepers {*gc_async_fifo|rcb.bin[*]}] -to [get_keepers {*gc_async_fifo|rcb_d1[*]}] -get_value_from_clock_period min_clock_period -value_multiplier 1.75
set_max_skew -from [get_keepers {*gc_async_fifo|rcb.bin[*]}] -to [get_keepers {*gc_async_fifo|rcb_d1[*]}] -get_skew_value_from_clock_period min_clock_period -skew_value_multiplier 1.2

set_data_delay -from [get_keepers {*gc_async_fifo|wcb.bin[*]}] -to [get_keepers {*gc_async_fifo|wcb_d1[*]}] -get_value_from_clock_period min_clock_period -value_multiplier 1.75
set_max_skew -from [get_keepers {*gc_async_fifo|wcb.bin[*]}] -to [get_keepers {*gc_async_fifo|wcb_d1[*]}] -get_skew_value_from_clock_period min_clock_period -skew_value_multiplier 1.2

set_data_delay -from [get_keepers {*gc_async_fifo|wcb.gray[*]}] -to [get_keepers {*gc_async_fifo|wcb_d1[*]}] -get_value_from_clock_period min_clock_period -value_multiplier 1.75
set_max_skew -from [get_keepers {*gc_async_fifo|wcb.gray[*]}] -to [get_keepers {*gc_async_fifo|wcb_d1[*]}]  -get_skew_value_from_clock_period min_clock_period -skew_value_multiplier 1.2
