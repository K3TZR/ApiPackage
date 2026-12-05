import Foundation
import os

extension ApiModel {
  func parse(_ statusType: String, _ statusMessage: String, _ connectionHandle: UInt32?) {

    // Check for unknown Object Types
    guard let objectType = ObjectType(rawValue: statusType)  else {
      // log it and ignore the message
      apiLog(.warning, "ApiModel: unknown status token = \(statusType)")
      return
    }

    if routeStatus1(objectType, statusMessage, connectionHandle) { return }
    if routeStatus2(objectType, statusMessage, connectionHandle) { return }
    _ = routeStatus3(objectType, statusMessage, connectionHandle)
  }

  private func routeStatus1(_ objectType: ObjectType, _ statusMessage: String, _ connectionHandle: UInt32?) -> Bool {
    switch objectType {
    case .amplifier:
      Amplifier.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kRemoved))
    case .atu:                  atu.parse(Array(statusMessage.keyValuesArray() ))
    case .bandSetting:
      BandSetting.status(
        self, Array(statusMessage.keyValuesArray().dropFirst(1)), !statusMessage.contains(kRemoved))
    case .client:
      preProcessClient(
        statusMessage.keyValuesArray(), !statusMessage.contains(kDisconnected), connectionHandle)
    case .cwx:                  cwx.parse(Array(statusMessage.keyValuesArray().dropFirst(1) ))
    case .display:              preProcessDisplay(statusMessage)
    case .equalizer:
      Equalizer.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kRemoved))
    default: return false
    }
    return true
  }

  private func routeStatus2(_ objectType: ObjectType, _ statusMessage: String, _ connectionHandle: UInt32?) -> Bool {
    switch objectType {
    case .gps:                  gps.parse(Array(statusMessage.keyValuesArray(delimiter: "#").dropFirst(1)) )
    case .interlock:            preProcessInterlock(statusMessage)
    case .memory:               Memory.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kRemoved))
    case .meter:
      Meter.status(
        self, statusMessage.keyValuesArray(delimiter: "#"), !statusMessage.contains(kRemoved))
    case .profile:
      Profile.status(
        self, statusMessage.keyValuesArray(delimiter: "="), !statusMessage.contains(kNotInUse))
    case .radio:                Radio.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kNotInUse))
    case .slice:                Slice.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kNotInUse))
    default: return false
    }
    return true
  }

  private func routeStatus3(_ objectType: ObjectType, _ statusMessage: String, _ connectionHandle: UInt32?) -> Bool {
    switch objectType {
    case .stream:               preProcessStream(statusMessage, connectionHandle)
    case .tnf:                  Tnf.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kRemoved))
    case .transmit:             preProcessTransmit(statusMessage)
    case .usbCable:             UsbCable.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kRemoved))
    case .wan:                  wan.parse(Array(statusMessage.keyValuesArray()) )
    case .waveform:             waveform.parse(Array(statusMessage.keyValuesArray(delimiter: "=").dropFirst(1)) )
    case .xvtr:                 Xvtr.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kNotInUse))
    case .panadapter, .waterfall: break                                                   // handled by "display"
    default: return false
    }
    return true
  }

  /// Parse a client connect status message
  /// - Parameters:
  ///   - properties: message properties as a KeyValuesArray
  ///   - handle: the radio's connection handle
  func parseConnection(properties: KeyValuesArray, handle: UInt32, connectionHandle: UInt32?) {
    var clientId = ""
    var program = ""
    var station = ""
    var pttEnabled = false

    enum Property: String {
      case clientId = "client_id"
      case pttEnabled = "local_ptt"
      case program
      case station
    }

    // if handle is mine, this client is fully initialized
    clientInitialized = ( handle == connectionHandle )

    // parse remaining properties
    for property in properties.dropFirst(2) {

      // check for unknown properties
      guard let token = Property(rawValue: property.key) else {
        // log it and ignore this Key
        apiLog(.warning, "ApiModel: unknown client property, \(property.key)=\(property.value)")
        continue
      }
      // Known properties, in alphabetical order
      switch token {

      case .clientId:         clientId = property.value
      case .pttEnabled:       pttEnabled = property.value.bValue
      case .program:          program = property.value.trimmingCharacters(in: .whitespaces)
      case .station:
        station = property.value.replacingOccurrences(of: "\u{007f}", with: "").trimmingCharacters(
          in: .whitespaces)
      }
    }

    if let activeSelection, let radio = radios.first(where: { $0.id == activeSelection.radioId }) {
      if let index = radio.guiClients.firstIndex(where: { $0.handle == handle.hex }) {
        radio.guiClients[index].clientId = UUID(uuidString: clientId)!
        radio.guiClients[index].program = program
        radio.guiClients[index].station = station
        radio.guiClients[index].pttEnabled = pttEnabled
        logUpdatedClient(radio.guiClients[index], radio: radio, handle: handle, clientId: clientId)

      } else {
        radio.guiClients.append(
          GuiClient(
            handle: handle.hex, station: station, program: program,
            clientId: UUID(uuidString: clientId), pttEnabled: pttEnabled))
        apiLog(
          .debug,
          "ApiModel: STATION  ADDED   Name <\(station)> " +
          "Radio <\(radio.packet.nickname)> " +
          "Program <\(program)> " +
          "Handle <\(handle.hex)> " +
          "Client Id <\(UUID(uuidString: clientId)!)>"
        )

      }
      // Bind to the station after either adding or updating the client.
      if connectionIsGui == false && station == activeSelection.station && boundClientId == nil {
        bind(station, clientId)
      }
    }
  }

  private func logUpdatedClient(_ client: GuiClient, radio: Radio, handle: UInt32, clientId: String) {
    apiLog(.debug,
      "ApiModel: STATION  UPDATED Name <\(client.station)> " +
      "Radio <\(radio.packet.nickname)> " +
      "Program <\(client.program)> " +
      "Ip <\(client.ip)> " +
      "Host <\(client.host)> " +
      "Handle <\(handle.hex)> " +
      "ClientId <\(UUID(uuidString: clientId)!)>"
    )
  }

  //    if let radio = radios.first(where: {$0.guiClients.contains   }) {
  //      if handle == connectionHandle {
  //        if var guiClient = radio.guiClients.first(where: {handle.hex == $0.handle} ) {
  //          radio.guiClients.remove(guiClient)
  //          guiClient.clientId = UUID(uuidString: clientId)!
  //          if !program.isEmpty { guiClient.program = program }
  //          if !station.isEmpty { guiClient.station = station }
  //          radio.guiClients.insert(guiClient)
  // apiLog(.debug, "ApiModel: STATION  UPDATED Name <\(station)> Program <\(program)> Handle <\(handle.hex)> ClientId
  // <\(UUID(uuidString: clientId)!)> on RADIO <\(radio.packet.nickname)> ")
  //
  //          // if needed, bind to the Station
  //          if connectionIsGui == false && station == activeStation {
  //            bind(clientId)
  //          }
  //
  //        } else {
  // radio.guiClients.insert(GuiClient(handle: handle.hex, station: station, program: program, clientId:
  // UUID(uuidString: clientId)))
  // apiLog(.debug, "ApiModel: STATION  ADDED   Name <\(station)> Program <\(program)> Handle <\(handle.hex)> Client Id
  // <\(UUID(uuidString: clientId)!)> on RADIO <\(radio.packet.nickname)>")
  //
  //          // if needed, bind to the Station
  //          if connectionIsGui == false && station == activeStation {
  //            bind(clientId)
  //          }
  //        }
  //      }

  /// Parse a client disconnect status message
  /// - Parameters:
  ///   - properties: message properties as a KeyValuesArray
  ///   - handle: the radio's connection handle
  func parseDisconnection(properties: KeyValuesArray, handle: UInt32, connectionHandle: UInt32?) {
    var reason = ""

    enum Property: String {
      case duplicateClientId        = "duplicate_client_id"
      case forced
      case wanValidationFailed      = "wan_validation_failed"
    }

    // is it me?
    if handle == connectionHandle {
      // YES, parse remaining properties
      for property in properties.dropFirst(2) {
        // check for unknown property
        guard let token = Property(rawValue: property.key) else {
          // log it and ignore this Key
          apiLog(.warning, "ApiModel: unknown client disconnection property, \(property.key)=\(property.value)")
          continue
        }
        // Known properties, in alphabetical order
        switch token {

        case .duplicateClientId:    if property.value.bValue { reason = "Duplicate ClientId" }
        case .forced:               if property.value.bValue { reason = "Forced" }
        case .wanValidationFailed:  if property.value.bValue { reason = "Wan validation failed" }
        }
      }
      apiLog(.warning, "ApiModel: client disconnection, reason = \(reason)")

      clientInitialized = false

    }
    //    else {
    //      // is it a know GuiClient?
    //      if let index = guiClients.firstIndex(where: {$0.handle == handle.hex}) {
    //        // YES, remove and log it
    //        let removed = guiClients[index]
    //        guiClients.remove(at: index)
    // apiLog(.debug, "ApiModel: STATION  REMOVED Name <\(removed.station)> Program <\(removed.program)> Ip
    // <\(removed.ip)> Host <\(removed.host)> Handle <\(removed.handle)> ClientId <\(removed.clientId?.uuidString
    // ?? "Unknown")>")
    //      }
    //    }
  }

  func parseGuiClients(_ properties: KeyValuesArray) -> [GuiClient] {
    var guiClients = [GuiClient]()
    var handles = [String]()
    var hosts = [String]()
    var ips = [String]()
    var programs = [String]()
    var stations = [String]()

    enum Property: String {
      case guiClientHandles           = "gui_client_handles"
      case guiClientHosts             = "gui_client_hosts"
      case guiClientIps               = "gui_client_ips"
      case guiClientPrograms          = "gui_client_programs"
      case guiClientStations          = "gui_client_stations"
    }

    // process each key/value pair, <key=value>
    for property in properties {
      // check for unknown Keys
      switch Property(rawValue: property.key) {

      case .guiClientHandles:
        handles = property.value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(
          delimiter: ",")
      case .guiClientHosts:
        hosts = property.value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(
          delimiter: ",")
      case .guiClientIps:
        ips = property.value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(
          delimiter: ",")
      case .guiClientPrograms:
        programs = property.value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(
          delimiter: ",")
      case .guiClientStations:
        stations = property.value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(
          delimiter: ",")
      default:                          break
      }
    }
    // all three must be populated
    if (programs.isEmpty || stations.isEmpty || handles.isEmpty || ips.isEmpty || hosts.isEmpty) == false {
      // must be an equal number of entries in each
      if programs.count == stations.count && programs.count == handles.count
        && programs.count == ips.count && programs.count == hosts.count {
        for (index, handle) in handles.enumerated() {
          guiClients.append(
            GuiClient(
              handle: handle, station: stations[index], program: programs[index], ip: ips[index],
              host: hosts[index]))
        }
      }
    }
    return guiClients
  }

  /// Parse a Message.
  /// - Parameters:
  ///   - commandSuffix:      a Command Suffix
  func parseMessage(_ msg: String) {
    // separate it into its components
    let components = msg.dropFirst().components(separatedBy: "|")

    // ignore incorrectly formatted messages
    if components.count < 2 {
      apiLog(.warning, "ApiModel: incomplete message = c\(msg)")
      return
    }

    // log it
    FlexError.logError(errorCode: components[0], msgText: components[1])

    // Errors are logged; no additional action is currently taken.
  }

  /// Parse a Status
  /// - Parameters:
  ///   - commandSuffix:      a Command Suffix
  func parseStatus(_ commandSuffix: String) {

    // separate it into its components ( [0] = <apiHandle> [1] = <remainder> )
    let components = commandSuffix.dropFirst().components(separatedBy: "|")

    // ignore incorrectly formatted status
    guard components.count > 1 else {
      apiLog(.warning, "ApiModel: incomplete status = c\(commandSuffix)")
      return
    }

    // find the space & get the msgType
    let spaceIndex = components[1].firstIndex(of: " ")!
    let statusType = String(components[1][..<spaceIndex])

    // everything past the msgType is in the remainder
    let messageIndex = components[1].index(after: spaceIndex)
    let statusMessage = String(components[1][messageIndex...])

    // is this status message the first for our handle?
    if firstStatusMessageReceived == false && components[0].handle == connectionHandle {
      // YES, set the API state to finish the UDP initialization
      firstStatusMessageReceived = true
      onFirstStatusMessageReceived()
    }

    parse(statusType, statusMessage, self.connectionHandle)
  }

  func removeAll(of type: ObjectType) {
    switch type {
    case .amplifier:            amplifiers.removeAll()
    case .bandSetting:          bandSettings.removeAll()
    case .equalizer:            equalizers.removeAll()
    case .memory:               memories.removeAll()
    case .meter:                meters.removeAll()
    case .panadapter:           panadapters.removeAll()
    default: removeRemainingObjects(of: type)
    }
  }

  private func removeRemainingObjects(of type: ObjectType) {
    switch type {
    case .profile:              profiles.removeAll()
    case .slice:                slices.removeAll()
    case .tnf:                  tnfs.removeAll()
    case .usbCable:             usbCables.removeAll()
    case .waterfall:            waterfalls.removeAll()
    case .xvtr:                 xvtrs.removeAll()
    default: break
    }
  }

  /// Remove all Radio objects
  func removeAllObjects() {
    removeAll(of: .amplifier)
    removeAll(of: .bandSetting)
    removeAll(of: .equalizer)
    removeAll(of: .memory)
    removeAll(of: .meter)
    removeAll(of: .panadapter)
    removeAll(of: .profile)
    removeAll(of: .slice)
    removeAll(of: .tnf)
    removeAll(of: .usbCable)
    removeAll(of: .waterfall)
    removeAll(of: .xvtr)
    apiLog(.debug, "ApiModel: removed all objects")
  }

  private func replyHandlerIp(_ command: String, _ reply: String) {
    if let cont = awaitClientIpValidation {
      awaitClientIpValidation = nil
      cont.resume(returning: reply)
    }
  }

  private func replyHandlerWanValidation(_ command: String, _ reply: String) {
    if let cont = awaitWanValidation {
      awaitWanValidation = nil
      cont.resume(returning: reply)
    }
  }

}
