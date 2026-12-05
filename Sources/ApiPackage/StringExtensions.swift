import Foundation
import SwiftUI

public extension String {
  var bValue: Bool { (Int(self) ?? 0) == 1 ? true : false }
  var cgValue: CGFloat { CGFloat(self) }
  var dValue: Double { Double(self) ?? 0 }
  var fValue: Float { Float(self) ?? 0 }
  var handle: UInt32? { self.hasPrefix("0x") ? UInt32(String(self.dropFirst(2)), radix: 16) : UInt32(self, radix: 16) }
  var iValue: Int { Int(self) ?? 0 }
  var iValueOpt: Int? { self == "-1" ? nil : Int(self) }
  var list: [String] { self.components(separatedBy: ",") }
  var mhzToHz: Int { Int( (Double(self) ?? 0) * 1_000_000 ) }
  var objectId: UInt32? { UInt32(self, radix: 10) }
  var sequenceNumber: Int { Int(self, radix: 10) ?? 0 }
  var streamId: UInt32? {
    self.hasPrefix("0x") ? UInt32(String(self.dropFirst(2)), radix: 16) : UInt32(self, radix: 16)
  }
  var tnfDepth: TnfDepth { TnfDepth(rawValue: self) ?? .normal }
  var trimmed: String { self.trimmingCharacters(in: CharacterSet.whitespaces) }
  var tValue: Bool { self.lowercased() == "true" ? true : false }
  var uValue: UInt { UInt(self) ?? 0 }
  var uValue32: UInt32 { UInt32(self) ?? 0 }

  var toMhz: String {
    if let doubleFreq = Double(self) {
      switch doubleFreq {
      case 1..<75:                    // MHz
        return String(doubleFreq)
      case 1_000..<75_000:            // KHz
        return String(doubleFreq / 1_000)
      case 1_000_000..<75_000_000:    // Hz
        return String(doubleFreq / 1_000_000)
      default:
        return ""
      }
    } else {
      return ""
    }
  }

  var isValidFrequency: Bool {
    let digitsCharacters = CharacterSet(charactersIn: "0123456789.")
    return CharacterSet(charactersIn: self).isSubset(of: digitsCharacters) && self.filter { $0 == "."}.count <= 1
  }

  /// Parse a String of <key=value>'s separated by the given Delimiter
  /// - Parameters:
  ///   - delimiter:          the delimiter between key values (defaults to space)
  ///   - keysToLower:        convert all Keys to lower case (defaults to YES)
  ///   - valuesToLower:      convert all values to lower case (defaults to NO)
  /// - Returns:              a KeyValues array
  func keyValuesArray(
    delimiter: String = " ", keysToLower: Bool = true, valuesToLower: Bool = false
  ) -> KeyValuesArray {
    var keyValueArray = KeyValuesArray()

    // split it into an array of <key=value> values
    let keyAndValues = self.components(separatedBy: delimiter)

    for index in 0..<keyAndValues.count {
      // separate each entry into a Key and a Value
      var keyValue = keyAndValues[index].components(separatedBy: "=")

      // when "delimiter" is last character there will be an empty entry, don't include it
      if keyValue[0] != "" {
        // if no "=", set value to empty String (helps with strings with a prefix to KeyValues)
        // make sure there are no whitespaces before or after the entries
        if keyValue.count == 1 {

          // remove leading & trailing whitespace
          keyValueArray.append( (keyValue[0].trimmingCharacters(in: NSCharacterSet.whitespaces), "") )
        }
        if keyValue.count == 2 {
          // lowercase as needed
          if keysToLower { keyValue[0] = keyValue[0].lowercased() }
          if valuesToLower { keyValue[1] = keyValue[1].lowercased() }

          // remove leading & trailing whitespace
          keyValueArray.append(
            (
              keyValue[0].trimmingCharacters(in: NSCharacterSet.whitespaces),
              keyValue[1].trimmingCharacters(in: NSCharacterSet.whitespaces)
            ))
        }
      }
    }
    return keyValueArray
  }

  /// Parse a String of <key=value>'s separated by the given Delimiter
  /// - Parameters:
  ///   - delimiter:          the delimiter between key values (defaults to space)
  ///   - keysToLower:        convert all Keys to lower case (defaults to YES)
  ///   - valuesToLower:      convert all values to lower case (defaults to NO)
  /// - Returns:              a KeyValues array
  func keyValuesArrayIndexed(
    delimiter: String = " ", keysToLower: Bool = true, valuesToLower: Bool = false
  ) -> KeyValuesArrayIndexed {
    var keyValueArray = KeyValuesArrayIndexed()

    // split it into an array of <key=value> values
    let keyAndValues = self.components(separatedBy: delimiter)

    for index in 0..<keyAndValues.count {
      // separate each entry into a Key and a Value
      var keyValue = keyAndValues[index].components(separatedBy: "=")

      // when "delimiter" is last character there will be an empty entry, don't include it
      if keyValue[0] != "" {
        // if no "=", set value to empty String (helps with strings with a prefix to KeyValues)
        // make sure there are no whitespaces before or after the entries
        if keyValue.count == 1 {

          // remove leading & trailing whitespace
          keyValueArray.append(
            IndexedKeyValue(
              key: keyValue[0].trimmingCharacters(in: .whitespaces), value: "", index: index))
        }
        if keyValue.count == 2 {
          // lowercase as needed
          if keysToLower { keyValue[0] = keyValue[0].lowercased() }
          if valuesToLower { keyValue[1] = keyValue[1].lowercased() }

          // remove leading & trailing whitespace
          keyValueArray.append(IndexedKeyValue(
            key: keyValue[0].trimmingCharacters(in: .whitespaces),
            value: keyValue[1].trimmingCharacters(in: .whitespaces),
            index: index
          ))
        }
      }
    }
    return keyValueArray
  }

  func padRight(_ length: Int, _ char: String = " ") -> String {
    self.padding(toLength: length, withPad: char, startingAt: 0)
  }

  /// Parse a String of <value>'s separated by the given Delimiter
  /// - Parameters:
  ///   - delimiter:          the delimiter between values (defaults to space)
  ///   - valuesToLower:      convert all values to lower case (defaults to NO)
  /// - Returns:              a values array
  func valuesArray(delimiter: String = " ", valuesToLower: Bool = false) -> ValuesArray {
    guard self != "" else {return [String]() }

    // split it into an array of <value> values, lowercase as needed
    var array =
      valuesToLower
      ? self.components(separatedBy: delimiter).map { $0.lowercased() }
      : self.components(separatedBy: delimiter)
    array = array.map { $0.trimmingCharacters(in: .whitespaces) }

    return array
  }

  /// Replace spaces with a specified value
  /// - Parameters:
  ///   - value:      the String to replace spaces
  /// - Returns:      the adjusted String
  func replacingSpaces(with value: String = "\u{007F}") -> String {
    return self.replacingOccurrences(of: " ", with: value)
  }

  enum TruncationPosition {
    case head
    case middle
    case tail
  }

  func truncated(limit: Int, position: TruncationPosition = .tail, leader: String = "...") -> String {
    guard self.count > limit else { return self }

    switch position {
    case .head:
      return leader + self.suffix(limit)
    case .middle:
      let headCharactersCount = Int(ceil(Float(limit - leader.count) / 2.0))

      let tailCharactersCount = Int(floor(Float(limit - leader.count) / 2.0))

      return "\(self.prefix(headCharactersCount))\(leader)\(self.suffix(tailCharactersCount))"
    case .tail:
      return self.prefix(limit) + leader
    }
  }

  /// Replace spaces and equal signs in a CWX Macro with alternate characters
  /// - Returns:      the String after processing
  func fix(spaceReplacement: String = "\u{007F}", equalsReplacement: String = "*") -> String {
    var newString: String = ""
    var quotes = false

    // We could have spaces inside quotes, so we have to convert them to something else for key/value parsing.
    // An equal sign '=' (for Prosign BT) inside quotes becomes '*' so splitting on "=" still works.
    // This prevents '*' from being stored in a macro. Using the ASCII byte for '=' will not work.
    for char in self {
      if char == "\"" {
        quotes = !quotes

      } else if char == " " && quotes {
        newString += spaceReplacement

      } else if char == "=" && quotes {
        newString += equalsReplacement

      } else {
        newString.append(char)
      }
    }
    return newString
  }

  /// Undo any changes made to a Cwx Macro string by the fix method    ///
  /// - Returns:          the String after undoing the fixString changes
  func unfix(spaceReplacement: String = "\u{007F}", equalsReplacement: String = "*") -> String {
    var newString: String = ""

    for char in self {
      if char == Character(spaceReplacement) {
        newString += " "

      } else if char == Character(equalsReplacement) {
        newString += "="

      } else {
        newString.append(char)
      }
    }
    return newString
  }
}

// ----------------------------------------------------------------------------
// MARK: - URL Extensions

extension URL {
  public static var appSupport: URL {
    return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
  }
}

// ----------------------------------------------------------------------------
// MARK: - Version Extensions

extension Version {
  // Flex6000 specific versions
  public var isV3: Bool { major >= 3 }
  public var isV2NewApi: Bool { major == 2 && minor >= 5 }
  public var isGreaterThanV22: Bool { major >= 2 && minor >= 2 }
  public var isV2: Bool { major == 2 && minor < 5 }
  public var isV1: Bool { major == 1 }

  public var isNewApi: Bool { isV3 || isV2NewApi }
  public var isOldApi: Bool { isV1 || isV2 }
}

// ----------------------------------------------------------------------------
// MARK: - View Extensions

// extension View {
//  public func cursor(_ cursor: NSCursor) -> some View {
//    if #available(macOS 13.0, *) {
//      return self.onContinuousHover { phase in
//        switch phase {
//        case .active(let p):
//          
//          print("p = \(p)")
//          cursor.push()
//        case .ended:
//          NSCursor.pop()
//        }
//      }
//    } else {
//      return self.onHover { inside in
//        if inside {
//          cursor.push()
//        } else {
//          NSCursor.pop()
//        }
//      }
//    }
//  }
// }

// ----------------------------------------------------------------------------
// MARK: - Property Wrappers

// @propertyWrapper
// final public class Atomic<Value> {
//    private let queue = DispatchQueue(label: "net.k3tzr.atomic", qos: .userInitiated, attributes: [.concurrent])
//    private var value: Value
//
//    public init(wrappedValue: Value) {
//        self.value = wrappedValue
//    }
//
//    public var wrappedValue: Value {
//        get {
//            queue.sync { value }
//        }
//        set {
//            queue.sync(flags: .barrier) { value = newValue }
//        }
//    }
//
//    public func mutate(_ mutation: (inout Value) -> Void) {
//        return queue.sync(flags: .barrier)  { mutation(&value) }
//    }
// }
