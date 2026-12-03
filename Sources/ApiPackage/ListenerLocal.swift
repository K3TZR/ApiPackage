//
//  LocalListener.swift
//  ApiPackage
//
//  Created by Douglas Adams on 10/28/21
//  Copyright © 2021 Douglas Adams. All rights reserved.
//
//  Modernized December 2025 for improved concurrency and error handling.
//

import Foundation

/// Owns the socket used for local discovery broadcasts.
actor ListenerLocalActor {
  private let udpQueue = DispatchQueue(label: "ListenerLocal.udpQ")
  private var udpSocket: DatagramSocket?
  private var onReceiveData: (@MainActor @Sendable (Data, Data) -> Void)?

  func start(port: Int) throws {
    guard let port = UInt16(exactly: port) else { throw POSIXError(.EINVAL) }
    let socket = try DatagramSocket(port: port, reusePort: true, queue: udpQueue)
    udpSocket?.close()
    udpSocket = socket
    socket.receive { [weak self] data, address in
      Task { await self?.didReceive(data: data, address: address) }
    }
    apiLog(.debug, "Local Listener: socket bound to port <\(port)>")
  }

  func stop() {
    udpSocket?.close()
    udpSocket = nil
    apiLog(.debug, "Local Listener: socket CLOSED")
  }

  private func didReceive(data: Data, address: Data) async {
    await onReceiveData?(data, address)
  }

  func setOnReceiveData(_ closure: (@MainActor @Sendable (Data, Data) -> Void)?) {
    onReceiveData = closure
  }
}

/// Listener implementation that listens for UDP broadcasts from a Flex6000 Radio.
///
/// This class wraps ListenerLocalActor to manage the UDP socket on a background queue,
/// while exposing async/throwing APIs and publishing received data processing on the main actor.
@MainActor
public final class ListenerLocal: NSObject, ObservableObject {
  
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Creates a ListenerLocal instance bound to the given ApiModel.
  /// - Parameter apiModel: The ApiModel instance to send processed data to.
  public init(_ apiModel: ApiModel, port: Int) {
    self._api = apiModel
    self.socketActor = ListenerLocalActor()
    super.init()
    
    Task { [weak self] in
      guard let self = self else { return }
      await self.socketActor.setOnReceiveData { [weak self] data, _ in
        self?.handleReceivedData(data)
      }
    }
  }
  
  deinit {
    let actor = socketActor
    Task.detached {
      await actor.setOnReceiveData(nil)
      await actor.stop()
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Public API
  
  /// Starts listening on the specified UDP port.
  ///
  /// - Parameter port: The UDP port to bind and listen on.
  /// - Throws: Errors if binding or starting reception fails.
  public func start(port: Int) async throws {
    try await socketActor.start(port: port)
  }
  
  /// Stops listening and closes the UDP socket.
  public func stop() async {
    await socketActor.stop()
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private
  
  nonisolated private let _api: ApiModel
  
  private let socketActor: ListenerLocalActor
  
  /// Handles data received from the UDP socket.
  /// Decodes VITA packets, validates them, and sends discovery packets to the ApiModel.
  /// - Parameter data: The raw Data received from the socket.
  private func handleReceivedData(_ data: Data) {
    do {
      let vita = try Vita.decodeThrowing(from: data)
      guard vita.isDiscoveryPacket() else {
        apiLog(.error, "Local Listener: not a Discovery packet")
        return
      }
      // Prefer structured parsing; fall back to legacy only if parsing fails
      do {
        let properties = try vita.parseDiscoveryProperties(strict: false)
        Task { await MainActor.run { self._api.process(.local, properties, data) } }
      } catch {
        apiLog(.error, "Local Listener: discovery payload parse failed: \(error)")
        // Fallback legacy parsing to avoid dropping packets in production
        let fallbackString = String(decoding: vita.payloadData, as: UTF8.self)
          .trimmingCharacters(in: .controlCharacters)
          .trimmingCharacters(in: CharacterSet(charactersIn: "\0"))
        let properties = fallbackString.keyValuesArray()
        Task { await MainActor.run { self._api.process(.local, properties, data) } }
      }
    } catch {
      apiLog(.error, "Local Listener: Vita decode failed: \(error)")
    }
  }
}

