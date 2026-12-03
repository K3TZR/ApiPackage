//
//  TcpCommand.swift
//  FlexApiFeature/Tcp
//
//  Created by Douglas Adams on 12/24/21.
//

import Foundation
import Network
import Security

/// Manages TCP communication with a radio.
public final class Tcp: @unchecked Sendable {
  private let queue = DispatchQueue(label: "TcpStream.receiveQ")
  private let lock = NSLock()
  private let timeout: Double
  private var delegate: TcpProcessor?
  private var connection: NWConnection?
  private var receiveBuffer = Data()
  private var connectedHost = "0.0.0.0"

  public var interfaceIpAddress: String {
    lock.lock()
    defer { lock.unlock() }
    return connectedHost
  }

  public init(timeout: Double = 0.5) {
    self.timeout = timeout
  }

  public func setDelegate(_ delegate: TcpProcessor) {
    lock.lock()
    self.delegate = delegate
    lock.unlock()
  }

  public func connect(_ packet: Packet) throws {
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
    let newConnection = NWConnection(host: NWEndpoint.Host(packet.publicIp), port: port, using: parameters)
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
      newConnection.cancel()
    }
  }

  public func disconnect() {
    lock.lock()
    let oldConnection = connection
    connection = nil
    receiveBuffer.removeAll()
    lock.unlock()
    oldConnection?.cancel()
  }

  public func send(_ command: String, _ sequenceNumber: Int) {
    lock.lock()
    let current = connection
    lock.unlock()
    current?.send(content: Data(command.utf8), completion: .contentProcessed { error in
      if let error { apiLog(.error, "Tcp: send failed: \(error)") }
    })
  }

  private func receive(from current: NWConnection) {
    current.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self, weak current] data, _, complete, error in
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

public enum TcpStatusType {
  case didConnect
  case didSecure
  case didDisconnect
}

public struct TcpStatus: Identifiable, Equatable {
  public static func == (lhs: TcpStatus, rhs: TcpStatus) -> Bool {
    lhs.id == rhs.id
  }
  
  public init(_ statusType: TcpStatusType, host: String, port: UInt16, error: Error? = nil, reason: String? = nil) {
    self.statusType = statusType
    self.host = host
    self.port = port
    self.error = error
    self.reason = reason
  }
  
  public var id = UUID()
  public var statusType: TcpStatusType = .didDisconnect
  public var host = ""
  public var port: UInt16 = 0
  public var error: Error?
  public var reason: String?
}
