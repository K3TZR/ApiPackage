import Darwin
import Dispatch
import Foundation

/// A bound IPv4 datagram socket with a serial receive queue.
final class DatagramSocket: @unchecked Sendable {
    private let fd: Int32
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var source: DispatchSourceRead?
    private var closed = false

    init(port: UInt16, reusePort: Bool = false, queue: DispatchQueue) throws {
        self.queue = queue
        let socket = Darwin.socket(AF_INET, SOCK_DGRAM, 0)
        guard socket >= 0 else { throw Self.error() }
        do {
            if reusePort {
                var enabled: Int32 = 1
                guard setsockopt(socket, SOL_SOCKET, SO_REUSEPORT, &enabled, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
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
        fd = socket
    }

    func receive(_ handler: @escaping @Sendable (Data, Data) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        guard !closed, source == nil else { return }
        let descriptor = fd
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
                    sendto(fd, bytes.baseAddress, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard result >= 0 else { throw Self.error() }
    }

    func close() {
        lock.lock()
        defer { lock.unlock() }
        guard !closed else { return }
        closed = true
        if let source {
            source.cancel()
            self.source = nil
        } else {
            Darwin.close(fd)
        }
    }

    deinit { close() }

    private static func error() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
