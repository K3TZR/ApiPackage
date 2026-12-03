//
//  UdpStream.swift
//  FlexApiFeature/Udp
//
//  Created by Douglas Adams on 8/15/15.
//

import Foundation

/// Manages an IPv4 UDP socket for sending to and receiving streams from a radio.
///
/// Create the object, install a ``StreamProcessor`` with ``setDelegate(_:)``,
/// and call ``bind(_:)`` with the radio's discovery packet. Binding starts
/// reception automatically. Call ``unbind()`` when the connection ends.
///
/// The socket receives datagrams on a private queue and decodes them as VITA
/// packets. Successfully decoded packets pass through a buffer of up to 256
/// packets to the delegate on the main actor. When that buffer fills, the oldest
/// queued packet is dropped. Datagrams that fail VITA decoding are ignored.
/// Rebinding or unbinding ends the previous delivery stream and cancels its
/// consumer; a delegate call already in progress may finish.
///
/// All public operations and properties are isolated to the main actor.
@MainActor
public final class Udp: NSObject {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Creates a UDP manager without opening a socket.
  ///
  /// - Parameter receivePort: The first local port to try for a local radio
  ///   connection. The default is 4991. After a successful binding, the
  ///   selected port becomes the starting point for the next local binding.
  public init(receivePort: UInt16 = 4991) {
    _receivePort = receivePort
    super.init()
  }
    
  /// Sets the recipient for decoded VITA packets.
  ///
  /// Set the delegate before calling ``bind(_:)``. Each binding captures its
  /// current delegate weakly; changing the delegate affects the next binding,
  /// not the packet-delivery task already running.
  ///
  /// - Parameter delegate: The processor to call for each decoded packet.
  public func setDelegate(_ delegate: StreamProcessor) {
    _delegate = delegate
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Public methods
  
  /// Replaces the current binding and begins receiving packets.
  ///
  /// For a local radio, binding starts at the configured receive port and
  /// tries up to 20 consecutive ports. A SmartLink connection without hole
  /// punching starts at the packet's public UDP port and also tries up to 20.
  /// A SmartLink connection requiring hole punching tries only its negotiated
  /// port. The packet must contain the appropriate port, representable as a
  /// `UInt16`; in particular, `publicUdpPort` must be present for a
  /// SmartLink connection without hole punching.
  ///
  /// On success, the selected port becomes both the reported receive port and
  /// destination send port, and the packet's public IP becomes ``sendIp``.
  /// The same socket is used for sending and receiving. If port zero is
  /// selected, the returned value remains zero even if the system assigns an
  /// ephemeral port.
  ///
  /// - Parameter packet: Discovery information used to choose the port and
  ///   destination address.
  /// - Returns: The selected receive and send ports. The current implementation
  ///   returns a tuple on success and throws on failure; it does not return nil.
  /// - Throws: `ApiError.udpBind` if none of the attempted ports can be bound.
//  public func bind(_ isWan: Bool, _ publicIp: String, _ requiresHolePunch: Bool, _ holePunchPort: Int, _ publicUdpPort: Int?) -> (UInt16, UInt16)? {
  public func bind(_ packet: Packet) throws -> (UInt16, UInt16)? {
    // Each binding owns a bounded stream. On overflow the oldest queued
    // packet is dropped; disconnect discards queued packets for that binding.
    stopPacketDelivery()
    _socket?.close()
    let (packets, continuation) = AsyncStream<Vita>.makeStream(bufferingPolicy: .bufferingNewest(256))
    _packetContinuation = continuation
    let delegate = _delegate
    _packetTask = Task { @MainActor [weak delegate] in
      for await packet in packets {
        guard !Task.isCancelled, let delegate else { break }
        await delegate.streamProcessor(packet)
      }
    }

    var success               = false
    var portToUse             : UInt16 = 0
    var tries                 = kMaxBindAttempts
    
    // identify the port
    switch (packet.source == .smartlink, packet.requiresHolePunch) {
      
    case (true, true):        // isWan w/hole punch
      portToUse = UInt16(packet.negotiatedHolePunchPort)
      sendPort = UInt16(packet.negotiatedHolePunchPort)
      tries = 1  // isWan w/hole punch
      
    case (true, false):       // isWan
      portToUse = UInt16(packet.publicUdpPort!)
      sendPort = UInt16(packet.publicUdpPort!)
      
    default:                  // local
      portToUse = _receivePort
    }
    
    // Find a UDP port, scan from the default Port Number up looking for an available port
    for _ in 0..<tries {
      do {
        _socket = try DatagramSocket(port: portToUse, queue: _receiveQ)
        success = true
        
      } catch {
        // try the next Port Number
        portToUse += 1
      }
      if success { break }
    }
    
    // was a port bound?
    if success {
      // YES, save the actual port & ip in use
      _receivePort = portToUse
            
      sendPort = portToUse
            
      sendIp = packet.publicIp
      _isBound = true
      
      // a UDP bind has been established
      beginReceiving()
      
      return (_receivePort, sendPort)
      
    } else {
      stopPacketDelivery()
      _socket?.close()
      throw ApiError.udpBind
    }
  }
  
  /// Starts receiving datagrams for the current binding.
  ///
  /// ``bind(_:)`` invokes this method automatically. Calling it again while
  /// reception is active, or before a binding exists, has no effect. Only
  /// successfully decoded VITA packets are submitted for delegate delivery.
  public func beginReceiving() {
    guard let continuation = _packetContinuation else { return }
    _socket?.receive { data, _ in
      if let vita = Vita.decode(from: data) {
        continuation.yield(vita)
      }
    }
  }
  
  /// Ends packet delivery and closes the current socket.
  ///
  /// The delivery stream is finished and its task is cancelled before the
  /// socket is closed. Descriptor closure can complete asynchronously after
  /// this method returns. Each call emits a ``UdpStatusType/didUnBind``
  /// status to the currently registered status stream, even if no socket was
  /// bound.
  public func unbind() {
    _isBound = false
    stopPacketDelivery()
    
    // tell the receive socket to close
    _socket?.close()
    
    _statusStream( UdpStatus(.didUnBind, receivePort: _receivePort, sendPort: sendPort, error: nil ))
  }
  
  /// Sends a datagram to the current ``sendIp`` and ``sendPort``.
  ///
  /// The destination address must be a numeric IPv4 address. If no socket has
  /// been created, the call does nothing. Socket errors are logged and are not
  /// returned to the caller. Successful submission does not guarantee UDP
  /// delivery.
  ///
  /// - Parameter data: The complete datagram payload.
  public func send(_ data: Data) {
    do {
      try _socket?.send(data, host: sendIp, port: sendPort)
    } catch {
      apiLog(.error, "Udp: send failed: \(error)")
    }
  }
  
  /// Encodes and sends a command using ASCII.
  ///
  /// The command is sent as supplied; this method adds no terminator. If it
  /// cannot be encoded as ASCII, no datagram is sent.
  ///
  /// - Parameter command: The command text to send.
  public func send(_ command: String) {
    if let data = command.data(using: String.Encoding.ascii, allowLossyConversion: false) {
      send(data)
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Properties
  
  /// Numeric IPv4 destination address used by subsequent sends.
  ///
  /// A successful binding sets this to the discovery packet's public IP.
  public var sendIp = ""
  /// Destination UDP port used by subsequent sends.
  ///
  /// A successful binding sets this to the selected local binding port.
  public var sendPort: UInt16 = 4991 // default port number
  
  private var _statusStream: (UdpStatus) -> Void = { _ in }
  
  private var _delegate: StreamProcessor?
  private var _packetContinuation: AsyncStream<Vita>.Continuation?
  private var _packetTask: Task<Void, Never>?

  private func stopPacketDelivery() {
    _packetContinuation?.finish()
    _packetContinuation = nil
    _packetTask?.cancel()
    _packetTask = nil
  }
  private var _isBound = false
  private var _receivePort: UInt16 = 0
//  private let _receiveQ = DispatchQueue(label: "UdpStream.ReceiveQ", qos: .userInteractive)
  private let _receiveQ = DispatchQueue(label: "UdpStream.ReceiveQ")
  private var _socket: DatagramSocket?

  private let kMaxBindAttempts = 20
}

// ----------------------------------------------------------------------------
// MARK: - Stream definition extension

extension Udp {
  
  /// Creates a stream for subsequent UDP status events.
  ///
  /// Accessing this property replaces the previous status callback, so only the
  /// most recently created stream receives future events. Previously emitted
  /// statuses are not replayed. The current implementation emits a
  /// ``UdpStatusType/didUnBind`` event from ``unbind()``; bind failures are
  /// thrown and send failures are logged.
  public var statusStream: AsyncStream<UdpStatus> {
    AsyncStream { continuation in
      _statusStream = { status in
        continuation.yield(status)
      }
      continuation.onTermination = { @Sendable _ in
      }
    }
  }
}

// ----------------------------------------------------------------------------
// MARK: - Public structs and enums

/// The kind of UDP status event.
public enum UdpStatusType: Sendable {
  /// The socket was unbound.
  case didUnBind
  /// A binding failed.
  case failedToBind
  /// A receive operation failed.
  case readError
}

/// A UDP status event and the ports associated with it.
///
/// Equality compares the event identifiers, rather than the status fields.
public struct UdpStatus: Identifiable, Equatable, Sendable {
  public static func == (lhs: UdpStatus, rhs: UdpStatus) -> Bool {
    lhs.id == rhs.id
  }

  /// Creates a status event with a new identifier.
  ///
  /// - Parameters:
  ///   - statusType: The type of event.
  ///   - receivePort: The receive port associated with the event.
  ///   - sendPort: The destination port associated with the event.
  ///   - error: The underlying error, when available.
  public init(_ statusType: UdpStatusType, receivePort: UInt16, sendPort: UInt16, error: Error? = nil) {
    self.statusType = statusType
    self.receivePort = receivePort
    self.sendPort = sendPort
    self.error = error
  }

  /// Identifier used to distinguish and compare events.
  public var id = UUID()
  /// The type of event.
  public var statusType: UdpStatusType = .didUnBind
  /// The receive port associated with the event.
  public var receivePort: UInt16 = 0
  /// The destination port associated with the event.
  public var sendPort: UInt16 = 0
  /// The underlying error, if one was supplied.
  public var error: Error?
}
