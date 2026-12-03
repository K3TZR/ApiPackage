//
//  DaxIq.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 3/9/17.
//  Copyright © 2017 Douglas Adams & Mario Illgen. All rights reserved.
//

import Foundation

// DaxIq Class implementation
//      creates an DaxIq instance to be used by a Client to support the
//      processing of a UDP stream of IQ data from the Radio to the client. DaxIq
//      objects are added / removed by TCP messages. They are collected
//      in the apiModel.daxIqs collection.
/// Observable DAX IQ stream metadata reported by the radio.
///
/// Status and property updates are handled on the main actor. Static command
/// helpers construct protocol text without sending it.
@MainActor
@Observable
public final class DaxIq {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Creates a DaxIq with the supplied identifier and default state.
  public init(_ id: UInt32) {
    self.id = id
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public static status method
  
  /// Applies stream status to the API model.
  ///
  /// The status handler finds or creates an entry in the model's DAX IQ collection using the first hexadecimal stream ID, then parses the remaining fields.
  /// An invalid ID is ignored. The input must be nonempty because the first
  /// element is accessed without a bounds check.
  ///
  /// - Parameters:
  ///   - apiModel: Model that owns the stream state.
  ///   - properties: Nonempty stream status pairs beginning with the stream ID.
  public static func status(_ apiModel: ApiModel, _ properties: KeyValuesArray) {
    // get the id
    if let id = properties[0].key.streamId {
      let daxIq: DaxIq
      if let index = apiModel.daxIqs.firstIndex(where: { $0.id == id }) {
        // exists, retrieve
        daxIq = apiModel.daxIqs[index]
      } else {
        // new, add
        daxIq = DaxIq(id)
        apiModel.daxIqs.append(daxIq)
      }
      // parse
      daxIq.parse(Array(properties.dropFirst(1)) )
    }
  }

//  // get the id
//    if let id = properties[0].key.streamId {
//      // add it if not already present
//      if apiModel.daxIqs[id] == nil { apiModel.daxIqs[id] = DaxIq() }
//      // parse the properties
//      apiModel.daxIqs[id]!.parse( Array(properties.dropFirst(1)) )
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
      
      guard let token = Property(rawValue: property.key) else {
        // unknown Key, log it and ignore the Key
        apiLog(.propertyWarning, "DaxIq: unknown property, \(property.key) = \(property.value)", property.key) 
        continue
      }
      self.apply(property: token, value: property.value)
    }
    // is it initialized?
    if _initialized == false && clientHandle != 0 {
      // NO, it is now
      _initialized = true
      apiLog(.debug, "DaxIq: ADDED channel <\(self.channel)>")
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Methods
  
  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
  private func apply(property: DaxIq.Property, value: String) {
    switch property {
      
    case .clientHandle:     clientHandle = value.handle ?? 0
    case .channel:          channel = value.iValue
    case .ip:               ip = value
    case .isActive:         isActive = value.bValue
    case .pan:              pan = value.streamId ?? 0
    case .rate:             rate = value.iValue
    case .type:             break  // included to inhibit unknown token warnings
    }
  }

  // ------------------------------------------------------------------------------
  // MARK: - Public Properties
  
  public let id: UInt32
  
  public var delegate: StreamHandler?
  
  public var channel = 0
  public var clientHandle: UInt32 = 0
  public var ip = ""
  public var isActive = false
  public var pan: UInt32 = 0
  public var rate = 0
  
  /// Status property names and their wire-protocol keys.
  public enum Property: String {
    case channel        = "daxiq_channel"
    case clientHandle   = "client_handle"
    case ip
    case isActive       = "active"
    case pan
    case rate           = "daxiq_rate"
    case type
  }
  
  // ------------------------------------------------------------------------------
  // MARK: - Private Properties
  
  private var _initialized = false
  
  private var _rxPacketCount      = 0
  private var _rxLostPacketCount  = 0
  private var _txSampleCount      = 0
  private var _rxSequenceNumber   = -1
  
  // ----------------------------------------------------------------------------
  // MARK: - Public Static command methods
  
  /// Builds a `stream create type=dax_iq channel=` protocol command; it does not send it.
  public static func create(_ channel: Int) -> String {
    "stream create type=dax_iq channel=\(channel)"
  }
  /// Builds a `stream remove` protocol command; it does not send it.
  public static func remove(_ id: UInt32) -> String {
    "stream remove \(id.hex)"
  }
}
