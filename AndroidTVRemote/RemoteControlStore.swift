import Combine
import Foundation
import SwiftUI

@MainActor
final class RemoteControlStore: ObservableObject {
    static let shared = RemoteControlStore()

    @Published private(set) var status: RemoteStatus = .idle
    @Published private(set) var pairedDevice: RemoteDevice?
    @Published private(set) var currentAppName = "Home"
    @Published private(set) var volumeLevel: Int?
    @Published private(set) var volumeMaximum: Int?
    @Published private(set) var lastError: String?

    @Published var pairingCode = ""
    @Published var textDraft = ""

    var statusDidChange: ((RemoteStatus) -> Void)?

    private let persistence = PairedDeviceStore()
    private let session: AndroidTVSession
    private var reconnectTask: Task<Void, Never>?
    private var hasActivePairing = false

    init() {
        self.session = AndroidTVSession()
        self.pairedDevice = persistence.loadLastDevice()
        bindSession()

        if let pairedDevice {
            status = .idle
            currentAppName = "Ready for \(pairedDevice.name)"
        }
    }

    deinit {
        reconnectTask?.cancel()
    }

    func updateStatus(_ newStatus: RemoteStatus) {
        status = newStatus
        statusDidChange?(newStatus)
    }

    func connect(to device: RemoteDevice) {
        reconnectTask?.cancel()
        lastError = nil
        pairingCode = ""
        pairedDevice = device
        hasActivePairing = false

        persistence.saveLastDevice(device)
        updateStatus(.connecting(device.name))
        session.connect(to: device)
    }

    func reconnectLastDevice() {
        guard let device = pairedDevice else { return }
        connect(to: device)
    }

    func disconnect() {
        reconnectTask?.cancel()
        hasActivePairing = false
        session.disconnect()
        updateStatus(.idle)
    }

    func submitPairingCode() {
        let normalized = pairingCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()

        guard normalized.count == 6,
              normalized.range(of: "^[0-9A-F]{6}$", options: .regularExpression) != nil else {
            updateStatus(.error("The pairing code must be exactly six hex characters."))
            return
        }

        pairingCode = normalized
        session.finishPairing(with: normalized)
    }

    func send(_ command: RemoteCommand) {
        lastError = nil
        session.send(command)
    }

    func sendRawKeyCode(_ keyCode: UInt, direction: Direction = .SHORT) {
        lastError = nil
        session.sendRawKeyCode(keyCode, direction: direction)
    }

    func sendAppLink(_ appLink: String) {
        let normalized = appLink.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return }
        lastError = nil
        session.sendAppLink(normalized)
    }

    func sendTextDraft() {
        let text = textDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        session.sendText(text)
        textDraft = ""
    }

    private func bindSession() {
        session.onStateChanged = { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handle(event)
            }
        }
    }

    private func handle(_ event: AndroidTVSession.Event) {
        switch event {
        case .pairingRequired(let deviceName):
            hasActivePairing = true
            updateStatus(.awaitingCode(deviceName))

        case .connecting(let deviceName):
            updateStatus(.connecting(deviceName))

        case .connected(let deviceName):
            hasActivePairing = false
            updateStatus(.connected(deviceName))
            lastError = nil

        case .currentAppChanged(let appName):
            currentAppName = appName.isEmpty ? "Home" : appName

        case .volumeChanged(let level, let maximum):
            if let level {
                volumeLevel = Int(level)
            }
            if let maximum {
                volumeMaximum = Int(maximum)
            }

        case .disconnected(let reason):
            scheduleReconnectIfNeeded(reason: reason)

        case .error(let message):
            lastError = message
            updateStatus(.error(message))
        }
    }

    private func scheduleReconnectIfNeeded(reason: String?) {
        guard let device = pairedDevice else {
            updateStatus(.idle)
            return
        }

        if hasActivePairing {
            updateStatus(.awaitingCode(device.name))
            return
        }

        if let reason {
            lastError = reason
        }

        updateStatus(.connecting(device.name))
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            self?.reconnectLastDevice()
        }
    }
}
