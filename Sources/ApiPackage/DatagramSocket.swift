import Darwin
import Dispatch
import Foundation

/// A nonblocking IPv4 UDP socket bound to all local interfaces.
///
/// The socket uses the same bound descriptor for receiving and sending, so
/// outbound datagrams use the bound source port. It accepts datagrams from any
/// sender; it does not establish a connection to a particular peer.
///
/// Call ``receive(_:)`` once to start delivery, and call ``close()`` when the
/// socket is no longer needed. Deinitialization also closes it.
///
/// The socket protects its lifecycle and sends with a lock. Its unchecked
/// `Sendable` conformance relies on that synchronization and on the dispatch
/// source serializing its own event and cancellation handlers. Supply a serial
/// queue when packet handlers must execute in order. The handler itself must be
/// safe to invoke on the supplied queue.
final class DatagramSocket: @unchecked Sendable {
    private let fileDescriptor: Int32
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var source: DispatchSourceRead?
    private var closed = false

    /// Creates and binds a nonblocking UDP socket.
    ///
    /// - Parameters:
    ///   - port: Local port in host byte order. Pass zero to let the system
    ///     choose a port.
    ///   - reusePort: Whether to enable `SO_REUSEPORT` before binding.
    ///   - queue: Queue on which received datagrams and the source's
    ///     cancellation handler are delivered.
    /// - Throws: A `POSIXError` if socket creation, configuration, or binding
    ///   fails. The descriptor is closed before an initialization error returns.
    init(port: UInt16, reusePort: Bool = false, queue: DispatchQueue) throws {
        self.queue = queue
        let socket = Darwin.socket(AF_INET, SOCK_DGRAM, 0)
        guard socket >= 0 else { throw Self.error() }
        do {
            if reusePort {
                var enabled: Int32 = 1
                guard setsockopt(
                    socket, SOL_SOCKET, SO_REUSEPORT, &enabled, socklen_t(MemoryLayout<Int32>.size)
                ) == 0 else {
                    throw Self.error()
                }
            }
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = port.bigEndian
            address.sin_addr = in_addr(s_addr: in_addr_t(INADDR_ANY))
            let result = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.bind(socket, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            guard result == 0 else { throw Self.error() }
            guard fcntl(socket, F_SETFL, O_NONBLOCK) == 0 else { throw Self.error() }
        } catch {
            Darwin.close(socket)
            throw error
        }
        fileDescriptor = socket
    }

    /// Starts receiving datagrams on the queue supplied at initialization.
    ///
    /// Each invocation receives the complete datagram and the sender's raw
    /// socket address, respectively. The address is a byte copy of the
    /// `sockaddr` returned by `recvfrom`, with its reported length. A zero-byte
    /// datagram is delivered as empty `Data`.
    ///
    /// The read handler processes up to 64 datagrams per dispatch event and
    /// stops that pass when `recvfrom` returns an error. Receive errors are not
    /// reported to the caller. Calling this method after receiving has started
    /// or after the socket is closed has no effect; it does not replace the
    /// existing handler.
    ///
    /// - Parameter handler: A sendable closure called for each datagram. It
    ///   runs on the supplied queue and should return promptly.
    func receive(_ handler: @escaping @Sendable (Data, Data) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        guard !closed, source == nil else { return }
        let descriptor = fileDescriptor
        let reader = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        reader.setEventHandler {
            // Yield to cancellation and other work during sustained traffic.
            for _ in 0..<64 {
                var bytes = [UInt8](repeating: 0, count: 65535)
                var address = sockaddr_storage()
                var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
                let count = withUnsafeMutablePointer(to: &address) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        recvfrom(descriptor, &bytes, bytes.count, 0, $0, &length)
                    }
                }
                guard count >= 0 else { break }
                let addressData = withUnsafeBytes(of: &address) { Data($0.prefix(Int(length))) }
                handler(Data(bytes.prefix(count)), addressData)
            }
        }
        let socketLock = lock
        reader.setCancelHandler {
            socketLock.lock()
            Darwin.close(descriptor)
            socketLock.unlock()
        }
        source = reader
        reader.resume()
    }

    /// Sends one datagram from this socket's bound local port.
    ///
    /// - Parameters:
    ///   - data: The datagram payload.
    ///   - host: A numeric IPv4 address, such as `192.0.2.1`. Hostnames and
    ///     IPv6 addresses are not resolved or accepted.
    ///   - port: Destination port in host byte order.
    /// - Throws: `POSIXError.EINVAL` for an invalid address, `POSIXError.EBADF`
    ///   after closure, or a POSIX error if `sendto` fails.
    ///
    /// Successful return means the system accepted the datagram; UDP does not
    /// guarantee delivery to the destination.
    func send(_ data: Data, host: String, port: UInt16) throws {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        guard host.withCString({ inet_pton(AF_INET, $0, &address.sin_addr) }) == 1 else {
            throw POSIXError(.EINVAL)
        }
        lock.lock()
        defer { lock.unlock() }
        guard !closed else { throw POSIXError(.EBADF) }
        let result = data.withUnsafeBytes { bytes in
            withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(
                        fileDescriptor, bytes.baseAddress, bytes.count, 0, $0,
                        socklen_t(MemoryLayout<sockaddr_in>.size)
                    )
                }
            }
        }
        guard result >= 0 else { throw Self.error() }
    }

    /// Stops the socket and prevents future sends or receive registration.
    ///
    /// This operation is idempotent. If receiving was started, it cancels the
    /// dispatch source; the descriptor is closed asynchronously by the source's
    /// cancellation handler after any executing handler finishes. Consequently,
    /// a receive callback already in progress may finish after this method
    /// returns, and immediate rebinding to the same port may need to wait for
    /// descriptor closure. Without a receive source, the descriptor closes
    /// synchronously.
    func close() {
        lock.lock()
        defer { lock.unlock() }
        guard !closed else { return }
        closed = true
        if let source {
            source.cancel()
            self.source = nil
        } else {
            Darwin.close(fileDescriptor)
        }
    }

    deinit { close() }

    private static func error() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
