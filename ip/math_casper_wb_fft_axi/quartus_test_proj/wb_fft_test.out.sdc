## Generated SDC file "wb_fft_test.out.sdc"

## Copyright (C) 2023  Intel Corporation. All rights reserved.
## Your use of Intel Corporation's design tools, logic functions 
## and other software and tools, and any partner logic 
## functions, and any output files from any of the foregoing 
## (including device programming or simulation files), and any 
## associated documentation or information are expressly subject 
## to the terms and conditions of the Intel Program License 
## Subscription Agreement, the Intel Quartus Prime License Agreement,
## the Intel FPGA IP License Agreement, or other applicable license
## agreement, including, without limitation, that your use is for
## the sole purpose of programming logic devices manufactured by
## Intel and sold by Intel or its authorized distributors.  Please
## refer to the Intel FPGA Software License Subscription Agreements 
## on the Quartus Prime software download page.


## VENDOR  "Intel Corporation"
## PROGRAM "Quartus Prime"
## VERSION "Version 23.4.0 Build 79 11/22/2023 SC Pro Edition"

## DATE    "Fri Dec  8 19:34:13 2023"

##
## DEVICE  "AGIB027R31B1E1V"
##


#**************************************************************
# Time Information
#**************************************************************

set_time_format -unit ns -decimal_places 3



#**************************************************************
# Create Clock
#**************************************************************

create_clock -name {internal_clk} -period 10.000 -waveform { 0.000 5.000 } [get_nodes { auto_fab*|*|*sdm_gpo_out_user_reset~internal_ctrl_clock }]
create_clock -name {clkgen|iopll_0_refclk} -period 10.000 -waveform { 0.000 5.000 } [get_ports {i_ref_clk}]


#**************************************************************
# Create Generated Clock
#**************************************************************

create_generated_clock -name {clkgen|iopll_0_n_cnt_clk} -source [get_ports {i_ref_clk}] -duty_cycle 50/1 -multiply_by 1 -master_clock {clkgen|iopll_0_refclk} [get_registers {clkgen|iopll_0|tennm_pll~ncntr_reg}] 
create_generated_clock -name {clkgen|iopll_0_m_cnt_clk} -source [get_ports {i_ref_clk}] -duty_cycle 50/1 -multiply_by 1 -divide_by 15 -master_clock {clkgen|iopll_0_refclk} [get_registers {clkgen|iopll_0|tennm_pll~mcntr_reg}] 
create_generated_clock -name {dspclk} -source [get_ports {i_ref_clk}] -duty_cycle 50/1 -multiply_by 15 -divide_by 2 -master_clock {clkgen|iopll_0_refclk} [get_pins {clkgen|iopll_0|tennm_pll|outclk[1]}] 


#**************************************************************
# Set Clock Latency
#**************************************************************



#**************************************************************
# Set Clock Uncertainty
#**************************************************************

set_clock_uncertainty -rise_from [get_clocks {clkgen|iopll_0_m_cnt_clk}] -rise_to [get_clocks {clkgen|iopll_0_m_cnt_clk}]  0.030  
set_clock_uncertainty -rise_from [get_clocks {clkgen|iopll_0_m_cnt_clk}] -fall_to [get_clocks {clkgen|iopll_0_m_cnt_clk}]  0.030  
set_clock_uncertainty -fall_from [get_clocks {clkgen|iopll_0_m_cnt_clk}] -rise_to [get_clocks {clkgen|iopll_0_m_cnt_clk}]  0.030  
set_clock_uncertainty -fall_from [get_clocks {clkgen|iopll_0_m_cnt_clk}] -fall_to [get_clocks {clkgen|iopll_0_m_cnt_clk}]  0.030  
set_clock_uncertainty -rise_from [get_clocks {clkgen|iopll_0_n_cnt_clk}] -rise_to [get_clocks {clkgen|iopll_0_n_cnt_clk}]  0.030  
set_clock_uncertainty -rise_from [get_clocks {clkgen|iopll_0_n_cnt_clk}] -fall_to [get_clocks {clkgen|iopll_0_n_cnt_clk}]  0.030  
set_clock_uncertainty -fall_from [get_clocks {clkgen|iopll_0_n_cnt_clk}] -rise_to [get_clocks {clkgen|iopll_0_n_cnt_clk}]  0.030  
set_clock_uncertainty -fall_from [get_clocks {clkgen|iopll_0_n_cnt_clk}] -fall_to [get_clocks {clkgen|iopll_0_n_cnt_clk}]  0.030  
set_clock_uncertainty -rise_from [get_clocks {clkgen|iopll_0_refclk}] -rise_to [get_clocks {clkgen|iopll_0_refclk}]  0.030  
set_clock_uncertainty -rise_from [get_clocks {clkgen|iopll_0_refclk}] -fall_to [get_clocks {clkgen|iopll_0_refclk}]  0.030  
set_clock_uncertainty -rise_from [get_clocks {clkgen|iopll_0_refclk}] -rise_to [get_clocks {dspclk}]  0.030  
set_clock_uncertainty -rise_from [get_clocks {clkgen|iopll_0_refclk}] -fall_to [get_clocks {dspclk}]  0.030  
set_clock_uncertainty -fall_from [get_clocks {clkgen|iopll_0_refclk}] -rise_to [get_clocks {clkgen|iopll_0_refclk}]  0.030  
set_clock_uncertainty -fall_from [get_clocks {clkgen|iopll_0_refclk}] -fall_to [get_clocks {clkgen|iopll_0_refclk}]  0.030  
set_clock_uncertainty -fall_from [get_clocks {clkgen|iopll_0_refclk}] -rise_to [get_clocks {dspclk}]  0.030  
set_clock_uncertainty -fall_from [get_clocks {clkgen|iopll_0_refclk}] -fall_to [get_clocks {dspclk}]  0.030  
set_clock_uncertainty -rise_from [get_clocks {dspclk}] -rise_to [get_clocks {dspclk}]  0.030  
set_clock_uncertainty -rise_from [get_clocks {dspclk}] -fall_to [get_clocks {dspclk}]  0.030  
set_clock_uncertainty -fall_from [get_clocks {dspclk}] -rise_to [get_clocks {dspclk}]  0.030  
set_clock_uncertainty -fall_from [get_clocks {dspclk}] -fall_to [get_clocks {dspclk}]  0.030  


#**************************************************************
# Set Input Delay
#**************************************************************



#**************************************************************
# Set Output Delay
#**************************************************************



#**************************************************************
# Set Clock Groups
#**************************************************************

set_clock_groups -asynchronous -group [get_clocks {internal_clk}] 


#**************************************************************
# Set False Path
#**************************************************************

set_false_path -through [get_pins {clkgen|iopll_0|tennm_pll|dprio_rst_n}]  
set_false_path -from [get_keepers -no_duplicates {clkgen|iopll_0|tennm_pll~pll_e_reg__nff}] -to [get_keepers -no_duplicates {pll_locked_d1~IRTM_2}]


#**************************************************************
# Set Multicycle Path
#**************************************************************



#**************************************************************
# Set Maximum Delay
#**************************************************************



#**************************************************************
# Set Minimum Delay
#**************************************************************



#**************************************************************
# Set Input Transition
#**************************************************************

