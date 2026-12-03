//
//  Waterfall.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 5/31/15.
//

import Foundation

/// Observable state for a waterfall display reported by the radio.
///
/// Status messages update this main-actor model. Static command helpers
/// construct protocol text and do not themselves send commands.
@MainActor
@Observable
public final class Waterfall: Identifiable {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Creates a Waterfall with the supplied identifier and default state.
  public init(_ id: UInt32) {
    self.id = id
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Public Static command methods
  
  /* ----- from the FlexApi source -----
   display panafall set 0x" + _stream_id.ToString("X") + " rxant=" + _rxant);
   display panafall set 0x" + _stream_id.ToString("X") + " rfgain=" + _rfGain);
   display panafall set 0x" + _stream_id.ToString("X") + " daxiq_channel=" + _daxIQChannel);
   display panafall set 0x" + _stream_id.ToString("X") + " fps=" + value);
   display panafall set 0x" + _stream_id.ToString("X") + " average=" + value);
   display panafall set 0x" + _stream_id.ToString("x") + " weighted_average=" + Convert.ToByte(_weightedAverage));
   display panafall set 0x" + _stream_id.ToString("X") + " loopa=" + Convert.ToByte(_loopA));
   display panafall set 0x" + _stream_id.ToString("X") + " loopb=" + Convert.ToByte(_loopB));
   display panafall set 0x" + _stream_id.ToString("X") + " line_duration=" + _fallLineDurationMs.ToString());
   display panafall set 0x" + _stream_id.ToString("X") + " black_level=" + _fallBlackLevel.ToString());
   display panafall set 0x" + _stream_id.ToString("X") + " color_gain=" + _fallColorGain.ToString());
   display panafall set 0x" + _stream_id.ToString("X") + " auto_black=" + Convert.ToByte(_autoBlackLevelEnable));
   display panafall set 0x" + _stream_id.ToString("X") + " gradient_index=" + _fallGradientIndex.ToString());
   display panafall remove 0x" + _stream_id.ToString("X"));
   */
  
  /// Builds a `display panafall remove` protocol command; it does not send it.
  public static func remove(id: UInt32) -> String {
    "display panafall remove \(id.hex)"
  }
  /// Builds a `display panafall set` protocol command; it does not send it.
  public static func set(id: UInt32, property: Property, value: String) -> String {
    "display panafall set \(id.hex) \(property.rawValue)=\(value)"
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Public Static status method
  
  /// Creates, updates, or removes the matching object in the API model.
  ///
  /// The first key is parsed as a hexadecimal stream ID. When `inUse` is true,
  /// remaining properties are applied to an existing or new object; otherwise
  /// the matching object is removed. An invalid ID is ignored. The input must
  /// be nonempty because the first element is accessed without a bounds check.
  public static func status(_ apiModel: ApiModel, _ properties: KeyValuesArray, _ inUse: Bool) {

    // get the id
    if let id = properties[0].key.streamId {
      let index = apiModel.waterfalls.firstIndex(where: { $0.id == id })
      // is it in use?
      if inUse {
        let waterfall: Waterfall
        if let index = index {
          // exists, retrieve
          waterfall = apiModel.waterfalls[index]
        } else {
          // new, add
          waterfall = Waterfall(id)
          apiModel.waterfalls.append(waterfall)
        }
        // parse
        waterfall.parse(Array(properties.dropFirst(1)))
        
      } else {
        // remove
        if let index = index {
          apiModel.waterfalls.remove(at: index)
          apiLog(.debug, "Waterfall: REMOVED Id <\(id)>")
        } else {
          apiLog(.debug, "Waterfall: attempt to remove a non-existing entry")
        }
      }
    }
  }

//  // get the id
//    if let id = properties[0].key.streamId {
//      let index = apiModel.waterfalls.firstIndex(where: { $0.id == id })
//      // is it in use?
//      if inUse {
//        // YES, add it if not already present
//        if index == nil {
//          apiModel.waterfalls.append(Waterfall(id))
//          apiModel.waterfalls.last!.parse(Array(properties.dropFirst(1)) )
//        } else {
//          // parse the properties
//          apiModel.waterfalls[index!].parse(Array(properties.dropFirst(1)) )
//        }
//        
//      } else {
//        // NO, remove it
//        apiModel.waterfalls.remove(at: index!)
//        apiLog(.debug, "Waterfall: REMOVED Id <\(id.hex)>")
//      }
//    }
//  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Public parse method
  
  /// Parse Waterfall properties
  /// - Parameter properties:       a KeyValuesArray
  /// Applies recognized radio status properties, logging unknown keys.
  ///
  /// - Parameter properties: Status key/value pairs for this object.
  public func parse(_ properties: KeyValuesArray) {
    // process each key/value pair, <key=value>
    for property in properties {
      // check for unknown Keys
      guard let token = Waterfall.Property(rawValue: property.key) else {
        // log it and ignore the Key
        apiLog(.propertyWarning, "Waterfall: Id <\(self.id.hex)> unknown property <\(property.key) = \(property.value)>", property.key)
        continue
      }
      self.apply(property: token, value: property.value)
    }
    // is it initialized?
    if _initialized == false && panadapterId != 0 {
      // NO, it is now
      _initialized = true
      apiLog(.debug, "Waterfall: ADDED Id <\(self.id.hex)> handle <\(self.clientHandle.hex)>") 
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Methods
  
  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
  private func apply(property: Waterfall.Property, value: String) {
    switch property {
      
    case .autoBlackEnabled:   autoBlackEnabled = value.bValue
    case .blackLevel:         blackLevel = value.iValue
    case .clientHandle:       clientHandle = value.handle ?? 0
    case .colorGain:          colorGain = value.iValue
    case .gradientIndex:      gradientIndex = value.iValue
    case .lineDuration:       lineDuration = value.iValue
    case .panadapterId:       panadapterId = value.streamId ?? 0
      // the following are ignwater.ored here
    case .available, .band, .bandwidth, .bandZoomEnabled, .capacity, .center, .daxIq, .daxIqChannel,
        .daxIqRate, .loopA, .loopB, .rfGain, .rxAnt, .segmentZoomEnabled, .wide, .xPixels, .xvtr:  break
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Properties
  
  public let id: UInt32

  public var autoBlackEnabled = false
  public var autoBlackLevel: UInt32 = 0
  public var blackLevel = 0
  public var clientHandle: UInt32 = 0
  public var colorGain = 0
  public var gradientIndex = 0
  public var lineDuration = 0
  public var panadapterId: UInt32?
  
  public var selectedGradient = Waterfall.gradients[0]

  public static let gradients = [
    "Basic",
    "Dark",
    "Deuteranopia",
    "Grayscale",
    "Purple",
    "Tritanopia"
  ]
    
  /// Status property names and their wire-protocol keys.
  public enum Property: String {
    case clientHandle         = "client_handle"   // New Api only
    
    // on Waterfall
    case autoBlackEnabled     = "auto_black"
    case blackLevel           = "black_level"
    case colorGain            = "color_gain"
    case gradientIndex        = "gradient_index"
    case lineDuration         = "line_duration"
    
    // unused here
    case available
    case band
    case bandZoomEnabled      = "band_zoom"
    case bandwidth
    case capacity
    case center
    case daxIq                = "daxiq"
    case daxIqChannel         = "daxiq_channel"
    case daxIqRate            = "daxiq_rate"
    case loopA                = "loopa"
    case loopB                = "loopb"
    case panadapterId         = "panadapter"
    case rfGain               = "rfgain"
    case rxAnt                = "rxant"
    case segmentZoomEnabled   = "segment_zoom"
    case wide
    case xPixels              = "x_pixels"
    case xvtr
  }
  
  private var _initialized = false
}

