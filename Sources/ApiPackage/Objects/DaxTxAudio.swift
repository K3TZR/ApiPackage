//
//  DaxTxAudio.swift
//  FlexApiFeature/Objects
//
//  Created by Mario Illgen on 27.03.17.
//  Copyright © 2017 Douglas Adams & Mario Illgen. All rights reserved.
//

import AVFoundation
import Foundation

// DaxTxAudio
//      creates a DaxTxAudio instance to be used by a Client to support the
//      processing of a UDP stream of Tx Audio from the client to the Radio. The DaxTxAudio
//      is added / removed by TCP messages.
/// Observable DAX transmit audio stream metadata reported by the radio.
///
/// Status and property updates are handled on the main actor. Static command
/// helpers construct protocol text without sending it.
@MainActor
@Observable
public final class DaxTxAudio {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization

  /// Creates a DaxTxAudio with the supplied identifier and default state.
  public init(_ id: UInt32) {
    self.id = id
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public Static status method

  /// Applies stream status to the API model.
  ///
  /// The status handler finds or creates an entry in the model's transmit-audio collection using the first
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
      let daxTxAudio: DaxTxAudio
      if let index = apiModel.daxTxAudios.firstIndex(where: { $0.id == id }) {
        // exists, retrieve
        daxTxAudio = apiModel.daxTxAudios[index]
      } else {
        // new, add
        daxTxAudio = DaxTxAudio(id)
        apiModel.daxTxAudios.append(daxTxAudio)
      }
      // parse
      daxTxAudio.parse(Array(properties.dropFirst(1)) )
    }
  }

//  // get the id
//    if let id = properties[0].key.streamId {
//      // add it if not already present
//      if apiModel.daxTxAudio == nil { apiModel.daxTxAudio = DaxTxAudio(id) }
//      // parse the properties
//      apiModel.daxTxAudio?.parse( Array(properties.dropFirst(1)) )
//    }
//  }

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
        apiLog(.propertyWarning, "DaxTxAudio: unknown property, \(property.key) = \(property.value)", property.key)
        continue
      }
      self.apply(property: token, value: property.value)
    }
    // is it initialized?
    if _initialized == false && clientHandle != 0 {
      // NO, it is now
      _initialized = true
      apiLog(.debug, "DaxTxAudio: ADDED handle <\(self.clientHandle.hex)>")
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private Methods

  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
  private func apply(property: DaxTxAudio.Property, value: String) {
    switch property {

    case .clientHandle:       clientHandle = value.handle ?? 0
    case .ip:                 ip = value
    case .isTransmitChannel:  isTransmitChannel = value.bValue
    case .type:               break  // included to inhibit unknown token warnings
    }
  }

  // ------------------------------------------------------------------------------
  // MARK: - Public Properties

  public var id: UInt32
  public var delegate: DaxAudioInputHandler?

  public var clientHandle: UInt32 = 0
  public var ip = ""
  public var isTransmitChannel = false
  /// Transmit gain used to calculate `txGainScalar` on a value change.
  ///
  /// Zero produces a zero scalar; other values are mapped using a -10 to
  /// +10 dB formula. The implementation does not clamp the supplied value.
  public var txGain = 0 {
    didSet { if txGain != oldValue {
      if txGain == 0 {
        txGainScalar = 0.0
        return
      }
      let minimumDecibels: Float = -10.0
      let maximumDecibels: Float = +10.0
      let decibels: Float = minimumDecibels + (Float(txGain) / 100.0) * (maximumDecibels - minimumDecibels)
      txGainScalar = pow(10.0, decibels / 20.0)
    }}}
  /// Scalar calculated by the transmit-gain observer.
  public var txGainScalar: Float = 0

  /// Status property names and their wire-protocol keys.
  public enum Property: String {
    case clientHandle      = "client_handle"
    case ip
    case isTransmitChannel = "tx"
    case type
  }

  // ------------------------------------------------------------------------------
  // MARK: - Private Properties

  private var _initialized = false
  private var _txSequenceNumber: UInt8 = 0
  private var _vita: Vita?

  // ----------------------------------------------------------------------------
  // MARK: - Public Static command methods

  /// Builds a `stream create type=dax_tx compression=` protocol command; it does not send it.
  public static func create(compression: String) -> String {
    "stream create type=dax_tx compression=\(compression)"
  }
  /// Builds a `stream remove` protocol command; it does not send it.
  public static func remove(_ id: UInt32) -> String {
    "stream remove \(id.hex)"
  }
}
