import Foundation
import Network

public final class LocalEventServer: @unchecked Sendable {
    private let port: UInt16
    private let queue = DispatchQueue(label: "com.tastierino.localserver", qos: .userInitiated)
    private let lock = NSLock()
    private var listener: NWListener?
    private var _isRunning = false
    private var _onEvent: (@Sendable (IncomingProviderEvent) -> Void)?
    private var _onControlRequest: (@Sendable (String, String, Data) -> (String, String))?

    public var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isRunning
    }

    public var boundPort: UInt16 {
        lock.lock()
        let current = listener?.port?.rawValue
        lock.unlock()
        return current ?? port
    }

    public var onEvent: (@Sendable (IncomingProviderEvent) -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _onEvent
        }
        set {
            lock.lock()
            _onEvent = newValue
            lock.unlock()
        }
    }

    public var onControlRequest: (@Sendable (String, String, Data) -> (String, String))? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _onControlRequest
        }
        set {
            lock.lock()
            _onControlRequest = newValue
            lock.unlock()
        }
    }

    public init(port: UInt16 = 47321) {
        self.port = port
    }

    deinit {
        stop()
    }

    public func start() throws {
        lock.lock()
        if listener != nil {
            lock.unlock()
            return
        }
        lock.unlock()

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        if let nwPort = NWEndpoint.Port(rawValue: port) {
            params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: nwPort)
        }

        let newListener = try NWListener(using: params)
        newListener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            self.lock.lock()
            switch state {
            case .ready:
                self._isRunning = true
            case .failed, .cancelled:
                self._isRunning = false
            default:
                break
            }
            self.lock.unlock()
        }

        newListener.newConnectionHandler = { [weak self] connection in
            self?.handleConnection(connection)
        }

        lock.lock()
        self.listener = newListener
        lock.unlock()

        newListener.start(queue: queue)
    }

    public func stop() {
        lock.lock()
        let current = listener
        listener = nil
        _isRunning = false
        lock.unlock()
        current?.cancel()
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        receiveHTTPRequest(on: connection, accumulated: Data())
    }

    private func receiveHTTPRequest(on connection: NWConnection, accumulated: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            if error != nil {
                connection.cancel()
                return
            }

            var buffer = accumulated
            if let data {
                buffer.append(data)
            }

            if let separatorRange = buffer.range(of: Data("\r\n\r\n".utf8)) {
                let headerData = buffer[..<separatorRange.lowerBound]
                let bodyStart = separatorRange.upperBound
                let headerString = String(data: headerData, encoding: .utf8) ?? ""
                let contentLength = Self.parseContentLength(headerString)
                let bodyLength = buffer.count - bodyStart

                if bodyLength >= contentLength || isComplete {
                    let bodyData = Data(buffer[bodyStart..<min(bodyStart + max(contentLength, 0), buffer.count)])
                    let response = self.processRequest(headerString: headerString, body: bodyData)
                    self.sendResponse(response, on: connection)
                    return
                }
            }

            if isComplete {
                self.sendResponse(Self.httpResponse(status: "400 Bad Request", body: #"{"error":"incomplete request"}"#), on: connection)
                return
            }

            self.receiveHTTPRequest(on: connection, accumulated: buffer)
        }
    }

    private func processRequest(headerString: String, body: Data) -> Data {
        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            return Self.httpResponse(status: "400 Bad Request", body: #"{"error":"empty request"}"#)
        }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else {
            return Self.httpResponse(status: "400 Bad Request", body: #"{"error":"malformed request line"}"#)
        }
        let method = String(parts[0]).uppercased()
        let path = String(parts[1])

        if method == "GET" && path == "/v1/health" {
            return Self.httpResponse(
                status: "200 OK",
                body: #"{"status":"ok","version":"\#(AppVersion.current)"}"#
            )
        }

        if method == "POST" && path == "/v1/events" {
            do {
                let event = try JSONDecoder().decode(IncomingProviderEvent.self, from: body)
                TastierinoLogger.shared.log(.server, "POST /v1/events provider=\(event.provider.rawValue) session=\(event.sessionId) state=\(event.state)")
                let callback = onEvent
                callback?(event)
                return Self.httpResponse(status: "200 OK", body: #"{"ok":true}"#)
            } catch {
                return Self.httpResponse(status: "400 Bad Request", body: #"{"error":"invalid json payload"}"#)
            }
        }

        if let controlHandler = onControlRequest {
            let (status, responseBody) = controlHandler(method, path, body)
            return Self.httpResponse(status: status, body: responseBody)
        }

        return Self.httpResponse(status: "404 Not Found", body: #"{"error":"not found"}"#)
    }

    private func sendResponse(_ data: Data, on connection: NWConnection) {
        connection.send(content: data, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private static func parseContentLength(_ header: String) -> Int {
        for line in header.components(separatedBy: "\r\n") {
            let lower = line.lowercased()
            if lower.hasPrefix("content-length:") {
                let value = line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
                return Int(value) ?? 0
            }
        }
        return 0
    }

    private static func httpResponse(status: String, body: String) -> Data {
        let bodyData = Data(body.utf8)
        let header = "HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nContent-Length: \(bodyData.count)\r\nConnection: close\r\n\r\n"
        var response = Data(header.utf8)
        response.append(bodyData)
        return response
    }
}
