//
//  Gps.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 8/15/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

import Foundation

/// Observable GPS information reported by the radio.
///
/// The model stores location, time, status, and tracking values on the main
/// actor. It parses radio status but does not issue GPS commands.
@MainActor
@Observable
public final class Gps {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  public init() {}

  // ----------------------------------------------------------------------------
  // MARK: - Public Static command methods
  
  //TODO:

  // ----------------------------------------------------------------------------
  // MARK: - Public parse method
  
  /// Parse a Gps status message
  /// - Parameter properties:       a KeyValuesArray
  /// Updates recognized GPS status fields and skips unknown keys.
  ///
  /// Numeric conversion failures become zero; the installed flag is true only
  /// for the text `present`. The first parse call logs initialization.
  public func parse(_ properties: KeyValuesArray) {
    // process each key/value pair, <key=value>
    for property in properties {
      // Check for Unknown Keys
      guard let token = Gps.Property(rawValue: property.key)  else {
        // log it and ignore the Key
        apiLog(.propertyWarning, "Gps: unknown property, \(property.key) = \(property.value)", property.key) 
        continue
      }
      self.apply(property: token, value: property.value)
    }
    // is it initialized?
    if _initialized == false{
      // NO, it is now
      _initialized = true
      apiLog(.debug, "Gps: initialized") 
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Methods
  
  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
  private func apply(property: Gps.Property, value: String) {
    switch property {
      
    case .altitude:       altitude = value
    case .frequencyError: frequencyError = value.dValue
    case .grid:           grid = value
    case .installed:      installed = value == "present" ? true : false
    case .latitude:       latitude = value
    case .longitude:      longitude = value
    case .speed:          speed = value
    case .time:           time = value
    case .track:          track = value.dValue
    case .tracked:        tracked = value.bValue
    case .visible:        visible = value.bValue
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Properties
  
  /// Reported altitude text.
  public var altitude = ""
  /// Reported frequency error, or zero when conversion fails.
  public var frequencyError: Double = 0
  /// Reported grid locator.
  public var grid = ""
  /// Whether the GPS status text equals `present`.
  public var installed = false
  /// Reported latitude text.
  public var latitude = ""
  /// Reported longitude text.
  public var longitude = ""
  /// Reported speed text.
  public var speed = ""
  /// Reported time text.
  public var time = ""
  /// Reported track value, or zero when conversion fails.
  public var track: Double = 0
  /// Reported tracked flag.
  public var tracked = false
  /// Reported visible flag.
  public var visible = false

  public  enum Property: String {
    case altitude
    case frequencyError = "freq_error"
    case grid
    case latitude = "lat"
    case longitude = "lon"
    case speed
    case installed = "status"
    case time
    case track
    case tracked
    case visible
  }
  
  public var _initialized = false
}
