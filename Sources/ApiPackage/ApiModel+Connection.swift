import Foundation
import os

extension ApiModel {
  /// Starts connection setup for a selected radio.
  ///
  /// If the selection matches an entry in ``radios``, this starts TCP,
  /// optionally requests a client disconnect, waits for the first status,
  /// performs SmartLink setup when applicable, binds UDP, sends initial
  /// commands, and starts pinging. For local discovery it also sends the
  /// selected UDP port to the radio. If no radio matches, the method returns
  /// without attempting a connection.
  ///
  /// Connection setup can throw, and this method does not automatically roll
  /// back earlier setup steps on failure. It records `isGui` and the test
  /// delegate, but does not assign ``activeSelection``.
  ///
  /// - Parameters:
  ///   - selection: Radio ID, station, and optional client to disconnect.
  ///   - isGui: Whether to connect as a GUI client.
  ///   - programName: Program name sent during setup.
  ///   - mtuValue: Network MTU value sent during setup.
  ///   - guiClientId: Identifier supplied for the GUI client.
  ///   - lowBandwidthDax: Whether to request reduced-bandwidth DAX.
  ///   - lowBandwidthConnect: Whether to request reduced connection bandwidth.
  ///   - testDelegate: Optional recipient of TCP input and output messages.
  /// - Throws: TCP, first-status, SmartLink, or UDP setup errors.
  public func connect(selection: PickerSelection,
                      isGui: Bool,
                      programName: String,
                      mtuValue: Int,
                      guiClientId: UUID,
                      lowBandwidthDax: Bool = false,
                      lowBandwidthConnect: Bool = false,
                      testDelegate: TcpProcessor? = nil) async throws {

    self.connectionIsGui = isGui
    self.testDelegate = testDelegate

    if let radio = radios.first(where: {$0.id == selection.radioId}) {
      if radio.packet.source == .smartlink {
        guard let listenerSmartlink else { throw ApiError.connection }
        wanHandle = try await listenerSmartlink.smartlinkConnect(
          for: radio.packet.serial, holePunchPort: radio.packet.negotiatedHolePunchPort)
        apiLog(.debug, "ApiModel: wanHandle received")
      }

      try tcp.connect(radio.packet)
      apiLog(.debug, "ApiModel: TCP connection started")

      if selection.disconnectHandle != nil {
        // pending disconnect
        sendTcp("client disconnect \(selection.disconnectHandle!)")
      }

      // wait for the first Status message with my handle
      try await awaitFirstStatusMessage(timeout: 10)
      apiLog(.debug, "ApiModel: First status message received")

      // is this a Wan connection?
      if radio.packet.source == .smartlink {
        // send Wan Validate & wait for the reply
        apiLog(.debug, "ApiModel: Wan validate sent for handle=\(self.wanHandle!)")
        let replyComponents = await sendTcpAwaitReply("wan validate handle=\(wanHandle!)")
        //      let reply = await wanValidation()
        apiLog(.debug, "ApiModel: Wan validation = \(String(describing: replyComponents))")
      }

      // bind UDP
      let ports = try udp.bind(radio.packet)
      apiLog(.debug, "ApiModel: UDP bound, receive port <\(ports!.0)> send port <\(ports!.1)>")

      // is this a Wan connection?
      if radio.packet.source == .smartlink {
        // send Wan Register (no reply)
        sendUdp("client udp_register handle=" + connectionHandle!.hex )
        apiLog(.debug, "ApiModel: UDP registration sent")

        // send Client Ip & wait for the reply
        let replyComponents = await sendTcpAwaitReply("client ip")
        //      sendTcp("client ip", replyHandler: ipReplyHandler)
        //      let reply = await clientIpValidation()
        apiLog(.debug, "ApiModel: Client ip <\(String(describing: replyComponents))>")
      }

      // send the initial commands
      sendInitialCommands(InitialCommandOptions(
        isGui: isGui,
        programName: programName,
        stationName: selection.station,
        mtuValue: mtuValue,
        lowBandwidthDax: lowBandwidthDax,
        lowBandwidthConnect: lowBandwidthConnect,
        guiClientId: guiClientId
      ))
      apiLog(.debug, "ApiModel: initial commands sent, isGui <\(isGui)>")

      startPinging()
      apiLog(.debug, "ApiModel: pinging <\(radio.packet.publicIp)>")

      // set the UDP port for a Local connection
      if radio.packet.source == .local {
        sendTcp("client udpport " + "\(udp.sendPort)")
        apiLog(.debug, "ApiModel: Client Udp port <\(self.udp.sendPort)>")
      }
    }
  }

  /// Stops the current radio connection and resets connection-related state.
  ///
  /// This stops pinging, unbinds UDP, cancels TCP, resumes pending
  /// continuations, clears the active selection and selected object collections,
  /// and resets reply and sequence tracking. Discovered radios and discovery
  /// listeners are retained.
  ///
  /// - Parameter reason: Optional disconnect reason.
  public func disconnect(_ reason: String? = nil) async {
    if reason == nil {
      apiLog(.debug, "ApiModel: Disconnect, \((reason == nil ? "User initiated" : reason!))")
    }

    // stop any listeners
    //    _listenerLocal?.stop()
    //    _listenerLocal = nil
    //    _listenerSmartlink?.stop()
    //    _listenerSmartlink = nil

    firstStatusMessageReceived = false

    // stop pinging (if active)
    stopPinging()
    apiLog(.debug, "ApiModel: Pinging STOPPED")

    connectionHandle = nil

    // stop udp
    udp.unbind()
    apiLog(.debug, "ApiModel: Disconnect, UDP unbound")

    tcp.disconnect()

    // clear any pending continuations to avoid leaks
    if let continuation = awaitFirstStatusMessage {
      awaitFirstStatusMessage = nil
      firstStatusWaitID = nil
      continuation.resume(throwing: ApiContinuationError.timeout)
    }
    if let continuation = awaitTcpReply {
      awaitTcpReply = nil
      continuation.resume(returning: TcpReply(sequenceNumber: -1, responseCode: "", text: ""))
    }
    if let continuation = awaitClientIpValidation {
      awaitClientIpValidation = nil
      continuation.resume(returning: "")
    }
    if let continuation = awaitWanValidation {
      awaitWanValidation = nil
      continuation.resume(returning: "")
    }

    activeSelection = nil
    removeAllObjects()

    await replyDictionary.removeAll()
    await sequencer.reset()
    apiLog(.debug, "ApiModel: Disconnect, Objects removed")
  }
}
