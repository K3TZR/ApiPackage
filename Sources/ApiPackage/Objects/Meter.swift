//
//  Meter.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 6/2/15.
//  Copyright (c) 2015 Douglas Adams, K3TZR
//

import Foundation

/// Main-actor meter metadata and published value for a radio meter.
///
/// Status messages create, update, or remove meters in the API model;
/// ``MeterStream`` converts incoming meter samples and updates known meters.
@MainActor
public final class Meter: Identifiable, ObservableObject {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  public init(_ id: UInt32) {
    self.id = id
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private properties
  
  public var _initialized = false
  
  // ----------------------------------------------------------------------------
  // MARK: - Public Static status method
  
  /// Creates, updates, or removes a meter in the API model.
  ///
  /// The decimal ID is taken from the portion of the first key before the
  /// period. Input must be nonempty; the first element is accessed directly.
  public static func status(_ apiModel: ApiModel, _ properties: KeyValuesArray, _ inUse: Bool) {

    // get the id
    if let id = UInt32(properties[0].key.components(separatedBy: ".")[0], radix: 10) {
      let index = apiModel.meters.firstIndex(where: { $0.id == id })
      
      // is it in use?
      if inUse {
        let meter: Meter
        if let index {
          // exists, retrieve
          meter = apiModel.meters[index]
        } else {
          // new, add
          meter = Meter(id)
          apiModel.meters.append(meter)
        }
        // parse
        meter.parse(Array(properties) )
        
      } else {
        // remove
        if let index {
          apiModel.meters.remove(at: index)
          apiLog(.debug, "Meter: REMOVED Id <\(id)>")
        } else {
          apiLog(.debug, "Meter: attempt to remove a non-existing entry")
        }
      }
    }
  }
    // get the id
//    if let id = UInt32(properties[0].key.components(separatedBy: ".")[0], radix: 10) {
//      let index = apiModel.meters.firstIndex(where: { $0.id == id })
//      // is it in use?
//      if inUse {
//        if index == nil {
//          apiModel.meters.append(Meter(id))
//          apiModel.meters.last!.parse(properties)
//        } else {
//          // parse the properties
//          apiModel.meters[index!].parse(properties)
//        }
//        
//      } else {
//        // NO, remove it
//        apiModel.meters.remove(at: index!)
//        apiLog(.debug, "Meter: REMOVED Id \(id)")
//      }
//    }
//  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Public Parse methods
  
  /// Applies meter metadata from keys in `number.property` form.
  ///
  /// Unknown property names are logged and skipped. Each key must contain a
  /// period: the implementation indexes the second component without checking.
  ///
  /// - Parameter properties: Meter status key/value pairs.
  public func parse(_ properties: KeyValuesArray) {
    // process each key/value pair, <n.key=value>
    for property in properties {
      // separate the Meter Number from the Key
      let numberAndKey = property.key.components(separatedBy: ".")
      
      // get the Key
      let key = numberAndKey[1]
      
      // check for unknown Keys
      guard let token = Meter.Property(rawValue: key) else {
        // unknown, log it and ignore the Key
        apiLog(.propertyWarning, "Meter: Id <\(self.id.hex)> unknown property <\(property.key) = \(property.value)>", property.key) 
        continue
      }
      self.apply(property: token, value: property.value)
    }
    // is it initialized?
    if _initialized == false && group != "" && units != "" {
      //NO, it is now
      _initialized = true
      apiLog(.debug, "Meter: ADDED Id <\(self.id.hex)> name <\(self.name)> source <\(self.source)> group <\(self.group)>") 
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Methods
  
  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
  private func apply(property: Meter.Property, value: String) {
    switch property {
      
    case .desc:     desc = value
    case .fps:      fps = value.iValue
    case .high:     high = value.fValue
    case .low:      low = value.fValue
    case .name:     name = value.lowercased()
    case .group:    group = value
    case .source:   source = value.lowercased()
    case .units:    units = value.lowercased()
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public set property methods
  
  public func setValue(_ value: Float) {
    self.value = value
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Properties
  
  @Published public var value: Float = 0
  
  public let id: UInt32
  
  public var desc: String = ""
  public var fps: Int = 0
  public var high: Float = 0
  public var low: Float = 0
  public var group: String = ""
  public var name: String = ""
  public var peak: Float = 0
  public var source: String = ""
  public var units: String = ""
  
  
  public enum Source: String {
    case codec      = "cod"
    case tx
    case slice      = "slc"
    case radio      = "rad"
    case amplifier  = "amp"
  }
  public enum ShortName: String, CaseIterable {
    case codecOutput            = "codec"
    case hwAlc                  = "hwalc"
    case microphoneAverage      = "mic"
    case microphoneOutput       = "sc_mic"
    case microphonePeak         = "micpeak"
    case postClipper            = "comppeak"
    case postFilter1            = "sc_filt_1"
    case postFilter2            = "sc_filt_2"
    case postGain               = "gain"
    case postRamp               = "aframp"
    case postSoftwareAlc        = "alc"
    case powerForward           = "fwdpwr"
    case powerReflected         = "refpwr"
    case preRamp                = "b4ramp"
    case preWaveAgc             = "pre_wave_agc"
    case preWaveShim            = "pre_wave"
    case signal24Khz            = "24khz"
    case signalPassband         = "level"
    case signalPostNrAnf        = "nr/anf"
    case signalPostAgc          = "agc+"
    case swr                    = "swr"
    case temperaturePa          = "patemp"
    case voltageAfterFuse       = "+13.8b"
    case voltageBeforeFuse      = "+13.8a"
  }
  
  public enum Property: String {
    case desc
    case fps
    case high       = "hi"
    case low
    case name       = "nam"
    case group      = "num"
    case source     = "src"
    case units      = "unit"
  }
}

