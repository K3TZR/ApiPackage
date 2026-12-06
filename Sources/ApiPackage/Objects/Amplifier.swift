//
//  Amplifier.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 8/7/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

import Foundation

/// Observable state for an amplifier reported by a radio.
///
/// The model is main-actor isolated and identified by the numeric amplifier
/// ID supplied in status messages. ``status(_:_:_:)`` creates, updates, or
/// removes instances in an ``ApiModel``; ``parse(_:)`` applies their
/// property updates.
///
/// The public fields are mutable local state. Assigning one directly does not
/// send a command to the radio. In particular, changing ``ant`` directly
/// does not rebuild ``antennaDict``; parsing an `ant` status does.
@MainActor
@Observable
public final class Amplifier: Identifiable {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization

  /// Creates an amplifier with an ID and default property values.
  ///
  /// - Parameter id: Numeric amplifier identifier.
  public init(_ id: UInt32) {
    self.id = id
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public Static status method

  /// Applies an amplifier status to the model's amplifier collection.
  ///
  /// The first property key must contain a decimal `UInt32` amplifier ID.
  /// When `inUse` is true, the matching amplifier is created if needed and
  /// the remaining properties are parsed. When false, the matching amplifier
  /// is removed; a missing entry is logged. An unparseable ID is ignored.
  ///
  /// - Parameters:
  ///   - apiModel: Model whose amplifier collection is updated.
  ///   - properties: Nonempty status pairs, beginning with the amplifier ID.
  ///   - inUse: Whether to create or update the amplifier rather than remove it.
  ///
  /// - Important: The implementation indexes the first element without a
  ///   bounds check; callers must supply at least one property.
  public static func status(_ apiModel: ApiModel, _ properties: KeyValuesArray, _ inUse: Bool) {

    // get the id
    if let id = properties[0].key.objectId {
      let index = apiModel.amplifiers.firstIndex(where: { $0.id == id })

      // is it in use?
      if inUse {
        let amplifier: Amplifier
        if let index {
          // exists, retrieve
          amplifier = apiModel.amplifiers[index]
        } else {
          // new, add
          amplifier = Amplifier(id)
          apiModel.amplifiers.append(amplifier)
        }
        // parse
        amplifier.parse(Array(properties.dropFirst(1)) )

      } else {
        // remove
        if let index {
          apiModel.amplifiers.remove(at: index)
          apiLog(.debug, "Amplifier: REMOVED Id <\(id)>")
        } else {
          apiLog(.debug, "Amplifier: attempt to remove a non-existing entry")
        }
      }
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public parse method

  /// Applies recognized amplifier property updates.
  ///
  /// Unknown keys produce property warnings and are skipped. An `ant` update
  /// also rebuilds ``antennaDict``. Invalid handle or port values become
  /// zero. The first call marks the instance initialized and logs its
  /// addition, even if no recognized properties were supplied.
  ///
  /// - Parameter properties: Amplifier property key/value pairs.
  public func parse(_ properties: KeyValuesArray) {
    // process each key/value pair, <key=value>
    for property in properties {
      guard let token = Amplifier.Property(rawValue: property.key) else {
        apiLog(
          .propertyWarning,
          "Amplifier: Id <\(self.id.hex)> unknown property <\(property.key) = \(property.value)>",
               property.key)
        continue
      }
      apply(property: token, value: property.value)
    }
    // is it initialized?
    if _initialized == false {
      // NO, it is now
      _initialized = true
      apiLog(.debug, "Amplifier: ADDED Id <\(self.id.hex)> model <\(self.model)>")
    }
  }

  /// Converts and stores a recognized status property.
  ///
  /// - Parameters:
  ///   - property: Recognized amplifier property key.
  ///   - value: Text supplied for that property.
  private func apply(property: Amplifier.Property, value: String) {
    switch property {

    case .ant:          ant = value; antennaDict = antennaSettings(value)
    case .handle:       handle = value.handle ?? 0
    case .ip:           ip = value
    case .model:        model = value
    case .port:         port = value.iValue
    case .serialNumber: serialNumber = value
    case .state:        state = value
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private Helper methods

  /// Parses comma-separated `key:value` antenna mappings.
  ///
  /// Entries without exactly two nonempty colon-separated components are
  /// skipped. Later entries with the same key replace earlier ones.
  ///
  /// - Parameter settings: Raw antenna mapping text.
  /// - Returns: Parsed mappings keyed by the first component.
  private func antennaSettings(_ settings: String) -> [String: String] {
    var antDict = [String: String]()

    // pairs are comma delimited
    let pairs = settings.split(separator: ",")
    // each setting is <ant:ant>
    for setting in pairs {
      if !setting.contains(":") { continue }
      let parts = setting.split(separator: ":")
      if parts.count != 2 {continue }
      antDict[String(parts[0])] = String(parts[1])
    }
    return antDict
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public Properties

  /// Numeric amplifier identifier.
  public let id: UInt32

  /// Raw comma-separated antenna mapping text most recently parsed.
  public var ant: String = ""
  /// Parsed antenna mappings, rebuilt when an `ant` status is parsed.
  public var antennaDict = [String: String]()
  /// Amplifier handle parsed from hexadecimal status text.
  public var handle: UInt32 = 0
  /// Reported amplifier IP address.
  public var ip: String = ""
  /// Reported amplifier model.
  public var model: String = ""
  /// Reported amplifier port.
  public var port: Int = 0
  /// Reported amplifier serial number.
  public var serialNumber: String = ""
  /// Reported amplifier state text.
  public var state: String = ""

  /// Recognized amplifier status keys and their wire-protocol names.
  public enum Property: String {
    /// Antenna mapping text.
    case ant
    /// Amplifier handle.
    case handle
    /// IP address.
    case ip
    /// Model name.
    case model
    /// Network port.
    case port
    /// Serial number, encoded as `serial_num`.
    case serialNumber  = "serial_num"
    /// State text.
    case state
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private Properties

  /// Tracks whether the first parse call has logged this amplifier's addition.
  private var _initialized = false

  // ----------------------------------------------------------------------------
  // MARK: - Public Static command methods

  // TODO:
}
