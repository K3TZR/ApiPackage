import Foundation

// ----------------------------------------------------------------------------
// MARK: - Vita types

extension Vita {
  /// Fixed header layout used by the Flex packet encoder.
  ///
  /// The fields correspond to a 28-byte header: the descriptor and word count,
  /// stream ID, OUI and class codes, and integer and fractional timestamps.
  /// Multi-byte fields are stored in network byte order when encoded. Generic
  /// VITA headers can omit some fields; this layout includes them all.
  public struct VitaHeader {
    // this struct mirrors the structure of a Vita Header
    //      some of these fields are optional in a generic Vita-49 header
    //      however they are always present in the Flex usage of Vita-49
    //
    //      all of the UInt16 & UInt32 fields must be BigEndian
    //
    //      This header is 28 bytes / 7 UInt32 words
    //
    /// Packet type and class/trailer presence flags.
    public var packetDesc: UInt8 = 0
    /// Timestamp type bits and four-bit packet sequence.
    public var timeStampDesc: UInt8 = 0
    /// Packet size in 32-bit words.
    public var packetSize: UInt16 = 0
    /// Stream identifier.
    public var streamId: UInt32 = 0
    /// Organizationally unique identifier word.
    public var oui: UInt32 = 0
    /// Combined information-class and packet-class codes.
    public var classCodes: UInt32 = 0
    /// Integer timestamp word.
    public var integerTimeStamp: UInt32 = 0
    /// Most significant word of the fractional timestamp.
    public var fractionalTimeStampMsb: UInt32 = 0
    /// Least significant word of the fractional timestamp.
    public var fractionalTimeStampLsb: UInt32 = 0
  }

  /// Predefined outgoing packet configurations accepted by ``Vita/init(type:streamId:reducedBW:)``.
  public  enum VitaTypes {
    case discovery
    case netCW
    case opusTxV2
    case opusTx
    case txAudio
  }

  /// VITA packet-type values from the header descriptor.
  ///
  /// The decoder accepts only the two data types that contain a stream ID.
  public enum PacketTypes: UInt8, Sendable {          // Packet Types
    case ifData             = 0x00
    case ifDataWithStream   = 0x01
    case extData            = 0x02
    case extDataWithStream  = 0x03
    case ifContext          = 0x04
    case extContext         = 0x05

    public func description() -> String {
      switch self {
      case .ifData:             return "IfData"
      case .ifDataWithStream:   return "IfDataWithStream"
      case .extData:            return "ExtData"
      case .extDataWithStream:  return "ExtDataWithStream"
      case .ifContext:          return "IfContext"
      case .extContext:         return "ExtContext"
      }
    }
  }

  /// Integer timestamp type encoded in the header.
  public enum TsiTypes: UInt8, Sendable {             // Timestamp - Integer
    case none   = 0x00
    case utc    = 0x01
    case gps    = 0x02
    case other  = 0x03

    public func description() -> String {
      switch self {
      case .none:   return "None"
      case .utc:    return "Utc"
      case .gps:    return "Gps"
      case .other:  return "Other"
      }
    }
  }

  /// Fractional timestamp type encoded in the header.
  public enum TsfTypes: UInt8, Sendable {             // Timestamp - Fractional
    case none         = 0x00
    case sampleCount  = 0x01
    case realtime     = 0x02
    case freeRunning  = 0x03

    public func description() -> String {
      switch self {
      case .none:         return "None"
      case .sampleCount:  return "SampleCount"
      case .realtime:     return "Realtime"
      case .freeRunning:  return "FreeRunning"
      }
    }
  }

  /// Recognized Flex packet class codes.
  ///
  /// A packet with a class ID is rejected by the decoder if its class code is
  /// not represented by this enumeration.
  public enum ClassCode: UInt16, Sendable {    // Packet Class Codes
    case daxAudio          = 0x03e3
    case daxAudioReducedBw = 0x0123
    case daxAudio48Float   = 0x03e4   // 22.11.2026 ergänzt (FlexLib 4.3.19): DAX-Audio Fließkomma 48 kHz
    case daxAudio96Float   = 0x03e5   //   … Fließkomma 96 kHz
    case daxAudio48Int16   = 0x0124   //   … int16 48 kHz
    case daxAudio96Int16   = 0x0125   //   … int16 96 kHz
    case daxIq24           = 0x02e3
    case daxIq48           = 0x02e4
    case daxIq96           = 0x02e5
    case daxIq192          = 0x02e6
    case discovery         = 0xffff
    case meter             = 0x8002
    case opus              = 0x8005
    case panadapter        = 0x8003
    case waterfall         = 0x8004

    public func description() -> String { // swiftlint:disable:this cyclomatic_complexity
      switch self {
      case .daxAudio:          return "DaxAudio"
      case .daxAudioReducedBw: return "DaxAudioReducedBw"
      case .daxAudio48Float:   return "DaxAudio48Float"
      case .daxAudio96Float:   return "DaxAudio96Float"
      case .daxAudio48Int16:   return "DaxAudio48Int16"
      case .daxAudio96Int16:   return "DaxAudio96Int16"
      case .daxIq24:           return "DaxIq24"
      case .daxIq48:           return "DaxIq48"
      case .daxIq96:           return "DaxIq96"
      case .daxIq192:          return "DaxIq192"
      case .discovery:         return "Discovery"
      case .meter:             return "Meter"
      case .opus:              return "Opus"
      case .panadapter:        return "Panadapter"
      case .waterfall:         return "Waterfall"
      }
    }
  }
}

// ----------------------------------------------------------------------------
// MARK: - Protocols

@MainActor
/// Receives decoded VITA stream packets on the main actor.
public protocol StreamProcessor: AnyObject {
  /// Processes one decoded packet.
  func streamProcessor(_ vita: Vita) async
}

/// Receives a VITA packet for audio processing.
public protocol AudioProcessor: AnyObject {
  /// Processes one packet.
  func audioProcessor(_ vita: Vita)
}

// MARK: - Vita Helpers (Discovery)

public enum VitaDecodingError: Error {
  /// Packet decoding failed, or a strict discovery field lacked an equals sign.
  case invalidPacket
  /// The packet is not marked as a discovery packet.
  case notDiscovery
  /// The discovery payload is not valid UTF-8.
  case invalidUTF8
}

public extension Vita {
  /// Decodes a packet or reports an invalid packet error.
  ///
  /// - Parameter data: Bytes of one VITA datagram.
  /// - Returns: The decoded packet.
  /// - Throws: ``VitaDecodingError/invalidPacket`` if decoding fails.
  static func decodeThrowing(from data: Data) throws -> Vita {
    guard let vita = Self.decode(from: data) else {
      throw VitaDecodingError.invalidPacket
    }
    return vita
  }

  /// Returns whether the class ID is present and identifies a discovery packet.
  ///
  /// This check does not inspect the stream identifier or payload.
  func isDiscoveryPacket() -> Bool {
    return self.classIdPresent && self.classCode == .discovery
  }

  /// Parses a UTF-8 discovery payload into space-separated key/value pairs.
  ///
  /// Leading and trailing control characters and nulls are trimmed. Each
  /// remaining field is split at its first equals sign; keys or values may be
  /// empty, and later equals signs remain in the value.
  ///
  /// - Parameter strict: If true, a field without an equals sign causes an
  ///   error. If false, such fields are skipped.
  /// - Returns: Parsed pairs in payload order.
  /// - Throws: ``VitaDecodingError/notDiscovery`` for another packet class,
  ///   ``VitaDecodingError/invalidUTF8`` for invalid UTF-8, or
  ///   ``VitaDecodingError/invalidPacket`` for a malformed field in strict mode.
  func parseDiscoveryProperties(strict: Bool = false) throws -> [(key: String, value: String)] {
    guard isDiscoveryPacket() else { throw VitaDecodingError.notDiscovery }
    guard let raw = String(data: Data(self.payloadData), encoding: .utf8) else {
      throw VitaDecodingError.invalidUTF8
    }
    let cleaned = raw
      .trimmingCharacters(in: .controlCharacters)
      .trimmingCharacters(in: CharacterSet(charactersIn: "\0"))

    var result: [(key: String, value: String)] = []
    for part in cleaned.split(separator: " ") {
      guard let separator = part.firstIndex(of: "=") else {
        if strict { throw VitaDecodingError.invalidPacket } else { continue }
      }
      let key = String(part[..<separator])
      let value = String(part[part.index(after: separator)...])
      result.append((key, value))
    }
    return result
  }
}
