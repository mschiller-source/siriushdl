##################################################################################
# Models of packet flow through the DBE datapath
##################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
##################################################################################
from dbe_ip_utils.cores.output_packetizer import *
from dbe_ip_utils.cores.switch import *

# Container class for TX parameters of the Segmented Bus BFM
class TbGenTxConfig:
  def __init__(self, genId):
    self.genId      = genId
    self.txPkts     = 0
    self.txErrors   = 0
    self.txRateGbps = 0.0
    self.seed1      = 0
    self.seed2      = 0

  def __str__(self):
    configStr  = f"Segmented Bus BFM Generator {self.genId}\n"
    configStr += f"self.txPkts     = {self.txPkts}\n"
    configStr += f"self.txErrors   = {self.txErrors}\n"
    configStr += f"self.txRateGbps = {self.txRateGbps}\n"
    configStr += f"self.seed1      = {self.seed1}\n"
    configStr += f"self.seed2      = {self.seed2}\n"
    return configStr

# Container class for stream stats
class StreamStats:
  def __init__(self,streamId:int, clockRateMHz:float):
    self.streamId = streamId
    self.currentQueueDepthBytes = 0
    self.pktSizeMin             = 16384 # Set to largest expected value so first packet size seen immediately overrides
    self.pktSizeMax             = 64 # Set to smallest expected value so first packet size seen immediately overrides
    self.pkts                   = 0
    self.bytes                  = 0
    self.errs                   = 0
    self.errBytes               = 0
    self.drops                  = 0
    self.firstPacketTimestamp   = 0
    self.lastPacketTimestamp    = 0
    self.clockRateMHz           = clockRateMHz
    self.clockPeriod            = 1/(clockRateMHz*1E6)
    
  def _getStreamRateGbps(self):
    return (self.bytes*8)/(self.lastPacketTimestamp-self.firstPacketTimestamp)/self.clockPeriod/1E9

  def __str__(self):
    statsStr = f"Stream ID {self.streamId} Statistics\n"
    statsStr += f"Current Queue Depth = {self.currentQueueDepthBytes} Bytes\n"
    statsStr += f"Completed Pkts      = {self.pkts}\n"
    statsStr += f"Completed Bytes     = {self.bytes}\n"
    statsStr += f"Errored Pkts        = {self.errs}\n"
    statsStr += f"Errored Bytes       = {self.errBytes}\n"
    statsStr += f"Dropped Pkts        = {self.drops}\n"
    statsStr += f"Min Pkt Size        = {self.pktSizeMin} Bytes\n"
    statsStr += f"Max Pkt Size        = {self.pktSizeMax} Bytes\n"
    try:
      statsStr += f"Rate (estimated)    = {self._getStreamRateGbps()} Gbps\n"
    except ZeroDivisionError:
      statsStr += f"Rate  (estimated)   = N/A\n"

    return statsStr

class QueueUpdateEvent:
  def __init__(self, streamId:int, clockTimeStamp:int, queueUpdateBytes:int, lastEvent:bool):
    self.clockTimestamp = clockTimeStamp
    self.streamId = streamId
    self.queueUpdateBytes = queueUpdateBytes
    self.lastEvent = lastEvent

class GenClientModel:
  def __init__(self, startStreamId:int, numStreams:int, queueUpdateRateCycles:int, queueUpdateBytes:int, totalQueueBytesToSend:int):
    self.nextStreamId = startStreamId
    self.startStreamId = startStreamId
    self.numStreams = numStreams
    self.queueUpdateRateCycles = queueUpdateRateCycles
    self.queueUpdateBytes = queueUpdateBytes
    self.clockTimestamp = 0
    self.queueBytesSent = 0
    self.totalQueueBytesToSend = totalQueueBytesToSend

  def __getNextStreamId(self)->int:
    next = self.nextStreamId
    if(self.nextStreamId==self.startStreamId+self.numStreams-1):
      self.nextStreamId = self.startStreamId
    else:
      self.nextStreamId += 1
    return next

  def __getNextClock(self)->int:
    next = self.clockTimestamp
    self.clockTimestamp += self.queueUpdateRateCycles
    return next

  def step(self)->QueueUpdateEvent:
    if(self.queueBytesSent<self.totalQueueBytesToSend):
      streamId = self.__getNextStreamId()
      currentTime = self.__getNextClock()
      self.queueBytesSent += self.queueUpdateBytes
      lastEvent = (self.queueBytesSent>=self.totalQueueBytesToSend)
      return QueueUpdateEvent(streamId, currentTime, self.queueUpdateBytes, lastEvent)
    else:
      raise Exception("QueueClietModel: Did not honor lastEvent from previous QueueUpdateEvent")

class OutputPacketizerModel:
  def __init__(self, config:OutputPacketizerConfig, clockRateMHz:float):
    self.config = config
    self.streamStats = {}
    self.clockRateMhz = clockRateMHz
    self.__populateStreams()

  def __populateStreams(self):
    for stream in self.config.streamConfigs:
      if(stream.streamValid):
        self.streamStats[stream.streamId] = StreamStats(stream.streamId, self.clockRateMhz)

  def isStreamGenerated(self,streamId:int)->bool:
    return (streamId in self.streamStats)

  def __updateStreamStats(self, queueUpdate:QueueUpdateEvent):
    self.streamStats[queueUpdate.streamId].currentQueueDepthBytes += queueUpdate.queueUpdateBytes

    # Check to see if this stream has accumulated enough data to generate a scheduling event
    if(self.streamStats[queueUpdate.streamId].currentQueueDepthBytes>=self.config.streamConfigs[queueUpdate.streamId].pktSize):
      # A packet can be scheduled!
      # Update the current queue depth
      self.streamStats[queueUpdate.streamId].currentQueueDepthBytes -= self.config.streamConfigs[queueUpdate.streamId].pktSize

      # Only update the first packet timestamp for the first packet
      if(self.streamStats[queueUpdate.streamId].pkts == 0):
        self.streamStats[queueUpdate.streamId].firstPacketTimestamp = queueUpdate.clockTimestamp

      # Update pkt count
      self.streamStats[queueUpdate.streamId].pkts  += 1
      # Update byte count
      self.streamStats[queueUpdate.streamId].bytes += self.config.streamConfigs[queueUpdate.streamId].pktSize
      # Update max pktSize
      if(self.config.streamConfigs[queueUpdate.streamId].pktSize>self.streamStats[queueUpdate.streamId].pktSizeMax):
        self.streamStats[queueUpdate.streamId].pktSizeMax = self.config.streamConfigs[queueUpdate.streamId].pktSize
      # Update min pktSize
      if(self.config.streamConfigs[queueUpdate.streamId].pktSize<self.streamStats[queueUpdate.streamId].pktSizeMin):
        self.streamStats[queueUpdate.streamId].pktSizeMin = self.config.streamConfigs[queueUpdate.streamId].pktSize
      # Always Update last packet timestamp
      self.streamStats[queueUpdate.streamId].lastPacketTimestamp = queueUpdate.clockTimestamp

  def run(self, dut, client1:GenClientModel, client2:GenClientModel)->dict[StreamStats]:
    lastEvent = False
    while not lastEvent:
      # Check to see if we should track this stream's queue depth
      clientQueueUpdate= client1.step()
      if self.isStreamGenerated(clientQueueUpdate.streamId):
        self.__updateStreamStats(clientQueueUpdate)
        #dut._log.info(f"Update from stream {clientQueueUpdate.streamId}: last={clientQueueUpdate.lastEvent}")
        #dut._log.info(str(self.streamStats[clientQueueUpdate.streamId]))
      lastEvent = clientQueueUpdate.lastEvent

      clientQueueUpdate= client2.step()
      if self.isStreamGenerated(clientQueueUpdate.streamId):
        self.__updateStreamStats(clientQueueUpdate)
        #dut._log.info(f"Update from stream {clientQueueUpdate.streamId}: last={clientQueueUpdate.lastEvent}")
        #dut._log.info(str(self.streamStats[clientQueueUpdate.streamId]))
      lastEvent = clientQueueUpdate.lastEvent

    return self.streamStats

class DbeSwitchModel:
  def __init__(self, config:SwitchConfig, numPorts:int, allowIng:list[int], allowEgr:list[int], allowHairpin:list[int]):
    self.numIngPorts  = numPorts
    self.numEgrPorts  = numPorts
    self.allowIng     = allowIng
    self.allowEgr     = allowEgr
    self.allowHairpin = allowHairpin
    self.config = config

    self.ingStreamStats = []
    for ip in range(self.numIngPorts):
      self.ingStreamStats.append({})

    self.egrStreamStats = []
    for ep in range(self.numEgrPorts):
      self.egrStreamStats.append({})

  def __updateStreamStats(self, currentStats:StreamStats, updateStats:StreamStats)->StreamStats:
    if(updateStats.streamId not in currentStats):
      currentStats[updateStats.streamId] = StreamStats(updateStats.streamId, clockRateMHz=updateStats.clockRateMHz)

    # Only update the first packet timestamp on the first packet
    if(currentStats[updateStats.streamId].pkts==0):
      currentStats[updateStats.streamId].firstPacketTimestamp = updateStats.firstPacketTimestamp

    # Update pkt count
    currentStats[updateStats.streamId].pkts  += updateStats.pkts
    # Update byte count
    currentStats[updateStats.streamId].bytes += updateStats.bytes
    # Update errs count
    currentStats[updateStats.streamId].errs += updateStats.errs
    # Update errBytes count
    currentStats[updateStats.streamId].errBytes += updateStats.errBytes
    # Update drop count
    currentStats[updateStats.streamId].drops += updateStats.drops
    # Update max pktSize
    if(updateStats.pktSizeMax>currentStats[updateStats.streamId].pktSizeMax):
      currentStats[updateStats.streamId].pktSizeMax = updateStats.pktSizeMax
    # Update min pktSize
    if(updateStats.pktSizeMin<currentStats[updateStats.streamId].pktSizeMin):
      currentStats[updateStats.streamId].pktSizeMin = updateStats.pktSizeMin
    # The lowest timestamp is the one transmitted first
    if(updateStats.firstPacketTimestamp<currentStats[updateStats.streamId].firstPacketTimestamp):
      currentStats[updateStats.streamId].firstPacketTimestamp = updateStats.firstPacketTimestamp
    # The highest timestamp is the one transmitted last
    if(updateStats.lastPacketTimestamp>currentStats[updateStats.streamId].lastPacketTimestamp):
      currentStats[updateStats.streamId].lastPacketTimestamp = updateStats.lastPacketTimestamp

    return currentStats

  def __updateIngStreamStats(self, ingPortId:int, updateStats:StreamStats):
    self.ingStreamStats[ingPortId] = self.__updateStreamStats(self.ingStreamStats[ingPortId], updateStats)

  def __updateEgrStreamStats(self, egrPortId:int, updateStats:StreamStats):
    self.egrStreamStats[egrPortId] = self.__updateStreamStats(self.egrStreamStats[egrPortId], updateStats)

  def __aggregateStreamStats(self, portStats:StreamStats, streamStats:StreamStats)->StreamStats:
    for streamId in streamStats:
      # Give a default first timestamp using the first packet, then find the smallest
      if(portStats.pkts==0):
        portStats.firstPacketTimestamp = streamStats[streamId].firstPacketTimestamp

      # Update pkt count
      portStats.pkts += streamStats[streamId].pkts
      # Update byte count
      portStats.bytes += streamStats[streamId].bytes
      # Update errs
      portStats.errs += streamStats[streamId].errs
      # Update errBytes
      portStats.errBytes += streamStats[streamId].errBytes
      # Update drops
      portStats.drops += streamStats[streamId].drops
      # Update max pktSize
      if(streamStats[streamId].pktSizeMax>portStats.pktSizeMax):
        portStats.pktSizeMax = streamStats[streamId].pktSizeMax
      # Update min pktSize
      if(streamStats[streamId].pktSizeMin<portStats.pktSizeMin):
        portStats.pktSizeMin = streamStats[streamId].pktSizeMin
      # The lowest timestamp is the one transmitted first
      streamTimeStampTranslated = self.__translateTimeStamp(streamStats[streamId].firstPacketTimestamp, streamStats[streamId].clockRateMHz, portStats.clockRateMHz)
      if(streamTimeStampTranslated<portStats.firstPacketTimestamp):
        portStats.firstPacketTimestamp = streamTimeStampTranslated
      # The highest timestamp is the one transmitted last
      streamTimeStampTranslated = self.__translateTimeStamp(streamStats[streamId].lastPacketTimestamp, streamStats[streamId].clockRateMHz, portStats.clockRateMHz)
      if(streamTimeStampTranslated>portStats.lastPacketTimestamp):
        portStats.lastPacketTimestamp = streamTimeStampTranslated

    return portStats

  def __translateTimeStamp(self, timeStamp:int, srcClockRateMHz:float, destClockRateMHz:float)->int:
    return round(timeStamp/srcClockRateMHz*destClockRateMHz)

  def __ing(self, ingPortId:int, streamStats:StreamStats):
    self.__updateIngStreamStats(ingPortId, streamStats)

  def __luDrop(self, ingPortId:int, streamStats:StreamStats):
    self.ingStreamStats[ingPortId][streamStats.streamId].drops = streamStats.pkts

  def __fwd(self, fwdResult, streamStats:StreamStats):
    # Egress is responsible for dropping any packets with errors
    # Filter them out before updating the stream stats
    fwdStats = StreamStats(streamId=streamStats.streamId, clockRateMHz=streamStats.clockRateMHz)
    # Ideally the generator would report TX error min/max as well
    fwdStats.pktSizeMin       = streamStats.pktSizeMin
    fwdStats.pktSizeMax       = streamStats.pktSizeMax
    fwdStats.pkts             = streamStats.pkts - streamStats.errs
    fwdStats.bytes            = streamStats.bytes - streamStats.errBytes
    fwdStats.drops            = streamStats.errs
    fwdStats.errs             = 0
    fwdStats.errBytes         = 0
    self.firstPacketTimestamp = streamStats.firstPacketTimestamp
    self.lastPacketTimestamp  = streamStats.lastPacketTimestamp
    # The switch's classifier was configured to forward a stream present from the generator
    # Assign the stream stats to the correct egress ports based on the forwarding results
    if(fwdResult.broadcast):
      # Broadcast forwards a packet to all network-facing ports (which notably excludes the analyzer port)
      for egrPortId in range(self.numEgrPorts):
        self.__updateEgrStreamStats(egrPortId, fwdStats)
    else:
      # No broadcast means direct forwarding to a single port (unless snooped)
      self.__updateEgrStreamStats(fwdResult.egrPortId, fwdStats)

  def runIngressPort(self, ingPortId:int, ingStreamStats:dict[StreamStats]):
    for ip in self.config.ingPortConfigs:
      if(ip.ingPortId==ingPortId):
        ingPort = ip
        break

    if(self.allowIng[ingPortId]==1):
      for streamId in ingStreamStats:
        self.__ing(ingPortId, ingStreamStats[streamId])
        entryHit = False
        if(ingPort.luMode==0):
          # Ingress Port-based lookups
          # The packets are ingressing this port, so use the ingPortId
          for entry in ingPort.luEntries:
            if(entry.entryId==ingPort.ingPortId):
              entryHit = True
              fwdResult = entry

        elif(ingPort.luMode==1):
          # Stream ID-based lookups
          for entry in ingPort.luEntries:
            if(entry.entryId==streamId):
              entryHit = True
              fwdResult = entry

        if(entryHit):
          # Check if the egress destination is allowed before updating the ingress stream stats
          # Hairpins or egress ports that don't exist are LU dropped
          if(self.allowHairpin[ingPortId]==1):
            if(self.allowEgr[fwdResult.egrPortId]==1):
              # Egress Port exists
              self.__fwd(fwdResult, ingStreamStats[streamId])
            else:
              # Egress not allowed to this port so LU drop everything for this stream
              self.__luDrop(ingPortId, ingStreamStats[streamId])
          else:
            if(fwdResult.egrPortId!=ingPortId and self.allowEgr[fwdResult.egrPortId]==1):
              # Not a hairpin and egress port exists
              self.__fwd(fwdResult, ingStreamStats[streamId])
            else:
              # Hair pin or egress port doesn't exist --> LU drop
              self.__luDrop(ingPortId, ingStreamStats[streamId])
        else:
          # Miss
          self.__luDrop(ingPortId, ingStreamStats[streamId])

  def getIngPortStats(self, ingPortId:int, ingClockRateMHz:float)->StreamStats:
    # Aggregate stats from all the streams
    portStats = StreamStats(streamId=-1, clockRateMHz=ingClockRateMHz)
    return self.__aggregateStreamStats(portStats, self.ingStreamStats[ingPortId])

  def getEgrPortStats(self, egrPortId:int, egrClockRateMHz:float)->StreamStats:
    # Aggregate stats from all the streams
    portStats = StreamStats(streamId=-1, clockRateMHz=egrClockRateMHz)
    return self.__aggregateStreamStats(portStats, self.egrStreamStats[egrPortId])