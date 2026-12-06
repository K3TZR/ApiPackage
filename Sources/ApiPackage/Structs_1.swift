//
//  Structs.swift
//  SharedFeatures/Shared
//
//  Created by Douglas Adams on 10/23/21.
//

import AVFoundation
import Foundation
import SwiftUI

/// A frequency expressed as an integer number of hertz.
public typealias Hz = Int // swiftlint:disable:this type_name
/// A frequency expressed as a floating-point number of megahertz.
public typealias MHz = Double

// ----------------------------------------------------------------------------
// MARK: - Constants

/// Radio software version used as the package's supported-version reference.
public let kVersionSupported = Version("3.2.34")
/// Protocol text representing a connected state.
public let kConnected = "connected"
/// Protocol text representing a disconnected state.
public let kDisconnected = "disconnected"
/// Protocol text representing a successful reply.
public let kNoError = "0"
/// Protocol text indicating that a resource is not in use.
public let kNotInUse = "in_use=0"
/// Protocol text indicating that an object was removed.
public let kRemoved = "removed"

/// Shared app-group suite identifier used by Flex applications.
public let FlexSuite = "group.net.k3tzr.flexapps" // swiftlint:disable:this identifier_name

// ----------------------------------------------------------------------------
// MARK: - Structs & Enums

/// Flags selecting groups of radio controls.
///
/// Combine individual flags with option-set operations; ``all`` contains all
/// six flags defined here. Raw values are bit masks.
public struct ControlsOptions: OptionSet, Sendable {

  public init(rawValue: Int) {
    self.rawValue = rawValue
  }

  public let rawValue: Int

  public static let rx  = ControlsOptions(rawValue: 1 << 0) // swiftlint:disable:this identifier_name
  public static let tx  = ControlsOptions(rawValue: 1 << 1) // swiftlint:disable:this identifier_name
  public static let ph1 = ControlsOptions(rawValue: 1 << 2)
  public static let ph2 = ControlsOptions(rawValue: 1 << 3)
  public static let cw  = ControlsOptions(rawValue: 1 << 4) // swiftlint:disable:this identifier_name
  public static let eq  = ControlsOptions(rawValue: 1 << 5) // swiftlint:disable:this identifier_name

  public static let all: ControlsOptions = [.rx, .tx, .ph1, ph2, .cw, .eq]
}

/// Presentation style for a spectrum display.
///
/// Raw values are the display strings "Line", "Filled", and "Gradient".
public enum SpectrumType: String, Equatable, CaseIterable {
  case line = "Line"
  case filled = "Filled"
  case gradient = "Gradient"
}

/// Broad connection progress: disconnected, in process, or connected.
public enum ConnectionStatus {
  case disconnected
  case inProcess
  case connected
}

/// A radio antenna's standard name and its user-defined display name.
///
/// Both names are mutable and participate in synthesized hashing and coding.
public struct Antenna: Hashable, Codable {
  /// Standard antenna name reported by the radio.
  public var stdName: String
  /// User-defined antenna name.
  public var customName: String

  /// Creates an antenna with its standard and custom names.
  public init(stdName: String, customName: String) {
    self.stdName = stdName
    self.customName = customName
  }
}

/// A saved radio name and IP address with a locally generated identifier.
///
/// Initialization creates a new UUID. The `location` argument is currently
/// accepted for compatibility but is not stored. Synthesized equality, hashing,
/// and coding include the stored identifier, name, and address.
public struct KnownRadio: Identifiable, Hashable, Codable {
  /// Persistent identity of this saved record.
  public var id: UUID
  /// Saved display name.
  public var name: String
  /// Saved IP address as text.
  public var ipAddress: String

  /// Creates a radio record with a new identifier.
  ///
  /// - Parameters:
  ///   - name: Display name to save.
  ///   - location: Currently unused; no location is retained.
  ///   - ipAddress: IP address to save.
  public init(_ name: String, _ location: String, _ ipAddress: String) {
    self.id = UUID()
    self.name = name
    self.ipAddress = ipAddress
  }
}

/// Three color stops used to render a spectrum gradient.
///
/// The default stops are translucent green, yellow, and red at locations 0.4,
/// 0.6, and 0.9. The public `stops` array can also be changed directly.
public struct SpectrumGradient {
  /// Gradient stops, initialized to the default three-color spectrum.
  public var stops: [Gradient.Stop] =
  [
    .init(color: .green.opacity(0.2), location: 0.4),
    .init(color: .yellow.opacity(0.3), location: 0.6),
    .init(color: .red.opacity(0.4), location: 0.9)
  ]

  public init() {}

  /// Replaces the three existing stops when exactly three stops are supplied.
  ///
  /// Other input counts leave the gradient unchanged. The existing `stops`
  /// array must contain at least three elements because this method updates
  /// its first three entries by index.
  ///
  /// - Parameter stops: The three replacement stops, in their desired order.
  public mutating func setStops( stops: [Gradient.Stop] ) {
    guard stops.count == 3 else { return }
    self.stops[0] = stops[0]
    self.stops[1] = stops[1]
    self.stops[2] = stops[2]
  }
}

/// API connection and radio-operation failures.
///
/// Each case's raw value is a descriptive message; the enum does not include
/// an underlying error or additional context.
public enum ApiError: String, Error {
  case instantiation = "Failed to create Radio object"
  case connection = "Failed to connect to Radio"
  case replyError = "Reply with error"
  case tcpConnect = "Tcp Failed to connect"
  case udpBind = "Udp Failed to bind"
  case wanConnect = "WanConnect Failed"
  case wanValidation = "WanValidation Failed"
  case statusTimeout = "Timeout waiting for receipt of the first Status message from the Radio"
}

/// Radio client connection mode, with a display-oriented raw value.
public enum ConnectionType: String, Equatable {
  case gui = "Radio"
  case nonGui = "Station"
}

/// A numeric major, minor, and patch version with a separate build number.
///
/// String parsing accepts three or four dot-separated components. Comparison
/// operators compare major, minor, and patch only; the build number does not
/// affect equality or ordering.
public struct Version: Sendable {
  var major: Int = 1
  var minor: Int = 0
  var patch: Int = 0
  var build: Int = 1

  /// Parses three or four dot-separated integer components.
  ///
  /// Three components imply build 1. For a nonnumeric component, major
  /// defaults to 1, minor and patch to 0, and build to 1. Any other component
  /// count defaults the entire value to 1.0.0, build 1.
  ///
  /// - Parameter versionString: A value such as `3.2.34` or `3.2.34.5`.
  public init(_ versionString: String = "1.0.0") {
    let components = versionString.components(separatedBy: ".")
    switch components.count {
    case 3:
      major = Int(components[0]) ?? 1
      minor = Int(components[1]) ?? 0
      patch = Int(components[2]) ?? 0
      build = 1
    case 4:
      major = Int(components[0]) ?? 1
      minor = Int(components[1]) ?? 0
      patch = Int(components[2]) ?? 0
      build = Int(components[3]) ?? 1
    default:
      major = 1
      minor = 0
      patch = 0
      build = 1
    }
  }

  /// Reads the main bundle's short version and build number.
  ///
  /// The combined values are parsed by ``init(_:)``. This initializer is
  /// intended for an app or framework with a main bundle information
  /// dictionary; it force-unwraps that dictionary.
  public init() {
    // only useful for Apps & Frameworks (which have a Bundle), not Packages
    let versions = Bundle.main.infoDictionary!["CFBundleShortVersionString"] as? String ?? "?"
    let build   = Bundle.main.infoDictionary![kCFBundleVersionKey as String] as? String ?? "?"
    self.init(versions + ".\(build)")
  }

  /// Version and build formatted as `major.minor.patch (build)`.
  public var longString: String { "\(major).\(minor).\(patch) (\(build))" }
  /// Version formatted as `major.minor.patch`, without the build.
  public var string: String { "\(major).\(minor).\(patch)" }

  public static func == (lhs: Version, rhs: Version) -> Bool {
    lhs.major == rhs.major && lhs.minor == rhs.minor && lhs.patch == rhs.patch
  }

  public static func < (lhs: Version, rhs: Version) -> Bool {
    switch (lhs, rhs) {

    case (let lhs, let rhs) where lhs == rhs: return false
    case (let lhs, let rhs) where lhs.major < rhs.major: return true
    case (let lhs, let rhs) where lhs.major == rhs.major && lhs.minor < rhs.minor: return true
    case (let lhs, let rhs) where lhs.major == rhs.major && lhs.minor == rhs.minor && lhs.patch < rhs.patch: return true
    default: return false
    }
  }
  public static func >= (lhs: Version, rhs: Version) -> Bool {
    switch (lhs, rhs) {

    case (let lhs, let rhs) where lhs == rhs: return true
    case (let lhs, let rhs) where lhs.major > rhs.major: return true
    case (let lhs, let rhs) where lhs.major == rhs.major && lhs.minor > rhs.minor: return true
    case (let lhs, let rhs) where lhs.major == rhs.major && lhs.minor == rhs.minor && lhs.patch > rhs.patch: return true
    default: return false
    }
  }
}

// public enum TcpMessageDirection {
//  case received
//  case sent
// }

/// A timestamped TCP message for display or inspection.
///
/// Each initialized message gets a new UUID. Equality compares identifiers
/// only, not message text or the other fields.
public struct TcpMessage: Identifiable, Equatable, Sendable {
  /// Identity used to distinguish and compare messages.
  public var id: UUID
  /// Message text.
  public var text: String
  /// Whether the message is incoming.
  public var isInput: Bool
  /// Time associated with the message.
  public var timeStamp: Date
  /// Caller-supplied interval associated with the message.
  public var interval: Double
  /// Color used to display the message.
  public var color: Color

  public static func == (lhs: TcpMessage, rhs: TcpMessage) -> Bool {
    lhs.id == rhs.id
  }

  /// Creates a message with a new identifier.
  ///
  /// - Parameters:
  ///   - text: Message text.
  ///   - isInput: Whether the message is incoming; defaults to true.
  ///   - timeStamp: Message time; defaults to the current date.
  ///   - interval: Caller-supplied interval.
  ///   - color: Display color; defaults to the primary color.
  public init
  (
    text: String,
    isInput: Bool = true,
    timeStamp: Date = Date(),
    interval: Double,
    color: Color = .primary
  ) {
    self.id = UUID()
    self.text = text
    self.isInput = isInput
    self.timeStamp = timeStamp
    self.interval = interval
    self.color = color
  }
}

/// The category of a WAN connection, public-IP, or settings status.
public enum WanStatusType {
  case connect
  case publicIp
  case settings
}

/// A WAN status category and the optional details associated with it.
///
/// Equality is synthesized from all stored fields. A field may be absent when
/// it does not apply to the status or was not provided.
public struct WanStatus: Equatable {
  /// Kind of WAN status.
  public var type: WanStatusType
  /// Optional name associated with the status.
  public var name: String?
  /// Optional callsign.
  public var callsign: String?
  /// Optional radio serial number.
  public var serial: String?
  /// Optional WAN connection handle.
  public var wanHandle: String?
  /// Optional public IP address.
  public var publicIp: String?

  /// Creates a WAN status from its category and optional fields.
  public init(
    _ type: WanStatusType,
    _ name: String?,
    _ callsign: String?,
    _ serial: String?,
    _ wanHandle: String?,
    _ publicIp: String?
  ) {
    self.type = type
    self.name = name
    self.callsign = callsign
    self.serial = serial
    self.wanHandle = wanHandle
    self.publicIp = publicIp
  }
}

/// How a radio discovery packet was obtained.
///
/// Raw values are the user-facing strings `Direct`, `Local`, and `Smartlink`.
public enum PacketSource: String, Equatable, Codable, Sendable {
  case direct = "Direct"
  case local = "Local"
  case smartlink = "Smartlink"
}

/// Failures obtaining a SmartLink ID token or connecting the WAN listener.
public enum WanListenerError: Error {
  case kFailedToObtainIdToken
  case kFailedToConnect
}

/// A display label and optional number for a band, identified by a UUID.
public struct Band: Identifiable {

  /// Creates a band with a label and an optional number.
  ///
  /// - Parameters:
  ///   - label: Display label.
  ///   - number: Band number as text; defaults to an empty string.
  public init(_ label: String, _ number: String = "") {
    self.label = label
    self.number = number
  }
  /// Generated band identifier.
  public var id = UUID()
  /// Band display label.
  public var label: String
  /// Band number as text.
  public var number: String
}
