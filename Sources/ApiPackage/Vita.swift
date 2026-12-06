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

    case .discovery:
      self.init(packetType: .extDataWithStream, classCode: .discovery, streamId: streamId,
                tsi: .utc, tsf: .sampleCount)
    case .netCW:
      self.init(packetType: .extDataWithStream, classCode: .daxAudio, streamId: streamId,
                tsi: .other, tsf: .sampleCount)
    case .opusTxV2:
      self.init(packetType: .extDataWithStream, classCode: .daxAudio, streamId: streamId,
                tsi: .other, tsf: .sampleCount)
    case .opusTx:
      self.init(packetType: .extDataWithStream, classCode: .opus, streamId: streamId,
                tsi: .other, tsf: .sampleCount)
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
  public static func decode(from data: Data) -> Vita? { // swiftlint:disable:this cyclomatic_complexity
    // swiftlint:disable:previous function_body_length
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
      guard let packetType = PacketTypes(rawValue: (header.packetDesc & packetTypeMask) >> 4) else { return nil }
      guard packetType == .ifDataWithStream || packetType == .extDataWithStream else { return nil }
      vita.packetType = packetType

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
      if packetType == .ifDataWithStream || packetType == .extDataWithStream {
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
        guard let classCode = ClassCode(rawValue: UInt16(classCodes & classCodeMask)) else { return nil }
        vita.classCode = classCode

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
    // swiftlint:disable:next todo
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
    header.timeStampDesc = ((vita.tsiType.rawValue & 0x03) << 6)
      | ((vita.tsfType.rawValue & 0x03) << 4) | (sequenceNumber & 0x0f)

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
    //        let payloadWords = Int((Float(vita.payloadSize) / Float(MemoryLayout<UInt32>.size))
    //          .rounded(.awayFromZero))
    //        let payloadBytes = payloadWords * MemoryLayout<UInt32>.size

    // create the payload array at the appropriate size (always a multiple of UInt32 size)
    var payloadArray = [UInt8](repeating: 0x20, count: vita.payloadSize)

    // packet size is Header + Payload (no Trailer)
    vita.packetSize = vita.payloadSize + MemoryLayout<VitaHeader>.size

    // convert the payload to an array of UInt8
    let cString = payloadString.cString(using: .ascii)!
    for index in 0..<cString.count - 1 {
      payloadArray[index] = UInt8(cString[index])
    }
    // give the Vita struct a pointer to the payload
    vita.payloadData = payloadArray

    // return the encoded Vita struct as Data
    return Vita.encodeAsData(vita, sequenceNumber: sequenceNumber)
  }

  // ----------------------------------------------------------------------------
  // MARK: - Properties

  /// Stream identifier used for discovery packets.
  public static let DiscoveryStreamId: UInt32 = 0x00000800

  /// Packet class, when a class ID is present.
  public var classCode: ClassCode = .panadapter
  /// Whether the packet descriptor marks a class ID as present.
  public var classIdPresent: Bool = true
  /// Packet size in bytes, converted to or from 32-bit words in the wire header.
  public var packetSize: Int = 0
  /// Payload bytes copied from the datagram or supplied for encoding.
  public var payloadData                           = [UInt8]()
  /// Number of payload bytes to decode or take from the supplied payload.
  public var payloadSize: Int = 0
  /// Numeric identifier of the stream associated with the packet.
  public var streamId: UInt32 = 0

  // filled with defaults, values are changed when created
  //      Types are shown for clarity

  /// Packet type encoded in the header descriptor.
  public var packetType: PacketTypes = .extDataWithStream
  /// Whether the packet descriptor marks a four-byte trailer as present.
  public var trailerPresent: Bool = false
  /// Interpretation of the integer timestamp field.
  public var tsiType: TsiTypes = .utc
  /// Interpretation of the fractional timestamp fields.
  public var tsfType: TsfTypes = .sampleCount
  /// Stored sequence bits; decoding reads the low four bits of the descriptor.
  public var sequence: Int = 0
  /// Integer timestamp word.
  public var integerTimestamp: UInt32 = 0
  /// Most significant 32 bits of the fractional timestamp.
  public var fracTimeStampMsb: UInt32 = 0
  /// Least significant 32 bits of the fractional timestamp.
  public var fracTimeStampLsb: UInt32 = 0
  /// Organizationally unique identifier read from the packet class ID.
  public var oui: UInt32 = kFlexOui
  /// Information-class portion of the class ID.
  public var informationClassCode: UInt32 = kFlexInformationClassCode
  /// Four-byte trailer value when a trailer is present.
  public var trailer: UInt32 = 0
  /// Decoded header size in bytes; defaults to the fixed Flex header size.
  public var headerSize: Int = MemoryLayout<VitaHeader>.size

  // Flex specific codes
  static let kFlexOui: UInt32 = 0x1c2d
  static let kOuiMask: UInt32 = 0x00ffffff
  static let kFlexInformationClassCode: UInt32 = 0x534c

  static let kClassIdPresentMask: UInt8 = 0x08
  static let kTrailerPresentMask: UInt8 = 0x04
}
