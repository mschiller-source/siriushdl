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
#--  % File Name   : quartus.py
#--  % Project     : synective blog
#--  % Version     : 1.0
#--  % Author      : Ahmad Zaklouta (ahmad.zaklouta@synective.se)
#--  % Date Created: 2022-03-26
#--  % Language    : python
#--  % Library     :
#--  % Dependencies: -
#--    - create_quartus_compile_order.tcl
#--    - generate_quartus_sim_script.tcl
#--    -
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
#--  - python script file to facilate adding Quartus IPs to vunit project.
#--  -
#-------------------------------------------------------------------------------

import sys
from pathlib import Path
from vunit import VUnit
from vunit.sim_if.factory import SIMULATOR_FACTORY
import os 
import subprocess as sp
from shutil import copyfile

# tcl scripts
create_quartus_compile_order = str(Path(__file__).parent / "tcl" / "create_quartus_compile_order.tcl")
generate_quartus_sim_script = str(Path(__file__).parent / "tcl" / "generate_quartus_sim_script.tcl")

def add_quartus_ips(vunit_obj, simulation_dir_path, standard_lib_path, quartus_project_file, 
                    simulator=None, ip_generation='yes', support_logic='no',
                    standard_lib='no', sim_lang='verilog'):
    """
    Add and compile if necessary all Quartus porject IPs to vunit project.
      vunit_obj : vunit object passed from vunit python runner.
      simulation_dir_path : path to simulation direcetory.
      quartus_project_file : full path to Quartus project file *.qpf.
      simulator=None : simulator name, only modelsim and questasim are supported for now.
                       - Default is None, simulator is fetched from SIMULATOR_FACTORY.
      ip_generation='yes' : run Quartus ip_generation <'yes'/'no'>.
                            - Default is 'yes', Quartus IPs must be generated for simulation either from Quartus or here.
      support_logic='no' : run Quartus support_logic Generation <'yes'/'no'>
                           rtus.py defines - Default is 'no', some Quartus IP like f-tile needs support_logic Generation for creating simulation model.
      standard_lib='no' : Compile Quartus standard libraries <'yes'/'no'>.
                          - Default is 'no', it is recommended to compile the libraries separatley and add them in python runner
                            as this process might take to long time.
      sim_lang='verilog' : simulation language for Quartus IPs and standard libraries <'verilog'/'vhdl'>.
                           - Default is 'verilog', verilog is recommended.
                             don't confuse this with your testbench simulation language, this is just for Quartus IPs and standard libraries.
      return : this function return the elaboration option for modelsim/questasim that should be used with set_sim_option("modelsim.vsim_flags")
               the elaboration options are extractied from Quartus simulation script.
    """

    # check if the quartus project exist
    if not Path(quartus_project_file).exists():
      print("Could not find quartus project %s" % quartus_project_file)
      sys.exit(1)

    simulator_class = SIMULATOR_FACTORY.select_simulator()
    simulator_name = simulator_class.name if simulator is None else simulator
    # only modelsim/questasim are supported for now
    if simulator_name != "modelsim" and simulator_name != "questasim":
      print("only modelsim/questasim are supported for now")
      sys.exit(1)
      
    # create quartus simulation scripts
    # This will create a directory "quartus" in SIMULATION_DIR_PATH that contains the generated scripts by Quartus
    sp.check_call("quartus_sh -t {} -project {} -sim_path {} -standard_lib_dir {} -simulator {} \
      -ip_generation {} -support_logic {} -standard_lib {} \
      -sim_lang {}".format(generate_quartus_sim_script, quartus_project_file, simulation_dir_path, standard_lib_path,
                           simulator_name, ip_generation, support_logic, standard_lib, sim_lang),shell=True)

    # create compile order file from quartus simulation scripts
    # this will extract the required Quartus IP simulation files and put them in quartus_ip_simulation_files.txt
    # and extract the required Quartus IP memory files and put them in quartus_ip_memory_files.txt
    elab_option = run_tcl_script(create_quartus_compile_order, str(simulation_dir_path))

    # generated file listing all Quartus IPs simulation files
    quartus_ip_file = simulation_dir_path / "quartus/quartus_ip_simulation_files.txt"
    # generated file listing all Quartus IPs memory files
    quartus_memory_file = simulation_dir_path / "quartus/quartus_ip_memory_files.txt"

    # add Quartus IPs files to vunit project
    add_from_quartus_compile_order_file(vunit_obj, simulation_dir_path, quartus_ip_file, quartus_memory_file)

    # Add Quartus standard libraries to vunit project as external libraries
    add_quartus_standard_libraries(vunit_obj, simulation_dir_path)
    
    return elab_option    
    
def run_tcl_script(script_name, *args):
    """
    function to run tcl script with argumnet
    """
    # Imported here: only the Quartus IP flow needs Tcl/Tk, and the CI image has no tkinter
    import tkinter as tk
    tcl = tk.Tk()
    tcl.tk.eval('set argv0 {{{}}}'.format(script_name))
    tcl.tk.eval('set argv {}; set argc 0')
    for a in args:
        tcl.tk.eval('lappend argv {{{}}}; incr argc'.format(a))
    tcl.tk.eval('source $argv0')
    elab_option = tcl.tk.eval('elab_option')
    return elab_option

def add_from_quartus_compile_order_file(vunit_obj, simulation_dir_path, quartus_ip_file, quartus_memory_file):
    """
    Add Quartus IP:s files from quartus_ip_file
    Copy Quartus IP:s memory files from quartus_memory_file to vunit_out/modelsim
    """
    # Create Quartus library
    quartus_lib = vunit_obj.add_library("quartus_lib")

    # add required quartus ip simulation files to quartus_lib
    unique = set()
    with Path(quartus_ip_file).open("r", encoding="utf-8") as ifile:
      for line in ifile.readlines():
        key = (Path(line).name)
        if key in unique:
          continue
        unique.add(key)  #auto_tiles
        if "test_jesd_auto_tiles" in line.strip():
          quartus_lib.add_source_files(line.strip(),defines={"TOP_LEVEL_ENTITY_INSTANCE_PATH":"test_jesd_inst"})
        else:
          quartus_lib.add_source_files(line.strip())

    # copy required quartus ip memory files to vunit_out/modelsim
    destination = str(simulation_dir_path / "modelsim")
    if not os.path.exists(destination):
      os.mkdir(destination)
    with Path(quartus_memory_file).open("r", encoding="utf-8") as ifile:
      for line in ifile.readlines():
        des = str(Path(destination) / Path(line.strip()).name)
        copyfile(line.strip(), des)
    
def add_quartus_standard_libraries(vunit_obj, simulation_dir_path):
    """
    Add Quartus standard libraries to vunit project as external libraries
    """
    # adding Quartus verilog libraries if they exist
    lib_path = Path(simulation_dir_path) / "quartus" / "verilog_libs"
    if Path(lib_path).exists():
      for dir in lib_path.iterdir():
        vunit_obj.add_external_library(dir.name, dir)
        print("Quartus verilog {} library has been added from {}".format(dir.name, str(Path(lib_path))))
    else:
      print("No Quartus VERILOG standard library found")

    # adding Quartus vhdl libraries if they exist
    lib_path = Path(simulation_dir_path) / "quartus" / "vhdl_libs"
    if Path(lib_path).exists():
      for dir in lib_path.iterdir():
        vunit_obj.add_external_library(dir.name, dir)
        print("Quartus vhdl {} library has been added from {}".format(dir.name, str(Path(lib_path))))
    else:
      print("No Quartus VHDL standard library found")