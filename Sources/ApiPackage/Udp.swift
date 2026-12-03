//
//  UdpStream.swift
//  FlexApiFeature/Udp
//
//  Created by Douglas Adams on 8/15/15.
//

import Foundation

///  UDP Stream Class implementation
///      manages all Udp communication with a Radio
@MainActor
public final class Udp: NSObject {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  public init(receivePort: UInt16 = 4991) {
    _receivePort = receivePort
    super.init()
  }
    
  public func setDelegate(_ delegate: StreamProcessor) {
    _delegate = delegate
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Public methods
  
  /// Bind to a UDP Port
  /// - Parameters:
  ///   - isWan: Local/Wan flag
  ///   - publicIp: IP Address string
  ///   - requiresHolePunch: HolePunch flag
  ///   - holePunchPort: port number
  ///   - publicUdpPort: port number
  /// - Returns: receivePort, sendPort tuple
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
  
  /// Begin receiving UDP data
  public func beginReceiving() {
    guard let continuation = _packetContinuation else { return }
    _socket?.receive { data, _ in
      if let vita = Vita.decode(from: data) {
        continuation.yield(vita)
      }
    }
  }
  
  /// Unbind from the UDP port
  public func unbind() {
    _isBound = false
    stopPacketDelivery()
    
    // tell the receive socket to close
    _socket?.close()
    
    _statusStream( UdpStatus(.didUnBind, receivePort: _receivePort, sendPort: sendPort, error: nil ))
  }
  
  /// Send Data to the Radio using UDP on the current ip & port
  /// - Parameters:
  ///   - data: data to send encoded as a Data
  public func send(_ data: Data) {
    do {
      try _socket?.send(data, host: sendIp, port: sendPort)
    } catch {
      apiLog(.error, "Udp: send failed: \(error)")
    }
  }
  
  /// Send a command String (as Data) to the Radio using UDP on the current ip & port
  /// - Parameters:
  ///   - data: data to send encoded as a Data
  public func send(_ command: String) {
    if let data = command.data(using: String.Encoding.ascii, allowLossyConversion: false) {
      send(data)
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Properties
  
  public var sendIp = ""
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
  
  /// A stream of UDP status changes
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

public enum UdpStatusType: Sendable {
  case didUnBind
  case failedToBind
  case readError
}

public struct UdpStatus: Identifiable, Equatable, Sendable {
  public static func == (lhs: UdpStatus, rhs: UdpStatus) -> Bool {
    lhs.id == rhs.id
  }

  public init(_ statusType: UdpStatusType, receivePort: UInt16, sendPort: UInt16, error: Error? = nil) {
    self.statusType = statusType
    self.receivePort = receivePort
    self.sendPort = sendPort
    self.error = error
  }

  public var id = UUID()
  public var statusType: UdpStatusType = .didUnBind
  public var receivePort: UInt16 = 0
  public var sendPort: UInt16 = 0
  public var error: Error?
}
