import Foundation
import os

extension ApiModel {
  // ----------------------------------------------------------------------------
  // MARK: - Private Pre-Process methods

  public func preProcessClient(_ properties: KeyValuesArray, _ inUse: Bool = true, _ connectionHandle: UInt32?) {
    // is there a valid handle"
    if let handle = properties[0].key.handle {
      switch properties[1].key {

      case kConnected:       parseConnection(properties: properties, handle: handle, connectionHandle: connectionHandle)
      case kDisconnected:
        parseDisconnection(
          properties: properties, handle: handle, connectionHandle: connectionHandle)
      default:                      break
      }
    }
  }

  func preProcessDisplay(_ statusMessage: String) {
    let properties = statusMessage.keyValuesArray()
    // Waterfall or Panadapter?
    switch properties[0].key {
    case ObjectType.panadapter.rawValue:
      Panadapter.status(
        self, Array(statusMessage.keyValuesArray().dropFirst()), !statusMessage.contains(kRemoved))
    case ObjectType.waterfall.rawValue:
      Waterfall.status(
        self, Array(statusMessage.keyValuesArray().dropFirst()), !statusMessage.contains(kRemoved))
    default: break
    }
  }

  func preProcessInterlock(_ statusMessage: String) {
    let properties = statusMessage.keyValuesArray()
    // Band Setting or Interlock?
    switch properties[0].key {
    case ObjectType.bandSetting.rawValue:
      BandSetting.status(
        self, Array(statusMessage.keyValuesArray().dropFirst()), !statusMessage.contains(kRemoved))
    default:                                interlock.parse(properties) ; interlockStateChange(interlock.state)
    }
  }

  /// Routes a stream status message to its stream-type handler.
  ///
  /// A removal message removes the matching stream. Other messages are
  /// filtered for the current client when a test delegate is installed, then
  /// routed by stream type. The input must contain at least one parsed
  /// key/value field; invalid stream IDs and unknown types are logged.
  ///
  /// - Parameters:
  ///   - statusMessage: Stream status text beginning with a stream ID.
  ///   - connectionHandle: Current client handle used by the client filter.
  public func preProcessStream(_ statusMessage: String, _ connectionHandle: UInt32?) {
    let properties = statusMessage.keyValuesArray()

    // is the 1st KeyValue a StreamId?
    if let id = properties[0].key.streamId {

      // is it a removal?
      if statusMessage.contains(kRemoved) {
        // YES
        removeStream(having: id)

      } else {
        // NO is it for me?
        if isForThisClient(properties, connectionHandle) {
          // YES
          guard properties.count > 1 else {
            apiLog(.warning, "ApiModel: invalid Stream message: \(statusMessage)")
            return
          }
          guard let token = StreamType(rawValue: properties[1].value) else {
            // log it and ignore the Key
            apiLog(.warning, "ApiModel: unknown Stream type: \(properties[1].value)")
            return
          }
          processStreamStatus(token, properties)
        }
      }
    } else {
      apiLog(.warning, "ApiModel: invalid Stream message: \(statusMessage)")
    }
  }

  private func processStreamStatus(_ type: StreamType, _ properties: KeyValuesArray) {
    switch type {
    case .daxIqStream:          DaxIq.status(self, properties)
    case .daxMicAudioStream:    DaxMicAudio.status(self, properties)
    case .daxRxAudioStream:     DaxRxAudio.status(self, properties)
    case .daxTxAudioStream:     DaxTxAudio.status(self, properties)
    case .remoteRxAudioStream:  RemoteRxAudio.status(self, properties)
    case .remoteTxAudioStream:  RemoteTxAudio.status(self, properties)
    case .panadapter, .waterfall: break // Should not be routed here.
    }
  }

  func preProcessTransmit(_ statusMessage: String) {
    let properties = statusMessage.keyValuesArray()
    // Band Setting or Transmit?
    switch properties[0].key {
    case ObjectType.bandSetting.rawValue:
      BandSetting.status(
        self, Array(statusMessage.keyValuesArray().dropFirst(1)), !statusMessage.contains(kRemoved))
    default:                                transmit.parse( Array(properties.dropFirst() ))
    }
  }

  /// Change the MOX property when an Interlock state change occurs
  /// - Parameter state:            a new Interloack state
  private func interlockStateChange(_ state: String) {
    if let activeSelection, let radio = radios.first(where: { $0.id == activeSelection.radioId }) {
      let currentMox = radio.mox

      // if PTT_REQUESTED or TRANSMITTING
      if state == Interlock.States.pttRequested.rawValue || state == Interlock.States.transmitting.rawValue {
        // and mox not on, turn it on
        if currentMox == false { radio.mox = true }

        // if READY or UNKEY_REQUESTED
      } else if state == Interlock.States.ready.rawValue || state == Interlock.States.unKeyRequested.rawValue {
        // and mox is on, turn it off
        if currentMox == true { radio.mox = false  }
      }
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private continuation methods

  func awaitFirstStatusMessage(timeout: Int) async throws {
    if firstStatusMessageReceived { return }
    if let previous = awaitFirstStatusMessage {
      awaitFirstStatusMessage = nil
      firstStatusWaitID = nil
      previous.resume(throwing: ApiContinuationError.alreadyWaiting)
    }
    let waitID = UUID()
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      awaitFirstStatusMessage = continuation
      firstStatusWaitID = waitID
      apiLog(.debug, "ApiModel: waiting for first status message")

      Task { @MainActor in
        try? await Task.sleep(for: .seconds(timeout))
        guard firstStatusWaitID == waitID, let continuation = awaitFirstStatusMessage else { return }
        awaitFirstStatusMessage = nil
        firstStatusWaitID = nil
        continuation.resume(throwing: ApiContinuationError.timeout)
      }
    }
  }

  func clientIpValidation() async -> (String) {
    if let previous = awaitClientIpValidation {
      awaitClientIpValidation = nil
      previous.resume(returning: "")
    }
    return await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
      awaitClientIpValidation = continuation
      apiLog(.debug, "ApiModel: Client ip request sent")
    }
  }

  func wanValidation() async -> (String) {
    if let previous = awaitWanValidation {
      awaitWanValidation = nil
      previous.resume(returning: "")
    }
    return await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
      awaitWanValidation = continuation
      apiLog(.debug, "ApiModel: Wan validate sent for handle=\(self.wanHandle ?? "nil")")
    }
  }

  func tcpReply(timeout: Duration? = nil) async throws -> TcpReply {
    // fail any previous waiter to avoid leaks (must run on MainActor)
    await MainActor.run {
      if let previous = awaitTcpReply {
        awaitTcpReply = nil
        previous.resume(returning: TcpReply(sequenceNumber: -1, responseCode: "", text: ""))
      }
    }
    if let timeout {
      return try await withThrowingTaskGroup(of: TcpReply.self) { group in
        group.addTask { [weak self] in
          guard let self else { throw ApiContinuationError.timeout }
          return await withCheckedContinuation { (continuation: CheckedContinuation<TcpReply, Never>) in
            Task { @MainActor in
              self.awaitTcpReply = continuation
              apiLog(.debug, "ApiModel: awaiting a TCP reply (timeout)")
            }
          }
        }
        group.addTask {
          try await Task.sleep(for: timeout)
          throw ApiContinuationError.timeout
        }
        let result = try await group.next()!
        group.cancelAll()
        return result
      }
    } else {
      return await withCheckedContinuation { (continuation: CheckedContinuation<TcpReply, Never>) in
        Task { @MainActor in
          awaitTcpReply = continuation
          apiLog(.debug, "ApiModel: awaiting a TCP reply")
        }
      }
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private Stream methods

  private func removeStream(having id: UInt32) {
    if let index = daxIqs.firstIndex(where: { $0.id == id }) {
      daxIqs.remove(at: index)
      apiLog(.debug, "ApiModel: DaxIq \(id.hex): REMOVED")

    } else if daxMicAudio?.id == id {
      daxMicAudio = nil
      apiLog(.debug, "ApiModel: DaxMicAudio \(id.hex): REMOVED")

    } else if let index = daxRxAudios.firstIndex(where: { $0.id == id }) {
      daxRxAudios.remove(at: index)
      apiLog(.debug, "ApiModel: DaxRxAudio \(id.hex): REMOVED")

    } else if let index = daxTxAudios.firstIndex(where: { $0.id == id }) {
      daxTxAudios.remove(at: index)
      apiLog(.debug, "ApiModel: DaxTxAudio \(id.hex): REMOVED")

    } else if remoteRxAudio?.id == id {
      remoteRxAudio = nil
      apiLog(.debug, "ApiModel: RemoteRxAudio \(id.hex): REMOVED")

    } else if remoteTxAudio?.id == id {
      remoteTxAudio = nil
      apiLog(.debug, "ApiModel: RemoteTxAudio \(id.hex): REMOVED")
    }
  }

  /// Determine if status is for this client
  /// - Parameters:
  ///   - properties:     a KeyValuesArray
  ///   - clientHandle:   the handle of ???
  /// - Returns:          true if a mtch
  private func isForThisClient(_ properties: KeyValuesArray, _ connectionHandle: UInt32?) -> Bool {
    var clientHandle: UInt32 = 0

    guard testDelegate != nil else { return true }

    if let connectionHandle {
      // find the handle property
      for property in properties.dropFirst(2) where property.key == "client_handle" {
        clientHandle = property.value.handle ?? 0
      }
      return clientHandle == connectionHandle
    }
    return false
  }
}
