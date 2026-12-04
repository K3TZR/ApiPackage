//
//  Packet.swift
//  SharedFeature/Packet
//
//  Created by Douglas Adams on 10/28/21
//  Copyright © 2021 Douglas Adams. All rights reserved.
//

import Foundation

// ----------------------------------------------------------------------------
// MARK: - Packet Struct

/// Parsed discovery information and connection metadata for a radio.
///
/// Initialize a packet from a discovery source and key/value properties.
/// Recognized fields populate the stored properties; missing fields keep their
/// defaults. Unknown keys are logged as property warnings and ignored.
/// Repeated recognized keys are processed in order, so later values replace
/// earlier ones. The SmartLink `last_seen` field is explicitly ignored.
///
/// The identifier combines serial number and public IP and therefore changes
/// if either field changes. Equality is synthesized from stored properties,
/// while ordering compares the concatenation of nickname and model. Ordering
/// and equality can therefore distinguish packets differently.
public struct Packet: Identifiable, Comparable, Equatable, Sendable {
  /// Orders packets lexicographically by nickname followed directly by model.
  ///
  /// The comparison does not use serial number, source, or connection fields.
  public static func < (lhs: Packet, rhs: Packet) -> Bool {
      lhs.nickname + lhs.model < rhs.nickname + rhs.model
    }
  
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Parses discovery properties from the given source.
  ///
  /// Nonoptional numeric values use zero when integer parsing fails; optional
  /// port values are nil for `-1` or an invalid integer. Boolean fields are
  /// true only when their value parses as integer 1. GUI-client lists remove
  /// DEL characters, split on commas, and trim surrounding whitespace.
  ///
  /// - Parameters:
  ///   - source: Origin of the discovery information.
  ///   - properties: Key/value pairs in the order they were received.
  public init(_ source: PacketSource, _ properties: KeyValuesArray) {
    self.source = source
    
    // process each key/value pair, <key=value>
    for property in properties {
      // check for unknown Keys
      guard let token = Packet.Property(rawValue: property.key) else {
        // log it and ignore the Key
        apiLog(.propertyWarning, "Packet: Unknown property - \(property.key) = \(property.value)", property.key)
        continue
      }
      self.apply(property: token, value: property.value)
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Methods
  
  /// Converts one recognized protocol property and updates its stored field.
  ///
  /// Local and SmartLink aliases for host, IP, and nickname map to the same
  /// fields. Values not supplied by discovery retain their defaults.
  private mutating func apply(property: Packet.Property, value: String) {
    switch property {
      
      // these fields in the received packet are copied to the Packet struct
    case .availableClients:           availableClients = value.iValue
    case .availablePanadapters:       availablePanadapters = value.iValue
    case .availableSlices:            availableSlices = value.iValue
    case .callsign:                   callsign = value
    case .discoveryProtocolVersion:   discoveryProtocolVersion = value
    case .externalPortLink:           externalPortLink = value.bValue
    case .fpcMac:                     fpcMac = value
    case .guiClientHandles:           guiClientHandles = value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(delimiter: ",")
    case .guiClientHosts:             guiClientHosts = value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(delimiter: ",")
    case .guiClientIps:               guiClientIps = value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(delimiter: ",")
    case .guiClientPrograms:          guiClientPrograms = value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(delimiter: ",")
    case .guiClientStations:          guiClientStations = value.replacingOccurrences(of: "\u{7F}", with: "").valuesArray(delimiter: ",")
    case .inUseHost, .inUseHostWan:   inUseHost = value
    case .inUseIp, .inUseIpWan:       inUseIp = value
    case .isSystemModel:              isSystemModel = value.bValue
    case .licensedClients:            licensedClients = value.iValue
    case .licenseIsUnknown:           licenseIsUnknown = value.bValue
    case .maxLicensedVersion:         maxLicensedVersion = value
    case .maxPanadapters:             maxPanadapters = value.iValue
    case .maxSlices:                  maxSlices = value.iValue
    case .minSoftwareVersion:         minSoftwareVersion = value
    case .model:                      model = value
    case .nickname, .radioName:       nickname = value
    case .port:                       port = value.iValue
    case .publicIp, .publicIpWan:     publicIp = value
    case .publicTlsPort:              publicTlsPort = value.iValueOpt
    case .publicUdpPort:              publicUdpPort = value.iValueOpt
    case .publicUpnpTlsPort:          publicUpnpTlsPort = value.iValueOpt
    case .publicUpnpUdpPort:          publicUpnpUdpPort = value.iValueOpt
    case .radioLicenseId:             radioLicenseId = value
    case .requiresAdditionalLicense:  requiresAdditionalLicense = value.bValue
    case .serial:                     serial = value
    case .status:                     status = value
    case .turfRegion:                 turfRegion = value
    case .upnpSupported:              upnpSupported = value.bValue
    case .version:                    version = value
    case .wanConnected:               wanConnected = value.bValue
      
    case .lastSeen:                   break // ignore this, will only be present in Smartlink properties
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Properties
  
  /// Identifier formed by joining serial and public IP with a vertical bar.
  public var id: String { serial + "|" + publicIp }
  /// Origin of the discovery information.
  public let source: PacketSource

  /// Whether manual port forwarding has been selected for the connection.
  public var isPortForwardOn = false
  /// Local IP address to use when binding a hole-punch TCP connection.
  public var localInterfaceIP = ""
  /// Negotiated port used for a hole-punch connection.
  public var negotiatedHolePunchPort = 0
  /// Whether connection setup should use the negotiated hole-punch port.
  public var requiresHolePunch = false
  /// Station names associated with this packet; not populated by the property parser.
  public var stations = [String]()

  // PACKET TYPE                                       LAN   WAN
  /// Number of available client slots reported by discovery.
  public var availableClients = 0                   //  X
  /// Number of available panadapters reported by discovery.
  public var availablePanadapters = 0               //  X
  /// Number of available slices reported by discovery.
  public var availableSlices = 0                    //  X
  /// Callsign reported by the radio or SmartLink.
  public var callsign = ""                          //  X     X
  /// Discovery protocol version reported by the radio.
  public var discoveryProtocolVersion = ""          //  X
  /// Whether the reported external-port link flag is enabled.
  public var externalPortLink = false
  /// Reported FPC MAC address.
  public var fpcMac = ""                            //  X
  /// Reported GUI-client handles, in discovery-list order.
  public var guiClientHandles = [String]()
  /// Reported GUI-client hosts, in discovery-list order.
  public var guiClientHosts = [String]()
  /// Reported GUI-client IP addresses, in discovery-list order.
  public var guiClientIps = [String]()
  /// Reported GUI-client program names, in discovery-list order.
  public var guiClientPrograms = [String]()
  /// Reported GUI-client station names, in discovery-list order.
  public var guiClientStations = [String]()
  /// Reported host currently using the radio, from the local or WAN key.
  public var inUseHost = ""                         //  X     X
  /// Reported IP currently using the radio, from the local or WAN key.
  public var inUseIp = ""
  ///
  public var isSystemModel = false                  //  X     X
  /// Number of licensed clients reported by discovery.
  public var licensedClients = 0
  ///
  public var licenseIsUnknown = false               //  X
  /// Maximum licensed software version as reported text.
  public var maxLicensedVersion = ""                //  X     X
  /// Maximum panadapter count reported by discovery.
  public var maxPanadapters = 0                     //  X
  /// Maximum slice count reported by discovery.
  public var maxSlices = 0                          //  X
  /// Minimum software version reported by discovery.
  public var minSoftwareVersion = ""                //
  /// Radio model name.
  public var model = ""                             //  X     X
  /// Radio nickname; the SmartLink radio-name key maps to this field.
  public var nickname = ""                          //  X     X   in WAN as "radio_name"
  /// Radio TCP port reported by local discovery.
  public var port = 0                               //  X
  /// Radio IP address; populated from the local IP or SmartLink public-IP key.
  public var publicIp = ""                          //  X     X   in LAN as "ip"
  /// Public TLS port, or nil if absent, invalid, or reported as -1.
  public var publicTlsPort: Int?                    //        X
  /// Public UDP port, or nil if absent, invalid, or reported as -1.
  public var publicUdpPort: Int?                    //        X
  /// UPnP TLS port, or nil if absent, invalid, or reported as -1.
  public var publicUpnpTlsPort: Int?                //        X
  /// UPnP UDP port, or nil if absent, invalid, or reported as -1.
  public var publicUpnpUdpPort: Int?                //        X
  /// Reported radio license identifier.
  public var radioLicenseId = ""                    //  X     X
  /// Whether discovery reports that an additional license is required.
  public var requiresAdditionalLicense = false      //  X     X
  /// Radio serial number.
  public var serial = ""                            //  X     X
  /// Radio status text reported by discovery.
  public var status = ""                            //  X     X
  /// Radio region text reported by discovery.
  public var turfRegion = ""                      //  X     X
  /// Whether SmartLink reports UPnP support.
  public var upnpSupported = false                  //        X
  /// Radio software version as reported text.
  public var version = ""                           //  X     X
  /// Whether discovery reports that the radio is connected to WAN.
  public var wanConnected = false                   //  X

  private var handles = [String]()
  private var hosts = [String]()
  private var ips = [String]()
  private var programs = [String]()
  
  /// Discovery keys recognized by the parser, including local and WAN aliases.
  private enum Property: String {
    case availableClients           = "available_clients"
    case availablePanadapters       = "available_panadapters"
    case availableSlices            = "available_slices"
    case callsign
    case discoveryProtocolVersion   = "discovery_protocol_version"
    case externalPortLink           = "external_port_link"
    case fpcMac                     = "fpc_mac"
    case guiClientHandles           = "gui_client_handles"
    case guiClientHosts             = "gui_client_hosts"
    case guiClientIps               = "gui_client_ips"
    case guiClientPrograms          = "gui_client_programs"
    case guiClientStations          = "gui_client_stations"
    case inUseHost                  = "inuse_host"
    case inUseHostWan               = "inusehost"
    case inUseIp                    = "inuse_ip"
    case inUseIpWan                 = "inuseip"
    case isSystemModel              = "is_system_model"
    case lastSeen                   = "last_seen"
    case licensedClients            = "licensed_clients"
    case licenseIsUnknown           = "license_is_unknown"
    case maxLicensedVersion         = "max_licensed_version"
    case maxPanadapters             = "max_panadapters"
    case maxSlices                  = "max_slices"
    case minSoftwareVersion         = "min_software_version"
    case model
    case nickname                   = "nickname"
    case port
    case publicIp                   = "ip"
    case publicIpWan                = "public_ip"
    case publicTlsPort              = "public_tls_port"
    case publicUdpPort              = "public_udp_port"
    case publicUpnpTlsPort          = "public_upnp_tls_port"
    case publicUpnpUdpPort          = "public_upnp_udp_port"
    case radioLicenseId             = "radio_license_id"
    case radioName                  = "radio_name"
    case requiresAdditionalLicense  = "requires_additional_license"
    case serial                     = "serial"
    case status
    case turfRegion                 = "turf_region"
    case upnpSupported              = "upnp_supported"
    case version                    = "version"
    case wanConnected               = "wan_connected"
  }
}
