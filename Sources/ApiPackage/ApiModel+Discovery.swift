import Foundation
import os

extension ApiModel {
  /// Finds the first meter matching a short name and optional slice ID.
  ///
  /// When `sliceId` is supplied, the meter's group must also match it.
  /// Returns nil if no meter matches.
  public func meterBy(shortName: Meter.ShortName, sliceId: UInt32? = nil) -> Meter? {

    if sliceId == nil {
      for meter in meters where meter.name == shortName.rawValue {
        return meter
      }
    } else {
      for meter in meters where sliceId! == UInt32(meter.group) && meter.name == shortName.rawValue {
        return meter
      }
    }
    return nil
  }

  /// Adds or updates a discovered radio from parsed discovery properties.
  ///
  /// Radios are matched by packet ID. Existing entries update their discovery
  /// packet, timestamps, timing statistics, discovery bytes, and GUI-client
  /// list; a new entry is appended when there is no match.
  ///
  /// - Parameters:
  ///   - source: Origin of the discovery information.
  ///   - properties: Parsed discovery key/value pairs.
  ///   - discoveryData: Original discovery bytes, when available.
  public func process(_ source: PacketSource, _ properties: KeyValuesArray, _ discoveryData: Data?) {

    process(Packet(source, properties), properties, discoveryData)
  }

  func process(_ packet: Packet, _ properties: KeyValuesArray, _ discoveryData: Data?) {
    let newGuiClients = parseGuiClients(properties)

    let name = packet.nickname.isEmpty ? packet.model : packet.nickname

    // is it a Radio that has been seen previously?
    if let radio = radios.first(where: {$0.packet.id == packet.id}) {

      // KNOWN RADIO, has its packet changed?
      if radio.packet != packet {
        // YES, overwrite the Packet
        radio.packet = packet
        // apiLog(.debug, "ApiModel: RADIO    UPDATED Name <\(name)> Serial <\(packet.serial)> Source <\(packet.source
        // == .local ? "Local" : "Smartlink")>")
      }

      let previousSeen = radio.lastSeen

      // update the TimeStamp
      radio.lastSeen = Date()
      radio.discoveryData = discoveryData

      radio.intervalLast = radio.lastSeen.timeIntervalSince(previousSeen)
      if radio.intervalLast > radio.intervalPeak {
        radio.intervalPeak = radio.intervalLast
      }

      updateGuiClients(newGuiClients, for: radio, name: name)
      // identify any missing Stations
      let toBeRemoved = Set(radio.guiClients.map(\.station)).subtracting(Set(newGuiClients.map(\.station)))

      // are ther any missing stations?
      guard !toBeRemoved.isEmpty else { return }

      // remove any missing stations
      for station in toBeRemoved {
        radio.guiClients.removeAll(where: { $0.station == station })
        apiLog(.debug, "ApiModel: STATION REMOVED  Name <\(station)>")
      }

    } else {
      // UNKNOWN radio, add it
      let radio = Radio(packet, newGuiClients, discoveryData)
      radios.append( radio )
      apiLog(
        .debug,
        "ApiModel: RADIO    ADDED   Name <\(name)> " +
        "Serial <\(packet.serial)> " +
        "Source <\(packet.source == .local ? "Local" : "Smartlink")> " +
        "timeStamp <\(radio.lastSeen)>"
      )

      // log the GuiClients
      for guiClient in newGuiClients {
        apiLog(.debug,
          "ApiModel: STATION  ADDED   Name <\(guiClient.station)> " +
          "Radio <\(name)> " +
          "Program <\(guiClient.program)> " +
          "Ip <\(guiClient.ip)> " +
          "Host <\(guiClient.host)> " +
          "Handle <\(guiClient.handle)> " +
          "ClientId <\(guiClient.clientId?.uuidString ?? "Unknown")>"
        )
      }
    }

  }

  private func updateGuiClients(_ newGuiClients: [GuiClient], for radio: Radio, name: String) {
  for newGuiClient in newGuiClients {
    // is it already in GuiClients
    if let index = radio.guiClients.firstIndex(where: {$0.handle == newGuiClient.handle}) {
      // YES, found in GuiClients, update it as needed
        if radio.guiClients[index].station.isEmpty || radio.guiClients[index].program.isEmpty
          || radio.guiClients[index].ip.isEmpty || radio.guiClients[index].host.isEmpty {
        if radio.guiClients[index].station.isEmpty { radio.guiClients[index].station = newGuiClient.station }
        if radio.guiClients[index].program.isEmpty { radio.guiClients[index].program = newGuiClient.program }
        if radio.guiClients[index].ip.isEmpty { radio.guiClients[index].ip = newGuiClient.ip }
        if radio.guiClients[index].host.isEmpty { radio.guiClients[index].host = newGuiClient.host }
        apiLog(.debug,
          "ApiModel: STATION  UPDATED Name <\(radio.guiClients[index].station)> " +
          "Radio <\(name)> " +
          "Program <\(radio.guiClients[index].program)> " +
          "Ip <\(radio.guiClients[index].ip)> " +
          "Host <\(radio.guiClients[index].host)> " +
          "Handle <\(radio.guiClients[index].handle)> " +
          "ClientId <\(radio.guiClients[index].clientId?.uuidString ?? "Unknown")>"
        )
      }
    } else {
      // NO, not found in GuiClients, add it
      radio.guiClients.append(newGuiClient)
      apiLog(.debug,
        "ApiModel: STATION  ADDED   Name <\(newGuiClient.station)> " +
        "Radio <\(name)> " +
        "Program <\(newGuiClient.program)> " +
        "Ip <\(newGuiClient.ip)> " +
        "Host <\(newGuiClient.host)> " +
        "Handle <\(newGuiClient.handle)> " +
        "ClientId <\(newGuiClient.clientId?.uuidString ?? "Unknown")>"
      )
    }
  }
  }

  /// Removes all discovered radios whose packet has the specified source.
  ///
  /// - Parameter source: Discovery source to remove.
  public func removeRadios(_ source: PacketSource) {
    for (index, radio) in radios.enumerated().reversed() where radio.packet.source == source {
      let name = radio.packet.nickname.isEmpty ? radio.packet.model : radio.packet.nickname
      //      for guiClient in radio.guiClients {
      // apiLog(.debug, "ApiModel: STATION  REMOVED Name <\(guiClient.station)> Radio <\(name)> Program
      // <\(guiClient.program)> Ip <\(guiClient.ip)> Host <\(guiClient.host)> Handle <\(guiClient.handle)> ClientId
      // <\(guiClient.clientId?.uuidString ?? "Unknown")>")
      //      }
      // remove Radio
      radios.remove(at: index)
      apiLog(
        .debug,
        "ApiModel: RADIO    REMOVED Name <\(name)> " +
        "Serial <\(radio.packet.serial)> " +
        "Source <\(radio.packet.source == .local ? "Local" : "Smartlink")>"
      )
    }
  }

  /// Requests a SmartLink connectivity test for a radio serial number.
  ///
  /// This does nothing when no SmartLink listener is installed.
  public func sendSmartlinkTest(_ serial: String) {
    listenerSmartlink?.sendSmartlinkTest(for: serial)
  }
}
