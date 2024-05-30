import numpy as np
import sys
sys.path.append("/home/mschiller/git/siriushdl/sirius_python")
sys.path.append("/home/mschiller/git/siriushdl")
import jesd_mode30_bfm_1_0 as jesd
import math_round_sat_1_0 as math_rs

class jesd_mode30_lane_class:
  def get_normalized_bit(self, value, bit_index):
    return (np.uint64(value) >> np.uint64(bit_index)) & np.uint64(1)
  
  def jesd_scrambler(self,jesd_unscrambled):
    # jesd_unscrambled should be a uint64 or float128 1d numpy array
    # Returns a float128 1d numpy array of equal length
    jesd_unscrambled = jesd_unscrambled.astype(np.uint64)
    scrambler_nstate = np.zeros(58,dtype=np.uint64)
    jesd_scrambled = np.zeros(jesd_unscrambled.shape,dtype=np.uint64)
    # Now we need to scramble the data
    for widx in range(0,jesd_scrambled.shape[0]):
      cur_word = jesd_unscrambled[widx]
      for bitidx in range(63,-1,-1):
        dbit_in = self.get_normalized_bit(cur_word,bitidx)
        # shift into output
        scrambled_data_to_transmit = np.bitwise_xor(dbit_in,self.scrambler_state[0])
        jesd_scrambled[widx] = jesd_scrambled[widx] + np.left_shift(scrambled_data_to_transmit,np.uint64(bitidx))
        scrambler_nstate[0:57] = self.scrambler_state[1:58]
        scrambler_nstate[57] = scrambled_data_to_transmit
        scrambler_nstate[38] = np.bitwise_xor(scrambled_data_to_transmit,self.scrambler_state[39])
        #print(f"widx= {widx} bitidx= {bitidx}\nscrambled_data_to_transmit= {scrambled_data_to_transmit}\nscrambler_nstate= ",end="")
        #for pidx in range(57,-1,-1):
        #  print(scrambler_nstate[pidx],end="")  
        #print("\nScrambler State = ",end="")
        #for pidx in range(57,-1,-1):
        #  print(self.scrambler_state[pidx],end="")             
        #print("\n",end="")
        self.scrambler_state = scrambler_nstate.copy()
    return jesd_scrambled

  def jesd_crc12(self,data_to_generate_crc):
    # data_to_generate_crc should be a 1d numpy array in uint64 or larger uint
    # the array should be 32 elements long (though longer will be okay, but only a single CRC will be returned
    # output CRC will be returned as a uint8 numpy 1d array
    # crc[0] = bit 0, crc11=bit 11
    # valid values are 0,1
    # Note CRC does not have state, and operates on full blocks of 32 words.
    data_to_generate_crc = data_to_generate_crc.astype(np.uint64)
    crc_nstate = np.zeros(12,dtype=np.uint8)
    crc_state = np.zeros(12,dtype=np.uint8)
    for widxcrc in range(0,32):
      #print(f"widx= {widxcrc} crc_state= ",end="")
      #for pidx in range(11,-1,-1):
      #  print(crc_nstate[pidx],end="")  
      #print("\n")
      cur_word = data_to_generate_crc[widxcrc]
      for bitidx in range(63,-1,-1):
        dbit_in = self.get_normalized_bit(cur_word,bitidx)
        # shift the CRC LFSR and add in the new bit.
        dbit_xor = np.bitwise_xor(dbit_in,crc_state[11])
        crc_nstate[0] = dbit_xor
        crc_nstate[1] = np.bitwise_xor(crc_state[0],dbit_xor)
        crc_nstate[2] = np.bitwise_xor(crc_state[1],dbit_xor)
        crc_nstate[3] = np.bitwise_xor(crc_state[2],dbit_xor)
        
        crc_nstate[4] = crc_state[3]
        crc_nstate[5] = crc_state[4]
        crc_nstate[6] = crc_state[5]
        crc_nstate[7] = crc_state[6]
        crc_nstate[8] = np.bitwise_xor(crc_state[7],dbit_xor)
        crc_nstate[9] = np.bitwise_xor(crc_state[8],dbit_xor)
        crc_nstate[10] = crc_state[9]
        crc_nstate[11] = crc_state[10]

        crc_state = crc_nstate.copy()   
    return crc_state.astype(np.uint64)

  def jesd_adcdata_to_66(self,adc_data_to_transmit):
    # This assumes JESD204C with TI Jmode 30, and 12-bit ADC words
    # it's the responsbility of the higher level function to do lane mapping, as this function operates on a single lane
    # 
    # This function converts adc samples (assumes 12-bit integers in any numpy supported larger bitwidthformat) to 64 bit words, this assumes this pattern
    # ADCsamples are assumed to be a numpy 1d array
    # S0 S1 S2 S3 S4 <0000>, where 5 samples are packed into 64 bits with 4 binary 0's
    # Next it implements JESD204C scrambling.
    # Finally it adds JESD204C 64/66 header bits to the top bits
    # which results in:
    # H1H0 (S0 S1 S2 S3 S4 0000)  where the last part is actually scrambled as per JESD204C 64/66 scrambling.
    
    # Enforce that data input size is multiple of 160 (which fills a single frame), if not cut the data short.
    # and warn the user
    if (160*(adc_data_to_transmit.shape[0]//160))<adc_data_to_transmit.shape[0]:
      print(f"Truncating data to closest multiple of 160: {(160*(adc_data_to_transmit.shape[0]//160))} of {adc_data_to_transmit.shape[0]}")

    adc_data_to_transmit = adc_data_to_transmit[0:(160*(adc_data_to_transmit.shape[0]//160))]
    # Round/Sat to 12-bit integers
    adc_data_to_transmit = math_rs.roundsat(adc_data_to_transmit,1,12,0,1,1,1)
    # convert to unsigned 12-bit
    adc_data_to_transmit = np.where(adc_data_to_transmit<0,adc_data_to_transmit+4096,adc_data_to_transmit)
    adc_data_to_transmit = adc_data_to_transmit.astype(np.uint64)
    # pack words into Jesd_unscrambled
    jesd_unscrambled = np.left_shift(adc_data_to_transmit[0::5],52) + np.left_shift(adc_data_to_transmit[1::5],40) + np.left_shift(adc_data_to_transmit[2::5],28) + np.left_shift(adc_data_to_transmit[3::5],16) + np.left_shift(adc_data_to_transmit[4::5],4)

    jesd_scrambled = self.jesd_scrambler(jesd_unscrambled)
    #the next step is to add in the JESD204 Header bits
    # these bits repeat every 32 words in JMODE30
    jesd_scrambled = jesd_scrambled.astype(np.float128)
    header=np.zeros(32,dtype=np.float128)
    # We don't drive the CMD bits because TI Jmode30 doesn't use them, so the header being initialized to 0 will do that for us.    
    for widx in range(0,jesd_scrambled.shape[0],32):
      header[0] = self.crc12_to_transmit[11]
      header[1] = self.crc12_to_transmit[10]
      header[2] = self.crc12_to_transmit[9]
      header[3] = 1
      header[4] = self.crc12_to_transmit[8]
      header[5] = self.crc12_to_transmit[7]
      header[6] = self.crc12_to_transmit[6]
      header[7] = 1
      header[8] = self.crc12_to_transmit[5]
      header[9] = self.crc12_to_transmit[4]
      header[10] = self.crc12_to_transmit[3]
      header[11] = 1
      header[12] = self.crc12_to_transmit[2]
      header[13] = self.crc12_to_transmit[1]
      header[14] = self.crc12_to_transmit[0]
      header[15] = 1
      header[19] = 1
      header[21] = 1
      header[22] = 1 #eoEMB always '1' on JMODE30
      header[23] = 1
      header[31] = 1
      # convert 0 to 2, and 1 to 1, because bits are encoded as two bits.
      header = np.where(header==0,2,1)
      # next we need to create the CRC for the next word before we add in the current header and corrupt the 32 words that are needed to create the bit
      self.crc12_to_transmit = self.jesd_crc12(jesd_scrambled[widx:widx+32])
      self.crc12_to_transmit = self.crc12_to_transmit.astype(np.float128)     
      jesd_scrambled[widx:widx+32] = jesd_scrambled[widx:widx+32] + np.left_shift(header,64)
    return jesd_scrambled
  
  def gen_test_data(self):
    # generates a byte wide counting pattern packed into 64 bit words
    # this can be used to test the Scrambler
    # and then the CRC block
    data = np.zeros(32,dtype=np.uint64)
    for widx in range(0,32):
      for bidx in range(0,8):
        new_data =  np.left_shift((widx*8 + bidx),8*(7-bidx))
        data[widx] = data[widx] + np.uint64(new_data)
    return data


  def __init__(self):
    self.scrambler_state = np.zeros(58,dtype=np.uint64)
    self.scrambler_state[0]=1
    self.crc12_to_transmit = np.zeros(12,dtype=np.float128)


def main():
  vhex = np.vectorize(hex)
  test_lane=jesd.jesd_mode30_lane_class()
  testdata=test_lane.gen_test_data()
  jesd_scrambled=test_lane.jesd_scrambler(testdata)
  crc=test_lane.jesd_crc12(jesd_scrambled)
  #crc_int = np.uint64(0)
  #for idx in range(0,12):
  #  crc_int = crc_int + np.left_shift(crc[idx],np.uint64(idx))
  
  #print(f"CRC={vhex(crc_int)}")

 
    
if __name__=="__main__":
    main()