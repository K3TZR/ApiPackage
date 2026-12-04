//  Vita.swift
//  SharedFeatures/Shared
//
//  Created by Douglas Adams on 5/9/17.
//

import Foundation

/// An inspectable representation of the VITA packets used by Flex radios.
///
/// A value contains packet metadata, timestamp fields, a stream identifier, and
/// payload bytes. Use ``decode(from:)`` to parse an incoming datagram and
/// ``encodeAsData(_:sequenceNumber:)`` to construct outgoing bytes. The
/// implementation supports the packet layouts used here; it is not a general
/// encoder or decoder for every VITA-49 packet type.
///
/// Sizes stored on this type are measured in bytes. The packet-size field on
/// the wire is measured in 32-bit words. Encoding uses the stored sizes rather
/// than deriving them from the payload, so callers constructing a packet must
/// keep ``packetSize``, ``payloadSize``, and ``payloadData`` consistent.
public struct Vita: Sendable {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Creates a packet with the default field values.
  ///
  /// The initial value has no payload and a packet size of zero; callers must
  /// populate the relevant fields before encoding it.
  public init() {
    // nothing needed, all values are defaulted
  }
  
  /// Creates a packet configured for a supported outgoing stream type.
  ///
  /// The selected type determines the packet class, packet type, and timestamp
  /// types. This initializer does not populate the payload or its sizes.
  ///
  /// - Parameters:
  ///   - type: The predefined packet configuration.
  ///   - streamId: The numeric stream identifier.
  ///   - reducedBW: Selects the reduced-bandwidth class for `txAudio`; it has
  ///     no effect on the other configurations.
  public init(type: VitaTypes, streamId: UInt32, reducedBW: Bool = false) {
    switch type {
      
    case .discovery:    self.init(packetType: .extDataWithStream, classCode: .discovery, streamId: streamId, tsi: .utc, tsf: .sampleCount)
    case .netCW:        self.init(packetType: .extDataWithStream, classCode: .daxAudio, streamId: streamId, tsi: .other, tsf: .sampleCount)
    case .opusTxV2:     self.init(packetType: .extDataWithStream, classCode: .daxAudio, streamId: streamId, tsi: .other, tsf: .sampleCount)
    case .opusTx:       self.init(packetType: .extDataWithStream, classCode: .opus, streamId: streamId, tsi: .other, tsf: .sampleCount)
    case .txAudio:
      var classCode = ClassCode.daxAudio
      if reducedBW { classCode = ClassCode.daxAudioReducedBw }
      self.init(packetType: .ifDataWithStream, classCode: classCode, streamId: streamId, tsi: .other, tsf: .sampleCount)
    }
  }
  
  /// Configures the header fields shared by the predefined stream types.
  ///
  /// - Parameters:
  ///   - packetType: An IF or extension data packet with a stream identifier.
  ///   - classCode: The packet class.
  ///   - streamId: The numeric stream identifier.
  ///   - tsi: The integer timestamp type.
  ///   - tsf: The fractional timestamp type.
  init(packetType: PacketTypes, classCode: ClassCode, streamId: UInt32, tsi: TsiTypes, tsf: TsfTypes) {
    assert(packetType == .extDataWithStream || packetType == .ifDataWithStream)
    
    self.packetType = packetType
    self.classCode = classCode
    self.streamId = streamId
    self.tsiType = tsi
    self.tsfType = tsf
    if tsi == .utc {
      self.integerTimestamp = CFSwapInt32HostToBig(UInt32(Date().timeIntervalSince1970))
    }
  }
  
  /// Decodes a VITA datagram into a packet value.
  ///
  /// This decoder accepts IF and extension data packets with a stream ID and
  /// the Flex OUI. It reads optional class ID, timestamp, and trailer fields
  /// according to their flags, and rejects unsupported types, unknown class
  /// codes, and data too short for the fields being read.
  ///
  /// The wire packet-size field is recorded in bytes, but payload boundaries
  /// are calculated from the supplied data's length, not validated against
  /// that field. Payload bytes are copied into the returned value.
  ///
  /// - Parameter data: Bytes of one VITA datagram.
  /// - Returns: The decoded packet, or nil when decoding fails.
  public static func decode(from data: Data) -> Vita? {
    let minHeaderBytes = MemoryLayout<VitaHeader>.size
    let packetTypeMask: UInt8 = 0xf0
    let classIdPresentMask: UInt8 = 0x08
    let trailerPresentMask: UInt8 = 0x04
    let tsiTypeMask: UInt8 = 0xc0
    let tsfTypeMask: UInt8 = 0x30
    let packetSequenceMask: UInt8 = 0x0f
    let informationClassCodeMask: UInt32 = 0xffff0000
    let classCodeMask: UInt32 = 0x0000ffff
    let trailerSize = 4

    guard data.count >= minHeaderBytes else { return nil }

    var vita = Vita()

    return data.withUnsafeBytes { rawBuf -> Vita? in
        guard rawBuf.baseAddress != nil else { return nil }

      // Load header safely
      let header = rawBuf.load(fromByteOffset: 0, as: VitaHeader.self)

      // Validate OUI
      guard CFSwapInt32BigToHost(header.oui) == Vita.kFlexOui else { return nil }

      // Packet type
      guard let pt = PacketTypes(rawValue: (header.packetDesc & packetTypeMask) >> 4) else { return nil }
      guard pt == .ifDataWithStream || pt == .extDataWithStream else { return nil }
      vita.packetType = pt

      // Flags
      vita.classIdPresent = (header.packetDesc & classIdPresentMask) == classIdPresentMask
      vita.trailerPresent = (header.packetDesc & trailerPresentMask) == trailerPresentMask

      // Timestamps and sequence
      guard let intStamp = TsiTypes(rawValue: (header.timeStampDesc & tsiTypeMask) >> 6) else { return nil }
      guard let fracStamp = TsfTypes(rawValue: (header.timeStampDesc & tsfTypeMask) >> 4) else { return nil }
      vita.tsiType = intStamp
      vita.tsfType = fracStamp
      vita.sequence = Int(header.timeStampDesc & packetSequenceMask)

      // Packet size in bytes (header.packetSize is in 32-bit words)
      let packetSizeWordsBE = header.packetSize
      let packetSizeWords = Int(CFSwapInt16BigToHost(packetSizeWordsBE))
      let packetSizeBytes = packetSizeWords * 4
      vita.packetSize = packetSizeBytes

      // Optional fields start after first 4 bytes (packetDesc/timeStampDesc/packetSize)
      var headerCountWords = 0
      let optionalsOffsetBytes = 4 // after first 32-bit word

      // Stream ID (present for withStream types)
      if pt == .ifDataWithStream || pt == .extDataWithStream {
        let byteOffset = optionalsOffsetBytes + headerCountWords * 4
        guard data.count >= byteOffset + 4 else { return nil }
        let streamIdBE: UInt32 = rawBuf.load(fromByteOffset: byteOffset, as: UInt32.self)
        vita.streamId = CFSwapInt32BigToHost(streamIdBE)
        headerCountWords += 1
      }

      // Class ID present?
      if vita.classIdPresent {
        let ouiOffset = optionalsOffsetBytes + headerCountWords * 4
        let classCodesOffset = optionalsOffsetBytes + (headerCountWords + 1) * 4
        guard data.count >= classCodesOffset + 4 else { return nil }

        let ouiBE: UInt32 = rawBuf.load(fromByteOffset: ouiOffset, as: UInt32.self)
        vita.oui = CFSwapInt32BigToHost(ouiBE) & kOuiMask

        let classCodesBE: UInt32 = rawBuf.load(fromByteOffset: classCodesOffset, as: UInt32.self)
        let classCodes = CFSwapInt32BigToHost(classCodesBE)
        vita.informationClassCode = (classCodes & informationClassCodeMask) >> 16
        guard let cc = ClassCode(rawValue: UInt16(classCodes & classCodeMask)) else { return nil }
        vita.classCode = cc

        headerCountWords += 2
      }

      // Integer timestamp (if any)
      if vita.tsiType != .none {
        let byteOffset = optionalsOffsetBytes + headerCountWords * 4
        guard data.count >= byteOffset + 4 else { return nil }
        let intTsBE: UInt32 = rawBuf.load(fromByteOffset: byteOffset, as: UInt32.self)
        vita.integerTimestamp = CFSwapInt32BigToHost(intTsBE)
        headerCountWords += 1
      }

      // Fractional timestamp (if any)
      if vita.tsfType != .none {
        let msbOffset = optionalsOffsetBytes + headerCountWords * 4
        let lsbOffset = optionalsOffsetBytes + (headerCountWords + 1) * 4
        guard data.count >= lsbOffset + 4 else { return nil }
        let fracMsbBE: UInt32 = rawBuf.load(fromByteOffset: msbOffset, as: UInt32.self)
        let fracLsbBE: UInt32 = rawBuf.load(fromByteOffset: lsbOffset, as: UInt32.self)
        vita.fracTimeStampMsb = CFSwapInt32BigToHost(fracMsbBE)
        vita.fracTimeStampLsb = CFSwapInt32BigToHost(fracLsbBE)
        headerCountWords += 2
      }

      // Compute header size in bytes (first 32-bit word + optionals)
      vita.headerSize = 4 * (headerCountWords + 1)

      // Compute payload size in bytes
      let trailerBytes = vita.trailerPresent ? trailerSize : 0
      guard data.count >= vita.headerSize + trailerBytes else { return nil }
      vita.payloadSize = data.count - vita.headerSize - trailerBytes

      // Copy payload
      vita.payloadData = [UInt8](repeating: 0x00, count: vita.payloadSize)
      if vita.payloadSize > 0 {
        let payloadRange = vita.headerSize..<(vita.headerSize + vita.payloadSize)
        vita.payloadData.replaceSubrange(0..<vita.payloadSize, with: data[payloadRange])
      }

      // Trailer
      if vita.trailerPresent {
        let trailerOffset = data.count - 4
        let trailerBE: UInt32 = rawBuf.load(fromByteOffset: trailerOffset, as: UInt32.self)
        vita.trailer = CFSwapInt32BigToHost(trailerBE)
      }

      return vita
    }
  }
  
  /// Encodes a packet using the fixed Flex header layout.
  ///
  /// The encoder writes a full ``VitaHeader``, followed by up to
  /// ``payloadSize`` bytes from ``payloadData``, an optional trailer, and
  /// padding determined by ``packetSize``. The header's packet-size field is
  /// `packetSize` rounded up to 32-bit words. Optional header fields are not
  /// omitted based on their flags or timestamp types.
  ///
  /// The sequence bits in the header are the bitwise OR of the low four bits
  /// of `sequenceNumber` and the stored ``sequence`` value. The caller is
  /// responsible for valid, consistent sizes and values.
  ///
  /// - Parameters:
  ///   - vita: The packet fields and payload to encode.
  ///   - sequenceNumber: Sequence bits to include in the header.
  /// - Returns: The encoded bytes. The current implementation always returns a
  ///   value when its inputs are representable.
  public static func encodeAsData(_ vita: Vita, sequenceNumber: UInt8) -> Data? {
    // TODO: Handle optional fields
    
    // create a Header struct
    var header = VitaHeader()
    
    // populate the header fields from the Vita struct
    
    // packet type
    header.packetDesc = (vita.packetType.rawValue & 0x0f) << 4
    
    // class id & trailer flags
    if vita.classIdPresent { header.packetDesc |= Vita.kClassIdPresentMask }
    if vita.trailerPresent { header.packetDesc |= Vita.kTrailerPresentMask }
    
    // time stamps
    header.timeStampDesc = ((vita.tsiType.rawValue & 0x03) << 6) | ((vita.tsfType.rawValue & 0x03) << 4) | (sequenceNumber & 0x0f)
    
    header.integerTimeStamp = CFSwapInt32HostToBig(vita.integerTimestamp)
    header.fractionalTimeStampLsb = CFSwapInt32HostToBig(vita.fracTimeStampLsb)
    header.fractionalTimeStampMsb = CFSwapInt32HostToBig(vita.fracTimeStampMsb)
    
    // sequence number
    header.timeStampDesc |= (UInt8(vita.sequence) & 0x0f)
    
    // oui
    header.oui = CFSwapInt32HostToBig(Vita.kFlexOui & Vita.kOuiMask)
    
    // class codes
    let classCodes = UInt32(vita.informationClassCode << 16) | UInt32(vita.classCode.rawValue)
    header.classCodes = CFSwapInt32HostToBig(classCodes)
    
    // packet size (round up to allow for OpusTx with payload bytes not a multiple of 4)
    let adjustedPacketSize = UInt16( (Float(vita.packetSize) / 4.0).rounded(.up))
    header.packetSize = CFSwapInt16HostToBig( adjustedPacketSize )
    
    // stream id
    header.streamId = CFSwapInt32HostToBig(vita.streamId)
    
    // create the Data type and populate it with the VitaHeader
    var headerCopy = header
    var data = Data(bytes: &headerCopy, count: MemoryLayout<VitaHeader>.size)
    
    // append the payload bytes
    data.append(contentsOf: vita.payloadData.prefix(vita.payloadSize))
    
    // is there a Trailer?
    if vita.trailerPresent {
      // YES, append the trailer bytes using a local mutable copy
      var trailerCopy = vita.trailer
      data.append(Data(bytes: &trailerCopy, count: MemoryLayout<UInt32>.size))
    }
    
    // pad to 32 bit boundary with nulls
    let null: [UInt8] = [0]
    if vita.packetSize % 4 != 0 {
      data.append(null, count: 4 - (vita.packetSize % 4))
    }
    
    
    
    // return the Data type
    return data
  }
  
  /// Constructs and encodes a discovery packet.
  ///
  /// Payload strings are joined with spaces and encoded as ASCII. The input
  /// must be ASCII-encodable. The packet uses ``DiscoveryStreamId`` and has
  /// no trailer.
  ///
  /// - Parameters:
  ///   - payload: Discovery fields to join with spaces.
  ///   - sequenceNumber: Sequence bits passed to the encoder.
  /// - Returns: The encoded discovery packet.
  public static func discovery(payload: [String], sequenceNumber: UInt8) -> Data? {
    // create a new Vita struct (w/defaults & extDataWithStream / Discovery)
    var vita = Vita(type: .discovery, streamId: Vita.DiscoveryStreamId)
    
    // concatenate the strings, separated by space
    let payloadString = payload.joined(separator: " ")
    
    // calculate the actual length of the payload (in bytes)
    vita.payloadSize = payloadString.lengthOfBytes(using: .ascii)
    
    //        // calculate the number of UInt32 that can contain the payload bytes
    //        let payloadWords = Int((Float(vita.payloadSize) / Float(MemoryLayout<UInt32>.size)).rounded(.awayFromZero))
    //        let payloadBytes = payloadWords * MemoryLayout<UInt32>.size
    
    // create the payload array at the appropriate size (always a multiple of UInt32 size)
    var payloadArray = [UInt8](repeating: 0x20, count: vita.payloadSize)
    
    // packet size is Header + Payload (no Trailer)
    vita.packetSize = vita.payloadSize + MemoryLayout<VitaHeader>.size
    
    // convert the payload to an array of UInt8
    let cString = payloadString.cString(using: .ascii)!
    for i in 0..<cString.count - 1 {
      payloadArray[i] = UInt8(cString[i])
    }
    // give the Vita struct a pointer to the payload
    vita.payloadData = payloadArray
    
    // return the encoded Vita struct as Data
    return Vita.encodeAsData(vita, sequenceNumber: sequenceNumber)
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Properties
  
  /// Stream identifier used for discovery packets.
  public static let DiscoveryStreamId              : UInt32 = 0x00000800

  /// Packet class, when a class ID is present.
  public var classCode                             : ClassCode = .panadapter
  /// Whether the packet descriptor marks a class ID as present.
  public var classIdPresent                        : Bool = true
  /// Packet size in bytes, converted to or from 32-bit words in the wire header.
  public var packetSize                            : Int = 0
  /// Payload bytes copied from the datagram or supplied for encoding.
  public var payloadData                           = [UInt8]()
  /// Number of payload bytes to decode or take from the supplied payload.
  public var payloadSize                           : Int = 0
  /// Numeric identifier of the stream associated with the packet.
  public var streamId                              : UInt32 = 0
  
  // filled with defaults, values are changed when created
  //      Types are shown for clarity
  
  /// Packet type encoded in the header descriptor.
  public var packetType                     : PacketTypes = .extDataWithStream
  /// Whether the packet descriptor marks a four-byte trailer as present.
  public var trailerPresent                 : Bool = false
  /// Interpretation of the integer timestamp field.
  public var tsiType                        : TsiTypes = .utc
  /// Interpretation of the fractional timestamp fields.
  public var tsfType                        : TsfTypes = .sampleCount
  /// Stored sequence bits; decoding reads the low four bits of the descriptor.
  public var sequence                       : Int = 0
  /// Integer timestamp word.
  public var integerTimestamp               : UInt32 = 0
  /// Most significant 32 bits of the fractional timestamp.
  public var fracTimeStampMsb               : UInt32 = 0
  /// Least significant 32 bits of the fractional timestamp.
  public var fracTimeStampLsb               : UInt32 = 0
  /// Organizationally unique identifier read from the packet class ID.
  public var oui                            : UInt32 = kFlexOui
  /// Information-class portion of the class ID.
  public var informationClassCode           : UInt32 = kFlexInformationClassCode
  /// Four-byte trailer value when a trailer is present.
  public var trailer                        : UInt32 = 0
  /// Decoded header size in bytes; defaults to the fixed Flex header size.
  public var headerSize                     : Int = MemoryLayout<VitaHeader>.size

  // Flex specific codes
  static let kFlexOui                       : UInt32 = 0x1c2d
  static let kOuiMask                       : UInt32 = 0x00ffffff
  static let kFlexInformationClassCode      : UInt32 = 0x534c
  
  static let kClassIdPresentMask            : UInt8 = 0x08
  static let kTrailerPresentMask            : UInt8 = 0x04
}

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
    public var packetDesc                            : UInt8 = 0
    /// Timestamp type bits and four-bit packet sequence.
    public var timeStampDesc                         : UInt8 = 0
    /// Packet size in 32-bit words.
    public var packetSize                            : UInt16 = 0
    /// Stream identifier.
    public var streamId                              : UInt32 = 0
    /// Organizationally unique identifier word.
    public var oui                                   : UInt32 = 0
    /// Combined information-class and packet-class codes.
    public var classCodes                            : UInt32 = 0
    /// Integer timestamp word.
    public var integerTimeStamp                      : UInt32 = 0
    /// Most significant word of the fractional timestamp.
    public var fractionalTimeStampMsb                : UInt32 = 0
    /// Least significant word of the fractional timestamp.
    public var fractionalTimeStampLsb                : UInt32 = 0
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
  public enum PacketTypes : UInt8, Sendable {          // Packet Types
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
  public enum TsiTypes : UInt8, Sendable {             // Timestamp - Integer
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
  public enum TsfTypes : UInt8, Sendable {             // Timestamp - Fractional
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

    public func description() -> String {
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

import Foundation

/// Errors reported by the throwing decoder and discovery-payload parser.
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
      guard let eq = part.firstIndex(of: "=") else {
        if strict { throw VitaDecodingError.invalidPacket } else { continue }
      }
      let key = String(part[..<eq])
      let value = String(part[part.index(after: eq)...])
      result.append((key, value))
    }
    return result
  }
}

