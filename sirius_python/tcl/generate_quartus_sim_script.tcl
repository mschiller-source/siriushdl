#-------------------------------------------------------------------------------
#--    _____                       _   _             _           _            --
#--   / ____|                     | | (_)           | |         | |           --
#--  | (___  _   _ _ __   ___  ___| |_ ___   _____  | |     __ _| |__  ___    --
#--   \___ \| | | | '_ \ / _ \/ __| __| \ \ / / _ \ | |    / _` | '_ \/ __|   --
#--   ____) | |_| | | | |  __/ (__| |_| |\ V /  __/ | |___| (_| | |_) \__ \   --
#--  |_____/ \__, |_| |_|\___|\___|\__|_| \_/ \___| |______\__,_|_.__/|___/   --
#--           __/ |                                                           --
#--          |___/                                                            --
#--                                                                           --
#-- Intellectual Property of Synective AB, Sweden                             --
#-- Copyright (c) Synective Labs AB 2022, All Rights Reserved                 --
#-------------------------------------------------------------------------------
#--  % File Name   : generate_quartus_sim_script.tcl
#--  % Project     : synective blog
#--  % Version     : 1.0
#--  % Author      : Ahmad Zaklouta (ahmad.zaklouta@synective.se)
#--  % Date Created: 2022-03-26
#--  % Language    : tcl
#--  % Library     :
#--  % Dependencies: -
#--    - quartus_sh (quartus executable)
#--    - ip_generation (quartus executable)
#--    - ip-setup-simulation (quartus executable)
#      -  
#-------------------------------------------------------------------------------
#--  Revision History                                                         --
#--                                                                           --
#--   Ver    Date      Sign  Change Description                               --
#--  ----- ---------  ------ ---------------------------------------------------
#--  1.0   22-03-26    A-Z   Initial version.
#--
#-------------------------------------------------------------------------------
#--  TODO List
#--  -
#-------------------------------------------------------------------------------
#--  Description:
#--  - tcl script to generate quartus simulation scripts.
#--  -
#-------------------------------------------------------------------------------
package require cmdline
load_package project

set options {\
    { "project.arg" "" "Project name" }\
    { "sim_path.arg" "" "Simulation path" }\
    { "standard_lib_dir.arg" "" "Simulation standard lib path" }\
    { "simulator.arg" "" "simulator <modelsim/questasim>" }\
    { "ip_generation.arg" "" "do ip generation <yes/no>" }\
    { "support_logic.arg" "" "do support-logic Generation <yes/no>" }
    { "standard_lib.arg" "" "compile standard library <yes/no>" }\
    { "sim_lang.arg" "" "simulation language <verilog/vhdl>" }
}
array set opts [::cmdline::getoptions quartus(args) $options]

append sim_dir $opts(sim_path) /quartus
append standard_lib_dir $opts(standard_lib_dir) /quartus

# generate IP files (default ON, default sim language verilog)
if {$opts(ip_generation)} {
  puts "GENERATE QUARTUS SIM SCRIPT INFO: Starting IP Generation.\n"
  if {[catch {qexec "quartus_ipgenerate $opts(project) --generate_project_ip_files -simulation $opts(sim_lang) -synthesis $opts(sim_lang) -simulator $opts(simulator) --clear_ip_generation_dirs"} result]} {
      puts "Result: $result\n"
      post_message -type error "GENERATE QUARTUS SIM SCRIPT ERROR: IP Generation failed. See report files.\n"
      exit
  } else {
      puts "GENERATE QUARTUS SIM SCRIPT INFO: IP Generation was successful.\n"
  }
}

# some IPs (like f-tile) require Support-logic Generation (default is NO)
if {$opts(support_logic)} {
  puts "GENERATE QUARTUS SIM SCRIPT INFO: Starting Support-logic Generation.\n"
  if {[catch {qexec "quartus_sh --flow compile $opts(project) -start quick_elab -end tlg"} result]} {
      puts "Result: $result\n"
      post_message -type error "GENERATE QUARTUS SIM SCRIPT ERROR: Support-logic Generation failed. See report files.\n"
      exit
  } else {
      puts "GENERATE QUARTUS SIM SCRIPT INFO: Support-logic Generation was successful.\n"
  }
}


# generate simulation scripts
# this will generate the simulation scripts in ROOT/<simulation dir>/quartus
puts "GENERATE QUARTUS SIM SCRIPT INFO: Starting IP Simulation Script Generation.\n"
if {[catch {qexec "ip-setup-simulation --quartus-project=$opts(project) --output-directory=$sim_dir --compile-to-work"} result]} {
    puts "Result: $result\n"
    post_message -type error "GENERATE QUARTUS SIM SCRIPT ERROR: Quartus Simulation Scripts generation falied.\n"
    exit
} else {
    puts "GENERATE QUARTUS SIM SCRIPT INFO: Quartus Simulation Scripts generation was successfully.\n"
}

# compile quartus standard libraries
if {$opts(standard_lib)} {
  project_open $opts(project)
  # The syntax for the device family name in lowercase letters, with no spaces
  set family [string tolower [string map {" " ""} [get_global_assignment -name FAMILY]]]
  puts "GENERATE QUARTUS SIM SCRIPT INFO: Start Compiling Quartus Standard Libraries.\n"
  if {[catch {qexec "quartus_sh --simlib_comp -family $family -tool questasim -language vhdl -directory $standard_lib_dir"} result]} {
      puts "Result: $result\n"
      post_message -type error "GENERATE QUARTUS SIM SCRIPT ERROR: Compiling Quartus vhdl Standard Libraries failed.\n"
      exit
  } else {
      puts "GENERATE QUARTUS SIM SCRIPT INFO: Compiling Quartus vhdl Standard Libraries was successful.\n"
      puts "Quartus vhdl standard libraries have been compiled into $sim_dir/vhdl_libs"
  }
  if {[catch {qexec "quartus_sh --simlib_comp -family $family -tool questasim -language verilog -directory $standard_lib_dir"} result]} {
      puts "Result: $result\n"
      post_message -type error "GENERATE QUARTUS SIM SCRIPT ERROR: Compiling Quartus Verilog Standard Libraries failed.\n"
      exit
  } else {
      puts "GENERATE QUARTUS SIM SCRIPT INFO: Compiling Quartus Verilog Standard Libraries was successful.\n"
      puts "Quartus verilog standard libraries have been compiled into $sim_dir/verilog_libs"
  }
}

