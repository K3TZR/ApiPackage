//
//  Extensions.swift
//  SharedFeature/Extensions
//
//  Created by Douglas Adams on 3/19/22.
//

import Foundation
import SwiftUI

public typealias KeyValuesArray = [(key: String, value: String)]
/// A key and value with their position in the source string.
public struct IndexedKeyValue {
  public let key: String
  public let value: String
  public let index: Int

  public init(key: String, value: String, index: Int) {
    self.key = key
    self.value = value
    self.index = index
  }
}

public typealias KeyValuesArrayIndexed = [IndexedKeyValue]
public typealias ValuesArray = [String]

// ----------------------------------------------------------------------------
// MARK: - Functions

// struct TimedOutError: Error, Equatable {}

///
/// Execute an operation in the current task subject to a timeout.
///
/// - Parameters:
///   - seconds: The duration in seconds `operation` is allowed to run before timing out.
///   - operation: The async operation to perform.
/// - Returns: Returns the result of `operation` if it completed in time.
/// - Throws: Throws ``TimedOutError`` if the timeout expires before `operation` completes.
///   If `operation` throws an error before the timeout expires, that error is propagated to the caller.
public func withTimeout<R: Sendable>(
  seconds: TimeInterval,
  errorToThrow: ApiError,
  operation: @escaping @Sendable () async throws -> R
) async throws -> R {
  return try await withThrowingTaskGroup(of: R.self) { group in
    let deadline = Date(timeIntervalSinceNow: seconds)

    // Start actual work.
    group.addTask {
      return try await operation()
    }
    // Start timeout child task.
    group.addTask {
      let interval = deadline.timeIntervalSinceNow
      if interval > 0 {
        try await Task.sleep(nanoseconds: UInt64(seconds) * NSEC_PER_SEC)
      }
      try Task.checkCancellation()
      // We’ve reached the timeout.
      throw errorToThrow
    }
    // First finished child task wins, cancel the other task.
    let result = try await group.next()!
    group.cancelAll()
    return result
  }
}

// ----------------------------------------------------------------------------
// MARK: - Array Extensions

extension Swift.Array: Swift.RawRepresentable where Element: Codable {
  public init?(rawValue: String) {
    guard let data = rawValue.data(using: .utf8),
          let result = try? JSONDecoder().decode([Element].self, from: data)
    else {
      return nil
    }
    self = result
  }

  public var rawValue: String {
    guard let data = try? JSONEncoder().encode(self),
          let result = String(data: data, encoding: .utf8)
    else {
      return "[]"
    }
    return result
  }
}

// ----------------------------------------------------------------------------
// MARK: - Bool Extensions

public extension Bool {
  var as1or0Int: Int { self ? 1 : 0 }
  var as1or0: String { self ? "1" : "0" }
  var asTrueFalse: String { self ? "True" : "False" }
  var asTF: String { self ? "T" : "F" }
  var asOnOff: String { self ? "on" : "off" }
  var asPassFail: String { self ? "PASS" : "FAIL" }
  var asYesNo: String { self ? "YES" : "NO" }
}

// ----------------------------------------------------------------------------
// MARK: - CGFloat Extensions

public extension CGFloat {
  /// Force a CGFloat to be within a min / max value range
  /// - Parameters:
  ///   - min:        min CGFloat value
  ///   - max:        max CGFloat value
  /// - Returns:      adjusted value
  func bracket(_ min: CGFloat, _ max: CGFloat) -> CGFloat {

    var value = self
    if self < min { value = min }
    if self > max { value = max }
    return value
  }

  /// Create a CGFloat from a String
  /// - Parameters:
  ///   - string:     a String
  ///
  /// - Returns:      CGFloat value of String or 0
  init(_ string: String) {
    self = CGFloat(Float(string) ?? 0)
  }

  /// Format a String with the value of a CGFloat
  /// - Parameters:
  ///   - width:      number of digits before the decimal point
  ///   - precision:  number of digits after the decimal point
  ///   - divisor:    divisor
  /// - Returns:      a String representation of the CGFloat
  private func floatToString(width: Int, precision: Int, divisor: CGFloat) -> String {
    return String(format: "%\(width).\(precision)f", self / divisor)
  }
}

// ---------- Color Extension ----------
extension SwiftUI.Color: Swift.RawRepresentable {
  public init?(rawValue: String) {
    guard let data = Data(base64Encoded: rawValue) else {
      // invalid raw value
      return nil
    }
    do {
#if os(macOS)
      let color = try NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) ?? .systemPink
      self = Color(color)
#else
      let color = try NSKeyedUnarchiver.unarchivedObject(ofClass: UIColor.self, from: data) ?? .systemPink
      self = Color(color)
#endif
    } catch {
      self = .pink
    }
  }

  public var rawValue: String {
    do {
#if os(macOS)
      let data = try NSKeyedArchiver.archivedData(withRootObject: NSColor(self), requiringSecureCoding: false) as Data
#else
      let data = try NSKeyedArchiver.archivedData(withRootObject: UIColor(self), requiringSecureCoding: false) as Data
#endif
      return data.base64EncodedString()
    } catch {
      return ""
    }
  }
}

// ----------------------------------------------------------------------------
// MARK: - Dictionary Extensions

// extension Dictionary: RawRepresentable where Key == String, Value == String {
//  public init?(rawValue: String) {
//    guard let data = rawValue.data(using: .utf8),  // convert from String to Data
//          let result = try? JSONDecoder().decode([String:String].self, from: data)
//    else {
//      return nil
//    }
//    self = result
//  }
//  
//  public var rawValue: String {
//    guard let data = try? JSONEncoder().encode(self),   // data is  Data type
//          let result = String(data: data, encoding: .utf8) // coerce NSData to String
//    else {
//      return "{}"  // empty Dictionary represented as String
//    }
//    return result
//  }
// }

// ----------------------------------------------------------------------------
// MARK: - FileManager Extensions

extension FileManager {
  public static func appFolder(for bundleIdentifier: String) -> URL {
    let fileManager = FileManager.default
    let urls = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask )
    let appFolderUrl = urls.first!.appendingPathComponent( bundleIdentifier )

    // does the folder exist?
    if !fileManager.fileExists( atPath: appFolderUrl.path ) {

      // NO, create it
      do {
        try fileManager.createDirectory( at: appFolderUrl, withIntermediateDirectories: true, attributes: nil)
      } catch let error as NSError {
        fatalError("Error creating App Support folder: \(error.localizedDescription)")
      }
    }
    return appFolderUrl
  }
}

// ----------------------------------------------------------------------------
// MARK: - Float Extensions

public extension Float {
    // return the Power value of a Dbm (1 watt) value
    var powerFromDbm: Float {
        return Float( pow( Double(10.0), Double( (self - 30.0)/10.0) ) )
    }
}

// ----------------------------------------------------------------------------
// MARK: - Int Extensions

public extension Int {
  var hzToMhz: String { String(format: "%02.6f", Double(self) / 1_000_000.0) }
  func toHex(_ format: String = "0x%04X") -> String { String(format: format, self) }
}

public extension UInt16 {
  var hex: String { return String(format: "0x%04X", self) }
  func toHex(_ format: String = "0x%04X") -> String { String(format: format, self) }
}

public extension UInt32 {
  var hex: String { return String(format: "0x%08X", self) }
  func toHex(_ format: String = "0x%08X") -> String { String(format: format, self) }
}

public extension Int {
  func bracket(_ min: Int, _ max: Int) -> Int {
    return self > max ? min : self
  }
}

// ----------------------------------------------------------------------------
// MARK: - NSColor Extensions

// public extension NSColor {
//  // return a float4 version of an rgba NSColor
//  var float4Color: SIMD4<Float> { return SIMD4<Float>( Float(self.redComponent),
//                                                       Float(self.greenComponent),
//                                                       Float(self.blueComponent),
//                                                       Float(self.alphaComponent))
//  }
//  // return a bgr8Unorm version of an rgba NSColor
//  var bgra8Unorm: UInt32 {
//    
//    // capture the component values (assumes that the Blue & Red are swapped)
//    //      see the Note at the top of this class
//    let alpha = UInt32( UInt8( self.alphaComponent * CGFloat(UInt8.max) ) ) << 24
//    let red = UInt32( UInt8( self.redComponent * CGFloat(UInt8.max) ) ) << 16
//    let green = UInt32( UInt8( self.greenComponent * CGFloat(UInt8.max) ) ) << 8
//    let blue = UInt32( UInt8( self.blueComponent * CGFloat(UInt8.max) ) )
//    
//    // return the UInt32 (in bgra format)
//    return alpha + red + green + blue
//  }
// }

// ----------------------------------------------------------------------------
// MARK: - NumberFormatter Extensions

extension NumberFormatter {
  public static let dotted: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.groupingSeparator = "."
    formatter.numberStyle = .decimal
    return formatter
  }()
}
//
//// ----------------------------------------------------------------------------
//// MARK: - URL Extension
//
// extension URL {
//  static let appSettings = Self
//    .applicationSupportDirectory
//    .appending(path: "appSettings.json")
// }
//
//// ----------------------------------------------------------------------------
//// MARK: - PersistenceKey Extension
//
// extension PersistenceKey
// where Self == PersistenceKeyDefault<
//  FileStorageKey<AppSettings>
// > {
//  public static var appSettings: Self {
//    PersistenceKeyDefault(
//      .fileStorage(),
//      AppSettings()
//    )
//  }
// }

// ----------------------------------------------------------------------------
// MARK: - String Extensions
