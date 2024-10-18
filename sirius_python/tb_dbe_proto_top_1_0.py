#from vunit import VUnit
#import numpy as np
#import sys
#import os
#from pathlib import Path
#from scipy.io import savemat
##dir_path = os.path.dirname(os.path.realpath(__file__))
##print(dir_path)
##path_to_siriushdl_ip = os.path.join(dir_path,"../../../")
##sys.path.append(path_to_siriushdl_ip)
#
##from sirius_python.math_log10_1_0 import math_log10_fp as math_log10;
##from sirius_python.math_round_sat_1_0 import roundsat as roundsat;
##from sirius_python.dsp_nci_spec_analyzer_1_0 import dsp_nci_spec_analyzer_1_0_fp as nci_spec;
#
#import math_round_sat_1_0 as math_rs
#import dsp_nci_spec_analyzer_1_0 as dsp_nci
#from scipy.fft import fftshift
#from scipy.fft import fft
#
#
#def make_dbeproto_preconfig(fftsize,nci_func,nci_frames_per_output,nci_offset_dbV,nci_use_aximm,nci_use_axis,fft_in_data_bit_width,fft_out_data_bit_width,fft_frames_to_generate,fft_scale_sched):
#    """
#    Return a precheck function that will generate input data.
#    """
#
#    def pre_config(output_path):
#        print("Creating DBE Proto Top config files")
#        # Make the NCI Configuration File
#        output_file = Path(output_path) / f"nci_input_regs.txt"
#        f = open(output_file,'w')
#        header = np.zeros(8,dtype=np.int32)
#        header[0] = nci_func
#        header[1] = nci_frames_per_output
#        header[2] = nci_offset_dbV*256
#        header[3] = nci_use_aximm
#        header[4] = nci_use_axis
#        header[7] = 2129510127  #0x7EEDBEEF 
#        np.savetxt(f,header,fmt='%d')
#        f.close()
#
#        # make the FFT Configuration File
#        output_file = Path(output_path) / f"fft_input_regs.txt"
#        f = open(output_file,'w')
#        header = np.zeros(8,dtype=np.uint32)
#        header[0] = fftsize
#        header[1] = fft_in_data_bit_width
#        header[2] = fft_frames_to_generate*fftsize
#        header[3] = fft_scale_sched
#        header[7] = 2122219905
#        np.savetxt(f,header,fmt='%u')
#        f.close() 
#
#        print("Creating DBE Proto Top data files")
#        d_indices = np.arange(0,fft_frames_to_generate*(fftsize))
#        # Generate a near cw with 12-bits
#        data = 64*np.exp(1.0j * 2*np.pi * d_indices*(-2e9/8e9))
#        noise = data;
#        noise.real = np.random.normal(0, 32, size=(data.shape[0]))
#        noise.imag = np.random.normal(0, 32, size=(data.shape[0]))
#        data = data + noise
#        data = math_rs.roundsat(data,1,fft_in_data_bit_width,0,1,1,1)
#        output_file = Path(output_path) / f"DataInput0.txt"
#        f = open(output_file,'w')
#        data_to_write = np.zeros(data.size,dtype=np.int32)
#        data_to_write = np.real(data)
#        np.savetxt(f,data_to_write,fmt='%d')
#        f.close()
#        output_file = Path(output_path) / f"DataInput1.txt"
#        f = open(output_file,'w')
#        data_to_write = np.zeros(data.size,dtype=np.int32)
#        data_to_write = np.imag(data)
#        np.savetxt(f,data_to_write,fmt='%d')
#        f.close() 
#        print("Completed creation of DBE Proto Top files")
#        return True
#    return pre_config
#
#def make_dbeproto_postcheck(fftsize,nci_func,nci_frames_per_output,nci_offset_dbV,nci_use_aximm,nci_use_axis,fft_in_data_bit_width,fft_out_data_bit_width,fft_frames_to_generate,fft_scale_sched):
#    """
#    Return a post check function
#    """
#    
#    def post_check(output_path):
#        print("DBE Proto Post check: Not Implemented")
#        return True
#        
#
#    return post_check
#
#def tb_dbe_proto_top_setup_1_0(ui):
#  testbench=ui.test_bench("tb_dbe_proto_top_1_0")
#  testbench.set_attribute(".noquestafree","true")  # these tests for have issues in free questa, so only run them in other tools
#  #testbench.set_attribute(".licquestaonly","true")
#  testbench.set_attribute(".nonvc","true") # this test breaks the memory limit on nvc
#  testbench.set_attribute(".noghdl","true")
#  testbench.set_attribute(".dbetop","true") # runs as it's own job in licensed questa
#  # General settings for testcase
#
#  fftsize=8192
#  wb_factor=16
#  
#  nci_func=1
#  nci_frames_per_output=2048
#  
#  nci_offset_dbV=16.25
#  nci_use_aximm=1
#  nci_use_axis=1
#
#  fft_in_data_bit_width=12
#  fft_out_data_bit_width=18
#  fft_frames_to_generate=8*nci_frames_per_output;
#
#  fft_scale_sched = 0
#  for stage in range(0,13):
#    if (stage % 2)==1:
#      fft_scale_sched = fft_scale_sched + 2**stage
#      # scale at Stage 0
#    if stage==0:
#      fft_scale_sched = fft_scale_sched + 2**stage
#    if stage==2:
#      fft_scale_sched = fft_scale_sched + 2**stage
#
#
#  expected_output=(fftsize*((fft_frames_to_generate//nci_frames_per_output)-3))
#  sim_length = 80000 #80 millisecond simulation time.
#
#  testbench.add_config(
#    pre_config=make_dbeproto_preconfig(fftsize,nci_func,nci_frames_per_output,nci_offset_dbV,nci_use_aximm,nci_use_axis,fft_in_data_bit_width,fft_out_data_bit_width,fft_frames_to_generate,fft_scale_sched),
#    post_check=make_dbeproto_postcheck(fftsize,nci_func,nci_frames_per_output,nci_offset_dbV,nci_use_aximm,nci_use_axis,fft_in_data_bit_width,fft_out_data_bit_width,fft_frames_to_generate,fft_scale_sched),
#    name="basic",
#    generics=dict(g_expected_output_data=expected_output,g_max_simulation_length_us=sim_length))
   


from vunit import VUnit, VUnitCLI
from vunit.sim_if.factory import SIMULATOR_FACTORY

def tb_dbe_proto_top_setup_1_0(lib,ui,root):
    #testbench=ui.test_bench("tb_dbe_input_processor_1_0")
    print(f"Root = {root}")
    testbench = ui.add_cocotb_testbench(root / "sirius_python/cocotb_dbe_proto_top_1_0")
    testbench.set_attribute(".noquestafree","true")  # these tests for have issues in free questa, so only run them in other tools
    testbench.set_attribute(".licquestaonly","true")
    testbench.set_attribute(".dbe_top","true")
    testbench.add_config(name="ShortPPS",generics={"g_pps_clock_hz": 30000})