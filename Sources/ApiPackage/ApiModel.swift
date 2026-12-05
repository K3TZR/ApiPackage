//
//  ObjectModel.swift
//
//
//  Created by Douglas Adams on 10/22/23.
//

import Foundation
import os

/// Internal errors used when a connection wait is replaced or times out.
enum ApiContinuationError: Error {
  case alreadyWaiting
  case timeout
}

/// SmartLink ID token represented as its encoded string.
public typealias IdToken = String
/// SmartLink refresh token represented as a string.
public typealias RefreshToken = String

/// SmartLink authentication tokens returned or used by the listener.
public struct Tokens: Sendable {
  /// Encoded ID token.
  public var idToken: String
  /// Refresh token, when one was supplied.
  public var refreshToken: String?
  
  /// Creates a token pair from an ID token and optional refresh token.
  public init(_ idToken: String, _ refreshToken: String?) {
    self.idToken = idToken
    self.refreshToken = refreshToken
  }
}

/// A selected radio and station, with an optional client to disconnect.
///
/// Equality and coding use all stored fields.
public struct PickerSelection: Equatable, Codable, Sendable {
  /// Identifier used to find a radio in ``ApiModel/radios``.
  public var radioId: String
  /// Station name used during connection setup.
  public var station: String
  /// Optional client handle to disconnect during connection setup.
  public var disconnectHandle: String?
  
  /// Creates a selection from a radio ID, station, and optional client handle.
  public init(_ radioId: String, _ station: String, _ disconnectHandle: String? = nil) {
    self.radioId = radioId
    self.station = station
    self.disconnectHandle = disconnectHandle
  }
}

/// Observable, main-actor state and coordination for radio discovery and control.
///
/// The model keeps discovered radios and radio objects, handles TCP status and
/// replies, and passes UDP VITA packets to its ``StreamModel``. Its public
/// properties are main-actor isolated; TCP callbacks enter through the
/// nonisolated ``tcpProcessor(_:isInput:)`` method and schedule their
/// processing on the main actor.
///
/// Initialize the model, arrange discovery and selection, and call
/// ``connect(selection:isGui:programName:mtuValue:guiClientId:lowBandwidthDax:lowBandwidthConnect:testDelegate:)``
/// for a radio in ``radios``. Call ``disconnect(_:)`` to stop the current
/// radio connection and reset connection-related objects. Discovery listeners
/// are managed separately.
@MainActor
@Observable
public class ApiModel: TcpProcessor {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Creates the stream model, installs TCP and UDP delegates, and starts the
  /// discovery timeout timer. It does not start a radio connection or listeners.
  public init() {
    streamModel = StreamModel(self)
    _tcp.setDelegate(self)
    _udp.setDelegate(streamModel!)
    timeoutStart()
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Public properties
  
//  public let apiLog = ApiLog.shared
  
  /// Processes incoming UDP VITA streams and owns stream-processing state.
  public var streamModel: StreamModel?
  
  /// Whether the current connection was requested as a GUI client.
  public internal(set) var connectionIsGui = false
  /// Current radio and station selection, when set by the caller.
  public var activeSelection: PickerSelection?
  /// Current station name, when set.
  public var activeStation: String?
  /// Currently active slice, when available.
  public internal(set) var activeSlice: Slice?
  /// Client ID to which a non-GUI client has been bound, if any.
  public internal(set) var boundClientId: String?
  /// Whether status processing considers the current client initialized.
  public internal(set) var clientInitialized = false
  /// Handle reported by the radio for the current TCP connection.
  public internal(set) var connectionHandle: UInt32?
  /// Version text most recently received from the radio.
  public internal(set) var hardwareVersion: String?
  /// Current radio object, when available.
  public internal(set) var radio: Radio?
  /// Most recently stored SmartLink connectivity test result.
  public var smartlinkTestResult = SmartlinkTestResult()
  /// Optional recipient of TCP input and output for inspection.
  public var testDelegate: TcpProcessor?
  
  // single objects
  /// Automatic antenna tuner state.
  public var atu = Atu()
  /// CW keying state.
  public var cwx = Cwx()
  /// GPS state.
  public var gps = Gps()
  /// Transmit interlock state.
  public var interlock = Interlock()
  /// Remote receive audio stream, when present.
  public var remoteRxAudio: RemoteRxAudio?
  /// Remote transmit audio stream, when present.
  public var remoteTxAudio: RemoteTxAudio?
  /// Transmit configuration and state.
  public var transmit = Transmit()
  /// WAN-related radio state.
  public var wan = Wan()
  /// Waveform state.
  public var waveform = Waveform()
  
  // collection objects
  /// Amplifier objects known to the model.
  public var amplifiers = [Amplifier]()
  /// Band-specific settings known to the model.
  public var bandSettings = [BandSetting]()
  /// Equalizer objects known to the model.
  public var equalizers = [Equalizer]()
  /// GUI client objects known to the model.
  public var guiClients = [GuiClient]()
  /// Memory objects known to the model.
  public var memories = [Memory]()
  /// Meter objects known to the model.
  public var meters = [Meter]()
  /// Panadapter objects known to the model.
  public var panadapters = [Panadapter]()
  /// Profile objects known to the model.
  public var profiles = [Profile]()
  /// Radios discovered or otherwise added to the model.
  public var radios = [Radio]()
  /// Slice objects known to the model.
  public var slices = [Slice]()
  /// Tracking notch filters known to the model.
  public var tnfs = [Tnf]()
  /// USB cable objects known to the model.
  public var usbCables = [UsbCable]()
  /// Waterfall objects known to the model.
  public var waterfalls = [Waterfall]()
  /// Transverter objects known to the model.
  public var xvtrs = [Xvtr]()
  
  // single stream objects
  /// DAX microphone audio stream, when present.
  public var daxMicAudio: DaxMicAudio?
  /// DAX transmit audio streams.
  public var daxTxAudios = [DaxTxAudio]()
  //  public var meterStream: MeterStream?
  //  public var remoteTxAudioStream: RemoteTxAudioStream?
  
  // collection stream objects
  /// DAX IQ streams.
  public var daxIqs = [DaxIq]()
  /// DAX receive audio streams.
  public var daxRxAudios = [DaxRxAudio]()
  //  public var panadapterStreams = [UInt32:PanadapterStream]()
  //  public var waterfallStreams = [UInt32:WaterfallStream]()
  
  // Listeners
  /// Optional listener for SmartLink discovery and connections.
  public var listenerSmartlink: ListenerSmartlink?
  /// Optional listener for local discovery broadcasts.
  public var listenerLocal: ListenerLocal?
  
  /// Recent ping intervals; changes are excluded from observation.
  @ObservationIgnored
  public var pingIntervals: [TimeInterval] = Array(repeating: 0.0, count: 60)
  /// Index used when recording ping intervals; excluded from observation.
  @ObservationIgnored
  public var pingIntervalIndex = 0
  
  // ----------------------------------------------------------------------------
  // MARK: - Public types
  
  /// Status-message object tokens recognized by the radio status dispatcher.
  ///
  /// Raw values are the corresponding protocol tokens, which may differ from
  /// their Swift case names.
  public enum ObjectType: String {
    case amplifier
    case atu
    case bandSetting = "band"
    case client
    case cwx
    case display
    case equalizer = "eq"
    case gps
    case interlock
    case memory
    case meter
    case panadapter = "pan"
    case profile
    case radio
    case slice
    case stream
    case tnf
    case transmit
    case usbCable = "usb_cable"
    case wan
    case waterfall
    case waveform
    case xvtr
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private properties
  
  private var _awaitClientIpValidation: CheckedContinuation<String, Never>?
  private var _awaitFirstStatusMessage: CheckedContinuation<Void, Error>?
  private var _firstStatusWaitID: UUID?
  private var _awaitTcpReply: CheckedContinuation<(Int, String, String), Never>?
  private var _awaitWanValidation: CheckedContinuation<String, Never>?
  private let _broadcastCheckInterval = 10
  private let _broadcastTimeout = 30.0
  private var _firstStatusMessageReceived: Bool = false
  private var _guiClientId: String?
  private var _pinger: Pinger?
  private let _replyDictionary = ReplyDictionary()
  private let _sequencer = Sequencer()
  private var _tcp = Tcp()
  private var _timeoutTimer: DispatchSourceTimer?
  private let _udp = Udp()
  private var _wanHandle: String?
  
  // ----------------------------------------------------------------------------
  // MARK: - Public methods
  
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
    
    if let radio = radios.first(where: {$0.id == selection.radioId} ) {
      if radio.packet.source == .smartlink {
        guard let listenerSmartlink else { throw ApiError.connection }
        _wanHandle = try await listenerSmartlink.smartlinkConnect(for: radio.packet.serial, holePunchPort: radio.packet.negotiatedHolePunchPort)
        apiLog(.debug, "ApiModel: wanHandle received")
      }

      try _tcp.connect(radio.packet)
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
        apiLog(.debug, "ApiModel: Wan validate sent for handle=\(self._wanHandle!)")
        let replyComponents = await sendTcpAwaitReply("wan validate handle=\(_wanHandle!)")
        //      let reply = await wanValidation()
        apiLog(.debug, "ApiModel: Wan validation = \(String(describing: replyComponents))")
      }
      
      // bind UDP
      let ports = try _udp.bind(radio.packet)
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
      sendInitialCommands(isGui, programName, selection.station, mtuValue, lowBandwidthDax, lowBandwidthConnect, guiClientId)
      apiLog(.debug, "ApiModel: initial commands sent, isGui <\(isGui)>")
      
      startPinging()
      apiLog(.debug, "ApiModel: pinging <\(radio.packet.publicIp)>")
      
      // set the UDP port for a Local connection
      if radio.packet.source == .local {
        sendTcp("client udpport " + "\(_udp.sendPort)")
        apiLog(.debug, "ApiModel: Client Udp port <\(self._udp.sendPort)>")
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
    
    _firstStatusMessageReceived = false
    
    // stop pinging (if active)
    stopPinging()
    apiLog(.debug, "ApiModel: Pinging STOPPED")
    
    connectionHandle = nil
    
    // stop udp
    _udp.unbind()
    apiLog(.debug, "ApiModel: Disconnect, UDP unbound")
    
    _tcp.disconnect()
    
    // clear any pending continuations to avoid leaks
    if let c = _awaitFirstStatusMessage {
      _awaitFirstStatusMessage = nil
      _firstStatusWaitID = nil
      c.resume(throwing: ApiContinuationError.timeout)
    }
    if let c = _awaitTcpReply {
      _awaitTcpReply = nil
      c.resume(returning: (-1, "", ""))
    }
    if let c = _awaitClientIpValidation {
      _awaitClientIpValidation = nil
      c.resume(returning: "")
    }
    if let c = _awaitWanValidation {
      _awaitWanValidation = nil
      c.resume(returning: "")
    }
    
    activeSelection = nil
    removeAllObjects()
    
    await _replyDictionary.removeAll()
    await _sequencer.reset()
    apiLog(.debug, "ApiModel: Disconnect, Objects removed")
  }
  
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
        //        apiLog(.debug, "ApiModel: RADIO    UPDATED Name <\(name)> Serial <\(packet.serial)> Source <\(packet.source == .local ? "Local" : "Smartlink")>")
      }
      
      let previousSeen = radio.lastSeen

      // update the TimeStamp
      radio.lastSeen = Date()
      radio.discoveryData = discoveryData

      radio.intervalLast = radio.lastSeen.timeIntervalSince(previousSeen)
      if radio.intervalLast > radio.intervalPeak {
        radio.intervalPeak = radio.intervalLast
      }
      
      for newGuiClient in newGuiClients {
        // is it already in GuiClients
        if let index = radio.guiClients.firstIndex(where: {$0.handle == newGuiClient.handle} ){
          // YES, found in GuiClients, update it as needed
          if radio.guiClients[index].station.isEmpty || radio.guiClients[index].program.isEmpty || radio.guiClients[index].ip.isEmpty || radio.guiClients[index].host.isEmpty {
            if radio.guiClients[index].station.isEmpty { radio.guiClients[index].station = newGuiClient.station }
            if radio.guiClients[index].program.isEmpty { radio.guiClients[index].program = newGuiClient.program }
            if radio.guiClients[index].ip.isEmpty { radio.guiClients[index].ip = newGuiClient.ip }
            if radio.guiClients[index].host.isEmpty { radio.guiClients[index].host = newGuiClient.host }
            let i = index
            apiLog(.debug, "ApiModel: STATION  UPDATED Name <\(radio.guiClients[i].station)> Radio <\(name)> Program <\(radio.guiClients[i].program)> Ip <\(radio.guiClients[i].ip)> Host <\(radio.guiClients[i].host)> Handle <\(radio.guiClients[i].handle)> ClientId <\(radio.guiClients[i].clientId?.uuidString ?? "Unknown")>")
          }
        } else {
          // NO, not found in GuiClients, add it
          radio.guiClients.append(newGuiClient)
          apiLog(.debug, "ApiModel: STATION  ADDED   Name <\(newGuiClient.station)> Radio <\(name)> Program <\(newGuiClient.program)> Ip <\(newGuiClient.ip)> Host <\(newGuiClient.host)> Handle <\(newGuiClient.handle)> ClientId <\(newGuiClient.clientId?.uuidString ?? "Unknown")>")
        }
      }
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
      apiLog(.debug, "ApiModel: RADIO    ADDED   Name <\(name)> Serial <\(packet.serial)> Source <\(packet.source == .local ? "Local" : "Smartlink")> timeStamp <\(radio.lastSeen)>")
      
      // log the GuiClients
      for guiClient in newGuiClients {
        apiLog(.debug, "ApiModel: STATION  ADDED   Name <\(guiClient.station)> Radio <\(name)> Program <\(guiClient.program)> Ip <\(guiClient.ip)> Host <\(guiClient.host)> Handle <\(guiClient.handle)> ClientId <\(guiClient.clientId?.uuidString ?? "Unknown")>")
      }
    }
    
  }
  
  /// Removes all discovered radios whose packet has the specified source.
  ///
  /// - Parameter source: Discovery source to remove.
  public func removeRadios(_ source: PacketSource) {
    for (i, radio) in radios.enumerated().reversed() where radio.packet.source == source {
      let name = radio.packet.nickname.isEmpty ? radio.packet.model : radio.packet.nickname
      //      for guiClient in radio.guiClients {
      //        apiLog(.debug, "ApiModel: STATION  REMOVED Name <\(guiClient.station)> Radio <\(name)> Program <\(guiClient.program)> Ip <\(guiClient.ip)> Host <\(guiClient.host)> Handle <\(guiClient.handle)> ClientId <\(guiClient.clientId?.uuidString ?? "Unknown")>")
      //      }
      // remove Radio
      radios.remove(at: i)
      apiLog(.debug, "ApiModel: RADIO    REMOVED Name <\(name)> Serial <\(radio.packet.serial)> Source <\(radio.packet.source == .local ? "Local" : "Smartlink")>")
    }
  }
  
  /// Requests a SmartLink connectivity test for a radio serial number.
  ///
  /// This does nothing when no SmartLink listener is installed.
  public func sendSmartlinkTest(_ serial: String) {
    listenerSmartlink?.sendSmartlinkTest(for: serial)
  }
  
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
      let sequenceNumber = await _sequencer.next()
      
      // register to be notified when reply received
      await _replyDictionary.add(sequenceNumber, ReplyEntry(command, replyHandler))
      
      // assemble the command
      let command = "C" + "\(diagnostic ? "D" : "")" + "\(sequenceNumber)|" + command
      
      // tell TCP to send it
      _tcp.send(command + "\n", sequenceNumber)
      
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
  public func sendTcpAwaitReply(_ cmd: String, diagnostic: Bool = false) async -> (Int, String, String)  {
    // assign sequenceNumber
    let sequenceNumber = await _sequencer.next()
    
    // assemble the command
    let command =  "C" + "\(diagnostic ? "D" : "")" + "\(sequenceNumber)|" + cmd
    
    // tell TCP to send it
    _tcp.send(command + "\n", sequenceNumber)
    
    // sent messages provided to the Tester (if Tester exists)
    testDelegate?.tcpProcessor(command, isInput: false)
    
    let replyComponents: (Int, String, String)
    do {
      replyComponents = try await tcpReply(timeout: .seconds(10))
    } catch {
      apiLog(.error, "ApiModel: TCP reply timeout or error for command <\(cmd)>")
      return (-1, "timeout", "")
    }
    
    if replyComponents.0 != sequenceNumber {
      apiLog(.warning, "ApiModel: wrong reply sequence: expected <\(sequenceNumber)> got <\(replyComponents.0)>")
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
    _udp.send(data)
  }
  
  /// Sends an ASCII command using the current UDP binding.
  ///
  /// - Parameter string: Command text. No terminator is added, and text that
  ///   cannot be encoded as ASCII is not sent.
  public func sendUdp(_ string: String) {
    // tell Udp to send the String message
    _udp.send(string)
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
        
      case "H":  connectionHandle = String(msg.dropFirst()).handle ; apiLog(.debug, "ApiModel: connectionHandle <\(self.connectionHandle?.hex ?? "missing")>")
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
  
  private func bind(_ station: String, _ clientId: String) {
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
  
  private func onFirstStatusMessageReceived() {
    if let continuation = _awaitFirstStatusMessage {
      _awaitFirstStatusMessage = nil
      _firstStatusWaitID = nil
      continuation.resume()
    }
  }
  
  private func parse(_ statusType: String, _ statusMessage: String, _ connectionHandle: UInt32?) {
    
    // Check for unknown Object Types
    guard let objectType = ObjectType(rawValue: statusType)  else {
      // log it and ignore the message
      apiLog(.warning, "ApiModel: unknown status token = \(statusType)")
      return
    }
    
    switch objectType {
    case .amplifier:            Amplifier.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kRemoved))
    case .atu:                  atu.parse(Array(statusMessage.keyValuesArray() ))
    case .bandSetting:          BandSetting.status(self, Array(statusMessage.keyValuesArray().dropFirst(1) ), !statusMessage.contains(kRemoved))
    case .client:               preProcessClient(statusMessage.keyValuesArray(), !statusMessage.contains(kDisconnected), connectionHandle)
    case .cwx:                  cwx.parse(Array(statusMessage.keyValuesArray().dropFirst(1) ))
    case .display:              preProcessDisplay(statusMessage)
    case .equalizer:            Equalizer.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kRemoved))
    case .gps:                  gps.parse(Array(statusMessage.keyValuesArray(delimiter: "#").dropFirst(1)) )
    case .interlock:            preProcessInterlock(statusMessage)
    case .memory:               Memory.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kRemoved))
    case .meter:                Meter.status(self, statusMessage.keyValuesArray(delimiter: "#"), !statusMessage.contains(kRemoved))
    case .profile:              Profile.status(self, statusMessage.keyValuesArray(delimiter: "="), !statusMessage.contains(kNotInUse))
    case .radio:                Radio.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kNotInUse))
    case .slice:                Slice.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kNotInUse))
    case .stream:               preProcessStream(statusMessage, connectionHandle)
    case .tnf:                  Tnf.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kRemoved))
    case .transmit:             preProcessTransmit(statusMessage)
    case .usbCable:             UsbCable.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kRemoved))
    case .wan:                  wan.parse(Array(statusMessage.keyValuesArray()) )
    case .waveform:             waveform.parse(Array(statusMessage.keyValuesArray(delimiter: "=").dropFirst(1)) )
    case .xvtr:                 Xvtr.status(self, statusMessage.keyValuesArray(), !statusMessage.contains(kNotInUse))
      
    case .panadapter, .waterfall: break                                                   // handled by "display"
    }
  }
  
  /// Parse a client connect status message
  /// - Parameters:
  ///   - properties: message properties as a KeyValuesArray
  ///   - handle: the radio's connection handle
  private func parseConnection(properties: KeyValuesArray, handle: UInt32, connectionHandle: UInt32?) {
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
      case .station:          station = property.value.replacingOccurrences(of: "\u{007f}", with: "").trimmingCharacters(in: .whitespaces)
      }
    }
    
    if let activeSelection, let radio = radios.first(where: { $0.id == activeSelection.radioId }) {
      if let index = radio.guiClients.firstIndex(where: { $0.handle == handle.hex }) {
        radio.guiClients[index].clientId = UUID(uuidString: clientId)!
        radio.guiClients[index].program = program
        radio.guiClients[index].station = station
        radio.guiClients[index].pttEnabled = pttEnabled
        let ip = radio.guiClients[index].ip
        let host = radio.guiClients[index].host
        apiLog(.debug, "ApiModel: STATION  UPDATED Name <\(station)> Radio <\(radio.packet.nickname)> Program <\(program)> Ip <\(ip)> Host <\(host)> Handle <\(handle.hex)> ClientId <\(UUID(uuidString: clientId)!)>")
        
        // if needed, bind to the Station
        if connectionIsGui == false && station == activeSelection.station && boundClientId == nil {
          bind(station, clientId)
        }
        
      } else {
        radio.guiClients.append( GuiClient(handle: handle.hex, station: station, program: program, clientId: UUID(uuidString: clientId), pttEnabled: pttEnabled) )
        apiLog(.debug, "ApiModel: STATION  ADDED   Name <\(station)> Radio <\(radio.packet.nickname)> Program <\(program)> Handle <\(handle.hex)> Client Id <\(UUID(uuidString: clientId)!)>")
        
        // if needed, bind to the Station
        if connectionIsGui == false && station == activeSelection.station && boundClientId == nil {
          bind(station, clientId)
        }
      }
    }
  }
  
  
  
  //    if let radio = radios.first(where: {$0.guiClients.contains   }) {
  //      if handle == connectionHandle {
  //        if var guiClient = radio.guiClients.first(where: {handle.hex == $0.handle} ) {
  //          radio.guiClients.remove(guiClient)
  //          guiClient.clientId = UUID(uuidString: clientId)!
  //          if !program.isEmpty { guiClient.program = program }
  //          if !station.isEmpty { guiClient.station = station }
  //          radio.guiClients.insert(guiClient)
  //          apiLog(.debug, "ApiModel: STATION  UPDATED Name <\(station)> Program <\(program)> Handle <\(handle.hex)> ClientId <\(UUID(uuidString: clientId)!)> on RADIO <\(radio.packet.nickname)> ")
  //
  //          // if needed, bind to the Station
  //          if connectionIsGui == false && station == activeStation {
  //            bind(clientId)
  //          }
  //
  //        } else {
  //          radio.guiClients.insert(GuiClient(handle: handle.hex, station: station, program: program, clientId: UUID(uuidString: clientId)))
  //          apiLog(.debug, "ApiModel: STATION  ADDED   Name <\(station)> Program <\(program)> Handle <\(handle.hex)> Client Id <\(UUID(uuidString: clientId)!)> on RADIO <\(radio.packet.nickname)>")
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
  private func parseDisconnection(properties: KeyValuesArray, handle: UInt32, connectionHandle: UInt32?) {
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
    //        apiLog(.debug, "ApiModel: STATION  REMOVED Name <\(removed.station)> Program <\(removed.program)> Ip <\(removed.ip)> Host <\(removed.host)> Handle <\(removed.handle)> ClientId <\(removed.clientId?.uuidString ?? "Unknown")>")
    //      }
    //    }
  }
  
  private func parseGuiClients(_ properties: KeyValuesArray) -> [GuiClient] {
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
        
      case .guiClientHandles:           handles = property.value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(delimiter: ",")
      case .guiClientHosts:             hosts = property.value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(delimiter: ",")
      case .guiClientIps:               ips = property.value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(delimiter: ",")
      case .guiClientPrograms:          programs = property.value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(delimiter: ",")
      case .guiClientStations:          stations = property.value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(delimiter: ",")
      default:                          break
      }
    }
    // all three must be populated
    if (programs.isEmpty || stations.isEmpty || handles.isEmpty || ips.isEmpty || hosts.isEmpty) == false {
      // must be an equal number of entries in each
      if programs.count == stations.count && programs.count == handles.count && programs.count == ips.count && programs.count == hosts.count {
        for (i, handle) in handles.enumerated() {
          guiClients.append( GuiClient( handle: handle, station: stations[i], program: programs[i], ip: ips[i], host: hosts[i] ) )
        }
      }
    }
    return guiClients
  }
  
  /// Parse a Message.
  /// - Parameters:
  ///   - commandSuffix:      a Command Suffix
  private func parseMessage(_ msg: String) {
    // separate it into its components
    let components = msg.dropFirst().components(separatedBy: "|")
    
    // ignore incorrectly formatted messages
    if components.count < 2 {
      apiLog(.warning, "ApiModel: incomplete message = c\(msg)")
      return
    }
    
    // log it
    FlexError.logError(errorCode: components[0], msgText:  components[1])
    
    // FIXME: Take action on some/all errors?
  }
  
  /// Parse a Status
  /// - Parameters:
  ///   - commandSuffix:      a Command Suffix
  private func parseStatus(_ commandSuffix: String) {
    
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
    if _firstStatusMessageReceived == false && components[0].handle == connectionHandle {
      // YES, set the API state to finish the UDP initialization
      _firstStatusMessageReceived = true
      onFirstStatusMessageReceived()
    }
    
    parse(statusType, statusMessage, self.connectionHandle)
  }
  
  private func removeAll(of type: ObjectType) {
    switch type {
    case .amplifier:            amplifiers.removeAll()
    case .bandSetting:          bandSettings.removeAll()
    case .equalizer:            equalizers.removeAll()
    case .memory:               memories.removeAll()
    case .meter:                meters.removeAll()
    case .panadapter:           panadapters.removeAll()
    case .profile:              profiles.removeAll()
    case .slice:                slices.removeAll()
    case .tnf:                  tnfs.removeAll()
    case .usbCable:             usbCables.removeAll()
    case .waterfall:            waterfalls.removeAll()
    case .xvtr:                 xvtrs.removeAll()
    default:            break
    }
  }
  
  /// Remove all Radio objects
  private func removeAllObjects() {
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
    if let cont = _awaitClientIpValidation {
      _awaitClientIpValidation = nil
      cont.resume(returning: reply)
    }
  }
  
  private func replyHandlerWanValidation(_ command: String, _ reply: String) {
    if let cont = _awaitWanValidation {
      _awaitWanValidation = nil
      cont.resume(returning: reply)
    }
  }
  
  private func replyParser(_ replyMessage: String) -> (Int, String, String)? {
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
    return (sequenceNumber, replyValue, suffix)
  }
  
  /// Parse Replies
  /// - Parameters:
  ///   - commandSuffix:      a Reply Suffix
  private func replyProcessor(_ replyMessage: String) {
    
    // separate it into its components
    if let components = replyParser(replyMessage) {
      // If someone is awaiting a raw TCP reply, resume it first
      if let cont = _awaitTcpReply {
        _awaitTcpReply = nil
        cont.resume(returning: components)
        return
      }
      
      Task {
        var keyValues = KeyValuesArray()
        
        let sequenceNumber = components.0
        let replyValue = components.1
        let suffix = components.2
        
        // is there a ReplyEntry for the sequence number (in the ReplyDictionary)?
        if let replyEntry = await _replyDictionary[ sequenceNumber ] {
          
          // YES, remove that entry in the ReplyDictionary
          await _replyDictionary.remove(sequenceNumber)
          
          // Anything other than kNoError is an error, log it
          // ignore non-zero reply from "client program" command
          if replyValue != kNoError {
            if replyEntry.command.hasPrefix("client program ") {
              apiLog(.info, "FlexMsg: command <\(replyEntry.command)> code <\(replyValue)> message <\(FlexError.description(replyValue))>")
            } else {
              apiLog(.error, "ApiModel: command <\(replyEntry.command)> replyValue <\(replyValue)> description <\(FlexError.description(replyValue))>")
            }
          }
          
          if replyEntry.replyHandler == nil {
            
            // process replies to the internal "sendCommands"?
            switch replyEntry.command {
            case "radio uptime":  keyValues = "uptime=\(suffix)".keyValuesArray()
            case "version":       keyValues = suffix.keyValuesArray(delimiter: "#")
            case "ant list":      keyValues = "ant_list=\(suffix)".keyValuesArray()
            case "mic list":      keyValues = "mic_list=\(suffix)".keyValuesArray()
            case "info":          keyValues = suffix.keyValuesArray(delimiter: ",")
            case "ping":          updatePingInterval(replyEntry.timeStamp)
            default: return
            }
            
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
  
  private func updatePingInterval(_ timeStamp: Date) {
    let now = Date()
    pingIntervals[pingIntervalIndex] = now.timeIntervalSince(timeStamp)
    pingIntervalIndex = (pingIntervalIndex + 1) % pingIntervals.count
  }
  
  private func sendInitialCommands(_ isGui: Bool,
                                   _ programName: String,
                                   _ stationName: String,
                                   _ mtuValue: Int,
                                   _ lowBandwidthDax: Bool,
                                   _ lowBandwidthConnect: Bool,
                                   _ guiClientId: UUID) {
    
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
    //      send("sub spot all")    // TODO:
  }
  
  private func startPinging() {
    // tell the Radio to expect pings
    sendTcp("keepalive enable")
    // start pinging the Radio
    _pinger = Pinger(self)
  }
  
  private func stopPinging() {
    _pinger = nil
  }
  
  private func timeoutStart() {
    // Create the timer’s dispatch source
    _timeoutTimer = DispatchSource.makeTimerSource(queue: .main)
    
    // Setup the timer
    _timeoutTimer!.schedule(deadline: .now(), repeating: .seconds(_broadcastCheckInterval))
    
    // Set the event handler
    _timeoutTimer!.setEventHandler  { [weak self] in
      guard let self = self else { return }
      
      Task { await MainActor.run {
        for (i, radio) in self.radios.enumerated().reversed() {
          if radio.packet.source == .local {
            let interval = Date().timeIntervalSince(radio.lastSeen)
//            self.radios[i].intervals[self.radios[i].intervalIndex] = interval
//            
//            self.radios[i].intervalIndex = (self.radios[i].intervalIndex + 1) % self.radios[i].intervals.count
//
//            print(radio.packet.nickname, "Last seen", radio.lastSeen, "Interval", interval)
            
            if interval > self._broadcastTimeout {
              let name = radio.packet.nickname.isEmpty ? radio.packet.model : radio.packet.nickname
              //              for guiClient in radio.guiClients {
              //                apiLog(.debug, "ApiModel: STATION  REMOVED Name <\(guiClient.station)> Radio <\(name)> Program <\(guiClient.program)> Ip <\(guiClient.ip)> Host <\(guiClient.host)> Handle <\(guiClient.handle)> ClientId <\(guiClient.clientId?.uuidString ?? "Unknown")>")
              //              }
              
              // remove Radio
              self.radios.remove(at: i)
              apiLog(.debug, "ApiModel: RADIO    REMOVED Name <\(name)> Serial <\(radio.packet.serial)> Source <\(radio.packet.source == .local ? "Local" : "Smartlink")> timeout (\(interval) seconds)")
            }
          }
        }
      }}
    }
    
    // Start the timer
    _timeoutTimer!.resume()
  }
  
  func timeoutStop() {
    _timeoutTimer?.cancel()
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Pre-Process methods
  
  private func preProcessClient(_ properties: KeyValuesArray, _ inUse: Bool = true, _ connectionHandle: UInt32?) {
    // is there a valid handle"
    if let handle = properties[0].key.handle {
      switch properties[1].key {
        
      case kConnected:       parseConnection(properties: properties, handle: handle, connectionHandle: connectionHandle)
      case kDisconnected:    parseDisconnection(properties: properties, handle: handle, connectionHandle: connectionHandle)
      default:                      break
      }
    }
  }
  
  private func preProcessDisplay(_ statusMessage: String) {
    let properties = statusMessage.keyValuesArray()
    // Waterfall or Panadapter?
    switch properties[0].key {
    case ObjectType.panadapter.rawValue:  Panadapter.status(self, Array(statusMessage.keyValuesArray().dropFirst()), !statusMessage.contains(kRemoved) )
    case ObjectType.waterfall.rawValue:   Waterfall.status(self, Array(statusMessage.keyValuesArray().dropFirst()), !statusMessage.contains(kRemoved) )
    default: break
    }
  }
  
  private func preProcessInterlock(_ statusMessage: String) {
    let properties = statusMessage.keyValuesArray()
    // Band Setting or Interlock?
    switch properties[0].key {
    case ObjectType.bandSetting.rawValue:   BandSetting.status(self, Array(statusMessage.keyValuesArray().dropFirst()), !statusMessage.contains(kRemoved) )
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
          switch token {
            
          case .daxIqStream:          DaxIq.status(self, properties)
          case .daxMicAudioStream:    DaxMicAudio.status(self, properties)
          case .daxRxAudioStream:     DaxRxAudio.status(self, properties)
          case .daxTxAudioStream:     DaxTxAudio.status(self, properties)
          case .remoteRxAudioStream:  RemoteRxAudio.status(self, properties)
          case .remoteTxAudioStream:  RemoteTxAudio.status(self, properties)
            
          case .panadapter, .waterfall: break     // should never be seen here
          }
        }
      }
    } else {
      apiLog(.warning, "ApiModel: invalid Stream message: \(statusMessage)") 
    }
  }
  
  private func preProcessTransmit(_ statusMessage: String) {
    let properties = statusMessage.keyValuesArray()
    // Band Setting or Transmit?
    switch properties[0].key {
    case ObjectType.bandSetting.rawValue:   BandSetting.status(self, Array(statusMessage.keyValuesArray().dropFirst(1) ), !statusMessage.contains(kRemoved))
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
  
  private func awaitFirstStatusMessage(timeout: Int) async throws {
    if _firstStatusMessageReceived { return }
    if let previous = _awaitFirstStatusMessage {
      _awaitFirstStatusMessage = nil
      _firstStatusWaitID = nil
      previous.resume(throwing: ApiContinuationError.alreadyWaiting)
    }
    let waitID = UUID()
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      _awaitFirstStatusMessage = continuation
      _firstStatusWaitID = waitID
      apiLog(.debug, "ApiModel: waiting for first status message")

      Task { @MainActor in
        try? await Task.sleep(for: .seconds(timeout))
        guard _firstStatusWaitID == waitID, let continuation = _awaitFirstStatusMessage else { return }
        _awaitFirstStatusMessage = nil
        _firstStatusWaitID = nil
        continuation.resume(throwing: ApiContinuationError.timeout)
      }
    }
  }

  private func clientIpValidation() async -> (String) {
    if let previous = _awaitClientIpValidation {
      _awaitClientIpValidation = nil
      previous.resume(returning: "")
    }
    return await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
      _awaitClientIpValidation = continuation
      apiLog(.debug, "ApiModel: Client ip request sent")
    }
  }
  
  private func wanValidation() async -> (String) {
    if let previous = _awaitWanValidation {
      _awaitWanValidation = nil
      previous.resume(returning: "")
    }
    return await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
      _awaitWanValidation = continuation
      apiLog(.debug, "ApiModel: Wan validate sent for handle=\(self._wanHandle ?? "nil")")
    }
  }
  
  private func tcpReply(timeout: Duration? = nil) async throws -> (Int, String, String) {
    // fail any previous waiter to avoid leaks (must run on MainActor)
    await MainActor.run {
      if let previous = _awaitTcpReply {
        _awaitTcpReply = nil
        previous.resume(returning: (-1, "", ""))
      }
    }
    if let timeout {
      return try await withThrowingTaskGroup(of: (Int, String, String).self) { group in
        group.addTask { [weak self] in
          guard let self else { throw ApiContinuationError.timeout }
          return await withCheckedContinuation { (continuation: CheckedContinuation<(Int, String, String), Never>) in
            Task { @MainActor in
              self._awaitTcpReply = continuation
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
      return await withCheckedContinuation { (continuation: CheckedContinuation<(Int, String, String), Never>) in
        Task { @MainActor in
          _awaitTcpReply = continuation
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
    var clientHandle : UInt32 = 0
    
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
