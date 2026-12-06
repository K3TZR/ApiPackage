import AVFoundation
import Foundation
import SwiftUI

/// Port-forwarding, UPnP, and NAT results for a SmartLink radio test.
///
/// All flags initially default to false and the serial initially defaults to an
/// empty string. Equality compares all stored values.
public struct SmartlinkTestResult: Equatable {
  /// Whether the UPnP TCP port passed the test.
  public var upnpTcpPortWorking = false
  /// Whether the UPnP UDP port passed the test.
  public var upnpUdpPortWorking = false
  /// Whether the manually forwarded TCP port passed the test.
  public var forwardTcpPortWorking = false
  /// Whether the manually forwarded UDP port passed the test.
  public var forwardUdpPortWorking = false
  /// Whether the NAT reports support for hole punching.
  public var natSupportsHolePunch = false
  /// Serial number of the tested radio.
  public var radioSerial = ""

  public init() {}

  /// A multiline summary of the five connectivity flags.
  ///
  /// The summary does not include `radioSerial`.
  public var description: String {
        """
        Forward Tcp Port:\t\t\(forwardTcpPortWorking)
        Forward Udp Port:\t\t\(forwardUdpPortWorking)
        UPNP Tcp Port:\t\t\(upnpTcpPortWorking)
        UPNP Udp Port:\t\t\(upnpUdpPortWorking)
        Nat Hole Punch:\t\t\(natSupportsHolePunch)
        """
  }

  /// Whether exactly one supported port configuration passed.
  ///
  /// This is true when both forwarded ports work and both UPnP ports do not,
  /// or when both UPnP ports work and both forwarded ports do not. In either
  /// case, `natSupportsHolePunch` must be false.
  public var success: Bool {
    (
      forwardTcpPortWorking == true &&
      forwardUdpPortWorking == true &&
      upnpTcpPortWorking == false &&
      upnpUdpPortWorking == false &&
      natSupportsHolePunch  == false) ||
    (
      forwardTcpPortWorking == false &&
      forwardUdpPortWorking == false &&
      upnpTcpPortWorking == true &&
      upnpUdpPortWorking == true &&
      natSupportsHolePunch  == false)
  }
}

/// A colored log entry with a generated identifier.
///
/// Synthesized equality compares the identifier, text, and color.
public struct LogLine: Identifiable, Equatable {
  /// Generated log-entry identifier.
  public var id = UUID()
  /// Display text.
  public var text: String
  /// Display color.
  public var color: Color

  /// Creates a log entry with the supplied text and display color.
  public init(text: String, color: Color = .primary) {
    self.text = text
    self.color = color
  }
}

/// Text filtering modes offered by the log viewer.
public enum LogFilter: String, CaseIterable {
  case none
  case includes
  case excludes
  case prefix
}

/// Supported audio compression selections: uncompressed or Opus.
public enum AudioCompression: String {
  case none
  case opus
}

/// Selectable DAX microphone and receive-channel choices.
public enum DaxChoice: String, CaseIterable, Sendable {
  case none = "--- Select DAX ---"
  case mic
  case rx0
  case rx1
  case rx2
  case rx3
}

/// Display names for the available tracking-notch-filter depths.
public enum TnfDepth: String, CaseIterable, Sendable {
  case normal = "Normal"
  case deep = "Deep"
  case veryDeep = "Very Deep"
}

// Helper struct used by Audio routines
// public struct AudioDevice : Identifiable, Equatable {
//  public var id: AudioDeviceID
//  
//  public init(_ id: AudioDeviceID) {
//    self.id = id
//  }
//  
//  public var hasOutput: Bool {
//    get {
//      var address:AudioObjectPropertyAddress = AudioObjectPropertyAddress(
//        mSelector:AudioObjectPropertySelector(kAudioDevicePropertyStreamConfiguration),
//        mScope:AudioObjectPropertyScope(kAudioDevicePropertyScopeOutput),
//        mElement:0)
//      
//      var propsize: UInt32 = UInt32(MemoryLayout<CFString?>.size);
//      if AudioObjectGetPropertyDataSize(id, &address, 0, nil, &propsize) != 0 {
//        return false;
//      }
//      
//      let bufferList = UnsafeMutablePointer<AudioBufferList>.allocate(capacity:Int(propsize))
//      if AudioObjectGetPropertyData(id, &address, 0, nil, &propsize, bufferList) != 0 {
//        return false
//      }
//      
//      let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
//      for bufferNum in 0..<buffers.count {
//        if buffers[bufferNum].mNumberChannels > 0 { return true }
//      }
//      return false
//    }
//  }
//  
//  public var uid: String? {
//    get {
//      var address:AudioObjectPropertyAddress = AudioObjectPropertyAddress(
//        mSelector:AudioObjectPropertySelector(kAudioDevicePropertyDeviceUID),
//        mScope:AudioObjectPropertyScope(kAudioObjectPropertyScopeGlobal),
//        mElement:AudioObjectPropertyElement(kAudioObjectPropertyElementMain))
//      
//      var deviceUid: CFString? = nil
//      var propSize = UInt32(MemoryLayout<CFString?>.size)
//      guard AudioObjectGetPropertyData(id, &address, 0, nil, &propSize, &deviceUid) == 0 else { return nil }
//      return deviceUid as String?
//    }
//  }
//  
//  public var name: String? {
//    get {
//      var address:AudioObjectPropertyAddress = AudioObjectPropertyAddress(
//        mSelector:AudioObjectPropertySelector(kAudioDevicePropertyDeviceNameCFString),
//        mScope:AudioObjectPropertyScope(kAudioObjectPropertyScopeGlobal),
//        mElement:AudioObjectPropertyElement(kAudioObjectPropertyElementMain))
//      
//      var deviceName: CFString? = nil
//      var propSize = UInt32(MemoryLayout<CFString?>.size)
//      guard AudioObjectGetPropertyData(id, &address, 0, nil, &propSize, &deviceName) == 0 else { return nil }
//      return deviceName as String?
//    }
//  }
//  
//  public static func getDevices() -> [AudioDevice] {
//    var devices = [AudioDevice]()
//    var propsize: UInt32 = 0
//    var address: AudioObjectPropertyAddress =
// AudioObjectPropertyAddress(mSelector:AudioObjectPropertySelector(kAudioHardwarePropertyDevices),
//                                                                        
// mScope:AudioObjectPropertyScope(kAudioObjectPropertyScopeGlobal),
//                                                                        
// mElement:AudioObjectPropertyElement(kAudioObjectPropertyElementMain))
//    
//    if AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address,
// UInt32(MemoryLayout<AudioObjectPropertyAddress>.size), nil, &propsize) != 0 {
//      return devices
//    }
//    var deviceIds = [AudioDeviceID](repeating: AudioDeviceID(0), count: Int(propsize /
// UInt32(MemoryLayout<AudioDeviceID>.size)))
//    if AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &propsize,
// &deviceIds) != 0 {
//      return devices
//    }
//    for deviceId in deviceIds {
//      devices.append(AudioDevice(deviceId))
////      print("----->>>>> ", AudioDevice(deviceId).id, AudioDevice(deviceId).name)
//    }
//    return devices
//  }
// }

/// RMS and peak signal values converted to `CGFloat` for display.
public struct SignalLevel {
  /// Creates a level by converting RMS and peak values to `CGFloat`.
  public init(rms: Float, peak: Float) {
    self.rms = CGFloat(rms)
    self.peak = CGFloat(peak)
  }

  /// Root-mean-square value.
  public var rms: CGFloat
  /// Peak value.
  public var peak: CGFloat

  /// RMS and peak formatted to two decimal places, separated by a comma.
  public var desc: String {
    String(format: "%3.2f", rms) + ", " + String(format: "%3.2f", peak)
  }
}

/// Unit identifiers associated with radio meter values.
public enum MeterUnits: String {
  case none
  case amps
  case db // swiftlint:disable:this identifier_name
  case dbfs
  case dbm
  case degc
  case degf
  case percent
  case rpm
  case swr
  case volts
  case watts
}

/// Connection lifecycle and connection/disconnection error states.
public enum ConnectionState: String, Sendable {
  case connected
  case connecting
  case disconnected
  case disconnecting
  case errorOnConnect
  case errorOnDisconnect
}

/// Bit flags selecting TX, microphone, RX, and IQ DAX panels.
///
/// Combine flags using option-set operations; ``all`` contains every flag
/// defined by this type.
public struct DaxPanelOptions: OptionSet, Sendable {        // FIXME: move to Shared // swiftlint:disable:this todo
  public init(rawValue: UInt8) {
    self.rawValue = rawValue
  }

  public let rawValue: UInt8

  public static let tx  = DaxPanelOptions(rawValue: 1 << 0) // swiftlint:disable:this identifier_name
  public static let mic = DaxPanelOptions(rawValue: 1 << 1)
  public static let rx = DaxPanelOptions(rawValue: 1 << 2) // swiftlint:disable:this identifier_name
  public static let iq = DaxPanelOptions(rawValue: 1 << 3) // swiftlint:disable:this identifier_name

  public static let all: DaxPanelOptions = [.tx, .mic, .rx, iq]
}

/// Title and message text for an alert.
public struct AlertInfo: Sendable {
  /// Alert title.
  public var title: String
  /// Alert message.
  public var message: String

  /// Creates an alert from its title and message.
  public init(_ title: String, _ message: String) {
    self.title = title
    self.message = message
  }
}

/// Display modes for inspecting discovery packet contents and timing.
public enum DiscoveryDisplayType: String, CaseIterable {
  case vitaHeaderView = "Vita Header View"
  case vitaPayloadView = "Vita Payload View"
  case vitaHexView = "Vita Hex View"
  case vitaTimingView = "Vita Timing View"
}
