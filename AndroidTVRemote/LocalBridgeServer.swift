import Foundation
import Network

final class LocalBridgeServer {
    static let shared = LocalBridgeServer()

    private enum Config {
        static let enabledKey = "bridge.enabled"
        static let portKey = "bridge.port"
        static let tokenKey = "bridge.token"
        static let defaultPort = 6468
    }

    private let queue = DispatchQueue(label: "bridge.server.queue")
    private var listener: NWListener?
    private var requiredToken = ""

    private init() {}

    var isRunning: Bool {
        listener != nil
    }

    func start(port: UInt16, requiredToken: String) throws {
        stop()

        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw BridgeServerError.invalidPort
        }

        let listener = try NWListener(using: .tcp, on: nwPort)
        self.requiredToken = requiredToken
        self.listener = listener

        listener.stateUpdateHandler = { state in
            if case .failed = state {
                self.stop()
            }
        }

        listener.newConnectionHandler = { [weak self] connection in
            self?.handle(connection: connection)
        }

        listener.start(queue: queue)
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    func applyStoredConfiguration() {
        let defaults = UserDefaults.standard
        let enabled = defaults.bool(forKey: Config.enabledKey)

        guard enabled else {
            stop()
            return
        }

        let storedPort = defaults.integer(forKey: Config.portKey)
        let port = storedPort == 0 ? Config.defaultPort : storedPort
        let token = (defaults.string(forKey: Config.tokenKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        guard port > 0, port <= 65535, !token.isEmpty else {
            stop()
            return
        }

        try? start(port: UInt16(port), requiredToken: token)
    }

    private func handle(connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, _, _ in
            guard let self else {
                connection.cancel()
                return
            }

            guard let data,
                  let request = self.parseRequest(data: data) else {
                self.send(connection: connection, status: 400, payload: ["ok": false, "error": "Invalid HTTP request"])
                return
            }

            Task {
                let response = await self.process(request: request)
                await self.send(connection: connection, status: response.statusCode, payload: response.payload)
            }
        }
    }

    private func process(request: HTTPRequest) async -> HTTPResponse {
        if request.path == "/bridge/health" {
            return HTTPResponse(statusCode: 200, payload: ["ok": true, "status": "alive"])
        }

        if !requiredToken.isEmpty {
            let token = request.headers["x-bridge-token"] ?? ""
            if token != requiredToken {
                return HTTPResponse(statusCode: 401, payload: ["ok": false, "error": "Unauthorized"])
            }
        }

        switch (request.method, request.path) {
        case ("GET", "/bridge/devices"):
            let devices = await MainActor.run { AgentBridgeService.shared.listDevices() }
            let payloadData = encodeJSON(devices)
            return HTTPResponse(statusCode: 200, payload: ["ok": true, "devices": payloadData])

        case ("GET", "/bridge/state"):
            let state = await MainActor.run { AgentBridgeService.shared.state() }
            let payloadData = encodeJSON(state)
            return HTTPResponse(statusCode: 200, payload: ["ok": true, "state": payloadData])

        case ("GET", "/bridge/config"):
            let config = currentConfig()
            let payloadData = encodeJSON(config)
            return HTTPResponse(statusCode: 200, payload: ["ok": true, "config": payloadData])

        case ("POST", "/bridge/action"):
            guard let bodyData = request.body.data(using: .utf8),
                  let action = try? JSONDecoder().decode(BridgeActionRequest.self, from: bodyData) else {
                return HTTPResponse(statusCode: 400, payload: ["ok": false, "error": "Invalid action payload"])
            }

            do {
                let resultMessage = try await handleAction(action)
                return HTTPResponse(statusCode: 200, payload: ["ok": true, "result": resultMessage])
            } catch {
                return HTTPResponse(statusCode: 400, payload: ["ok": false, "error": error.localizedDescription])
            }

        default:
            return HTTPResponse(statusCode: 404, payload: ["ok": false, "error": "Route not found"])
        }
    }

    private func handleAction(_ action: BridgeActionRequest) async throws -> String {
        switch action.action {
        case "start_discovery":
            await MainActor.run { AgentBridgeService.shared.startDiscovery() }
            return "discovery_started"

        case "connect":
            guard let deviceId = action.deviceId else {
                throw BridgeServerError.invalidAction("Missing deviceId")
            }
            try await MainActor.run { try AgentBridgeService.shared.connect(deviceId: deviceId) }
            return "connecting"

        case "submit_pairing_code":
            guard let pairingCode = action.pairingCode else {
                throw BridgeServerError.invalidAction("Missing pairingCode")
            }
            await MainActor.run { AgentBridgeService.shared.submitPairingCode(pairingCode) }
            return "pairing_code_submitted"

        case "send_command":
            guard let command = action.command else {
                throw BridgeServerError.invalidAction("Missing command")
            }
            try await MainActor.run { try AgentBridgeService.shared.send(command: command) }
            return "command_sent"

        case "send_key":
            guard let keyCode = action.keyCode else {
                throw BridgeServerError.invalidAction("Missing keyCode")
            }
            try await MainActor.run {
                try AgentBridgeService.shared.sendRawKeyCode(keyCode, direction: action.direction)
            }
            return "raw_key_sent"

        case "launch_app":
            guard let appLink = action.appLink else {
                throw BridgeServerError.invalidAction("Missing appLink")
            }
            await MainActor.run { AgentBridgeService.shared.sendAppLink(appLink) }
            return "app_link_sent"

        case "send_text":
            guard let text = action.text else {
                throw BridgeServerError.invalidAction("Missing text")
            }
            await MainActor.run { AgentBridgeService.shared.sendText(text) }
            return "text_sent"

        case "disconnect":
            await MainActor.run { AgentBridgeService.shared.disconnect() }
            return "disconnected"

        default:
            throw BridgeServerError.invalidAction("Unsupported action: \(action.action)")
        }
    }

    private func currentConfig() -> BridgeConfig {
        let defaults = UserDefaults.standard
        let enabled = defaults.bool(forKey: Config.enabledKey)
        let storedPort = defaults.integer(forKey: Config.portKey)
        let port = storedPort == 0 ? Config.defaultPort : storedPort
        let hasToken = !(defaults.string(forKey: Config.tokenKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return BridgeConfig(
            enabled: enabled,
            port: port,
            tokenConfigured: hasToken
        )
    }

    private func parseRequest(data: Data) -> HTTPRequest? {
        guard let raw = String(data: data, encoding: .utf8),
              let separatorRange = raw.range(of: "\r\n\r\n") else {
            return nil
        }

        let headerBlock = String(raw[..<separatorRange.lowerBound])
        let body = String(raw[separatorRange.upperBound...])
        var headerLines = headerBlock.components(separatedBy: "\r\n")

        guard let requestLine = headerLines.first else {
            return nil
        }
        headerLines.removeFirst()

        let requestParts = requestLine.split(separator: " ")
        guard requestParts.count >= 2 else {
            return nil
        }

        let method = String(requestParts[0]).uppercased()
        let path = String(requestParts[1])

        var headers: [String: String] = [:]
        for line in headerLines {
            let pieces = line.split(separator: ":", maxSplits: 1)
            guard pieces.count == 2 else { continue }
            headers[String(pieces[0]).trimmingCharacters(in: .whitespaces).lowercased()] =
                String(pieces[1]).trimmingCharacters(in: .whitespaces)
        }

        return HTTPRequest(method: method, path: path, headers: headers, body: body)
    }

    private func send(connection: NWConnection, status: Int, payload: [String: Any]) {
        let jsonData = (try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])) ?? Data("{}".utf8)
        var response = "HTTP/1.1 \(status) \(httpReason(for: status))\r\n"
        response += "Content-Type: application/json\r\n"
        response += "Content-Length: \(jsonData.count)\r\n"
        response += "Connection: close\r\n\r\n"

        var responseData = Data(response.utf8)
        responseData.append(jsonData)

        connection.send(content: responseData, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func httpReason(for status: Int) -> String {
        switch status {
        case 200: return "OK"
        case 400: return "Bad Request"
        case 401: return "Unauthorized"
        case 404: return "Not Found"
        default: return "Error"
        }
    }

    private func encodeJSON<T: Encodable>(_ value: T) -> Any {
        guard let data = try? JSONEncoder().encode(value),
              let json = try? JSONSerialization.jsonObject(with: data) else {
            return NSNull()
        }
        return json
    }
}

private struct HTTPRequest {
    let method: String
    let path: String
    let headers: [String: String]
    let body: String
}

private struct HTTPResponse {
    let statusCode: Int
    let payload: [String: Any]
}

enum BridgeServerError: LocalizedError {
    case invalidPort
    case invalidAction(String)

    var errorDescription: String? {
        switch self {
        case .invalidPort:
            return "Invalid bridge port"
        case .invalidAction(let reason):
            return reason
        }
    }
}
