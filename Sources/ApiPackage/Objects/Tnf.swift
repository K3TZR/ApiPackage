//
//  Tnf.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 6/30/15.
//  Copyright © 2015 Douglas Adams. All rights reserved.
//

import Foundation

/// Observable state for a tracking notch filter reported by the radio.
///
/// Status messages update this main-actor model. The status handler manages
/// the corresponding API model collection; command helpers, where present,
/// return protocol strings without sending them.
@MainActor
@Observable
public final class Tnf: Identifiable {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Creates a Tnf with the supplied identifier and default state.
  public init(_ id: UInt32) {
    self.id = id
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Public Static status method
  
  /// Creates, updates, or removes the corresponding model collection entry.
  ///
  /// The first key provides the decimal numeric ID. When `inUse` is true the
  /// handler finds or creates an entry and parses the remaining properties;
  /// otherwise it removes a matching entry. 
  /// The input must be nonempty: the first element is indexed without a check.
  ///
  /// - Parameters:
  ///   - apiModel: Model owning the collection.
  ///   - properties: Status pairs beginning with the object ID.
  ///   - inUse: Whether to create/update rather than remove the entry.
  public static func status(_ apiModel: ApiModel, _ properties: KeyValuesArray, _ inUse: Bool) {

    // get the id
    if let id = UInt32(properties[0].key, radix: 10) {
      let index = apiModel.tnfs.firstIndex(where: { $0.id == id })
      // is it in use?
      if inUse {
        let tnf: Tnf
        if let index = index {
          // exists, retrieve
          tnf = apiModel.tnfs[index]
        } else {
          // new, add
          tnf = Tnf(id)
          apiModel.tnfs.append(tnf)
        }
        // parse
        tnf.parse(Array(properties.dropFirst(1)))
        
      } else {
        // remove
        if let index = index {
          apiModel.tnfs.remove(at: index)
          apiLog(.debug, "Tnf: REMOVED Id <\(id)>")
        } else {
          apiLog(.debug, "Tnf: attempt to remove a non-existing entry")
        }
      }
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Public parse method
  
  /// Parse Tnf properties
  /// - Parameter properties: a KeyValuesArray
  /// Applies recognized status properties and logs unknown keys.
  ///
  /// - Parameter properties: Radio-supplied property key/value pairs.
  public func parse(_ properties: KeyValuesArray) {
    // process each key/value pair, <key=value>
    for property in properties {
      // check for unknown Keys
      guard let token = Tnf.Property(rawValue: property.key) else {
        // log it and ignore the Key
        apiLog(.propertyWarning, "Tnf: Id <\(self.id.hex)> unknown property <\(property.key) = \(property.value)>", property.key)
        continue
      }
      self.apply(property: token, value: property.value)
    }
    // is it initialized?
    if _initialized == false && frequency != 0 {
      // NO, it is now
      _initialized = true
      apiLog(.debug, "Tnf: ADDED Id <\(self.id.hex)> frequency <\(self.frequency.hzToMhz)>")
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Methods
  
  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
   private func apply(property: Tnf.Property, value: String) {
    switch property {
      
    case .depth:      depth = value.tnfDepth
    case .frequency:  frequency = value.mhzToHz
    case .permanent:  permanent = value.bValue
    case .width:      width = value.mhzToHz
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Public Properties
  
  public let id: UInt32
  
//  public private(set) var depth: UInt = 0
  public private(set) var depth: TnfDepth = .normal
  public private(set) var frequency: Hz = 0
  public private(set) var permanent = false
  public private(set) var width: Hz = 0
  
  /// Status property names and their wire-protocol keys.
  public enum Property: String {
    case depth
    case frequency = "freq"
    case permanent
    case width
  }
  
  public enum Depth : UInt {
    case normal   = 1
    case deep     = 2
    case veryDeep = 3
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Properties
  
  private var _initialized = false
  
  // ----------------------------------------------------------------------------
  // MARK: - Public Static command methods
  
  /* ----- from the FlexApi source -----
   "tnf create freq=" + StringHelper.DoubleToString(_frequency, "f6")
   "tnf remove " + _id
   "tnf set " + _id + " freq=" + StringHelper.DoubleToString(_frequency, "f6")
   "tnf set " + _id + " depth=" + _depth
   "tnf set " + _id + " permanent=" + _permanent
   "tnf set " + _id + " width=" + StringHelper.DoubleToString(_bandwidth, "f6")
   */

  /// Builds a `tnf create freq=` protocol command; it does not send it.
  public static func add(at frequency: Hz) -> String {
    "tnf create freq=\(frequency.hzToMhz)"
  }
  /// Builds a `tnf remove` protocol command; it does not send it.
  public static func remove(id: UInt32) -> String {
    "tnf remove \(id)"
  }
  /// Builds a `tnf set` protocol command; it does not send it.
  public static func set(id: UInt32, property: Property, value: String) -> String {
    "tnf set \(id) \(property.rawValue)=\(value)"
  }
}


//public final actor TnfActor {
//  
//  // ----------------------------------------------------------------------------
//  // MARK: - Initialization
//  
//  public init(_ id: UInt32) {
//    self.id = id
//  }
//  
//  // ----------------------------------------------------------------------------
//  // MARK: - Properties
//  
//  public let id: UInt32
//  private var _initialized = false
//
//  
//  public var depth: TnfDepth = .normal
//  public var frequency: Hz = 0
//  public var permanent = false
//  public var width: Hz = 0
//  
//  /// Parse Tnf properties
//  /// - Parameter properties: a KeyValuesArray
//  public func parse(_ properties: KeyValuesArray) {
//    // process each key/value pair, <key=value>
//    for property in properties {
//      // check for unknown Keys
//      guard let token = Tnf.Property(rawValue: property.key) else {
//        // log it and ignore the Key
//        apiLog(.propertyWarning, "Tnf: Id <\(self.id.hex)> unknown property <\(property.key) = \(property.value)>", property.key)
//        continue
//      }
//      self.apply(property: token, value: property.value)
//    }
//    // is it initialized?
//    if _initialized == false && frequency != 0 {
//      // NO, it is now
//      _initialized = true
//      apiLog(.debug, "Tnf: ADDED Id <\(self.id.hex)> frequency <\(self.frequency.hzToMhz)>")
//    }
//  }
//  
//  // ----------------------------------------------------------------------------
//  // MARK: - Private Methods
//  
//  /// Apply a single property value
//  /// - Parameters:
//  ///   - property: Property enum value
//  ///   - value: String to apply
//   private func apply(property: Tnf.Property, value: String) {
//    switch property {
//      
//    case .depth:      depth = value.tnfDepth
//    case .frequency:  frequency = value.mhzToHz
//    case .permanent:  permanent = value.bValue
//    case .width:      width = value.mhzToHz
//    }
//  }
//}
