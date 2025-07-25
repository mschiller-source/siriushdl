##################################################################################
# Models of packet flow through the DBE datapath
##################################################################################
# Copyright (C) 2025 Associated Universities, Inc. Washington DC, USA. 
# Licensed under the 3-Clause BSD License Available from: https://opensource.org/license/bsd-3-clause
##################################################################################
from dbe_ip_utils.cores.output_packetizer import *
from dbe_ip_utils.cores.switch import *

# Container class for stream stats
class StreamStats:
  def __init__(self,streamId):
    self.streamId = streamId
    self.currentQueueDepthBytes = 0
    self.pktSizeMin             = 16384 # Set to largest expected value so first packet size seen immediately overrides
    self.pktSizeMax             = 64 # Set to smallest expected value so first packet size seen immediately overrides
    self.pkts                   = 0
    self.bytes                  = 0

  def __str__(self):
    statsStr = f"Stream ID {self.streamId} Statistics\n"
    statsStr += f"Current Queue Depth = {self.currentQueueDepthBytes} Bytes\n"
    statsStr += f"Completed Pkts      = {self.pkts}\n"
    statsStr += f"Completed Bytes     = {self.bytes}\n"
    statsStr += f"Min Pkt Size        = {self.pktSizeMin} Bytes\n"
    statsStr += f"Max Pkt Size        = {self.pktSizeMax} Bytes\n"
    return statsStr

class QueueUpdateEvent:
  def __init__(self, streamId:int, queueChunkBytes:int, lastEvent:bool):
    self.streamId = streamId
    self.queueChunkBytes = queueChunkBytes
    self.lastEvent = lastEvent

class GenClientModel:
  def __init__(self, startStreamId:int, numStreams:int, queueChunkBytes:int, totalQueueBytesToSend:int):
    self.nextStreamId = startStreamId
    self.startStreamId = startStreamId
    self.numStreams = numStreams
    self.queueChunkBytes = queueChunkBytes
    self.queueBytesSent = 0
    self.totalQueueBytesToSend = totalQueueBytesToSend

  def __getNextStreamId(self)->int:
    next = self.nextStreamId
    if(self.nextStreamId==self.startStreamId+self.numStreams-1):
      self.nextStreamId = self.startStreamId
    else:
      self.nextStreamId += 1
    return next

  def step(self)->QueueUpdateEvent:
    if(self.queueBytesSent<self.totalQueueBytesToSend):
      streamId = self.__getNextStreamId()
      self.queueBytesSent += self.queueChunkBytes
      lastEvent = (self.queueBytesSent>=self.totalQueueBytesToSend)
      return QueueUpdateEvent(streamId, self.queueChunkBytes, lastEvent)
    else:
      raise Exception("QueueClietModel: Did not honor lastEvent from previous QueueUpdateEvent")

class OutputPacketizerModel:
  def __init__(self, config:OutputPacketizerConfig, queueChunkBytes:int):
    self.config = config
    self.queueChunkBytes = queueChunkBytes
    self.streamStats = {}
    self.__populateStreams()

  def __populateStreams(self):
    for stream in self.config.streamConfigs:
      if(stream.streamValid):
        self.streamStats[stream.streamId] = StreamStats(stream.streamId)

  def isStreamGenerated(self,streamId:int)->bool:
    return (streamId in self.streamStats)

  def __updateStreamStats(self, queueUpdate:QueueUpdateEvent):
    self.streamStats[queueUpdate.streamId].currentQueueDepthBytes += queueUpdate.queueChunkBytes

    # Check to see if this stream has accumulated enough data to generate a scheduling event
    if(self.streamStats[queueUpdate.streamId].currentQueueDepthBytes>=self.config.streamConfigs[queueUpdate.streamId].pktSize):
      # A packet can be scheduled!
      # Update the current queue depth
      self.streamStats[queueUpdate.streamId].currentQueueDepthBytes -= self.config.streamConfigs[queueUpdate.streamId].pktSize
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
  def __init__(self, config:SwitchConfig, numIngPorts:int, numEgrPorts:int, analyzerPortId:int):
    self.numIngPorts = numIngPorts
    self.numEgrPorts = numEgrPorts
    self.analyzerPortId = analyzerPortId
    self.config = config
    self.streamStats = []
    for ep in range(self.numEgrPorts):
      self.streamStats.append({})

  def __updateStreamStats(self, egrPortId:int, newStats:StreamStats):
    if(newStats.streamId not in self.streamStats[egrPortId]):
      self.streamStats[egrPortId][newStats.streamId] = StreamStats(newStats.streamId)

    # Update pkt count
    self.streamStats[egrPortId][newStats.streamId].pkts  += newStats.pkts
    # Update byte count
    self.streamStats[egrPortId][newStats.streamId].bytes += newStats.bytes
    # Update max pktSize
    if(newStats.pktSizeMax>self.streamStats[egrPortId][newStats.streamId].pktSizeMax):
      self.streamStats[egrPortId][newStats.streamId].pktSizeMax = newStats.pktSizeMax
    # Update min pktSize
    if(newStats.pktSizeMin<self.streamStats[egrPortId][newStats.streamId].pktSizeMin):
      self.streamStats[egrPortId][newStats.streamId].pktSizeMin = newStats.pktSizeMin

  def runIngressPort(self, ingPortId:int, ingStreamStats:dict[StreamStats])->list[dict[StreamStats]]:
    for ip in self.config.ingPortConfigs:
      if(ip.ingPortId==ingPortId):
        ingPort = ip
        break

    for streamId in ingStreamStats:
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
        # The switch's classifier was configured to forward a stream present from the generator
        # Assign the stream stats to the correct egress ports based on the forwarding results
        if(fwdResult.broadcast):
          # Broadcast forwards a packet to all network-facing ports (which notably excludes the analyzer port)
          for egrPortId in range(self.numEgrPorts):
            if(egrPortId!=self.analyzerPortId):
              self.__updateStreamStats(egrPortId, ingStreamStats[streamId])
        else:
          # No broadcast means direct forwarding to a single port (unless snooped)
          self.__updateStreamStats(fwdResult.egrPortId, ingStreamStats[streamId])

        if(fwdResult.snoop):
          self.__updateStreamStats(self.analyzerPortId, ingStreamStats[streamId])

    return self.streamStats

  def getEgrPortStats(self, egrPortId:int)->StreamStats:
    # Aggregate stats from all the streams
    egrPortStats = StreamStats(streamId=-1)

    for streamId in self.streamStats[egrPortId]:
      # Update pkt count
      egrPortStats.pkts += self.streamStats[egrPortId][streamId].pkts
      # Update byte count
      egrPortStats.bytes += self.streamStats[egrPortId][streamId].bytes
      # Update max pktSize
      if(self.streamStats[egrPortId][streamId].pktSizeMax>egrPortStats.pktSizeMax):
        egrPortStats.pktSizeMax = self.streamStats[egrPortId][streamId].pktSizeMax
      # Update min pktSize
      if(self.streamStats[egrPortId][streamId].pktSizeMin<egrPortStats.pktSizeMin):
        egrPortStats.pktSizeMin = self.streamStats[egrPortId][streamId].pktSizeMin

    return egrPortStats