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
#--  % File Name   : create_quartus_compile_order.tcl
#--  % Project     : synective blog
#--  % Version     : 1.0
#--  % Author      : Ahmad Zaklouta (ahmad.zaklouta@synective.se)
#--  % Date Created: 2022-03-26
#--  % Language    : tcl
#--  % Library     :
#--  % Dependencies: -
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
#--  - tcl script to create quartus IPs/memory compile order file.
#--  -
#-------------------------------------------------------------------------------
append QSYS_SIMDIR [lindex $::argv 0] /quartus/
set USER_DEFINED_COMPILE_OPTIONS ""
set USER_DEFINED_VHDL_COMPILE_OPTIONS ""
set USER_DEFINED_VERILOG_COMPILE_OPTIONS ""

source $QSYS_SIMDIR/common/modelsim_files.tcl

puts "\nCREATE QUARTUS COMPILE ORDER INFO: Starting extracting required files for Quartus IPs.\n"

proc elab_option {} {
  set ELAB_OPTIONS ""
  if {[catch {exec vsim -version} result] == 0} { 
    if { ![ string match "*-64 vsim*" $result ] } {
      set SIMULATOR_TOOL_BITNESS "bit_32"
    } else {
      set SIMULATOR_TOOL_BITNESS "bit_64"
    }
    append ELAB_OPTIONS [subst [get_elab_options $SIMULATOR_TOOL_BITNESS]]
  } else { 
      puts "CREATE QUARTUS COMPILE ORDER Warning: Error getting elaboration options\n"
  } 
  return $ELAB_OPTIONS
}

set filename "quartus_ip_simulation_files.txt"
# open the filename for writing
set fileId [open $QSYS_SIMDIR$filename "w"]

set common_design_files [dict create]
set common_design_files [dict merge [get_common_design_files $USER_DEFINED_COMPILE_OPTIONS $USER_DEFINED_VERILOG_COMPILE_OPTIONS $USER_DEFINED_VHDL_COMPILE_OPTIONS "$QSYS_SIMDIR"]]
set design_files [dict values $common_design_files]
set design_files [concat $design_files [get_design_files $USER_DEFINED_COMPILE_OPTIONS $USER_DEFINED_VERILOG_COMPILE_OPTIONS $USER_DEFINED_VHDL_COMPILE_OPTIONS "$QSYS_SIMDIR"]]

foreach item $design_files {
    regexp {"([^""]*)"} $item -> data
    puts $fileId $data
}
close $fileId

set filename "quartus_ip_memory_files.txt"
# open the filename for writing
set fileId [open $QSYS_SIMDIR$filename "w"]

set memory_files [list]
set memory_files [concat $memory_files [get_memory_files "$QSYS_SIMDIR"]]

foreach item $memory_files {
  puts $fileId $item
}
close $fileId

puts "CREATE QUARTUS COMPILE ORDER INFO: Extracting required files for Quartus IPs was successful.\n"
puts "CREATE QUARTUS COMPILE ORDER INFO: list of required IPs files available in $QSYS_SIMDIR\\quartus_ip_simulation_files.txt.\n"
puts "CREATE QUARTUS COMPILE ORDER INFO: list of required memory files available in $QSYS_SIMDIR\\quartus_ip_memory_files.txt.\n"