import SwiftUI

struct ContentView: View {
    @StateObject private var discovery = DeviceDiscoveryService()
    @StateObject private var remoteStore = RemoteControlStore()

    private let appCards = QuickLaunchApp.featured

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.09, green: 0.10, blue: 0.14), Color(red: 0.05, green: 0.06, blue: 0.09)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                header
                statusPanel

                HStack(alignment: .top, spacing: 18) {
                    deviceList
                        .frame(width: 310)

                    remotePanel
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(20)
        }
        .onAppear {
            remoteStore.statusDidChange = { status in
                if case .connected = status {
                    discovery.stopBrowsing()
                }
            }
            refreshScan()
        }
        .onReceive(discovery.$devices) { devices in
            guard !devices.isEmpty else { return }
            if case .noDevices = remoteStore.status {
                remoteStore.updateStatus(.idle)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Android TV Remote")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Local Network Control")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
            }

            Spacer()

            Button {
                remoteStore.send(.settings)
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .padding(12)
                    .background(Circle().fill(Color.white.opacity(0.09)))
            }
            .buttonStyle(.plain)
            .disabled(!isConnected)

            Button {
                remoteStore.send(.power)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.green)
                    .padding(12)
                    .background(Circle().fill(Color.white.opacity(0.09)))
            }
            .buttonStyle(.plain)
            .disabled(!isConnected)
        }
    }

    private var statusPanel: some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text(remoteStore.status.title)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text(remoteStore.status.message)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer()

            if remoteStore.status.isBusy {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private var deviceList: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Discovered TVs")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Button("Scan") {
                    refreshScan()
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.12, green: 0.50, blue: 0.95))
            }

            if discovery.devices.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No devices found")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Check that your Android TV and Mac are on the same Wi-Fi and Android TV Remote Service is enabled.")
                        .font(.system(size: 12, weight: .regular, design: .rounded))
                        .foregroundStyle(.white.opacity(0.68))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(discovery.devices) { device in
                            Button {
                                remoteStore.connect(to: device)
                            } label: {
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(Color.green.opacity(0.8))
                                        .frame(width: 8, height: 8)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(device.name)
                                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                                            .foregroundStyle(.white)
                                        Text(device.subtitle)
                                            .font(.system(size: 11, weight: .regular, design: .rounded))
                                            .foregroundStyle(.white.opacity(0.62))
                                    }
                                    Spacer()
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color.white.opacity(0.05))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if case .awaitingCode = remoteStore.status {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Pairing code")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    TextField("A1B2C3", text: $remoteStore.pairingCode)
                        .textFieldStyle(.roundedBorder)
                    Button("Submit Pairing") {
                        remoteStore.submitPairingCode()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                )
            }

            if let error = remoteStore.lastError {
                Text(error)
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundStyle(Color(red: 1, green: 0.55, blue: 0.55))
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.11), lineWidth: 1)
        )
    }

    private var remotePanel: some View {
        VStack(spacing: 14) {
            quickAppsRow
            dpad
            mediaRow
            volumeRow
            textInput
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    private var quickAppsRow: some View {
        HStack(spacing: 10) {
            ForEach(appCards) { app in
                Button {
                    remoteStore.send(.launchApp(app.packageName))
                } label: {
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(hex: app.accent))
                            .frame(height: 42)
                            .overlay(
                                Text(String(app.title.prefix(1)))
                                    .font(.system(size: 19, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                            )
                        Text(app.title)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .disabled(!isConnected)
            }
        }
    }

    private var dpad: some View {
        VStack(spacing: 10) {
            remoteButton(symbol: "chevron.up", size: 56) { remoteStore.send(.dpadUp) }
            HStack(spacing: 10) {
                remoteButton(symbol: "chevron.left", size: 56) { remoteStore.send(.dpadLeft) }
                remoteButton(symbol: "circle.inset.filled", title: "OK", size: 72) { remoteStore.send(.select) }
                remoteButton(symbol: "chevron.right", size: 56) { remoteStore.send(.dpadRight) }
            }
            remoteButton(symbol: "chevron.down", size: 56) { remoteStore.send(.dpadDown) }
        }
    }

    private var mediaRow: some View {
        HStack(spacing: 10) {
            remoteButton(symbol: "arrowshape.turn.up.left", title: "Back", size: 54) { remoteStore.send(.back) }
            remoteButton(symbol: "house.fill", title: "Home", size: 54) { remoteStore.send(.home) }
            remoteButton(symbol: "playpause.fill", title: "Play", size: 54) { remoteStore.send(.playPause) }
            remoteButton(symbol: "speaker.slash.fill", title: "Mute", size: 54) { remoteStore.send(.mute) }
        }
    }

    private var volumeRow: some View {
        HStack(spacing: 12) {
            remoteButton(symbol: "plus", title: "Vol+", size: 52) { remoteStore.send(.volumeUp) }
            ProgressView(value: currentVolumeProgress)
                .tint(Color(red: 0.2, green: 0.6, blue: 1.0))
                .frame(maxWidth: .infinity)
            remoteButton(symbol: "minus", title: "Vol-", size: 52) { remoteStore.send(.volumeDown) }
        }
        .padding(.horizontal, 14)
    }

    private var textInput: some View {
        HStack(spacing: 8) {
            TextField("Type text to TV", text: $remoteStore.textDraft)
                .textFieldStyle(.roundedBorder)
                .disabled(!isConnected)
            Button("Send") {
                remoteStore.sendTextDraft()
            }
            .buttonStyle(.borderedProminent)
            .disabled(!isConnected || remoteStore.textDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func remoteButton(symbol: String, title: String? = nil, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                if let title {
                    Text(title)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                }
            }
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                Circle()
                    .fill(Color.white.opacity(0.10))
            )
            .overlay(
                Circle()
                    .stroke(Color.white.opacity(0.13), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isConnected)
    }

    private func refreshScan() {
        remoteStore.updateStatus(.discovering)
        discovery.startBrowsing()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            let currentlyConnected = {
                if case .connected = remoteStore.status {
                    return true
                }
                return false
            }()

            if discovery.devices.isEmpty {
                remoteStore.updateStatus(.noDevices)
            } else if !currentlyConnected {
                remoteStore.updateStatus(.idle)
            }
        }
    }

    private var isConnected: Bool {
        if case .connected = remoteStore.status {
            return true
        }
        return false
    }

    private var currentVolumeProgress: Double {
        guard let level = remoteStore.volumeLevel,
              let max = remoteStore.volumeMaximum,
              max > 0 else {
            return 0
        }
        return Double(level) / Double(max)
    }
}

private extension Color {
    init(hex: String) {
        let value = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: value).scanHexInt64(&int)

        let r, g, b: UInt64
        switch value.count {
        case 6:
            r = (int >> 16) & 0xFF
            g = (int >> 8) & 0xFF
            b = int & 0xFF
        default:
            r = 170
            g = 170
            b = 170
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: 1
        )
    }
}
