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

/// Serializes ownership of the socket used for local discovery broadcasts.
///
/// The socket receives datagrams on `udpQueue`. Each receive callback starts
/// a task that returns to this actor, which forwards the bytes and sender
/// address to the registered main-actor callback. These tasks are scheduled
/// independently, so the actor does not promise datagram delivery order.
actor ListenerLocalActor {
  private let udpQueue = DispatchQueue(label: "ListenerLocal.udpQ")
  private var udpSocket: DatagramSocket?
  private var onReceiveData: (@MainActor @Sendable (Data, Data) -> Void)?

  /// Binds a reusable IPv4 UDP socket and begins receiving.
  ///
  /// A new socket is bound before the existing socket is closed. If creation
  /// fails, the previous socket remains installed.
  ///
  /// - Parameter port: Local port, representable as a `UInt16`; zero requests
  ///   an ephemeral port from the system.
  /// - Throws: `POSIXError.EINVAL` for a port outside the `UInt16` range, or
  ///   a socket configuration or binding error.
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

  /// Closes the installed socket, if any, and clears the actor's reference.
  ///
  /// Closing an active receive source completes asynchronously. Already
  /// scheduled receive tasks can still reach the callback after this returns.
  func stop() {
    udpSocket?.close()
    udpSocket = nil
    apiLog(.debug, "Local Listener: socket CLOSED")
  }

  /// Forwards one received datagram and its raw sender address to the callback.
  ///
  /// The callback runs on the main actor. If none is registered, the datagram
  /// is ignored.
  private func didReceive(data: Data, address: Data) async {
    await onReceiveData?(data, address)
  }

  /// Replaces the callback used for subsequently forwarded datagrams.
  ///
  /// Pass nil to stop forwarding. The callback accepts the datagram bytes and
  /// the raw socket address returned by the socket.
  func setOnReceiveData(_ closure: (@MainActor @Sendable (Data, Data) -> Void)?) {
    onReceiveData = closure
  }
}

/// Receives local IPv4 discovery broadcasts from Flex radios.
///
/// Call ``start(port:)`` to bind a reusable UDP socket and ``stop()`` to
/// close it. Socket ownership is isolated to an internal actor. Datagram
/// callbacks are forwarded to the main actor, where this listener decodes
/// VITA packets and sends discovery properties to its ``ApiModel``.
///
/// Only packets identified as discovery packets are processed. Structured
/// discovery parsing skips malformed fields; if parsing throws, the listener
/// falls back to the legacy text parser. Invalid VITA and non-discovery
/// datagrams are logged and ignored.
///
/// Initialization schedules callback registration asynchronously; it does not
/// wait for that registration or begin listening. Datagrams received before
/// registration may be ignored. Stopping closes the socket but does not cancel
/// processing already scheduled on the main actor.
@MainActor
public final class ListenerLocal: NSObject, ObservableObject {

  // ----------------------------------------------------------------------------
  // MARK: - Initialization

  /// Creates a listener associated with an API model.
  ///
  /// This initializer schedules registration of the receive callback but does
  /// not bind a socket. The `port` argument is currently unused; supply the
  /// listening port to ``start(port:)``.
  ///
  /// - Parameters:
  ///   - apiModel: Model that receives parsed local discovery information.
  ///   - port: Currently unused initialization argument.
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

  /// Schedules callback removal and socket closure when the listener is released.
  deinit {
    let actor = socketActor
    Task.detached {
      await actor.setOnReceiveData(nil)
      await actor.stop()
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public API

  /// Binds a reusable IPv4 UDP socket and starts receiving discovery datagrams.
  ///
  /// A successful call replaces the previous socket. A failed binding leaves
  /// the previous socket in place. Starting the socket does not wait for the
  /// callback-registration task created during initialization.
  ///
  /// - Parameter port: Local port in the `UInt16` range. Zero lets the system
  ///   select a port; this API does not expose the assigned port.
  /// - Throws: `POSIXError.EINVAL` for an out-of-range port, or an error
  ///   creating, configuring, or binding the socket.
  public func start(port: Int) async throws {
    try await socketActor.start(port: port)
  }

  /// Requests closure of the current socket.
  ///
  /// The operation returns after the socket actor has cancelled the receive
  /// source. Descriptor closure and work already scheduled for received
  /// datagrams may complete afterward. Calling this without a socket is safe.
  public func stop() async {
    await socketActor.stop()
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private

  nonisolated private let _api: ApiModel

  private let socketActor: ListenerLocalActor

  /// Decodes and forwards a received discovery datagram on the main actor.
  ///
  /// The structured parser uses non-strict mode. On a parsing error, the
  /// payload is decoded as UTF-8 with replacement for invalid bytes and passed
  /// to the legacy key/value parser. Both paths schedule a call to the model
  /// with the original datagram. A VITA decoding failure or a non-discovery
  /// packet is logged and does not reach the model.
  ///
  /// - Parameter data: One raw UDP datagram.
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
        // Lossy decoding preserves the legacy fallback for malformed UTF-8.
        // swiftlint:disable:next optional_data_string_conversion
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
