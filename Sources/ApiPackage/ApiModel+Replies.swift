import Foundation
import os

struct InitialCommandOptions {
  let isGui: Bool
  let programName: String
  let stationName: String
  let mtuValue: Int
  let lowBandwidthDax: Bool
  let lowBandwidthConnect: Bool
  let guiClientId: UUID
}

extension ApiModel {
  private func replyParser(_ replyMessage: String) -> TcpReply? {
    // separate it into its components
    let components = replyMessage.dropFirst().components(separatedBy: "|")
    // ignore incorrectly formatted replies
    if components.count < 2 {
      apiLog(.warning, "ApiModel: incomplete reply, R\(replyMessage)")
      return nil
    }
    // get the sequence number, reply and any additional data
    let sequenceNumber = components[0].sequenceNumber
    let replyValue = components[1]
    let suffix = components.count < 3 ? "" : components[2]
    return TcpReply(sequenceNumber: sequenceNumber, responseCode: replyValue, text: suffix)
  }

  /// Parse Replies
  /// - Parameters:
  ///   - commandSuffix:      a Reply Suffix
  func replyProcessor(_ replyMessage: String) {

    // separate it into its components
    if let components = replyParser(replyMessage) {
      // If someone is awaiting a raw TCP reply, resume it first
      if let cont = awaitTcpReply {
        awaitTcpReply = nil
        cont.resume(returning: components)
        return
      }

      Task {
        var keyValues = KeyValuesArray()

        let sequenceNumber = components.sequenceNumber
        let replyValue = components.responseCode
        let suffix = components.text

        // is there a ReplyEntry for the sequence number (in the ReplyDictionary)?
        if let replyEntry = await replyDictionary[ sequenceNumber ] {

          // YES, remove that entry in the ReplyDictionary
          await replyDictionary.remove(sequenceNumber)

          // Anything other than kNoError is an error, log it
          // ignore non-zero reply from "client program" command
          if replyValue != kNoError {
            if replyEntry.command.hasPrefix("client program ") {
              apiLog(
                .info,
                "FlexMsg: command <\(replyEntry.command)> " +
                "code <\(replyValue)> " +
                "message <\(FlexError.description(replyValue))>"
              )
            } else {
              apiLog(
                .error,
                "ApiModel: command <\(replyEntry.command)> " +
                "replyValue <\(replyValue)> " +
                "description <\(FlexError.description(replyValue))>"
              )
            }
          }

          if replyEntry.replyHandler == nil {

            // process replies to the internal "sendCommands"?
            guard
              let parsed = parseInternalReply(
                replyEntry.command, suffix: suffix, timeStamp: replyEntry.timeStamp)
            else { return }
            keyValues = parsed

            if let activeSelection, let radio = radios.first(where: {$0.id == activeSelection.radioId }) {
              radio.parse(keyValues)
            }

          } else {
            // call the sender's Handler
            replyEntry.replyHandler?(replyEntry.command, replyMessage)
          }
        }
//        else {
//          // no reply entry for this sequence number
//          Task { await ApiLog.error("ApiModel: sequenceNumber \(sequenceNumber) not found in the ReplyDictionary") }
//        }
      }
    }
  }

  private func parseInternalReply(_ command: String, suffix: String, timeStamp: Date) -> KeyValuesArray? {
    switch command {
    case "radio uptime":  return "uptime=\(suffix)".keyValuesArray()
    case "version":       return suffix.keyValuesArray(delimiter: "#")
    case "ant list":      return "ant_list=\(suffix)".keyValuesArray()
    case "mic list":      return "mic_list=\(suffix)".keyValuesArray()
    case "info":          return suffix.keyValuesArray(delimiter: ",")
    case "ping":          updatePingInterval(timeStamp); return KeyValuesArray()
    default: return nil
    }
  }

  private func updatePingInterval(_ timeStamp: Date) {
    let now = Date()
    pingIntervals[pingIntervalIndex] = now.timeIntervalSince(timeStamp)
    pingIntervalIndex = (pingIntervalIndex + 1) % pingIntervals.count
  }

  func sendInitialCommands(_ options: InitialCommandOptions) {
    let isGui = options.isGui
    let programName = options.programName
    let stationName = options.stationName
    let mtuValue = options.mtuValue
    let lowBandwidthDax = options.lowBandwidthDax
    let lowBandwidthConnect = options.lowBandwidthConnect
    let guiClientId = options.guiClientId

    if isGui { sendTcp("client gui \(guiClientId.uuidString)") }
    sendTcp("client program " + programName)
    if isGui { sendTcp("client station \(stationName)") }
    if lowBandwidthConnect { lowBandwidthConnectRequest() }
    infoRequest()
    versionRequest()
    requestAntennaList()
    micListRequest()
    globalProfileRequest()
    txProfileRequest()
    micProfileRequest()
    displayProfileRequest()
    sendSubciptions()
    setMtuLimit(mtuValue)
    setLowBandwidthDax(lowBandwidthDax)
    uptimeRequest()
  }

  private func sendSubciptions(replyHandler: ReplyHandler? = nil) {
    sendTcp("sub tx all")
    sendTcp("sub atu all")
    sendTcp("sub amplifier all")
    sendTcp("sub meter all")
    sendTcp("sub pan all")
    sendTcp("sub slice all")
    sendTcp("sub gps all")
    sendTcp("sub audio_stream all")
    sendTcp("sub cwx all")
    sendTcp("sub xvtr all")
    sendTcp("sub memories all")
    sendTcp("sub daxiq all")
    sendTcp("sub dax all")
    sendTcp("sub usb_cable all")
    sendTcp("sub tnf all")
    sendTcp("sub client all")
    // Spot subscriptions are not currently requested.
  }

  func startPinging() {
    // tell the Radio to expect pings
    sendTcp("keepalive enable")
    // start pinging the Radio
    pinger = Pinger(self)
  }

  func stopPinging() {
    pinger = nil
  }

  func timeoutStart() {
    // Create the timer’s dispatch source
    timeoutTimer = DispatchSource.makeTimerSource(queue: .main)

    // Setup the timer
    timeoutTimer!.schedule(deadline: .now(), repeating: .seconds(broadcastCheckInterval))

    // Set the event handler
    timeoutTimer!.setEventHandler { [weak self] in
      guard let self = self else { return }

      Task { await MainActor.run {
        for (index, radio) in self.radios.enumerated().reversed() where radio.packet.source == .local {
          let interval = Date().timeIntervalSince(radio.lastSeen)
//            self.radios[index].intervals[self.radios[index].intervalIndex] = interval
//            
            // self.radios[index].intervalIndex = (self.radios[index].intervalIndex + 1) %
            // self.radios[index].intervals.count
//
//            print(radio.packet.nickname, "Last seen", radio.lastSeen, "Interval", interval)

          if interval > self.broadcastTimeout {
            let name = radio.packet.nickname.isEmpty ? radio.packet.model : radio.packet.nickname
            //              for guiClient in radio.guiClients {
            // apiLog(.debug, "ApiModel: STATION  REMOVED Name <\(guiClient.station)> Radio <\(name)> Program
            // <\(guiClient.program)> Ip <\(guiClient.ip)> Host <\(guiClient.host)> Handle <\(guiClient.handle)>
            // ClientId <\(guiClient.clientId?.uuidString ?? "Unknown")>")
            //              }

            // remove Radio
            self.radios.remove(at: index)
            apiLog(.debug,
              "ApiModel: RADIO    REMOVED Name <\(name)> " +
              "Serial <\(radio.packet.serial)> " +
              "Source <\(radio.packet.source == .local ? "Local" : "Smartlink")> " +
              "timeout (\(interval) seconds)"
            )
          }
        }
      }}
    }

    // Start the timer
    timeoutTimer!.resume()
  }

  func timeoutStop() {
    timeoutTimer?.cancel()
  }
}
