//
//  StreamModel.swift
//
//
//  Created by Douglas Adams on 3/22/24.
//

import Foundation

import AudioPackage

/// Radio protocol identifiers for stream types.
///
/// Raw values are the strings used in stream status and creation commands.
public enum StreamType: String {
  /// DAX IQ stream.
  case daxIqStream = "dax_iq"
  /// DAX microphone audio stream.
  case daxMicAudioStream = "dax_mic"
  /// DAX receive audio stream.
  case daxRxAudioStream = "dax_rx"
  /// DAX transmit audio stream.
  case daxTxAudioStream = "dax_tx"
  /// Panadapter display stream.
  case panadapter = "pan"
  /// Remote receive audio stream.
  case remoteRxAudioStream = "remote_audio_rx"
  /// Remote transmit audio stream.
  case remoteTxAudioStream = "remote_audio_tx"
  /// Waterfall display stream.
  case waterfall
}

/// Packet and error counters associated with one VITA stream category.
///
/// A new status starts with both counters at zero. The value itself does not
/// increment or reset counters.
public struct StreamStatus {
  /// Category to which the counters apply.
  public let type: VitaType
  /// Number of packets recorded by the owner of this value.
  public var packets = 0
  /// Number of errors recorded by the owner of this value.
  public var errors = 0
  
  /// Creates zeroed counters for a VITA stream category.
  public init(_ type: VitaType) {
    self.type = type
  }
}

/// Categories represented in the stream statistics array.
///
/// These are statistics labels, distinct from the wire-level
/// ``Vita/ClassCode`` values.
public enum VitaType: String {
  case daxAudio
  case daxAudioReducedBw
  case daxIq24
  case daxIq48
  case daxIq96
  case daxIq192
  case meter
  case opus
  case panadapter
  case waterfall
}

/// Routes decoded VITA packets to the currently installed stream consumers.
///
/// The model is main-actor isolated. DAX audio payloads are passed to
/// ``onDaxRxAudioPayload``, meter packets go to a lazily created
/// ``meterStream``, and Opus payloads go to ``rxAudioOutput`` when one is
/// installed. Panadapter, waterfall, and DAX IQ cases currently perform no
/// processing; other unhandled class codes are ignored.
///
/// The model retains its ``ApiModel``. Its published statistics array is
/// initialized with categories but is not incremented by the current routing
/// implementation.
@MainActor
final public class StreamModel: StreamProcessor, ObservableObject {
  // ----------------------------------------------------------------------------
  // MARK: - initialization

  /// Creates a stream router associated with an API model.
  ///
  /// - Parameter apiModel: Model supplied to a meter stream when it is created.
  public init(_ apiModel: ApiModel) {
    api = apiModel
  }

  // ----------------------------------------------------------------------------
  // MARK: - Properties
  
  // Statistics
  
  /// Published packet and error counters, initially zero for each VITA category.
  ///
  /// The current ``streamProcessor(_:)`` implementation does not update
  /// these counters. The array is publicly mutable.
  @Published public var stats: [StreamStatus] = [
    StreamStatus(.daxAudio),            // = 0
    StreamStatus(.daxAudioReducedBw),   // = 1
    StreamStatus(.daxIq24),             // = 2
    StreamStatus(.daxIq48),             // = 3
    StreamStatus(.daxIq96),             // = 4
    StreamStatus(.daxIq192),            // = 5
    StreamStatus(.meter),               // = 6
    StreamStatus(.opus),                // = 7
    StreamStatus(.panadapter),          // = 8
    StreamStatus(.waterfall),           // = 9
  ]

  /// Optional recipient of DAX audio payloads and their VITA stream IDs.
  ///
  /// Both normal and reduced-bandwidth DAX audio class codes invoke this
  /// callback. It receives no class-code or format argument. The callback is
  /// invoked synchronously from the main-actor stream processor.
  public var onDaxRxAudioPayload: (@Sendable(_ streamId: UInt32, _ payload: [UInt8]) -> Void)?
  
  // single streams
//  public var daxMicAudioStream: DaxMicAudioStream?
//  public var daxTxAudioStream: DaxTxAudioStream?
  /// Meter processor, created on the first meter packet if absent.
  ///
  /// Once created, the same processor receives later meter packets; routing
  /// does not replace it when a packet has a different stream ID.
  public var meterStream: MeterStream?
  /// Optional output that receives Opus payloads.
  ///
  /// If no output is installed, Opus packets are ignored.
  public var rxAudioOutput: RxAudioOutput?
//  public var remoteTxAudioStream: RemoteTxAudioStream?

//  // collection streams
//  public var daxIqStreams = IdentifiedArrayOf<DaxIqStream>()
//  public var daxRxAudioStreams = IdentifiedArrayOf<DaxRxAudioStream>()
//  public var panadapterStreams = IdentifiedArrayOf<PanadapterStream>()
//  public var waterfallStreams = IdentifiedArrayOf<WaterfallStream>()
  
//  public var rxAudioOutput: RxAudioOutput?
//  public var daxAudioOutputs: [DaxAudioPlayer?] = Array(repeating: nil, count: 5)
  
  private let api: ApiModel
  
  // ----------------------------------------------------------------------------
  // MARK: - Public methods
  
  /// Routes one decoded packet according to its VITA class code.
  ///
  /// Normal and reduced-bandwidth DAX audio invoke the payload callback.
  /// Meter packets create the meter processor on first use and are passed to
  /// it. Opus payloads are passed asynchronously to the optional remote-audio
  /// output. The currently unimplemented display and DAX IQ cases, discovery,
  /// and other unhandled classes are ignored. This method does not update
  /// ``stats``.
  ///
  /// - Parameter vita: Decoded VITA packet containing a class code, stream ID,
  ///   and payload.
  public func streamProcessor(_ vita: Vita) async {
    
    // pass Stream data to the appropriate Object
    switch vita.classCode {
    case .panadapter:
//      await MainActor.run { stats[8].packets += 1  }
//      //      if let object = panadapterStreams[id: vita.streamId] { object.streamProcessor(vita) }
      break
      
    case .waterfall:
//      await MainActor.run { stats[9].packets += 1  }
//      //      if let object = await waterfallStreams[id: vita.streamId] { object.streamProcessor(vita) }
      break
      
    case .daxIq24, .daxIq48, .daxIq96, .daxIq192:
//      //      if let object = daxIqStreams[id: vita.streamId] { object.streamProcessor(vita) }
      break
      
    case .daxAudio, .daxAudioReducedBw:
//      if daxRxAudioStreams[id: vita.streamId] == nil { daxRxAudioStreams.append( DaxRxAudioStream(vita.streamId)) }
//      await daxRxAudioStreams[id: vita.streamId]?.streamProcessor(vita)
      onDaxRxAudioPayload?(vita.streamId, vita.payloadData)
      break
      
    case .meter:
      // update the statistics
//      await MainActor.run { stats[6].packets += 1  }
      if meterStream == nil { meterStream = MeterStream(vita.streamId, apiModel: api) }
      meterStream?.streamProcessor(vita)
      
    case .opus:
      await rxAudioOutput?.audioProcessor(vita.payloadData)
      
    default:
//      apiLog(.debug, "StreamModel: unknown Vita class code: \(vita.classCode.description()) Stream Id = \(vita.streamId.hex)") 
      break
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: Public DAX Rx methods
  
//  public func daxRxAudioStop(_ channel: Int) {
//    Task {
//      for stream in daxRxAudioStreams where await stream.channel == channel {
//        await stream.stop()
//        await MainActor.run { ObjectModel.shared.sendTcp("stream remove \(stream.id.hex)") }
//        daxRxAudioStreams.remove(id: stream.id)
//      }
//    }
//  }
  
  // ----------------------------------------------------------------------------
  // MARK: Public Remote Audio methods
  
//  public func remoteRxAudioStop()  {
//    Task {
//      if let id = await remoteRxAudioStream?.stop() {
//        await MainActor.run { ObjectModel.shared.sendTcp("stream remove \(id.hex)")  }
//      }
//      remoteRxAudioStream = nil
//    }
//  }

//  public func remoteTxAudioStop()  {
//    Task {
//      if let id = await remoteTxAudioStream.stop() {
//        await MainActor.run { ObjectModel.shared.sendTcp("stream remove \(id.hex)")  }
//      }
//      remoteTxAudioStream = nil
//    }
//  }

  // ----------------------------------------------------------------------------
  // MARK: - Private Stream Status methods

  /// Evaluate a Status messaage
  /// - Parameters:
  ///   - properties: properties in KeyValuesArray form
//  private func daxIqStreamStatus(_ properties: KeyValuesArray) {
//    // get the id
//    if let id = properties[0].key.streamId {
//      // add it if not already present
//      if daxIqStreams[id: id] == nil { daxIqStreams.append( DaxIqStream(id) ) }
//      // parse the properties
//      daxIqStreams[id: id]!.parse( Array(properties.dropFirst(1)) )
//    }
//  }
//
//  private func daxTxAudioStreamStatus(_ properties: KeyValuesArray) {
//    // get the id
//    if let id = properties[0].key.streamId {
//      // add it if not already present
//      if daxTxAudioStream == nil { daxTxAudioStream = DaxTxAudioStream(id) }
//      // parse the properties
//      daxTxAudioStream?.parse( Array(properties.dropFirst(1)) )
//    }
//  }
//
//  private func remoteTxAudioStreamStatus(_ properties: KeyValuesArray) {
//    // get the id
//    if let id = properties[0].key.streamId {
//      // add it if not already present
//      if remoteTxAudioStream == nil { remoteTxAudioStream = RemoteTxAudioStream(id)  }
//      // parse the properties
//      remoteTxAudioStream?.parse( Array(properties.dropFirst(2)) )
//    }
//  }
  // ----------------------------------------------------------------------------
  // MARK: - Private Stream Helper methods

  /*
   "stream set 0x" + _streamId.ToString("X") + " daxiq_rate=" + _sampleRate
   "stream remove 0x" + _streamId.ToString("X")
   "stream set 0x" + _txStreamID.ToString("X") + " tx=" + Convert.ToByte(_transmit)
   "stream create type=dax_rx dax_channel=" + channel
   "stream create type=dax_mic"
   "stream create type=dax_tx"
   "stream create type=dax_iq daxiq_channel=" + channel
   "stream create type=remote_audio_rx"
   "stream create type=remote_audio_rx compression=opus"
   "stream create type=remote_audio_rx compression=none"
   "stream create type=remote_audio_tx"
   */
}

