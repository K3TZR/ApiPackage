//
//  Waveform.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 8/17/17.
//

import Foundation

/// Observable waveform installation-list state.
///
/// Status parsing stores the reported list as text. The uninstall helper
/// constructs a command string without sending it.
@MainActor
@Observable
public final class Waveform {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization

  public init() {}

  // ----------------------------------------------------------------------------
  // MARK: - Public Static command methods
  
  /* ----- from the FlexApi source -----
   "waveform uninstall " + waveform_name
   */

  /// Builds an uninstall command for the given waveform name.
  public static func uninstall(name: String) -> String {
    "waveform uninstall \(name)"
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public parse method
  
  /// Parse a Waveform status message
  /// - Parameter properties:       a KeyValuesArray
  /// Applies recognized waveform status properties.
  ///
  /// The `installed_list` value replaces the stored list. Unknown keys are
  /// logged and skipped; the first parse call logs initialization.
  public func parse(_ properties: KeyValuesArray) {
    // process each key/value pair, <key=value>
    for property in properties {
      // Check for Unknown Keys
      guard let token = Waveform.Property(rawValue: property.key)  else {
        // log it and ignore the Key
        apiLog(.propertyWarning, "Waveform: unknown property <\(property.key) = \(property.value)>", property.key)
        continue
      }
      // Known tokens, in alphabetical order
      switch token {
        
      case .list:   list = property.value
      }
    }
    // is it initialized?
    if _initialized == false {
      // NO, it is now
      _initialized = true
      apiLog(.debug, "Waveform: initialized") 
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Properties

  /// Installed waveform list exactly as received in status text.
  public var list = ""
  
  public enum Property: String {
    case list = "installed_list"
  }
  
  private var _initialized  = false
}
