//
//  GuiClient.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 11/17/24.
//  Copyright © 2015 Douglas Adams. All rights reserved.
//

import Foundation

/// A GUI client's handle, station, program, and connection metadata.
///
/// The handle supplies `id`. Synthesized equality and hashing include all
/// stored fields, so clients sharing a handle can compare unequal.
public struct GuiClient: Equatable, Hashable, Identifiable, Sendable {
//  public static func == (lhs: GuiClient, rhs: GuiClient) -> Bool {
// return lhs.handle == rhs.handle && lhs.station == rhs.station && lhs.program == rhs.program && lhs.ip == rhs.ip
// && lhs.host == rhs.host
//  }
//  
//  public func hash(into hasher: inout Hasher) {
//    hasher.combine(handle)
//  }

  // ----------------------------------------------------------------------------
  // MARK: - Initialization

  /// Creates a client record with optional network and identity details.
  ///
  /// - Parameters:
  ///   - handle: Radio client handle used as the record ID.
  ///   - station: Station name.
  ///   - program: Client program name.
  ///   - ip: Client IP address, if known.
  ///   - host: Client host name, if known.
  ///   - clientId: Optional GUI client UUID.
  ///   - pttEnabled: Whether local push-to-talk is enabled.
  ///   - available: Availability flag.
  public init(handle: String,
              station: String,
              program: String,
              ip ipAddress: String = "",
              host: String = "",
              clientId: UUID? = nil,
              pttEnabled: Bool = false,
              available: Bool = true) {
    self.handle = handle
    self.station = station
    self.program = program
    self.ip = ipAddress
    self.host = host

    self.clientId = clientId
    self.pttEnabled = pttEnabled
    self.available = available
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public properties

  /// Radio client handle.
  public var handle: String
  /// Station name.
  public var station: String
  /// Client program name.
  public var program: String
  /// Client IP address, when known.
  public var ip: String
  /// Client host name, when known.
  public var host: String

  /// Optional client UUID.
  public var clientId: UUID?
  /// Whether local push-to-talk is enabled.
  public var pttEnabled: Bool
  /// Client availability flag.
  public var available: Bool

  /// Identity derived from the current handle.
  public var id: String { handle }
}
