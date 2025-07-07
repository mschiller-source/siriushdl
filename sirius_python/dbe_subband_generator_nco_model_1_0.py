#################################################################################
## NRAO ngVLA
#################################################################################
## Python model of the DBE Subband Generator NCO
#################################################################################
## Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
## Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#################################################################################
from sirius_python.sirius_hdl_coco_helpers_1_0 import sg_sched_params,sg_sched_subband_config
from sirius_python.cocotb_subband_generator_helpers import gen_header_word

import numpy as np
import math
import random

#############################################
# Verification Model
#############################################
class DbeSubbandGeneratorNco:
  def __init__(self, samplesPerWord,
                     bitsPerIQ,
                     phaseAccumBits,
                     lutTableDepthLog,
                     ditherScalarLog,
                     ditherPrngMaxPhaseBits,
                     hdlFullCosineLut:np.ndarray=None,
                     hdlFullSineLut:np.ndarray=None):
    
    # Sizing parameters of the NCO
    self.samplesPerWord = samplesPerWord
    self.bitsPerIQ = bitsPerIQ
    self.phaseAccumBits = phaseAccumBits
    self.lutTableDepthLog = lutTableDepthLog
    self.ditherScalarLog = ditherScalarLog
    self.ditherPrngMaxPhaseBits = ditherPrngMaxPhaseBits

    # Set the PRNG parameters
    self.prng_poly = 2**99 + 2**36 + 1
    self.prng_poly_deg = 100

    C_PRNG_INIT_STATE0  = 0xe87bfcdefa80d65b0b48eebe3
    C_PRNG_INIT_STATE1  = 0x8956140c755f18ff78b07a8de
    C_PRNG_INIT_STATE2  = 0xfa7d5439136d44c97d87aafe6
    C_PRNG_INIT_STATE3  = 0x285dc956f1550abd383a1246e
    C_PRNG_INIT_STATE4  = 0xc0ba98abdba6e640b338fd0bb
    C_PRNG_INIT_STATE5  = 0xa59d03cd66af22b661890d2d1
    C_PRNG_INIT_STATE6  = 0x3965aeb360a95cd364c79701d
    C_PRNG_INIT_STATE7  = 0xe4976db98569f3e03bcdb6c6d
    C_PRNG_INIT_STATE8  = 0xcd256b5377f74862ceac0c533
    C_PRNG_INIT_STATE9  = 0x288248496c22217240d8e51ca
    C_PRNG_INIT_STATE10 = 0x9e8124885b1f81aa34852b111
    C_PRNG_INIT_STATE11 = 0xa77eba91786afdbcd973f5aa4
    C_PRNG_INIT_STATE12 = 0xb899db1ef6ec7087bd4bd6c0e
    C_PRNG_INIT_STATE13 = 0x1431f30d47397d952479f12d6
    C_PRNG_INIT_STATE14 = 0x9b187c5d1a2ae64724294e7b
    C_PRNG_INIT_STATE15 = 0x693e11beb2c3fc94851b6cd3b
    C_PRNG_INIT_STATES = [C_PRNG_INIT_STATE0,
                          C_PRNG_INIT_STATE1,
                          C_PRNG_INIT_STATE2,
                          C_PRNG_INIT_STATE3,
                          C_PRNG_INIT_STATE4,
                          C_PRNG_INIT_STATE5,
                          C_PRNG_INIT_STATE6,
                          C_PRNG_INIT_STATE7,
                          C_PRNG_INIT_STATE8,
                          C_PRNG_INIT_STATE9,
                          C_PRNG_INIT_STATE10,
                          C_PRNG_INIT_STATE11,
                          C_PRNG_INIT_STATE12,
                          C_PRNG_INIT_STATE13,
                          C_PRNG_INIT_STATE14,
                          C_PRNG_INIT_STATE15]
    self.currentLfsrState = C_PRNG_INIT_STATES

    self.hdlFullCosineLut = hdlFullCosineLut
    self.hdlFullSineLut = hdlFullSineLut

  # E.g. 0.5 is rounded down to 0
  #      1.5 is rounded up to 2
  #      -1.5 is rounded down to 2
  def _convergent_round(self, number):
    absDelta = abs(number) - abs(math.trunc(number))
    if(absDelta!=0.5):
      # No tie
      # Round as usual
      return round(number,0)
    else:
      # Tie --> round to an even number
      # Works for both positives and negatives since there can only be one even number between the floor/ceiling.
      # Check either floor/ceiling for eveness and pick appropriately.
      if(math.ceil(number)%2==0):
        return math.ceil(number)
      else:
        return math.floor(number)
  
  # The decimation setting informs the NCO on where the fixed-point of the sample number is
  # Use that setting to get the number of fractional bits associated with the decimation mode
  def _decode_decim_setting(self, decimSetting):
    if(decimSetting==0):
      fractionalBits = 4
    elif(decimSetting==1):
      fractionalBits = 5
    elif(decimSetting==2):
      assert False, f"decimSetting={decimSetting:#x} not supported"
    elif(decimSetting==3):
      fractionalBits = 6
    else:
      assert False, f"decimSetting={decimSetting:#x} not supported"
    return fractionalBits
  
  # Dither logic uses a one-hot encoding wherein:
  #   2^ditherSetting[0]=1 dither bits enabled OR
  #   2^ditherSetting[1]=2 dither bits enabled OR
  #   ...
  #   2^ditherSetting[7]=8 dither bits enabled
  def _decode_dither_setting(self, ditherSetting):
    if(ditherSetting==0):
      return 0
  
    for bit in range(self.ditherPrngMaxPhaseBits):
      bitMask = 2**bit
      if(((ditherSetting & bitMask) >> bit) == 1):
        return bit+1
  
    assert False, f"ditherSetting={ditherSetting} not supported"

  # The exponent of the terms in the polynomial should match the bit location of the
  # corresponding power in the integer assuming the integer is formatted from (MSB downto LSB).
  # Note that all primitive polynomials have an x^0 term (i.e. polynomial(0)='1').
  # This x^0 term has no impact on the XOR tree so is unused in the code below but
  # maintained for ease of polynomial representation.
  # E.g. The primitive polynomial x^7 + x^1 + 1 should be represented an integer = x"83"
  def _run_lfsr(self, lfsrSelect):
    assert (lfsrSelect>=0 and lfsrSelect<self.samplesPerWord), f"lfsrSelect={lfsrSelect} unexpected; should be between 0 and {self.samplesPerWord-1} (inclusive)"

    polyMask = 2**self.prng_poly_deg-1
    outputMask = 2**self.ditherPrngMaxPhaseBits-1

    # Use the initial state to produce output bits
    randOutput = self.currentLfsrState[lfsrSelect] & outputMask

    # Generate new LFSR state in accordance with the number requested via outputBits
    nextLfsrState = self.currentLfsrState[lfsrSelect]
    for bit in range(self.ditherPrngMaxPhaseBits):
      # Compute the next LSBit via the XOR tree specified by the poly
      xorTree = 0
      for tap in range(1,self.prng_poly_deg+1):
        tapMask = 2**tap
        lfsrStateAtTap = (nextLfsrState & tapMask) >> tap
        if((self.prng_poly & tapMask) == tapMask):
          xorTree = xorTree ^ lfsrStateAtTap

      # Non-conserving left shift to remove MSBit
      nextLfsrState = (nextLfsrState<<1) & polyMask

      # Add the bit to the LSBit of the next state
      nextLfsrState = nextLfsrState ^ xorTree

    # Update the current state
    self.currentLfsrState[lfsrSelect] = nextLfsrState
    return randOutput

  # Convert a raw positive int to a signed number
  def to_signed_int(self, rawInt, bits):
    signedMin = -1*(2**(bits-1))
    signedMax = 2**(bits-1)-1
    if(rawInt>signedMax):
      # Interpret this as a negative number
      signedInt = signedMin + (rawInt-(signedMax+1))
    else:
      signedInt = rawInt
    assert (signedInt >= signedMin and signedInt <= signedMax), f"Error with conversion to signed int; expected a number between {signedMin} and {signedMax} (inclusive) but got {signedInt} instead"
    return signedInt

  def _dither_phase(self, ditherEnBits, lfsrSelect, phase):
    # Always run the LFSR regardless of the number of ditherEnBits used
    # This mimics how the HDL runs the LFSR
    # Run LFSR, get random output vector, and update LFSR state
    randPhaseDither = self._run_lfsr(lfsrSelect)

    if(ditherEnBits==0):
      # Dithering not enabled, skip running LFSR
      return phase
    else:
      # Limit the size of the vector taken from the PRNG per the requested config
      randDitherMask = (2**ditherEnBits-1)
      randPhaseDitherTrimmed = randPhaseDither & randDitherMask

      randPhaseDitherSigned = self.to_signed_int(randPhaseDitherTrimmed, ditherEnBits)

      # Scale the randomness according to the scalar
      randPhaseDitherScaled = randPhaseDitherSigned<< self.ditherScalarLog

      # Apply dither according to the dither scaling and random dither value from the PRNG
      # Build a mask starting with the total number of phase bits needed
      phaseMask = 2**self.phaseAccumBits-1
      phaseDithered = (phase + randPhaseDitherScaled) & phaseMask

      return phaseDithered

  def _get_nco_sinusoids_output(self, numOutputSamples, phaseInit, phaseInc, ditherEnBits, useHdlLut=True):
    cosineData = np.zeros(numOutputSamples, dtype=np.int32)
    sineData = np.zeros(numOutputSamples, dtype=np.int32)
    phase = phaseInit % (2**self.phaseAccumBits)
    for sample in range(numOutputSamples):
      # The real HDL impl has a unique NCO (with unique PRNG) per sample in each data word
      # Track usage of PRNG per sample
      lfsrSelect = sample % self.samplesPerWord
      phaseDithered = self._dither_phase(ditherEnBits, lfsrSelect, phase)

      # Take dithered phase and translate to an address for a full LUT (not just quarter sine)
      phaseAddress = phaseDithered >> (self.phaseAccumBits - (self.lutTableDepthLog + 2))

      # Convert phase address to radians assuming the LUT has 4 quadrants of sine data
      phaseRads = 2.0 * math.pi * float(phaseAddress) / 2.0**(self.lutTableDepthLog + 2)

      if(useHdlLut):
        cosineData[sample] = self.hdlFullCosineLut[phaseAddress]
        sineData[sample] = self.hdlFullSineLut[phaseAddress]
      else:
        # Generate Cosine Data
        cosineRaw = math.cos(phaseRads)
        cosineData[sample] = self._convergent_round(cosineRaw*(2.0**(self.bitsPerIQ-1)-1))

        # Generate Sine Data
        sineRaw = math.sin(phaseRads)
        sineData[sample] = self._convergent_round(sineRaw*(2.0**(self.bitsPerIQ-1)-1))

      # Increment the phase
      phase += phaseInc
      phase = phase % (2**self.phaseAccumBits)

    return (cosineData, sineData)

  def run(self, inputData:np.ndarray, decimSetting:int, ditherSetting:int, phaseInit:int, phaseInc:int, sampleNumber0:int) -> (np.array, np.array):
    (numOutputSamples, ) = inputData.shape

    fractionalBits = self._decode_decim_setting(decimSetting)
    phaseMult = (sampleNumber0 * phaseInc) % 2**(self.phaseAccumBits + fractionalBits)
    currentPhase = (phaseMult>>fractionalBits) + phaseInit

    ditherEnBits = self._decode_dither_setting(ditherSetting)

    (cosineDataRaw, sineDataRaw)  = self._get_nco_sinusoids_output(numOutputSamples, currentPhase, phaseInc, ditherEnBits)

    # Start with multiplying the raw integers together even though the sine/cosine data are pure fractionals
    complexNcoData = np.array([(real + 1j*imag) for real,imag in zip(cosineDataRaw, sineDataRaw)], dtype=np.complex128)
    expectedComplexData = np.multiply(inputData,complexNcoData)

    # Simulate fixed-point numbers by dividing by 2**(bitsPerIQ-1)
    expectedComplexData = np.array([(real / 2**(self.bitsPerIQ-1)) + 1j*(imag / 2**(self.bitsPerIQ-1)) for real,imag in zip(np.real(expectedComplexData),np.imag(expectedComplexData))], dtype=np.complex128)

    expectedComplexDataRounded = np.array([(self._convergent_round(real) + 1j*self._convergent_round(imag)) for real,imag in zip(np.real(expectedComplexData),np.imag(expectedComplexData))], dtype=np.complex128)
    expectedComplexSinusoids = np.array([(cosine + 1j*sine) for cosine,sine in zip(cosineDataRaw, sineDataRaw)], dtype=np.complex128)

    return (expectedComplexDataRounded, expectedComplexSinusoids)

  # Provide the sample rate at which the target frequency will be used
  # Returns a value in Hz specifying the minimum achievable frequency with the configured NCO
  def getMinFrequency(self, samplesPerSecond):
    clkPeriodSeconds = 1/samplesPerSecond
    return 1/(2**self.phaseAccumBits * clkPeriodSeconds)

  # Provide the sample rate at which the target frequency will be used
  # Returns a value in Hz specifying the maximum achievable frequency with the configured NCO
  def getMaxFrequency(self, samplesPerSecond):
    clkPeriodSeconds = 1/samplesPerSecond
    return (2**(self.phaseAccumBits-1)-1) * self.getMinFrequency(samplesPerSecond)

  # Provide a target frequency in Hz (can be positive or negative)
  # Provide the sample rate at which the target frequency will be used
  def getPhaseIncFromHz(self, targetFreqHz, samplesPerSecond):
    minTargetFreqHz = self.getMinFrequency(samplesPerSecond)
    maxTargetFreqHz = self.getMaxFrequency(samplesPerSecond)

    if(targetFreqHz>0):
      assert (targetFreqHz >= minTargetFreqHz and targetFreqHz <= maxTargetFreqHz), f"Target frequency {targetFreqHz} Hz out of range; NCO as configured can only target positive frequencies between {minTargetFreqHz} and {maxTargetFreqHz} (inclusive)"
      return int(targetFreqHz/minTargetFreqHz)
    else:
      assert (targetFreqHz <= -1*minTargetFreqHz and targetFreqHz >= -1*maxTargetFreqHz), f"Target frequency {targetFreqHz} Hz out of range; NCO as configured can only target negative frequencies between {-1*minTargetFreqHz} and {-1*maxTargetFreqHz} (inclusive)"
      return 2**self.phaseAccumBits - self.getPhaseIncFromHz(-1*targetFreqHz, samplesPerSecond)

  # Returns a positive or negative frequency on the specified positive range
  def getRandomPhaseInc(self, targetMinFreqHz, targetMaxFreqHz, samplesPerSecond):
    ncoMinFreqHz = self.getMinFrequency(samplesPerSecond)
    ncoMaxFreqHz = self.getMaxFrequency(samplesPerSecond)
    assert (targetMinFreqHz>=ncoMinFreqHz), f"targetMinFreqHz={targetMinFreqHz} must be >= to {ncoMinFreqHz}"
    assert (targetMaxFreqHz<=ncoMaxFreqHz), f"targetMaxFreqHz={targetMaxFreqHz} must be <= to {ncoMaxFreqHz}"
    randPositiveFrequency = random.uniform(targetMinFreqHz, targetMaxFreqHz)
    randNegative = random.choice([-1, 1])
    randFrequency = randNegative * randPositiveFrequency
    return self.getPhaseIncFromHz(randFrequency, samplesPerSecond)

  def getPhaseFromRads(self, targetPhaseRads):
    phaseMod2Pi = targetPhaseRads % (2.0 * math.pi)
    phaseModScale = phaseMod2Pi / (2.0 * math.pi)
    return int(phaseModScale * 2**self.phaseAccumBits)

  def getRandomPhase(self, minPhase, maxPhase):
    assert (minPhase>=0.0), f"minPhase={minPhase} must be >= 0.0 rads"
    assert (maxPhase<=2.0*math.pi), f"maxPhase={maxPhase} must be <= 2.0*pi rads"
    randRads = random.uniform(minPhase, maxPhase)
    return self.getPhaseFromRads(randRads)
