//
//  Atu.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 8/15/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

import Foundation

/// Observable automatic antenna tuner state reported by the radio.
///
/// The main-actor model parses tuner flags and status messages. Static command
/// helpers return protocol strings; they do not transmit commands.
@MainActor
@Observable
public final class Atu {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  public init() {}
  
  // ----------------------------------------------------------------------------
  // MARK: - Public parse method
  
  /// Parse status message
  /// - Parameter properties:       a KeyValuesArray
  /// Applies tuner status key/value pairs, skipping unknown keys with a warning.
  /// Boolean fields are true for protocol integer 1; unknown status values
  /// become `Status.none`. The first parse call logs initialization.
  public func parse(_ properties: KeyValuesArray) {
    // process each key/value pair, <key=value>
    for property in properties {
      // Check for Unknown Keys
      guard let token = Atu.Property(rawValue: property.key)  else {
        // log it and ignore the Key
        apiLog(.propertyWarning, "Atu: unknown property <\(property.key) = \(property.value)>", property.key)
        continue
      }
      self.apply(property: token, value: property.value)
    }
    // is it initialized?
    if _initialized == false{
      // NO, it is now
      _initialized = true
      apiLog(.debug, "Atu: ADDED") 
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Methods
  
  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
   private func apply(property: Atu.Property, value: String) {
     switch property {
       
     case .enabled:          enabled = value.bValue
     case .memoriesEnabled:  memoriesEnabled = value.bValue
     case .status:           status = Atu.Status(rawValue: value) ?? .none
     case .usingMemory:      usingMemory = value.bValue
     }
   }

  // ----------------------------------------------------------------------------
  // MARK: - Public Properties
  
  /// Whether the tuner is enabled.
  public var enabled: Bool = false
  /// Whether tuner memories are enabled.
  public var memoriesEnabled: Bool = false
  /// Most recently parsed tuner status; unknown values map to `none`.
  public var status: Status = .none
  /// Whether the radio reports that a tuner memory is in use.
  public var usingMemory: Bool = false
  
  public enum Status: String {
    case none             = "NONE"
    case tuneNotStarted   = "TUNE_NOT_STARTED"
    case tuneInProgress   = "TUNE_IN_PROGRESS"
    case tuneBypass       = "TUNE_BYPASS"           // Success Byp
    case tuneSuccessful   = "TUNE_SUCCESSFUL"       // Success
    case tuneOK           = "TUNE_OK"
    case tuneFailBypass   = "TUNE_FAIL_BYPASS"      // Byp
    case tuneFail         = "TUNE_FAIL"
    case tuneAborted      = "TUNE_ABORTED"
    case tuneManualBypass = "TUNE_MANUAL_BYPASS"    // Byp
  }
  
  /// Status property names and their wire-protocol keys.
  public enum Property: String {
    case status
    case enabled            = "atu_enabled"
    case memoriesEnabled    = "memories_enabled"
    case usingMemory        = "using_mem"
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private Properties
  
  private var _initialized = false

  // ----------------------------------------------------------------------------
  // MARK: - Public Static command methods

  /* ----- from the FlexApi source -----
   "atu bypass"
   "atu clear"
   "atu set memories_enabled=" + Convert.ToByte(_atuMemoriesEnabled)
   "atu start"
   */

  /// Builds a `atu bypass` protocol command; it does not send it.
  public static func bypass() -> String {
    "atu bypass"
  }
  /// Builds a `atu clear` protocol command; it does not send it.
  public static func clear() -> String {
    "atu clear"
  }
  /// Builds an ATU set command. The supplied ID is currently unused.
  public static func set(id: UInt32, property: Property, value: String) -> String {
    "atu set \(property.rawValue)=\(value)"
  }
  /// Builds a `atu start` protocol command; it does not send it.
  public static func start() -> String {
    "atu start"
  }
}

