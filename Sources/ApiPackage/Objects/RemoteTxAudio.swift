//
//  RemoteTxAudio.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 2/9/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

import Foundation

// RemoteTxAudio
//      creates a RemoteTxAudio instance to be used by a Client to support the
//      processing of a UDP stream of Tx Audio from the client to the Radio. The RemoteTxAudio
//      is added / removed by TCP messages.
/// Observable remote transmit-audio stream metadata reported by the radio.
///
/// Status and property updates are handled on the main actor. Static command
/// helpers construct protocol text without sending it.
@MainActor
@Observable
public final class RemoteTxAudio: Identifiable {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Creates a RemoteTxAudio with the supplied identifier and default state.
  public init(_ id: UInt32) { self.id = id }

  // ----------------------------------------------------------------------------
  // MARK: - Public Static status method
  
  /// Applies stream status to the API model.
  ///
  /// The status handler creates the model's single remote transmit stream when absent and parses properties after the first two fields. An existing stream is reused.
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
      if apiModel.remoteTxAudio == nil { apiModel.remoteTxAudio = RemoteTxAudio(id) }
      // parse the properties
      apiModel.remoteTxAudio?.parse( Array(properties.dropFirst(2)) )
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public parse method
  
  ///  Parse  key/value pairs
  /// - Parameter properties: a KeyValuesArray
  /// Applies recognized stream properties, logging and skipping unknown keys.
  /// The first parse with a nonzero client handle logs initialization.
  ///
  /// - Parameter properties: Stream property key/value pairs.
  public func parse(_ properties: KeyValuesArray) {
    // process each key/value pair
    for property in properties {
      // check for unknown Keys
      guard let token = Property(rawValue: property.key) else {
        // log it and ignore the Key
        apiLog(.propertyWarning, "RemoteTxAudio: Id <\(self.id.hex)> unknown property <\(property.key) = \(property.value)>", property.key)
        continue
      }
      self.apply(property: token, value: property.value)
    }
    // is it initialized?
    if _initialized == false && clientHandle != 0 {
      // NO, it is now
      _initialized = true
      apiLog(.debug, "RemoteTxAudio: ADDED Id <\(self.id.hex)> handle <\(self.clientHandle.hex)>") 
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Methods
  
  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
  private func apply(property: RemoteTxAudio.Property, value: String) {
    switch property {
      
    case .clientHandle: clientHandle = value.handle ?? 0
    case .compression:  compression = value.lowercased()
    case .ip:           ip = value
    }
  }

  /// Starts the stream; the current implementation performs no action.
  public func start() {
   
  }
  
  /// Returns the stream ID; the current implementation does not stop a transport.
  public func stop() -> UInt32 {
    return id
  }

  /// Encodes an Opus transmit payload as VITA and sends it through UDP.
  ///
  /// The method uses `samples` as the payload byte count, and increments the
  /// packet sequence modulo 16 after each call. It assumes Opus input and does
  /// not return an encoding or send result.
  ///
  /// - Parameters:
  ///   - udp: UDP sender used for the encoded packet.
  ///   - buffer: Encoded audio bytes.
  ///   - samples: Payload size passed to the VITA encoder.
  public func sendAudio(_ udp: Udp, buffer: [UInt8], samples: Int) {
    
    // FIXME: This assumes Opus encoded audio
    
    // get an OpusTx Vita
    if _vita == nil { _vita = Vita(type: .opusTx, streamId: id) }
    
    // create new array for payload (interleaved L/R samples)
    _vita!.payloadData = buffer
    
    // set the length of the packet
    _vita!.payloadSize = samples                                              // 8-Bit encoded samples
    _vita!.packetSize = _vita!.payloadSize + MemoryLayout<Vita.VitaHeader>.size    // payload size + header size
    
    // set the sequence number
    _vita!.sequence = _txSequenceNumber
    
    // encode the Vita class as data and send to radio
    
    // FIXME: need sequence number ????
    
    if let vitaData = Vita.encodeAsData(_vita!, sequenceNumber: 0x00) {
      udp.send(vitaData)
    }
    // increment the sequence number (mod 16)
    _txSequenceNumber = (_txSequenceNumber + 1) % 16    
  }
  
  // ------------------------------------------------------------------------------
  // MARK: - Public Properties
  
  public let id : UInt32
  
  public var clientHandle: UInt32 = 0
  public var compression = ""
  public var ip = ""
  
  /// Status property names and their wire-protocol keys.
  public enum Property: String {
    case clientHandle = "client_handle"
    case compression
    case ip
  }
  
  // ------------------------------------------------------------------------------
  // MARK: - Private Properties
  
  private var _initialized = false
  private var _txSequenceNumber = 0
  private var _vita: Vita?
  
  // ----------------------------------------------------------------------------
  // MARK: - Public Static command methods
  
  /// Builds a `stream create type=remote_audio_tx compression=` protocol command; it does not send it.
  public static func create(compression: String) -> String {
    "stream create type=remote_audio_tx compression=\(compression)"
  }
  /// Builds a `stream remove` protocol command; it does not send it.
  public static func remove(_ id: UInt32) -> String {
    "stream remove \(id.hex)"
  }
}
