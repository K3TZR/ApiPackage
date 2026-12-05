import Foundation
import os

extension ApiModel {
  /// Schedules a sequenced command for transmission to the radio over TCP.
  ///
  /// The scheduled task obtains a sequence number, registers a reply entry,
  /// prefixes the command with `C` (or `CD` for diagnostic mode), appends a
  /// newline for transmission, and forwards the outgoing text to the optional
  /// test delegate. The method returns before that task completes.
  ///
  /// - Parameters:
  ///   - command: Command text without the sequence prefix or newline.
  ///   - diagnostic: Whether to use the diagnostic command prefix.
  ///   - replyHandler: Optional handler stored for the reply.
  public func sendTcp(_ command: String, diagnostic: Bool = false, replyHandler: ReplyHandler? = nil) {
    Task {
      // assign sequenceNumber
      let sequenceNumber = await sequencer.next()

      // register to be notified when reply received
      await replyDictionary.add(sequenceNumber, ReplyEntry(command, replyHandler))

      // assemble the command
      let command = "C" + "\(diagnostic ? "D" : "")" + "\(sequenceNumber)|" + command

      // tell TCP to send it
      tcp.send(command + "\n", sequenceNumber)

      // sent messages provided to the Tester (if Tester exists)
      testDelegate?.tcpProcessor(command, isInput: false)
    }
  }

  /// Sends a sequenced TCP command and waits for a reply.
  ///
  /// The implementation uses one shared pending reply continuation; another
  /// concurrent waiter replaces the previous one. It requests a ten-second
  /// timeout, returns `(-1, "timeout", "")` on an error, and logs a warning
  /// if the received sequence does not match. The reply tuple is returned even
  /// when its sequence differs.
  ///
  /// - Parameters:
  ///   - cmd: Command text without the sequence prefix or newline.
  ///   - diagnostic: Whether to use the diagnostic command prefix.
  /// - Returns: Reply sequence, response code, and reply text.
  public func sendTcpAwaitReply(_ cmd: String, diagnostic: Bool = false) async -> TcpReply {
    // assign sequenceNumber
    let sequenceNumber = await sequencer.next()

    // assemble the command
    let command =  "C" + "\(diagnostic ? "D" : "")" + "\(sequenceNumber)|" + cmd

    // tell TCP to send it
    tcp.send(command + "\n", sequenceNumber)

    // sent messages provided to the Tester (if Tester exists)
    testDelegate?.tcpProcessor(command, isInput: false)

    let replyComponents: TcpReply
    do {
      replyComponents = try await tcpReply(timeout: .seconds(10))
    } catch {
      apiLog(.error, "ApiModel: TCP reply timeout or error for command <\(cmd)>")
      return TcpReply(sequenceNumber: -1, responseCode: "timeout", text: "")
    }

    if replyComponents.sequenceNumber != sequenceNumber {
      apiLog(
        .warning,
        "ApiModel: wrong reply sequence: expected <\(sequenceNumber)> got <\(replyComponents.sequenceNumber)>"
      )
    } else {
      apiLog(.debug, "ApiModel: TCP reply = \(String(describing: replyComponents))")
    }
    return replyComponents
  }

  /// Sends one datagram using the current UDP binding.
  ///
  /// - Parameter data: Complete datagram bytes. Send errors are handled by
  ///   ``Udp`` and are not returned here.
  public func sendUdp(_ data: Data) {
    // tell Udp to send the Data message
    udp.send(data)
  }

  /// Sends an ASCII command using the current UDP binding.
  ///
  /// - Parameter string: Command text. No terminator is added, and text that
  ///   cannot be encoded as ASCII is not sent.
  public func sendUdp(_ string: String) {
    // tell Udp to send the String message
    udp.send(string)
  }

  /// Schedules an incoming TCP line for main-actor processing.
  ///
  /// The line is forwarded to the test delegate as input and dispatched by its
  /// first character: handle, message, reply, status, or version. Unknown
  /// prefixes produce a warning. The `isInput` argument is not consulted.
  ///
  /// - Parameters:
  ///   - msg: A line received from TCP.
  ///   - isInput: Direction supplied by the caller; currently ignored.
  nonisolated public func tcpProcessor(_ msg: String, isInput: Bool) {
    Task { await MainActor.run {

      // received messages sent to the Tester
      testDelegate?.tcpProcessor(msg, isInput: true)

      // the first character indicates the type of message
      switch msg.prefix(1).uppercased() {

      case "H":
        connectionHandle = String(msg.dropFirst()).handle
        apiLog(.debug, "ApiModel: connectionHandle <\(self.connectionHandle?.hex ?? "missing")>")
      case "M":  parseMessage( msg )
      case "R":  replyProcessor( msg )
      case "S":  parseStatus( msg )
      case "V":  hardwareVersion = String(msg.dropFirst())
      default:   apiLog(.warning, "ApiModel: unexpected message <\(msg)>")
      }
    }}
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private methods

  func bind(_ station: String, _ clientId: String) {
    boundClientId = clientId
    sendTcp("client bind client_id=\(clientId)")
    apiLog(.info, "ApiModel: NonGui bound to <\(station)> Client ID <\(clientId)>")
  }

  /// Applies successful replies for a subset of initial radio commands.
  ///
  /// Recognized commands include uptime, version, antenna list, microphone
  /// list, and info. Malformed or nonzero-error replies are logged; recognized
  /// data is applied only when the active selection identifies a known radio.
  ///
  /// - Parameters:
  ///   - command: Original command text.
  ///   - reply: Pipe-separated reply text.
  public func commandsReplyHandler(_ command: String, _ reply: String) {
    var keyValues: KeyValuesArray

    // separate it into its components
    let components = reply.components(separatedBy: "|")
    // ignore incorrectly formatted replies
    if components.count < 2 {
      apiLog(.warning, "ApiModel: incomplete reply, <r\(reply)>")
      return
    }
    if components[1] != kNoError {
      apiLog(.warning, "ApiModel: non-zero reply for command <\(command)> <\(reply)>")
      return
    }

    // get any additional data
    if components.count > 2 {
      let additionalData = components[2]

      // process replies to the internal "sendCommands"?
      switch command {
      case "radio uptime":  keyValues = "uptime=\(additionalData)".keyValuesArray()
      case "version":       keyValues = additionalData.keyValuesArray(delimiter: "#")
      case "ant list":      keyValues = "ant_list=\(additionalData)".keyValuesArray()
      case "mic list":      keyValues = "mic_list=\(additionalData)".keyValuesArray()
      case "info":          keyValues = additionalData.keyValuesArray(delimiter: ",")
      default: return
      }
      if let activeSelection, let radio = radios.first(where: { $0.id == activeSelection.radioId }) {
        radio.parse(keyValues)
      }
    }
  }

  func onFirstStatusMessageReceived() {
    if let continuation = awaitFirstStatusMessage {
      awaitFirstStatusMessage = nil
      firstStatusWaitID = nil
      continuation.resume()
    }
  }

}
