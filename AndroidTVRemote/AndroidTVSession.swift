import Foundation

final class AndroidTVSession {
    enum Event {
        case pairingRequired(String)
        case connecting(String)
        case connected(String)
        case currentAppChanged(String)
        case volumeChanged(UInt8?, UInt8?)
        case disconnected(String?)
        case error(String)
    }

    var onStateChanged: ((Event) -> Void)?

    private let certManager = CertManager()
    private let remoteIdentityStore = RemoteIdentityStore.shared
    private lazy var tlsManager = TLSManager { [weak self] in
        guard let self else {
            return .Error(.unexpectedCertData)
        }

        do {
            let identity = try self.remoteIdentityStore.prepareIdentity()
            return self.certManager.cert(identity.pkcs12URL, "androidtvremote")
        } catch {
            return .Error(.loadCertFromURLError(error))
        }
    }
    private let cryptoManager = CryptoManager()

    private var pairingManager: PairingManager?
    private var remoteManager: RemoteManager?
    private var currentDevice: RemoteDevice?
    private var isPairingInProgress = false

    init() {
        tlsManager.secTrustClosure = { [weak self] trust in
            guard let self else { return }
            guard let serverCertificate = SecTrustGetCertificateAtIndex(trust, 0) else { return }
            let data = SecCertificateCopyData(serverCertificate) as Data
            let temporaryURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
                .appendingPathComponent("androidtvremote_server_cert.der")
            do {
                try data.write(to: temporaryURL, options: .atomic)
                self.cryptoManager.serverPublicCertificate = { self.certManager.getSecKey(temporaryURL) }
            } catch {
                self.onStateChanged?(.error("Could not store server certificate: \(error.localizedDescription)"))
            }
        }

        cryptoManager.clientPublicCertificate = { [weak self] in
            guard let self else { return .Error(.noClientPublicCertificate) }
            do {
                let identity = try self.remoteIdentityStore.prepareIdentity()
                return self.certManager.getSecKey(identity.certificateDERURL)
            } catch {
                return .Error(.loadCertFromURLError(error))
            }
        }
    }

    func connect(to device: RemoteDevice) {
        disconnect()
        currentDevice = device
        onStateChanged?(.connecting(device.name))

        let remote = RemoteManager(
            tlsManager,
            CommandNetwork.DeviceInfo("MacBook", "Apple", "1.0", "AndroidTVRemote", "100"),
            nil
        )

        remote.stateChanged = { [weak self] state in
            guard let self else { return }
            self.handleRemoteState(state, for: device)
        }

        remote.receiveData = { [weak self] data, _ in
            guard let self, let data else { return }
            self.handleRemoteData(data)
        }

        remoteManager = remote
        remote.connect(device.host)
    }

    func disconnect() {
        pairingManager?.disconnect()
        pairingManager = nil
        remoteManager?.disconnect()
        remoteManager = nil
        isPairingInProgress = false
    }

    func finishPairing(with code: String) {
        pairingManager?.sendSecret(code)
    }

    func send(_ command: RemoteCommand) {
        guard let remoteManager else {
            onStateChanged?(.error("Remote is not connected."))
            return
        }

        switch command {
        case .dpadUp:
            remoteManager.send(KeyPress(.KEYCODE_DPAD_UP))
        case .dpadDown:
            remoteManager.send(KeyPress(.KEYCODE_DPAD_DOWN))
        case .dpadLeft:
            remoteManager.send(KeyPress(.KEYCODE_DPAD_LEFT))
        case .dpadRight:
            remoteManager.send(KeyPress(.KEYCODE_DPAD_RIGHT))
        case .select:
            remoteManager.send(KeyPress(.KEYCODE_DPAD_CENTER))
        case .back:
            remoteManager.send(KeyPress(.KEYCODE_BACK))
        case .home:
            remoteManager.send(KeyPress(.KEYCODE_HOME))
        case .playPause:
            remoteManager.send(KeyPress(.KEYCODE_MEDIA_PLAY_PAUSE))
        case .volumeUp:
            remoteManager.send(KeyPress(.KEYCODE_VOLUME_UP))
        case .volumeDown:
            remoteManager.send(KeyPress(.KEYCODE_VOLUME_DOWN))
        case .mute:
            remoteManager.send(KeyPress(.KEYCODE_VOLUME_MUTE))
        case .power:
            remoteManager.send(KeyPress(.KEYCODE_POWER))
        case .settings:
            remoteManager.send(KeyPress(.KEYCODE_SETTINGS))
        case .launchApp(let packageName):
            remoteManager.send(DeepLink("market://launch?id=\(packageName)"))
        }
    }

    func sendText(_ text: String) {
        guard !text.isEmpty else { return }
        for scalar in text.unicodeScalars {
            if let key = keyCode(for: scalar) {
                remoteManager?.send(KeyPress(key))
            }
        }
    }

    func sendRawKeyCode(_ keyCode: UInt, direction: Direction = .SHORT) {
        guard Key(rawValue: keyCode) == nil else {
            if let mapped = Key(rawValue: keyCode) {
                remoteManager?.send(KeyPress(mapped, direction))
            }
            return
        }

        remoteManager?.send(RawKeyPress(keyCode: keyCode, direction: direction))
    }

    func sendAppLink(_ appLink: String) {
        remoteManager?.send(DeepLink(appLink))
    }

    private func keyCode(for scalar: UnicodeScalar) -> Key? {
        switch scalar {
        case "A"..."Z":
            let value = UInt(scalar.value - 65 + UInt32(Key.KEYCODE_A.rawValue))
            return Key(rawValue: value)
        case "a"..."z":
            let value = UInt(scalar.value - 97 + UInt32(Key.KEYCODE_A.rawValue))
            return Key(rawValue: value)
        case "0"..."9":
            let value = UInt(scalar.value - 48 + UInt32(Key.KEYCODE_0.rawValue))
            return Key(rawValue: value)
        case " ":
            return .KEYCODE_SPACE
        default:
            return nil
        }
    }

    private func handleRemoteState(_ state: RemoteManager.RemoteState, for device: RemoteDevice) {
        switch state {
        case .connectionSetUp, .connectionPrepairing, .connected, .fisrtConfigMessageReceived, .firstConfigSent, .secondConfigSent:
            onStateChanged?(.connecting(device.name))
        case .paired(let runningApp):
            onStateChanged?(.connected(device.name))
            onStateChanged?(.currentAppChanged(runningApp ?? "Home"))
        case .error(let error):
            // Ignore transport shutdown noise while an explicit pairing flow is active.
            if isPairingInProgress {
                return
            }

            if shouldTryPairing(error) {
                startPairing(for: device)
            } else {
                onStateChanged?(.disconnected(error.localizedDescription))
            }
        case .idle:
            onStateChanged?(.disconnected(nil))
        }
    }

    private func shouldTryPairing(_ error: AndroidTVRemoteControlError) -> Bool {
        switch error {
        case .connectionFailed, .connectionWaitingError:
            return true
        case .receiveDataError(let receiveError):
            return receiveError.localizedDescription.localizedCaseInsensitiveContains("bad certificate")
        default:
            return false
        }
    }

    private func startPairing(for device: RemoteDevice) {
        guard !isPairingInProgress else { return }

        isPairingInProgress = true
        remoteManager?.disconnect()
        remoteManager = nil

        let pairing = PairingManager(tlsManager, cryptoManager, nil)
        pairing.stateChanged = { [weak self] state in
            guard let self else { return }
            self.handlePairingState(state, for: device)
        }
        pairingManager = pairing
        pairing.connect(device.host, "AndroidTVRemote Mac", "atvremote")
    }

    private func handlePairingState(_ state: PairingManager.PairingState, for device: RemoteDevice) {
        switch state {
        case .waitingCode:
            onStateChanged?(.pairingRequired(device.name))
        case .successPaired:
            isPairingInProgress = false
            pairingManager?.disconnect()
            pairingManager = nil
            connect(to: device)
        case .error(let error):
            isPairingInProgress = false
            onStateChanged?(.error(error.localizedDescription))
        default:
            break
        }
    }

    private func handleRemoteData(_ data: Data) {
        if let volume = VolumeLevel(data) {
            onStateChanged?(.volumeChanged(volume.volumeLevel, volume.volumeMax))
        }

        var response = SecondConfigurationResponse()
        if response.parse(data), let app = response.runAppName {
            onStateChanged?(.currentAppChanged(app))
        }
    }
}
