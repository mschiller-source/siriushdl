from vunit import VUnit
import numpy as np
import sys
import os
from pathlib import Path

dir_path = os.path.dirname(os.path.realpath(__file__))
print(dir_path)
path_to_siriushdl_ip = os.path.join(dir_path,"../../../")
sys.path.append(path_to_siriushdl_ip)

from sirius_python.math_log10_1_0 import math_log10_fp as math_log10;
from sirius_python.math_round_sat_1_0 import roundsat as roundsat;


def make_nci_preconfig(fft_size,data_bit_width,func_to_test,frames_per_output,offset,data):
    """
    Return a precheck function that will generate input data.
    """

    def pre_config(output_path):
        output_file = Path(output_path) / f"input_data.txt"
        f = open(output_file,'w')
        header = np.zeros(8,dtype=np.uint32)
        header[0] = fft_size
        header[1] = data_bit_width
        header[2] = data.size
        header[7] = 2122219905 #0x7E7E8181
        np.savetxt(f,header,fmt='%u')
        data_to_write = np.zeros(2*data.size,dtype=np.int32)
        data_to_write[0::2] = np.real(data)
        data_to_write[1::2] = np.imag(data)
        
        np.savetxt(f,data_to_write,fmt='%d')
        f.close()
        output_file = Path(output_path) / f"input_regs.txt"
        f = open(output_file,'w')
        header = np.zeros(8,dtype=np.uint32)
        header[0] = func_to_test
        header[1] = frames_per_output
        header[2] = offset
        header[7] = 4276993775  #0xFEEDBEEF 
        np.savetxt(f,header,fmt='%u')
        f.close()       
        return True
    return pre_config

def make_nci_postcheck(fft_size,data_bit_width,func_to_test,frames_per_output):
    """
    Return a precheck function that will generate input data and a "register" file
    """
    
    def post_check(output_path):
        # Read the data created by the pre_config script
        input_file = Path(output_path) / f"input_data.txt"
        input_data = np.loadtxt(input_file,dtype="int")
        header = input_data    
        input_cdata = input_data[8:input_data.size:2]+1j*input_data[9:input_data.size:2]
        if header[0] != (2**fft_size):
            print("Bad Header in input data")
            return False
        if header[1] != (data_bit_width):
            print("Input Data width mismatch")
            return False
        if header[2] != input_cdata.size:
            print("Input Data size mismatch")
            return False  
        if header[3] != scale_sched:
            print("Input Data Scale Mismatch")
            return False
        if header[7] != 2122219905:
            print("Input Data Magic Word Mismatch")
            return False
        
        # Read the stage data files (if they exist)
        #stage_data = np.zeros((input_cdata.size,g_fftsize_log2+1),dtype=np.complex128)
        #for stageidx in range(0,g_fftsize_log2+1):
            #stage_file = Path(output_path) / f"stage_data{stageidx}.txt"
            #data = np.loadtxt(stage_file,dtype="int32")
            #stage_cdata = data[0:data.size:2]+1j*data[1:data.size:2]
            #stage_data[:,stageidx] = stage_cdata
        

        output_file = Path(output_path) / f"output_data.txt"
        data = np.loadtxt(output_file,dtype="int32")
        print("Post check: %s" % str(output_file))
        vhdl_cdata = data[0:data.size:2]+1j*data[1:data.size:2]
        if input_cdata.shape != vhdl_cdata.shape:
            print("Fft Post check: Unexpected Data length")
            return False
        import shutil
        # Copy the download twiddle lookup tables into the script directory so they get used.
        for twididx in range(0,g_fftsize_log2):
            twid_size = 2**twididx
            twid_file = Path(output_path) / f"twiddlepkg_twidth{g_twiddle_width}_fftsize{twid_size}.txt"
            shutil.copy2(twid_file,os.path.realpath(os.path.dirname(__file__)))

        # VHDL only support DIF, and is configured to do bitrev
        if g_use_reorder==True:
            do_output_bit_rev = 1
        else:
            do_output_bit_rev = 0
        g_bits_to_round_off = np.zeros(g_fftsize_log2)
        g_output_width = g_out_dat_w * np.ones(g_fftsize_log2)
        for bit_idx in range(0,g_fftsize_log2):
            bit = (scale_sched >> bit_idx) & 1
            if bit==1:
                g_bits_to_round_off[bit_idx]=1
            else:
                g_bits_to_round_off[bit_idx]=0
        
        expected_cdata,stagedebug=pfft(input_cdata,g_fftsize_log2,g_twiddle_width,g_do_rounding,g_do_saturation,g_output_width,g_bits_to_round_off,1,0,do_output_bit_rev)

        file_path = Path(output_path) / f"matdata_debug.mat"
        matdict = {}
        matdict['expected_cdata'] = expected_cdata
        matdict['stagedebug'] = stagedebug
        matdict['vhdl_cdata'] = vhdl_cdata
        #matdict['stage_data'] = stage_data
        matdict['input_cdata'] = input_cdata
        #io.savemat(file_path, matdict)


        if np.array_equal(expected_cdata[:,0],vhdl_cdata):
            print("VHDL Matched Python!")
            print("Test Passed!")
            return True
        else:
            print("Data Did not match!")
            return False
        

    return post_check

def tb_dsp_nci_spec_analyzer_1_0_setup(ui):
  testbench=ui.test_bench("tb_dsp_nci_spec_analyzer_1_0")
  #testbench.add_config(name="InputIntFracLargerSatRound",generics=dict(g_input_int_width=7,g_input_frac_width=8,g_output_int_width=5,g_output_frac_width=4,g_do_saturate=True,g_do_rounding=True))



def main():
    d_indices = np.arange(0,32*(8192))
    # Generate a full scale cw with 12-bits
    data = 2047*np.exp(1.0j * 2*np.pi * d_indices*(-2e9/7e9))
    noise = np.random.normal(0, 5.5, size=(data.shape[0]))
    data = data + noise
    data = roundsat(data,1,16,0,1,1,1)

