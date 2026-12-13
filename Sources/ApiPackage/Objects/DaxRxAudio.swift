//
//  DaxRxAudio.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 2/24/17.
//  Copyright © 2017 Douglas Adams & Mario Illgen. All rights reserved.
//

import Foundation

// DaxRxAudio
//      creates a DaxRxAudio instance to be used by a Client to support the
//      processing of a UDP stream of Rx Audio from the Radio to the client. THe DaxRxAudio
//      is added / removed by TCP messages. 
/// Observable DAX receive audio stream metadata reported by the radio.
///
/// Status and property updates are handled on the main actor. Static command
/// helpers construct protocol text without sending it.
@MainActor
@Observable
public final class DaxRxAudio {
  // MARK: - Initialization

  /// Creates a DaxRxAudio with the supplied identifier and default state.
  public init(_ id: UInt32) {
    self.id = id
  }

  // MARK: - Public Static command methods

  // TODO:

  // MARK: - Public Static status method

  /// Applies stream status to the API model.
  ///
  /// The status handler finds or creates an entry in the model's receive-audio collection using the first
  /// hexadecimal stream ID, then parses the remaining fields.
  /// An invalid ID is ignored. The input must be nonempty because the first
  /// element is accessed without a bounds check.
  ///
  /// - Parameters:
  ///   - apiModel: Model that owns the stream state.
  ///   - properties: Nonempty stream status pairs beginning with the stream ID.
  public static func status(_ apiModel: ApiModel, _ properties: KeyValuesArray) {

    // get the id
    if let id = properties[0].key.streamId {
      let daxRxAudio: DaxRxAudio
      if let index = apiModel.daxRxAudios.firstIndex(where: { $0.id == id }) {
        // exists, retrieve
        daxRxAudio = apiModel.daxRxAudios[index]
      } else {
        // new, add
        daxRxAudio = DaxRxAudio(id)
        apiModel.daxRxAudios.append(daxRxAudio)
      }
      // parse
      daxRxAudio.parse(Array(properties.dropFirst(1)) )
    }
  }

//  // get the id
//    if let id = properties[0].key.streamId {
//      // add it if not already present
//      if apiModel.daxRxAudios[id] == nil { apiModel.daxRxAudios[id] = DaxRxAudio() }
//      // parse the properties
//      apiModel.daxRxAudios[id]!.parse( Array(properties.dropFirst(1)) )
//    }
//  }
//  
  // MARK: - Public parse method

  /// Parse key/value pairs
  /// - Parameter properties:       a KeyValuesArray
  /// Applies recognized stream properties, logging and skipping unknown keys.
  /// The first parse with a nonzero client handle logs initialization.
  ///
  /// - Parameter properties: Stream property key/value pairs.
  public func parse(_ properties: KeyValuesArray) {
    // Stream routing already consumes the type field.
    for property in properties where property.key != "type" {
      // check for unknown keys
      guard let token = Property(rawValue: property.key) else {
        // unknown, log it and ignore the Key
        apiLog(.propertyWarning, "DaxRxAudio: unknown property, \(property.key) = \(property.value)", property.key)
        continue
      }
      self.apply(property: token, value: property.value)
        //        // do we have a good reference to the GUI Client?
        //        if let handle = radio.findHandle(for: radio.boundClientId) {
        //          // YES,
        //          self.slice = radio.findSlice(letter: property.value, guiClientHandle: handle)
        //          let gain = rxGain
        //          rxGain = 0
        //          rxGain = gain
        //        } else {
        //          // NO, clear the Slice reference and carry on
        //          slice = nil
        //          continue
        //        }
    }
    // is it initialized?
    if _initialized == false && clientHandle != 0 {
      // NO, it is now
      _initialized = true
      apiLog(.debug, "DaxRxAudio: ADDED channel <\(self.daxChannel)> handle <\(self.clientHandle.hex)>")
    }
  }

  /// The latest peak in dBFS, or nil when audio packets have stopped.
  public var receiveLevel: Double? {
    guard let levelSample, levelSample.time.duration(to: .now) < .milliseconds(250) else { return nil }
    return levelSample.decibels
  }

  // The meter samples this state on its own display schedule.
  @ObservationIgnored private var levelSample: (time: ContinuousClock.Instant, decibels: Double)?
  @ObservationIgnored private var peak: Float = 0

  func measureAudioLevel(_ payload: [UInt8], reducedBandwidth: Bool) {
    let sampleSize = reducedBandwidth ? MemoryLayout<Int16>.size : MemoryLayout<Float>.size
    guard payload.count >= sampleSize else { return }

    let now = ContinuousClock.now
    if let levelSample, levelSample.time.duration(to: now) >= .milliseconds(250) {
      peak = 0
    }

    payload.withUnsafeBytes { bytes in
      for offset in stride(from: 0, to: bytes.count - sampleSize + 1, by: sampleSize) {
        let sample: Float
        if reducedBandwidth {
          let bits = UInt16(bigEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
          sample = Float(Int16(bitPattern: bits)) / Float(Int16.max)
        } else {
          let bits = UInt32(bigEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
          sample = Float(bitPattern: bits)
        }
        if sample.isFinite { peak = max(peak, abs(sample)) }
      }
    }

    if let levelSample, levelSample.time.duration(to: now) < .milliseconds(50) { return }
    levelSample = (now, 20 * log10(Double(min(max(peak, 0.001), 1))))
    peak = 0
  }

  // MARK: - Private Methods

  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
  private func apply(property: DaxRxAudio.Property, value: String) {
    switch property {

    case .clientHandle: clientHandle = value.handle ?? 0
    case .daxChannel:   daxChannel = value.iValue
    case .ip:           ip = value
    case .sliceLetter:  sliceLetter = value
    case .gain, .rxGain:
      if let gain = Int(value), (0...100).contains(gain) {
        rxGain = gain
      }
    }
  }

  // MARK: - Properties

  //  public var audioOutput: RxAudioOutput?

  public let id: UInt32

  public var clientHandle: UInt32 = 0
  public var ip = ""
  public var sliceLetter = ""
  public var daxChannel = 0
  /// Receive gain on the radio's 0–100 scale.
  public var rxGain = 0

  /// Status property names and their wire-protocol keys.
  public enum Property: String {
    case clientHandle   = "client_handle"
    case daxChannel     = "dax_channel"
    case ip
    case sliceLetter    = "slice"
    case gain
    case rxGain         = "rx_gain"
//    case type
  }

  private var _initialized = false
  private var _rxPacketCount      = 0
  private var _rxLostPacketCount  = 0
  private var _rxSequenceNumber   = -1

  private static let elementSizeStandard = MemoryLayout<Float>.size
  private static let elementSizeReduced = MemoryLayout<Int16>.size
  private static let channelCount = 2

  // MARK: - Public Static command methods

  /// Builds a `stream create type=dax_rx channel=` protocol command; it does not send it.
  public static func create(channel: Int, compression: String) -> String {
    "stream create type=dax_rx channel=\(channel) compression=\(compression)"
  }
  /// Builds a `stream remove` protocol command; it does not send it.
  public static func remove(_ id: UInt32) -> String {
    "stream remove \(id.hex)"
  }
}
