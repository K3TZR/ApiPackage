//
//  DaxMicAudio.swift
//  FlexApiFeature/Objects
//
//  Created by Mario Illgen on 27.03.17.
//  Copyright © 2017 Douglas Adams & Mario Illgen. All rights reserved.
//

import Foundation

// DaxMicAudio
//      creates a DaxMicAudio instance to be used by a Client to support the
//      processing of a UDP stream of Mic Audio from the Radio to the client. The DaxMicAudio
//      is added / removed by TCP messages.
/// Observable DAX microphone audio stream metadata reported by the radio.
///
/// Status and property updates are handled on the main actor. Static command
/// helpers construct protocol text without sending it.
@MainActor
@Observable
public final class DaxMicAudio: Identifiable {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization

  /// Creates a DaxMicAudio with the supplied identifier and default state.
  public init(_ id: UInt32) {
    self.id = id
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public Static status method

  /// Applies stream status to the API model.
  ///
  /// The status handler creates the model's single microphone stream when absent, then parses the fields after the
  /// stream ID. An existing stream is reused.
  /// An invalid ID is ignored. The input must be nonempty because the first
  /// element is accessed without a bounds check.
  ///
  /// - Parameters:
  ///   - apiModel: Model that owns the stream state.
  ///   - properties: Nonempty stream status pairs beginning with the stream ID.
  public static func status(_ apiModel: ApiModel, _ properties: KeyValuesArray) {
    // get the id
    if let id = properties[0].key.streamId {
      // add it if not already present
      if apiModel.daxMicAudio == nil { apiModel.daxMicAudio = DaxMicAudio(id) }
      // parse the properties
      apiModel.daxMicAudio?.parse( Array(properties.dropFirst(1)) )
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public parse method

  /// Parse key/value pairs
  /// - Parameter properties:       a KeyValuesArray
  /// Applies recognized stream properties, logging and skipping unknown keys.
  /// The first parse with a nonzero client handle logs initialization.
  ///
  /// - Parameter properties: Stream property key/value pairs.
  public func parse(_ properties: KeyValuesArray) {
    // process each key/value pair, <key=value>
    for property in properties {
      // check for unknown keys
      guard let token = Property(rawValue: property.key) else {
        // unknown Key, log it and ignore the Key
        apiLog(.propertyWarning, "DaxMicAudio \(self.id.hex): unknown property, \(property.key) = \(property.value)",
               property.key)
        continue
      }
      self.apply(property: token, value: property.value)
    }
    // is it initialized?
    if _initialized == false && clientHandle != 0 {
      // NO, it is now
      _initialized = true
      apiLog(.debug, "DaxMicAudio: ADDED Id <\(self.id.hex)> handle <\(self.clientHandle.hex)>")
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private Methods

  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
  private func apply(property: DaxMicAudio.Property, value: String) {
    switch property {

    case .clientHandle: clientHandle = value.handle ?? 0
    case .ip:           ip = value
    case .type:         break  // included to inhibit unknown token warnings
    }
  }

  // ------------------------------------------------------------------------------
  // MARK: - Public Properties

  public let id: UInt32

  public var clientHandle: UInt32 = 0
  public var ip = ""
  /// Microphone gain setting. Values are clamped to 0...100.
  ///
  /// The current observer updates `micGainScalar` only when the assigned
  /// value requires clamping; an in-range change leaves the scalar unchanged.
  public var micGain = 0 {
    didSet { if micGain != oldValue {
      var newGain = micGain
      // check limits
      if newGain > 100 { newGain = 100 }
      if newGain < 0 { newGain = 0 }
      if micGain != newGain {
        micGain = newGain
        if micGain == 0 {
          micGainScalar = 0.0
          return
        }
        let minimumDecibels: Float = -10.0
        let maximumDecibels: Float = +10.0
        let decibels: Float = minimumDecibels + (Float(micGain) / 100.0) * (maximumDecibels - minimumDecibels)
        micGainScalar = pow(10.0, decibels / 20.0)
      }
    }}}
  /// Scalar last calculated by the gain observer.
  public internal(set) var micGainScalar: Float = 0

  /// Status property names and their wire-protocol keys.
  public enum Property: String {
    case clientHandle = "client_handle"
    case ip
    case type
  }

  // ------------------------------------------------------------------------------
  // MARK: - Private Properties

  private var _initialized = false
  private var _rxLostPacketCount = 0
  private var _rxPacketCount = 0
  private var _rxSequenceNumber = -1
  private var _streamActive = false

  // ----------------------------------------------------------------------------
  // MARK: - Public Static command methods

  /// Builds a `stream create type=dax_mic` protocol command; it does not send it.
  public static func create() -> String {
    "stream create type=dax_mic"
  }
  /// Builds a `stream remove` protocol command; it does not send it.
  public static func remove(_ id: UInt32) -> String {
    "stream remove \(id.hex)"
  }
}
