//
//  Wan.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 8/17/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

import Foundation

/// Observable WAN authentication, connectivity, and port status.
///
/// Port fields start at -1. Parsing updates the reported values on the main
/// actor and does not initiate a WAN connection.
@MainActor
@Observable
public final class Wan {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization

  public init() {}

  // ----------------------------------------------------------------------------
  // MARK: - Public parse method

  /// Parse status message
  /// - Parameter properties:       a KeyValuesArray
  /// Applies WAN status properties, skipping and logging unknown keys.
  ///
  /// Boolean flags and integer ports use the package's string conversions; an
  /// invalid integer becomes zero. The first parse call logs initialization.
  public func parse(_ properties: KeyValuesArray) {
    // process each key/value pair, <key=value>
    for property in properties {
      // Check for Unknown Keys
      guard let token = Wan.Property(rawValue: property.key)  else {
        // log it and ignore the Key
        apiLog(.propertyWarning, "Wan: unknown property <\(property.key) = \(property.value)>", property.key)
        continue
      }
      // Known tokens, in alphabetical order
      self.apply(property: token, value: property.value)
    }
    // is it initialized?
    if _initialized == false {
      // NO, it is now
      _initialized = true
      apiLog(
        .debug,
        "Wan: initialized RadioAuthenticated <\(self.radioAuthenticated)> ServerConnected <\(self.serverConnected)>"
      )
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private Methods

  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
  private func apply(property: Wan.Property, value: String) {
    switch property {

    case .serverConnected:      serverConnected = value.bValue
    case .radioAuthenticated:   radioAuthenticated = value.bValue
    case .publicTlsPort:        publicTlsPort = value.iValue
    case .publicUdpPort:        publicUdpPort = value.iValue
    case .publicUpnpTlsPort:    publicUpnpTlsPort = value.iValue
    case .publicUpnpUdpPort:    publicUpnpUdpPort = value.iValue
    case .upnpSupported:        upnpSupported = value.bValue
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Properties

  /// Whether the radio reports successful WAN authentication.
  public internal(set) var radioAuthenticated: Bool = false
  /// Whether the radio reports a WAN server connection.
  public internal(set) var serverConnected: Bool = false
  /// Reported public TLS port; initially -1.
  public internal(set) var publicTlsPort: Int = -1
  /// Reported public UDP port; initially -1.
  public internal(set) var publicUdpPort: Int = -1
  /// Reported UPnP TLS port; initially -1.
  public internal(set) var publicUpnpTlsPort: Int = -1
  /// Reported UPnP UDP port; initially -1.
  public internal(set) var publicUpnpUdpPort: Int = -1
  /// Whether the radio reports UPnP support.
  public internal(set) var upnpSupported: Bool = false

  public enum Property: String {
    case publicTlsPort      = "public_tls_port"
    case publicUdpPort      = "public_udp_port"
    case publicUpnpTlsPort  = "public_upnp_tls_port"
    case publicUpnpUdpPort  = "public_upnp_udp_port"
    case radioAuthenticated = "radio_authenticated"
    case serverConnected    = "server_connected"
    case upnpSupported      = "upnp_supported"
  }

  private var _initialized = false

}
