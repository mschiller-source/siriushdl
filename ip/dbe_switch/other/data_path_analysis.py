################################################################################
# NRAO ngVLA
# SiriusHDL Library
#################################################################################
# Visualization of various data path parameters needed to maximize the number of
# sub-bands supported by the ngVLA under a wide range of operating conditions
#################################################################################
# Copyright (C) 2024 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
#################################################################################
import matplotlib.pyplot as plt
from matplotlib.ticker import MultipleLocator
import numpy as np
import math,copy

###########################################
# Configuration parameters
###########################################
# ethLinkSpeed: Speed of the Ethernet port used for the design
ethLinkSpeed = 400

# numVlanTags: Number of VLAN tags the generated Ethernet packets will contain in their 802.1q tag stack
numVlanTags = 0

# numReqSubBands: Maximum number of sub-bands per uplink interface as inferred by DBE0303
numReqSubBands = 35

# analyzeMaxSubBands: The goal is to maximize the number of sub-bands delivered across a 400G port.
#                     However, DBE0303 suggests that the number of sub-bands required may be fewer than what can actually be delivered for some sub-bands.
#                     By setting this parameter to True, the maximum number of sub-bands achievable are analyzed
#                     By setting this parameter to False, the maximum number of sub-bands achievable up to the target are analyzed
analyzeMaxSubBands = True

# quantizationDict: Dictionary with the quantization level as the key.
#                   Each entry will contain a dictionary containing:
#                       targetNumSubBands:     target number of sub-bands for this level of quantization for 
#                       optimalPktSize:        the min pkt size to achieve the max number of sub-bands
#                       maxAchievableSubBands: the max number of achievable sub-bands)
quantizationDict= dict.fromkeys([8, 10, 11, 12, 16])

# Initialize each entry
for quantization in quantizationDict:
    quantizationDict[quantization] = {"targetNumSubBands" : numReqSubBands, "optimalPktSize" : None, "maxAchievableSubBands" : None}

# Set slightly relaxed targets for the number of sub-bands
# These targets are ignored if analyzeMaxSubBands==True
quantizationDict[8]["targetNumSubBands"]  = 47
quantizationDict[10]["targetNumSubBands"] = 37
quantizationDict[11]["targetNumSubBands"] = 33
quantizationDict[12]["targetNumSubBands"] = 31
quantizationDict[16]["targetNumSubBands"] = 23

# packetGeneratorClkMhz: Clock speed the packet generator will run at in MHz
packetGeneratorClkMhz= 415.078125

# packetGeneratorSegments: Number of discrete segments the packet generators output bus will contain
packetGeneratorSegments = 16

# numDspSubSystemsPerPacketGenerator: Defines how many DSP sub-systems are connected to one packet generator (1--> ~200G output; 2 --> ~400G output)
numDspSubSystemsPerPacketGenerator = 2

# msps: Msamples per second; number of Msamples (1 sample = {I,Q}) for a given polarization that a DSP sub-system will produce
msps = 250

# maxSubBandsPerDspSubSystem: Maximum number of sub-bands the DSP sub-system can produce
maxSubBandsPerDspSubSystem = 28

###########################################
# Common constants used throughout
###########################################
# Ethernet
maxMtu = 9600
vrtPktOverhead = 92
vlanTagOverhead = 4
ethFramingOverhead = 20
minVrtPacketSize = vrtPktOverhead + vlanTagOverhead*numVlanTags

# Establish some basic assumptions about the architecture of the packet generator
packetGeneratorOutputBusBits = 512 * numDspSubSystemsPerPacketGenerator
packetGeneratorEthernetLinkSpeedTarget = 200 * numDspSubSystemsPerPacketGenerator

# DSP sub-system architecture assumptions
totalSubBandSamples = 224
subBandOutputIntervalUs = float(totalSubBandSamples / msps)

# numSubBandChunkWords: Number of data words (exclusive of header) that are transferred to the packet generator by the DSP sub-system
numSubBandChunkWords = 14

# numSamplesPerWord: Number of samples (1 sample = {I,Q}) contained in 1 word transferred by the DSP sub-system
numSamplesPerWord = 16

# maxNumBitsPerIQ: Maximum number of bits the packet generator keeps regardless of how many the DSP sub-system transferred
maxNumBitsPerIQ = 16

# signalDataPayloadWordSize: The defined word size for VRT 49.2 Signal Data Payloads
signalDataPayloadWordSize = 32

# Derived constants that are useful throughout
maxNumBitsPerSample = maxNumBitsPerIQ * 2
maxSubBandChunkWordSizeBits = numSamplesPerWord * maxNumBitsPerSample
segSizeBytes = packetGeneratorOutputBusBits/packetGeneratorSegments / 8
maxSubBandChunkBytes = numSubBandChunkWords * maxSubBandChunkWordSizeBits / 8

#########################################################################################
#########################################################################################
# VRT Payload BW Calculations
#########################################################################################
#########################################################################################
def getEthernetL2BwGbps(ethLinkSpeedGbps, pktSizesNpArray):
    ethL2BwGbps = (ethLinkSpeedGbps* (pktSizesNpArray) / (pktSizesNpArray+ ethFramingOverhead))
    return ethL2BwGbps

def getVRTAvailBwGbps(ethL2Gbps, segmentedBusThroughputGbps, numVlanTags, pktSizesNpArray):
    maxBw = np.minimum(ethL2Gbps, segmentedBusThroughputGbps)
    vrtAvailBw = (maxBw * (pktSizesNpArray-vrtPktOverhead-vlanTagOverhead*numVlanTags) / (pktSizesNpArray))
    return vrtAvailBw

def plotVrtAvailBwGbps(pktSizes, ethL2Gbps, vrtAvailBwGbps):
    fig,axes = plt.subplots()
    plotHandles = []
    plotHandle,= axes.plot(pktSizes,vrtAvailBwGbps, label="VRT 49.2 Signal Data Paylaod (numVlanTags={})".format(numVlanTags))
    plotHandles.append(plotHandle)
    plotHandle,= axes.plot(pktSizes,ethL2Gbps, label="{}G Ethernet L2".format(ethLinkSpeed))
    plotHandles.append(plotHandle)
    
    axes.legend(handles=plotHandles, loc="lower right")
    
    # Setup axis grids
    axes.xaxis.set_major_locator(MultipleLocator(500))
    axes.yaxis.set_major_locator(MultipleLocator(5))
    
    # Label the axes
    axes.set(xlabel="Packet Size (B)", \
           ylabel="Throughput (Gbps)", \
           title="Max VRT 49.2 Signal Data Payload Throughput over {}G Ethernet Link".format(ethLinkSpeed))
    axes.grid(visible=True,which="both",axis="both")

    return plotHandles

#########################################################################################
#########################################################################################
# Number of Supported Sub-band Calculations
#########################################################################################
#########################################################################################
def getNumSupportedSubBands(bitsPerSample, vrtAvailBwGbpsNpArray):
    numVoltages = 2
    numPolarizations = 2
    numSupportedSubBands = (vrtAvailBwGbpsNpArray *1E9) / bitsPerSample / numVoltages / numPolarizations / (msps * 1E6)
    return numSupportedSubBands

def plotNumSupportedSubBands(axes, plotHandles, pktSizes, subBandData, quantization):
    plotHandle, = axes.plot(pktSizes,subBandData, label="{}=bit quantization".format(quantization))
    plotHandles.append(plotHandle)
    return plotHandles

def plotOptimalPacketSize(axes, plotHandles, minPktSize, maxAchievableSubBands):
    plotHandle, = axes.plot(minPktSize,maxAchievableSubBands, "o",\
                          label="{}-byte frame for {} supported sub-bands".format(minPktSize, maxAchievableSubBands))
    plotHandles.append(plotHandle)
    return plotHandles

def plotRequiredSubBands(axes, plotHandles, pktSizes):
    subBands = np.zeros_like(pktSizes)
    subBands.fill(numReqSubBands)
    plotHandle, = axes.plot(pktSizes,subBands, "m--", label="Required number of Sub-bands")
    plotHandles.append(plotHandle)
    return plotHandles

def plotAllSubBandsData(pktSizes, subBandData, quantizationDict):
    fig,axes = plt.subplots()
    plotHandles = []
    subBandDataIndex=0
    for quantization in quantizationDict:
        plotHandles = plotNumSupportedSubBands(axes, plotHandles, pktSizes, subBandData[subBandDataIndex], quantization)
        optimalPacketSize    = quantizationDict[quantization]["optimalPktSize"]
        maxAchievableSubBands = quantizationDict[quantization]["maxAchievableSubBands"]
        plotHandles = plotOptimalPacketSize(axes, plotHandles, optimalPacketSize, maxAchievableSubBands)
        subBandDataIndex+=1
    plotHandles = plotRequiredSubBands(axes, plotHandles, pktSizes)

    axes.legend(handles=plotHandles, loc="lower right")
    
    # Setup axis grids
    axes.xaxis.set_major_locator(MultipleLocator(500))
    axes.yaxis.set_major_locator(MultipleLocator(5))
    
    # Label the axes
    axes.set(xlabel="Ethernet Frame Size (Bytes)\n(not VRT 49.2 Signal Data payload length)", \
           ylabel="Sub-bands", \
           title="Max Supported Sub-bands over {}G Ethernet Link\n(I+Q; 2 polarizations; {} VLAN Tags; {} MSPS per Sub-band)".format(ethLinkSpeed,numVlanTags,msps))
    axes.grid(visible=True,which="both",axis="both")


#########################################################################################
# Packet Generator Calculations
#########################################################################################
def limitSubBandAnalysis(quantizationEntry, analyzeMaxSubBands=True):
    targetNumSubBands = quantizationEntry["targetNumSubBands"]
    maxAchievableSubBands = quantizationEntry["maxAchievableSubBands"]
    if(analyzeMaxSubBands==True):
        # Already got the info we need
        return maxAchievableSubBands
    else:
        # If the number of supported sub-bands is less than required, only show the number supported
        return min(targetNumSubBands, maxAchievableSubBands)

def getPacketGeneratorThroughputGbps(numBitsPerIandQ, numSubBands, pktSizeNpArray):
    subBandThroughputOnePolarizationGbps = np.empty(pktSizeNpArray.shape,dtype=float)
    for i in range(pktSizeNpArray.shape[0]):
        vrtSignalDataPayloadLength = pktSizeNpArray[i]-vrtPktOverhead-vlanTagOverhead*numVlanTags
        numSamplesToFillPayload = vrtSignalDataPayloadLength * 8 / (numBitsPerIandQ*2)
        numWordsToFillPayload = numSamplesToFillPayload /numSamplesPerWord 
        numChunksToFillPayload = numWordsToFillPayload / numSubBandChunkWords
        txIntervalUs = (numChunksToFillPayload * subBandOutputIntervalUs) 
        subBandThroughputOnePolarizationGbps[i] = numSubBands * float(pktSizeNpArray[i] * 8 / txIntervalUs / 1E3)
    return subBandThroughputOnePolarizationGbps*numDspSubSystemsPerPacketGenerator

def getSegmentedBusThroughputGbps(busWidthBits, busClkMhz, segSizeBytes, ethFrameSizeBytesNpArray):
    if(busWidthBits % (segSizeBytes*8) != 0):
        raise Exception("Segment size ({} bytes) must be a multiple of the bus width ({} bits)".format(segSizeBytes,busWidthBits))

    busSpeedGbps = float(busWidthBits*busClkMhz/1E3)
    efficiency = np.empty(ethFrameSizeBytesNpArray.shape, dtype=float)
    for i in range(ethFrameSizeBytesNpArray.shape[0]):
        packetGeneratorSegmentsUsed = math.ceil(ethFrameSizeBytesNpArray[i] / segSizeBytes)
        efficiency[i] = float(ethFrameSizeBytesNpArray[i] / (packetGeneratorSegmentsUsed*segSizeBytes))

    return busSpeedGbps * efficiency

def plotGeneratorThroughputData(axes, plotHandles, pktSizes, generatorThroughputData, quantizationDict):
    dataIndex = 0
    for quantization in quantizationDict:
        quantizationEntry = quantizationDict[quantization]
        numSubBands = limitSubBandAnalysis(quantizationEntry, analyzeMaxSubBands)
        validPktSizes = []
        validGeneratorThroughput = []
        for pktSizeIndex in range(pktSizes.shape[0]):
            signalDataPayloadLength = pktSizes[pktSizeIndex] - vrtPktOverhead - numVlanTags*vlanTagOverhead
            signalDataPayloadSamples = signalDataPayloadLength * 8 / 2
            if((signalDataPayloadLength*8) % signalDataPayloadWordSize == 0 and \
                signalDataPayloadSamples % quantization == 0):
                validPktSizes.append(pktSizes[pktSizeIndex])
                validGeneratorThroughput.append(generatorThroughputData[dataIndex][pktSizeIndex])

        validPktSizesNp = np.array(validPktSizes)
        validGeneratorThroughputNp = np.array(validGeneratorThroughput)

        plotHandle, = axes.plot(validPktSizesNp,validGeneratorThroughputNp, ".", label="{}-bit quantization w/ {} sub-bands".format(quantization, numSubBands))
        plotHandles.append(plotHandle)

        dataIndex += 1

    return plotHandles

def plotSegmentedBusThroughput(axes, plotHandles, pktSizes, segmentedBusThroughputGbps):
    plotHandle, = axes.plot(pktSizes,segmentedBusThroughputGbps, label="{}-bit bus w/ {} segments @ {} MHz".format(packetGeneratorOutputBusBits, packetGeneratorSegments, packetGeneratorClkMhz))
    plotHandles.append(plotHandle)
    return plotHandles

def plotEthL2Throughput(axes, plotHandles, pktSizes, ethL2Gbps):
    plotHandle, = axes.plot(pktSizes,ethL2Gbps, label="L2 Capacity over a {}G Ethernet Link".format(packetGeneratorEthernetLinkSpeedTarget))
    plotHandles.append(plotHandle)
    return plotHandles

def plotPacketGeneratorData(pktSizes, generatorThroughputData, segmentedBusThroughputGbps, ethL2Gbps, quantizationDict):
    fig,axes = plt.subplots()
    plotHandles = []

    # Plot the generator throughput based on number of supported sub-bands and quantization level
    plotHandles = plotGeneratorThroughputData(axes, plotHandles, pktSizes, generatorThroughputData, quantizationDict)

    # Plot the capacity of the segmented bus
    #plotHandles = plotSegmentedBusThroughput(axes, plotHandles, pktSizes, segmentedBusThroughputGbps)

    # Overlay the L2 capacity of an Ethernet Link
    plotHandles = plotEthL2Throughput(axes, plotHandles,pktSizes, ethL2Gbps)

    axes.legend(handles=plotHandles, loc="lower right")
    
    # Setup axis grids
    axes.xaxis.set_major_locator(MultipleLocator(1000))
    axes.yaxis.set_major_locator(MultipleLocator(5))
    
    # Label the axes
    axes.set(xlabel="Ethernet Frame Size (bytes)\n(not VRT 49.2 Signal Data Payload Length)", \
           ylabel="Throughput (Gbps)", \
           title="Packet Generator Ethernet Frame Throughput (VRT 49.2 Signal Data Packets)\n(I+Q; {} polarization)".format(numDspSubSystemsPerPacketGenerator))
    axes.grid(visible=True,which="both",axis="both")

###########################################
# Available Bandwidth for VRT application
###########################################
pktSizes = np.arange(vrtPktOverhead+vlanTagOverhead*numVlanTags+maxSubBandChunkBytes, maxMtu, 1, dtype=int)
#pktSizes = np.arange(minVrtPacketSize, maxMtu, 1, dtype=int)
ethL2Gbps = getEthernetL2BwGbps(ethLinkSpeed, pktSizes)
segmentedBusThroughputGbps = getSegmentedBusThroughputGbps(packetGeneratorOutputBusBits, packetGeneratorClkMhz, segSizeBytes, pktSizes)
vrtAvailBwGbps = getVRTAvailBwGbps(ethL2Gbps, segmentedBusThroughputGbps, numVlanTags, pktSizes)

# Don't need to plot this but still use the calculations to compute the number of achievable sub-bands
## Start a new figure
plotVrtAvailBwGbps(pktSizes, ethL2Gbps, vrtAvailBwGbps)

###########################################
# Number of sub-bands
###########################################

#pktSizes = np.arange(minVrtPacketSize, maxMtu, 1, dtype=int)
subBandDataIndex = 0
subBandData = []
optimalPacketSizes = []
maxAchievableSubBands = []
for quantization in quantizationDict:
    subBandData.append(getNumSupportedSubBands(quantization,vrtAvailBwGbps))

    # Find the minimum packet size that produces the maximum number of achievable sub-bands
    maxAchievableSubBands= 0
    optimalPktSize = 0
    for pktSizeIndex in range(pktSizes.shape[0]):
        subBandsFloor = math.floor(subBandData[subBandDataIndex][pktSizeIndex])
        # Limit the number of supported sub-bands based on the number that actually exist
        # E.g. it's not possible to have 98 sub-bands using 4-bit quantization over a 400G port since only 56 will be generated
        if(subBandsFloor>=(2*maxSubBandsPerDspSubSystem)):
            maxAchievableSubBands = 2*maxSubBandsPerDspSubSystem
            optimalPktSize = pktSizes[pktSizeIndex]
            break

        elif(subBandsFloor>maxAchievableSubBands):
            maxAchievableSubBands = subBandsFloor
            optimalPktSize = pktSizes[pktSizeIndex]

    # Finally assign the max achievable sub-bands using the min. pkt size for later use
    quantizationDict[quantization]["optimalPktSize"] = optimalPktSize
    quantizationDict[quantization]["maxAchievableSubBands"] = maxAchievableSubBands
    subBandDataIndex += 1

# Start a new figure
plotAllSubBandsData(pktSizes, subBandData, quantizationDict)

###########################################
# Packet Generator Throughput
###########################################

# Plot the required capacity for the number of requested sub-bands
# Start the plot assuming the minimum VRT signal data payload waits for 1 chunk to complete
generatorThroughputData = []
for quantization in quantizationDict:
    quantizationEntry = quantizationDict[quantization]
    numSubBands = limitSubBandAnalysis(quantizationEntry, analyzeMaxSubBands)
    
    generatorThroughputData.append(getPacketGeneratorThroughputGbps(quantization, numSubBands, pktSizes))

# Analyze the specific packet generator which could operate at (~200 Gbps or ~400 Gbps)
ethL2Gbps = getEthernetL2BwGbps(packetGeneratorEthernetLinkSpeedTarget, pktSizes)

# Start a new figure
plotPacketGeneratorData(pktSizes,generatorThroughputData,segmentedBusThroughputGbps,ethL2Gbps,quantizationDict)

###########################################
# Reveal the final plots
###########################################
plt.show()
