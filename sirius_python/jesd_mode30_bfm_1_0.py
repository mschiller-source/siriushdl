#--------------------------------------------------------------------------------
#--
#-- Unit name:  jesd_mode30_bfm
#-- Created by: Matthew Schiller
#-- Description: BFM for TI JESD mode 30 on ADC12DJ5200RF
#
#--------------------------------------------------------------------------------
#--Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
#-- Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#--------------------------------------------------------------------------------
import numpy as np
import sys
import sirius_python.jesd_mode30_bfm_1_0 as jesd
import sirius_python.math_round_sat_1_0 as math_rs
import typing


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

  def jesd_crc12(self,data_to_generate_crc) -> np.ndarray[typing.Any, np.dtype[np.uint64]]:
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

  def jesd_adcdata_to_66(self,adc_data_to_transmit:np.ndarray[typing.Any, np.dtype[np.int64]],bit_error_inject:list):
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
    jesd_scrambled = jesd_scrambled.astype(np.uint64)
    header_out = np.zeros(adc_data_to_transmit.shape[0],dtype=np.uint8)
    # We don't drive the CMD bits because TI Jmode30 doesn't use them, so the header being initialized to 0 will do that for us.    
    for widx in range(0,jesd_scrambled.shape[0],32):
      header=np.zeros(32,dtype=np.uint8)
      crcint = np.uint64(0)
      for idx in range(0,12):
        #print(f"Header {idx} = {header[idx]}")
        crcint = crcint + np.left_shift( self.crc12_to_transmit.astype(np.uint64)[idx],np.uint64(idx))
      #print(f"CRC={hex(crcint)}")     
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

     # headerint = np.uint64(0)
      #for idx in range(0,32):
        #print(f"Header {idx} = {header[idx]}")
        #headerint = headerint + np.left_shift(header.astype(np.uint64)[idx],np.uint64(idx))
      #print(f"Header={hex(headerint)}")
      # convert 0 to 2, and 1 to 1, because bits are encoded as two bits.
      header = np.where(header==0,2,1)
      # next we need to create the CRC for the next word before we add in the current header and corrupt the 32 words that are needed to create the bit
      self.crc12_to_transmit = self.jesd_crc12(jesd_scrambled[widx:widx+32])
      self.crc12_to_transmit = self.crc12_to_transmit.astype(np.float128)     
      header_out[widx:widx+32]      = header
      #jesd_scrambled[widx:widx+32] = jesd_scrambled[widx:widx+32] + np.left_shift(header,64)
    jesd_python_list: list[int] = jesd_scrambled.tolist()
    header_python_list: list[int] = header_out.tolist()
    jesd_d_out: list[int] = jesd_python_list.copy()
    for idx in range(len(jesd_python_list)):
      jesd_d_out[idx] = jesd_python_list[idx] + (header_python_list[idx]*(2**64))
    
    # Bit errors are AFTER crc gen, so CRC errors would be expected if in data
    # Framing errors would be expected if bits are injected into framing.
    for bit_to_invert in bit_error_inject:
      if bit_to_invert>=0: #negative values are don't inject bit errors
        word_to_process:int = bit_to_invert//66
        bit_to_process:int = bit_to_invert%66
        dbit:int = (jesd_d_out[word_to_process]>>bit_to_process) & 1
        print(f"inj_bit_error: bit_to_integer = {bit_to_invert} word_to_process = {word_to_process} bit_to_process = {bit_to_process} dbit = {dbit} start_data = {hex(jesd_d_out[word_to_process])}")
        if dbit==0:
          # since the bit is 0, we want to add 2**n
          # eg if bit_to_process = 2, we add 4.
          jesd_d_out[word_to_process] = jesd_d_out[word_to_process] + (2**bit_to_process)
        else:
          # since the bit is 1 we subtract 2**N
          jesd_d_out[word_to_process] = jesd_d_out[word_to_process] - (2**bit_to_process)
        print(f"inj_bit_error: bit_to_integer = {bit_to_invert} word_to_process = {word_to_process} bit_to_process = {bit_to_process} dbit = {dbit} end_data   = {hex(jesd_d_out[word_to_process])}")
    self.data_to_transmit:list[int] = self.data_to_transmit + jesd_d_out
  def lane_data_available(self) -> bool:
    if (self.dwordidx+3)<=len(self.data_to_transmit):
      return True
    else:
      return False
  def get32_int(self) -> int:
    # self.data_to_transmit is 66 bit integers
    # self.dwordidx is the index of the current data_to_transmit word
    # self.lanepos is the bits used of the current data_to_transmit(dwordidx)
    #  if lanepos<0 we need to insert zeros into the 32-bit output word
    #  when lanepos=66 we have used all the current data_to_transmit and should incremebe dwordidx
    #print(f"get32_call: lanepos = {self.lanepos} dwordidx = {self.dwordidx}")
    if (self.dwordidx+2)>=len(self.data_to_transmit):
      raise Exception("Insufficient data left in ADC queue")
    data32_to_transmit = 0
    if len(self.bitslip)>0:
      # we might need to bitslip if bitslip value matches our cur get num
      if self.curgetnum==abs(self.bitslip[0]):
        # it's time to bit slip!
        if self.bitslip[0]<0:
          self.lanepos = self.lanepos-1
        else:
          self.lanepos = self.lanepos+1
        self.bitslip.pop(0)
    self.curgetnum = self.curgetnum + 1
    if self.lanepos<=-32: # we need NOTHING from the data_to_transmit
      self.lanepos = self.lanepos + 32
      return data32_to_transmit
    elif self.lanepos<0: # we need a partial word, right shifted of data to transmit.
      bits_to_get_from_word = 32+(self.lanepos)
      data32_to_transmit = self.data_to_transmit[self.dwordidx]//(2**(66-bits_to_get_from_word))
      self.lanepos = bits_to_get_from_word
      
    elif self.lanepos<(66-32):
      # we'll get ALL of the data we need from data_to_transmit
      lowbit = (66-self.lanepos)-32
      highbit = lowbit+32  # as used high bit is +1 from the highest bit used, eg if lanepos=0, highbit 66 but that's handy for using modulo.
      data32_to_transmit = self.data_to_transmit[self.dwordidx]
      #print(f"pre   lowbit = {lowbit} highbit = {highbit} data32_to_transmit = {data32_to_transmit}")
      data32_to_transmit = data32_to_transmit % (2**highbit)
      data32_to_transmit = data32_to_transmit//(2**lowbit)
      #print(f"post   lowbit = {lowbit} highbit = {highbit} data32_to_transmit = {data32_to_transmit}")
      self.lanepos = self.lanepos+32
      if self.lanepos==66:
        self.lanepos = 0
        self.dwordidx = self.dwordidx + 1
    else:
      # In this scenario we have to deal with the 32-bit word crossing between two data_to_transmit words
      # First let's get the bits we can from the first word, which will be in the least significant bits.
      lowbit = int(0)
      highbit = (66-self.lanepos)
      #print(f"lowbit = {lowbit} highbit = {highbit} lanepos = {self.lanepos} dwordidx = {self.dwordidx}")
      # if self.lanepos =62, we need to get 4 bits from the current word
      # but those need to end up in 31:28, so we'll need to shift them up by 28 (32 -highbit)
      data32_to_transmit = ((self.data_to_transmit[self.dwordidx]) % (2**highbit)) * (2**(32-highbit))
      #print(f"lowbit = {lowbit} highbit = {highbit} data32_to_transmit = {data32_to_transmit}")
      bits_to_get: int = 32-highbit
      lowbit: int = 66-bits_to_get
      highbit:int = int(66) 
     
      
      self.dwordidx:int = self.dwordidx + 1
      newdata = ((self.data_to_transmit[self.dwordidx])//(2**lowbit))
      #print(f"lowbit = {lowbit} highbit = {highbit} newdata = {newdata}")
      data32_to_transmit:int = data32_to_transmit + newdata
      #print(f"outdata = {data32_to_transmit}")
      self.lanepos:int = bits_to_get
      

    return int(data32_to_transmit)



  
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


  def __init__(self,ldelta:int,bitslip:list[int]):
    self.scrambler_state: np.ndarray[typing.Any, np.dtype[np.uint64]] = np.zeros(58,dtype=np.uint64)
    self.scrambler_state[0]=1
    self.crc12_to_transmit: np.ndarray[typing.Any, np.dtype[np.uint64]]  = np.zeros(12,dtype=np.uint64)
    self.data_to_transmit:list[int] = []
    self.bitslip: list[int] = bitslip
    self.curgetnum:int = int(0)
    if ldelta>=66:
      # if ldelta is more than 1 full data word, we skip full words
      self.dwordidx = ldelta//66
      self.lanepos = ldelta%66
    else:
      #ldelta could still be negative, in which case we'll generate "fill" bits in the get32_int.
      self.lanepos = ldelta
      self.dwordidx = int(0)

