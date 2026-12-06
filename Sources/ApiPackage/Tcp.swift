//
//  TcpCommand.swift
//  FlexApiFeature/Tcp
//
//  Created by Douglas Adams on 12/24/21.
//

import Foundation
import Network
import Security

/// Manages an IPv4 TCP connection to a radio and delivers newline-framed input.
///
/// Set a ``TcpProcessor`` delegate, then call ``connect(_:)`` with the
/// radio's discovery packet. Connection establishment is asynchronous. Once
/// ready, the connection reads bytes on a private serial queue, buffers partial
/// lines, and delivers complete ASCII lines to the delegate. The line feed is
/// removed; other characters, including a preceding carriage return, remain.
/// Lines that cannot be decoded as ASCII are discarded.
///
/// SmartLink connections use TLS. The current TLS verification callback accepts
/// the radio certificate without validating it. Local connections use plain TCP.
///
/// A lock protects the stored connection, delegate reference, receive buffer,
/// and reported host. The unchecked `Sendable` conformance relies on that
/// synchronization. Delegate methods run on the private receive queue, outside
/// the lock; delegates must handle any required synchronization themselves.
public final class Tcp: @unchecked Sendable {
  private let queue = DispatchQueue(label: "TcpStream.receiveQ")
  private let lock = NSLock()
  private let timeout: Double
  private var delegate: TcpProcessor?
  private var connection: NWConnection?
  private var receiveBuffer = Data()
  private var connectedHost = "0.0.0.0"

  /// The discovery packet's remote IP address from the most recently ready
  /// connection, or `0.0.0.0` before one becomes ready.
  ///
  /// Despite the property name, this is the packet's public IP, not the
  /// connection's local interface address. Disconnecting does not clear it.
  public var interfaceIpAddress: String {
    lock.lock()
    defer { lock.unlock() }
    return connectedHost
  }

  /// Creates a TCP manager without starting a connection.
  ///
  /// - Parameter timeout: Delay in seconds before cancelling a connection that
  ///   has not reached the ready state. The default is 8 seconds.
  public init(timeout: Double = 8) {
    self.timeout = timeout
  }

  /// Sets the recipient of subsequently delivered input lines.
  ///
  /// The manager retains the delegate. Calls to the delegate occur on the
  /// private receive queue and are made outside the manager's lock.
  ///
  /// - Parameter delegate: The processor that receives decoded lines.
  public func setDelegate(_ delegate: TcpProcessor) {
    lock.lock()
    self.delegate = delegate
    lock.unlock()
  }

  /// Starts a connection to the radio described by a discovery packet.
  ///
  /// A local connection uses the packet's `port`. A SmartLink connection uses
  /// `publicTlsPort`, or `negotiatedHolePunchPort` when hole punching is
  /// required. For hole punching, the requested local endpoint uses
  /// `localInterfaceIP` and the negotiated port. Connections require IPv4.
  ///
  /// Once the packet has passed synchronous validation, this method replaces
  /// and cancels any previous connection, clears buffered input, and starts the
  /// new connection. Returning does not mean the connection is ready. Later
  /// connection failures are logged; a connection that has not become ready
  /// by the configured timeout is cancelled.
  ///
  /// - Parameter packet: Radio address, port, and connection-mode information.
  /// - Throws: `POSIXError.EINVAL` if the selected port is invalid, a required
  ///   SmartLink TLS port is absent, or a hole-punch local IP is `0.0.0.0`.
  public func connect(_ packet: Packet) throws {
    let newConnection = try makeConnection(for: packet)
    lock.lock()
    let oldConnection = connection
    connection = newConnection
    receiveBuffer.removeAll()
    lock.unlock()
    oldConnection?.cancel()
    newConnection.stateUpdateHandler = { [weak self, weak newConnection] state in
      guard let self, let newConnection else { return }
      switch state {
      case .ready:
        self.lock.lock()
        guard self.connection === newConnection else { self.lock.unlock(); return }
        self.connectedHost = packet.publicIp
        self.lock.unlock()
        self.receive(from: newConnection)
      case .waiting(let error):
        apiLog(.debug, "Tcp: connection waiting: \(error)")
      case .failed(let error):
        apiLog(.error, "Tcp: connection failed: \(error)")
      default:
        break
      }
    }
    newConnection.start(queue: queue)
    queue.asyncAfter(deadline: .now() + timeout) { [weak newConnection] in
      guard let newConnection else { return }
      if case .ready = newConnection.state { return }
      apiLog(.debug, "Tcp: connection timed out")
      newConnection.cancel()
    }
  }

  private func makeConnection(for packet: Packet) throws -> NWConnection {
    let isWan = packet.source == .smartlink
    let portNumber: Int
    if isWan && packet.requiresHolePunch {
      guard packet.localInterfaceIP != "0.0.0.0" else { throw POSIXError(.EINVAL) }
      portNumber = packet.negotiatedHolePunchPort
    } else if isWan {
      guard let port = packet.publicTlsPort else { throw POSIXError(.EINVAL) }
      portNumber = port
    } else {
      portNumber = packet.port
    }
    guard let rawPort = UInt16(exactly: portNumber), let port = NWEndpoint.Port(rawValue: rawPort) else {
      throw POSIXError(.EINVAL)
    }

    let parameters: NWParameters
    if isWan {
      let tls = NWProtocolTLS.Options()
      // Radio TLS historically accepts the radio's certificate without validation.
      sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { _, _, completion in
        completion(true)
      }, queue)
      parameters = NWParameters(tls: tls)
    } else {
      parameters = .tcp
    }
    (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
    if isWan && packet.requiresHolePunch {
      parameters.requiredLocalEndpoint = .hostPort(host: NWEndpoint.Host(packet.localInterfaceIP), port: port)
    }
    return NWConnection(host: NWEndpoint.Host(packet.publicIp), port: port, using: parameters)
  }

  /// Cancels the current connection and discards buffered partial input.
  ///
  /// Calling this method without a current connection has no effect. Lines
  /// already extracted for a delegate call may still be delivered.
  public func disconnect() {
    lock.lock()
    let oldConnection = connection
    connection = nil
    receiveBuffer.removeAll()
    lock.unlock()
    oldConnection?.cancel()
  }

  /// Sends a UTF-8 command on the current connection.
  ///
  /// The command is sent exactly as supplied; no newline or sequence number
  /// is appended. If there is no current connection, the call does nothing.
  /// Asynchronous send errors are logged, not returned to the caller.
  ///
  /// - Parameters:
  ///   - command: Command text to encode as UTF-8.
  ///   - sequenceNumber: Sequence number supplied by the caller. The current
  ///     implementation does not use this value.
  public func send(_ command: String, _ sequenceNumber: Int) {
    lock.lock()
    let current = connection
    lock.unlock()
    current?.send(content: Data(command.utf8), completion: .contentProcessed { error in
      if let error { apiLog(.error, "Tcp: send failed: \(error)") }
    })
  }

  /// Reads chunks until the connection ends or fails, preserving partial lines.
  ///
  /// Each callback checks that the connection is still current before changing
  /// the shared buffer. Complete lines and the delegate reference are copied
  /// under the lock; delegate calls occur after the lock is released.
  private func receive(from current: NWConnection) {
    current.receive(
      minimumIncompleteLength: 1, maximumLength: 65536
    ) { [weak self, weak current] data, _, complete, error in
      guard let self, let current else { return }
      self.lock.lock()
      guard self.connection === current else { self.lock.unlock(); return }
      if let data { self.receiveBuffer.append(data) }
      var lines: [String] = []
      while let end = self.receiveBuffer.firstIndex(of: 10) {
        if let line = String(data: self.receiveBuffer.prefix(upTo: end), encoding: .ascii) {
          lines.append(line)
        }
        self.receiveBuffer.removeSubrange(...end)
      }
      let delegate = self.delegate
      self.lock.unlock()
      for line in lines { delegate?.tcpProcessor(line, isInput: true) }
      if let error { apiLog(.error, "Tcp: receive failed: \(error)") }
      if !complete && error == nil { self.receive(from: current) }
    }
  }
}

// ----------------------------------------------------------------------------
// MARK: - Public structs and enums

/// Kinds of TCP connection status represented by ``TcpStatus``.
///
/// The current ``Tcp`` implementation does not publish these status values.
public enum TcpStatusType {
  /// A TCP connection was established.
  case didConnect
  /// A TLS connection was secured.
  case didSecure
  /// A connection was disconnected.
  case didDisconnect
}

/// A TCP status value with optional error and reason details.
///
/// Equality compares the unique identifiers rather than the status fields.
/// The current ``Tcp`` implementation does not emit these values.
public struct TcpStatus: Identifiable, Equatable {
  public static func == (lhs: TcpStatus, rhs: TcpStatus) -> Bool {
    lhs.id == rhs.id
  }

  /// Creates a status value with a new identifier.
  ///
  /// - Parameters:
  ///   - statusType: The connection event.
  ///   - host: The host associated with the event.
  ///   - port: The port associated with the event.
  ///   - error: An underlying error, if available.
  ///   - reason: Additional context, if available.
  public init(_ statusType: TcpStatusType, host: String, port: UInt16, error: Error? = nil, reason: String? = nil) {
    self.statusType = statusType
    self.host = host
    self.port = port
    self.error = error
    self.reason = reason
  }

  /// Identifier used to distinguish and compare status values.
  public var id = UUID()
  /// The connection event.
  public var statusType: TcpStatusType = .didDisconnect
  /// The host associated with the event.
  public var host = ""
  /// The port associated with the event.
  public var port: UInt16 = 0
  /// The underlying error, if supplied.
  public var error: Error?
  /// Additional context, if supplied.
  public var reason: String?
}
