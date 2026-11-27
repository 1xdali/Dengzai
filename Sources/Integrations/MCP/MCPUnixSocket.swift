import Darwin
import Foundation

/// NDJSON frames with a size cap; sockets also have a total read deadline.
struct MCPLineReader {
    let fd: Int32
    private var buffered = Data()
    init(fd: Int32) { self.fd = fd }

    mutating func line(timeout: TimeInterval? = nil) -> Data? {
        let deadline = timeout.map { ProcessInfo.processInfo.systemUptime + $0 }
        var bytes = [UInt8](repeating: 0, count: 4096)
        while true {
            if let newline = buffered.firstIndex(of: 10) {
                guard newline - buffered.startIndex <= DengzaiMCP.maxBytes else { return nil }
                let result = Data(buffered[..<newline])
                buffered.removeSubrange(...newline)
                return result
            }
            guard buffered.count <= DengzaiMCP.maxBytes else { return nil }
            if let deadline {
                let remaining = deadline - ProcessInfo.processInfo.systemUptime
                guard remaining > 0 else { return nil }
                var event = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
                guard poll(&event, 1, Int32(ceil(remaining * 1000))) > 0 else { return nil }
            }
            let count = read(fd, &bytes, bytes.count)
            if count < 0 && errno == EINTR { continue }
            guard count > 0 else { return nil }
            buffered.append(contentsOf: bytes.prefix(count))
        }
    }
}

/// Owner-only directory, same-UID peers, no TCP listener. One request per connection.
final class MCPUnixSocket {
    private let source: DispatchSourceRead

    private static var directory: String? {
        // Resolve the login user's temp directory independently of a client's TMPDIR.
        let length = confstr(_CS_DARWIN_USER_TEMP_DIR, nil, 0)
        guard length > 0 else { return nil }
        var path = [CChar](repeating: 0, count: length)
        guard confstr(_CS_DARWIN_USER_TEMP_DIR, &path, length) == length else { return nil }
        return URL(fileURLWithPath: String(cString: path), isDirectory: true).appendingPathComponent("dengzai-mcp").path
    }

    private static func address(create: Bool) -> (path: String, socket: sockaddr_un)? {
        guard let directory = self.directory else { return nil }
        if create && mkdir(directory, 0o700) != 0 && errno != EEXIST { return nil }
        var info = stat()
        guard lstat(directory, &info) == 0, info.st_uid == geteuid(),
              info.st_mode & S_IFMT == S_IFDIR, info.st_mode & 0o777 == 0o700 else { return nil }
        let path = directory + "/app.sock"
        var address = sockaddr_un()
        let bytes = path.utf8CString
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes.map { UInt8(bitPattern: $0) }) }
        return (path, address)
    }

    private static func withAddress<T>(_ address: inout sockaddr_un, _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
        withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    private static func peerIsOwner(_ fd: Int32) -> Bool {
        var user: uid_t = 0, group: gid_t = 0
        return getpeereid(fd, &user, &group) == 0 && user == geteuid()
    }

    private static func writeFrame<T: Encodable>(_ value: T, to fd: Int32) -> Bool {
        var noSignal: Int32 = 1
        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        guard setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size)) == 0,
              setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0,
              var data = try? JSONEncoder().encode(value), data.count <= DengzaiMCP.maxBytes else { return false }
        data.append(10)
        return data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return false }
            var sent = 0
            while sent < bytes.count {
                let count = Darwin.write(fd, base.advanced(by: sent), bytes.count - sent)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { return false }
                sent += count
            }
            return true
        }
    }

    init?(handle: @escaping @MainActor (DengzaiMCP.Call) async -> DengzaiMCP.Result) {
        guard var endpoint = Self.address(create: true) else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        // The App's instance lock is already held. Remove only an owned stale socket.
        var info = stat()
        if lstat(endpoint.path, &info) == 0 {
            guard info.st_uid == geteuid(), info.st_mode & S_IFMT == S_IFSOCK, unlink(endpoint.path) == 0 else { close(fd); return nil }
        }
        guard Self.withAddress(&endpoint.socket, { bind(fd, $0, $1) }) == 0 else { close(fd); return nil }
        let path = endpoint.path
        guard chmod(path, 0o600) == 0, listen(fd, 8) == 0, fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else {
            close(fd); unlink(path); return nil
        }
        let queue = DispatchQueue(label: "local.dali.dengzai.mcp", qos: .utility)
        let clients = DispatchQueue(label: "local.dali.dengzai.mcp.clients", qos: .utility, attributes: .concurrent)
        let slots = DispatchSemaphore(value: 8)
        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler {
            let client = accept(fd, nil, nil)
            guard client >= 0 else { return }
            guard Self.peerIsOwner(client), fcntl(client, F_SETFL, 0) == 0 else { close(client); return }
            guard slots.wait(timeout: .now()) == .success else {
                // A new connection's send buffer is empty; never wait on the accept queue.
                if fcntl(client, F_SETFL, O_NONBLOCK) == 0 {
                    _ = Self.writeFrame(DengzaiMCP.Result(status: "busy", message: L("灯仔正在处理其他请求，请稍后再试。")), to: client)
                }
                close(client)
                return
            }
            clients.async {
                var reader = MCPLineReader(fd: client)
                guard let data = reader.line(timeout: 1), let call = try? JSONDecoder().decode(DengzaiMCP.Call.self, from: data),
                      call.tool != nil else {
                    close(client)
                    slots.signal()
                    return
                }
                Task { @MainActor in
                    let reply = await handle(call)
                    clients.async {
                        _ = Self.writeFrame(reply, to: client)
                        close(client)
                        slots.signal()
                    }
                }
            }
        }
        source.setCancelHandler { close(fd); unlink(path) }
        source.resume()
    }

    deinit { source.cancel() }

    static func call(_ call: DengzaiMCP.Call) -> DengzaiMCP.Result {
        let unavailable = DengzaiMCP.Result(status: "unavailable", message: "无法连接灯仔。请打开灯仔后重试。 / Open Dengzai and retry.")
        guard var endpoint = address(create: false) else { return unavailable }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return unavailable }
        defer { close(fd) }
        // A full listener backlog should fail quickly rather than block the AI client.
        guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0,
              withAddress(&endpoint.socket, { connect(fd, $0, $1) }) == 0,
              peerIsOwner(fd), fcntl(fd, F_SETFL, 0) == 0, writeFrame(call, to: fd) else { return unavailable }
        var reader = MCPLineReader(fd: fd)
        guard let bytes = reader.line(timeout: call.tool?.responseTimeout ?? 4), let result = try? JSONDecoder().decode(DengzaiMCP.Result.self, from: bytes) else {
            return .init(status: "no_response", message: "灯仔没有回复，操作是否完成未知。 / No reply from Dengzai; the outcome is unknown.")
        }
        return result
    }
}
