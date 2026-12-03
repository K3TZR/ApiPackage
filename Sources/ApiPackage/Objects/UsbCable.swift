//
//  UsbCable.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 6/25/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

import Foundation

/// Observable state for a radio USB cable and its configuration reported by the radio.
///
/// Status messages update this main-actor model. The status handler manages
/// the corresponding API model collection; command helpers, where present,
/// return protocol strings without sending them.
@MainActor
@Observable
public final class UsbCable {
  // ------------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Creates a UsbCable with the supplied identifier and default state.
  public init(_ id: String) {
    self.id = id
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public Static command methods
  
  /* ----- from FlexApi -----
   UsbBcdCable.cs
   "usb_cable set " + _serialNumber + " polarity=" + (_isActiveHigh ? "active_high" : "active_low")
   "usb_cable set " + _serialNumber + " source=" + UsbCableFreqSourceToString(_source)
   "usb_cable set " + _serialNumber + " source_rx_ant=" + _selectedRxAnt
   "usb_cable set " + _serialNumber + " source_tx_ant=" + _selectedTxAnt
   "usb_cable set " + _serialNumber + " source_slice=" + _selectedSlice
   "usb_cable set " + _serialNumber + " type=" + BcdCableTypeToString(_bcdType)
   
   UsbBitCable.cs
   "usb_cable setbit " + _serialNumber + " " + bit + " source=" + UsbCableFreqSourceToString(_bitSource[bit])
   "usb_cable setbit " + _serialNumber + " " + bit + " output=" + UsbBitCableOutputTypeToString(_bitOutput[bit])
   "usb_cable setbit " + _serialNumber + " " + bit + " polarity=" + (_bitActiveHigh[bit] ? "active_high" : "active_low")
   "usb_cable setbit " + _serialNumber + " " + bit + " enable=" + (_bitEnable[bit] ? "1" : "0")
   "usb_cable setbit " + _serialNumber + " " + bit + " ptt_dependent=" + (_bitPtt[bit] ? "1" : "0")
   "usb_cable setbit " + _serialNumber + " " + bit + " ptt_delay=" + delay
   "usb_cable setbit " + _serialNumber + " " + bit + " tx_delay=" + delay
   "usb_cable setbit " + _serialNumber + " " + bit + " source_rx_ant=" + _bitOrdinalRxAnt[bit]
   "usb_cable setbit " + _serialNumber + " " + bit + " source_tx_ant=" + _bitOrdinalTxAnt[bit]
   "usb_cable setbit " + _serialNumber + " " + bit + " source_slice=" + _bitOrdinalSlice[bit]
   "usb_cable setbit " + _serialNumber + " " + bit + " low_freq=" + Math.Round(_bitLowFreq[bit], 6).ToString("0.######") + " high_freq=" + Math.Round(_bitHighFreq[bit], 6).ToString("0.######")
   "usb_cable setbit " + _serialNumber + " " + bit + " band=" + _bitBand[bit].ToLower().Replace("m", "")
   
   UsbCable.cs
   "usb_cable set " + _serialNumber + " type=" + CableTypeToString(_cableType)
   "usb_cable set " + _serialNumber + " enable=" + Convert.ToByte(_enabled)
   "usb_cable set " + _serialNumber + " name=" + EncodeSpaceCharacters(_name)
   "usb_cable set " + _serialNumber + " log=" + (_loggingEnabled ? "1" : "0")
   "usb_cable remove " + _serialNumber
   
   UsbCatCable.cs
   "usb_cable set " + _serialNumber + " data_bits=" + (_dataBits == SerialDataBits.seven ? "7" : "8")
   "usb_cable set " + _serialNumber + " speed=" + SerialSpeedToString(_speed)
   "usb_cable set " + _serialNumber + " parity=" + _parity.ToString()
   "usb_cable set " + _serialNumber + " stop_bits=" + (_stopBits == SerialStopBits.one ? "1" : "2")
   "usb_cable set " + _serialNumber + " flow_control=" + _flowControl.ToString()
   "usb_cable set " + _serialNumber + " source=" + UsbCableFreqSourceToString(_source)
   "usb_cable set " + _serialNumber + " source_rx_ant=" + _selectedRxAnt
   "usb_cable set " + _serialNumber + " source_tx_ant=" + _selectedTxAnt
   "usb_cable set " + _serialNumber + " source_slice=" + _selectedSlice
   "usb_cable set " + _serialNumber + " auto_report=" + Convert.ToByte(_autoReport)
   
   UsbLdpaCable.cs
   "usb_cable set " + _serialNumber + " source=" + UsbCableFreqSourceToString(_source)
   "usb_cable set " + _serialNumber + " band=" + bandStr
   "usb_cable set " + _serialNumber + " preamp=" + Convert.ToByte(_isPreampOn)
   */
  
  // TODO:
  
  // ----------------------------------------------------------------------------
  // MARK: - Public Static status method
  
  /// Creates, updates, or removes the corresponding model collection entry.
  ///
  /// The first key provides the string ID. When `inUse` is true the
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
    let id = properties[0].key
    let index = apiModel.usbCables.firstIndex(where: { $0.id == id })
    
    // is it in use?
    if inUse {
      let usbCable: UsbCable
      if let index {
        // exists, retrieve
        usbCable = apiModel.usbCables[index]
      } else {
        // new, add
        usbCable = UsbCable(id)
        apiModel.usbCables.append(usbCable)
      }
      // parse
      usbCable.parse(Array(properties.dropFirst(1)) )
      
    } else {
      // remove
      if let index {
        apiModel.usbCables.remove(at: index)
        apiLog(.debug, "UsbCable: REMOVED Id <\(id)>")
      } else {
        apiLog(.debug, "UsbCable: attempt to remove a non-existing entry")
      }
    }
  }

//  // get the id
//    let id = properties[0].key
//    let index = apiModel.usbCables.firstIndex(where: { $0.id == id })
//    // is it in use?
//    if inUse {
//      // YES, add it if not already present
//      if index == nil {
//        apiModel.usbCables.append(UsbCable(id))
//        apiModel.usbCables.last!.parse(Array(properties.dropFirst(1)) )
//      } else {
//        // parse the properties
//        apiModel.usbCables[index!].parse(Array(properties.dropFirst(1)) )
//      }
//      
//    } else {
//      // NO, remove it
//      apiModel.usbCables.remove(at: index!)
//      apiLog(.debug, "UsbCable: REMOVED Id <\(id)>")
//    }
//  }

  // TODO: - incomplete
  
  /// Builds a `usb_cable set` protocol command; it does not send it.
  public static func set(id: String, property: Property, value: String) -> String {
    "usb_cable set \(id) \(property.rawValue)=\(value)"
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public parse method
  
  /// Parse key/value pairs
  /// - Parameter properties:       a KeyValuesArray
  /// Applies recognized status properties and logs unknown keys.
  ///
  /// - Parameter properties: Radio-supplied property key/value pairs.
  public func parse(_ properties: KeyValuesArray) {
    // is the Status for a cable of this type?
//    if cableType.rawValue == properties[0].value {
      // YES,
      // process each key/value pair, <key=value>
      for property in properties {
        // check for unknown Keys
        guard let token = UsbCable.Property(rawValue: property.key) else {
          // log it and ignore the Key
          apiLog(.propertyWarning, "USBCable: Id <\(id)> unknown property <\(property.key) = \(property.value)>", property.key)
          continue
        }
        self.apply(property: token, value: property.value)
      }
      
//    } else {
//      // NO, log the error
//      log("USBCable, status type: \(properties[0].key) != Cable type: \(cableType.rawValue)", .warning, #function, #file, #line)
//    }
    
    // is it initialized?
    if _initialized == false {
      // NO, it is now
      _initialized = true
      apiLog(.debug, "USBCable: ADDED Id <\(self.id)> Name <\(self.name)>") 
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Methods
  
  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
  private func apply(property: UsbCable.Property, value: String) {
    switch property {
      
    case .autoReport:   autoReport = value.bValue
    case .band:         band = value
//    case .cableType:    cableType = properties[0].value
    case .dataBits:     dataBits = value.iValue
    case .enable:       enable = value.bValue
    case .flowControl:  flowControl = value
    case .name:         name = value
    case .parity:       parity = value
    case .pluggedIn:    pluggedIn = value.bValue
    case .polarity:     polarity = value
    case .preamp:       preamp = value
    case .source:       source = value
    case .sourceRxAnt:  sourceRxAnt = value
    case .sourceSlice:  sourceSlice = value.iValue
    case .sourceTxAnt:  sourceTxAnt = value
    case .speed:        speed = value.iValue
    case .stopBits:     stopBits = value.iValue
    case .usbLog:       usbLog = value.bValue
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Properties
  
  public let id: String

  public var autoReport = false
  public var band = ""
//  public var cableType = "bcd"
  public var dataBits = 0
  public var enable = false
  public var flowControl = ""
  public var name = ""
  public var parity = ""
  public var pluggedIn = false
  public var polarity = ""
  public var preamp = ""
  public var source = ""
  public var sourceRxAnt = ""
  public var sourceSlice = 0
  public var sourceTxAnt = ""
  public var speed = 0
  public var stopBits = 0
  public var usbLog = false
  
//  public enum UsbCableType: String {
//    case bcd
//    case bit
//    case cat
//    case dstar
//    case invalid
//    case ldpa
//  }
  
  /// Status property names and their wire-protocol keys.
  public enum Property: String {
    case autoReport  = "auto_report"
    case band
//    case cableType   = "type"
    case dataBits    = "data_bits"
    case enable
    case flowControl = "flow_control"
    case name
    case parity
    case pluggedIn   = "plugged_in"
    case polarity
    case preamp
    case source
    case sourceRxAnt = "source_rx_ant"
    case sourceSlice = "source_slice"
    case sourceTxAnt = "source_tx_ant"
    case speed
    case stopBits    = "stop_bits"
    case usbLog      = "log"
    //        case usbLogLine = "log_line"
  }
  
  private var _initialized = false
}
