import Foundation

@MainActor
final class AgentBridgeService {
    static let shared = AgentBridgeService()

    private let discovery = DeviceDiscoveryService.shared
    private let remoteStore = RemoteControlStore.shared

    private init() {
        discovery.startBrowsing()
    }

    func startDiscovery() {
        discovery.startBrowsing()
    }

    func listDevices() -> [BridgeDevice] {
        discovery.devices.map {
            BridgeDevice(id: $0.id, name: $0.name, host: $0.host, serviceType: $0.serviceType)
        }
    }

    func state() -> BridgeState {
        let status = remoteStore.status
        let connectedName: String?
        if case .connected(let name) = status {
            connectedName = name
        } else {
            connectedName = nil
        }

        let awaitingCode: Bool
        if case .awaitingCode = status {
            awaitingCode = true
        } else {
            awaitingCode = false
        }

        return BridgeState(
            status: String(describing: status),
            statusTitle: status.title,
            statusMessage: status.message,
            connectedDeviceName: connectedName,
            currentAppName: remoteStore.currentAppName,
            volumeLevel: remoteStore.volumeLevel,
            volumeMaximum: remoteStore.volumeMaximum,
            lastError: remoteStore.lastError,
            awaitingPairingCode: awaitingCode
        )
    }

    func connect(deviceId: String) throws {
        guard let device = discovery.devices.first(where: { $0.id == deviceId }) else {
            throw NSError(domain: "AgentBridgeService", code: 404, userInfo: [NSLocalizedDescriptionKey: "Device not found"])
        }
        remoteStore.connect(to: device)
    }

    func submitPairingCode(_ code: String) {
        remoteStore.pairingCode = code
        remoteStore.submitPairingCode()
    }

    func send(command: String) throws {
        let normalized = command.trimmingCharacters(in: .whitespacesAndNewlines)

        if normalized.lowercased().hasPrefix("text:") {
            let text = String(normalized.dropFirst(5))
            sendText(text)
            return
        }

        if let remoteCommand = RemoteCommand(bridgeCommand: normalized) {
            remoteStore.send(remoteCommand)
            return
        }

        if let keyCode = UInt(normalized) {
            remoteStore.sendRawKeyCode(keyCode, direction: .SHORT)
            return
        }

        throw NSError(domain: "AgentBridgeService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Unknown command: \(command)"])
    }

    func sendRawKeyCode(_ keyCode: UInt, direction: String?) throws {
        guard let parsedDirection = Direction(bridgeDirection: direction) else {
            throw NSError(domain: "AgentBridgeService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid direction: \(direction ?? "")"])
        }

        remoteStore.sendRawKeyCode(keyCode, direction: parsedDirection)
    }

    func sendText(_ text: String) {
        remoteStore.textDraft = text
        remoteStore.sendTextDraft()
    }

    func sendAppLink(_ appLink: String) {
        remoteStore.sendAppLink(appLink)
    }

    func disconnect() {
        remoteStore.disconnect()
    }
}
