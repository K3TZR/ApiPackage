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

/// A TCP reply containing its sequence number, response code, and reply text.
public struct TcpReply: Sendable {
  /// The sequence number of the command that produced the reply.
  public let sequenceNumber: Int
  /// The response code returned by the radio.
  public let responseCode: String
  /// Additional reply text, if present.
  public let text: String

  /// Creates a TCP reply from its components.
  public init(sequenceNumber: Int, responseCode: String, text: String) {
    self.sequenceNumber = sequenceNumber
    self.responseCode = responseCode
    self.text = text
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
    tcp.setDelegate(self)
    udp.setDelegate(streamModel!)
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

  var awaitClientIpValidation: CheckedContinuation<String, Never>?
  var awaitFirstStatusMessage: CheckedContinuation<Void, Error>?
  var firstStatusWaitID: UUID?
  var awaitTcpReply: CheckedContinuation<TcpReply, Never>?
  var awaitWanValidation: CheckedContinuation<String, Never>?
  let broadcastCheckInterval = 10
  let broadcastTimeout = 30.0
  var firstStatusMessageReceived: Bool = false
  private var _guiClientId: String?
  var pinger: Pinger?
  let replyDictionary = ReplyDictionary()
  let sequencer = Sequencer()
  var tcp = Tcp()
  var timeoutTimer: DispatchSourceTimer?
  let udp = Udp()
  var wanHandle: String?

}
