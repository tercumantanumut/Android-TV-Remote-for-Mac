import AppKit
import SwiftUI

struct ContentView: View {
    @ObservedObject private var discovery = DeviceDiscoveryService.shared
    @ObservedObject private var remoteStore = RemoteControlStore.shared

    private let appCards = QuickLaunchApp.featured

    var body: some View {
        GeometryReader { proxy in
            let useVerticalLayout = proxy.size.width < 980 || proxy.size.height < 760

            ZStack {
                backgroundLayer

                VStack(spacing: 14) {
                    header
                    statusPanel
                    mainContent(vertical: useVerticalLayout)
                }
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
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

    private var backgroundLayer: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.10, blue: 0.14),
                    Color(red: 0.04, green: 0.05, blue: 0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            Circle()
                .fill(Color(red: 0.11, green: 0.54, blue: 0.96).opacity(0.14))
                .frame(width: 300, height: 300)
                .blur(radius: 50)
                .offset(x: -260, y: -220)

            Circle()
                .fill(Color(red: 0.19, green: 0.84, blue: 0.62).opacity(0.10))
                .frame(width: 260, height: 260)
                .blur(radius: 46)
                .offset(x: 280, y: 210)
        }
    }

    @ViewBuilder
    private func mainContent(vertical: Bool) -> some View {
        if vertical {
            ScrollView {
                VStack(spacing: 14) {
                    deviceList
                    remotePanel
                        .frame(minHeight: 520)
                }
                .padding(.bottom, 8)
            }
            .scrollIndicators(.never)
        } else {
            HStack(alignment: .top, spacing: 14) {
                deviceList
                    .frame(width: 320)
                remotePanel
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Android TV Remote")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Local network control from your Mac")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.65))
            }

            Spacer()

            appSettingsControl

            headerIconButton(systemName: "power") {
                remoteStore.send(.power)
            }
            .foregroundStyle(Color(red: 0.22, green: 0.94, blue: 0.70))
            .disabled(!isConnected)
            .accessibilityLabel("TV Power")
        }
    }

    private var statusPanel: some View {
        HStack(alignment: .center, spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(statusAccent)
                    .frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(remoteStore.status.title)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(remoteStore.status.message)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(2)
                }
            }

            Spacer()

            infoPill(label: currentAppDisplayName, tint: Color(red: 0.11, green: 0.54, blue: 0.96))
            infoPill(label: discovery.devices.isEmpty ? "No TVs" : "\(discovery.devices.count) TVs", tint: Color.white.opacity(0.8))

            if remoteStore.status.isBusy {
                ProgressView()
                    .controlSize(.small)
                    .tint(.white)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(cardBackground)
        .overlay(cardStroke)
    }

    private var deviceList: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Devices")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Available Android TV / Google TV devices")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.62))
                }

                Spacer()

                Button("Scan") {
                    refreshScan()
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.11, green: 0.54, blue: 0.96))
            }

            if discovery.devices.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No devices found")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Make sure your Mac and TV are on the same network and Android TV Remote Service is enabled.")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.68))
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(innerCardBackground)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(discovery.devices) { device in
                            Button {
                                remoteStore.connect(to: device)
                            } label: {
                                deviceRow(for: device)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.never)
            }

            if case .awaitingCode = remoteStore.status {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Pairing Code")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    TextField("A1B2C3", text: $remoteStore.pairingCode)
                        .textFieldStyle(.roundedBorder)
                    Button("Submit Pairing") {
                        remoteStore.submitPairingCode()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.19, green: 0.84, blue: 0.62))
                }
                .padding(14)
                .background(innerCardBackground)
            }

            if let error = remoteStore.lastError {
                Text(error)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(red: 1.0, green: 0.56, blue: 0.56))
            }
        }
        .padding(16)
        .background(cardBackground)
        .overlay(cardStroke)
    }

    private func deviceRow(for device: RemoteDevice) -> some View {
        let isSelected = remoteStore.pairedDevice?.id == device.id

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill((isSelected ? Color(red: 0.19, green: 0.84, blue: 0.62) : Color(red: 0.11, green: 0.54, blue: 0.96)).opacity(0.18))
                    .frame(width: 42, height: 42)
                Image(systemName: "tv.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(device.name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text(device.subtitle)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if isSelected {
                Text(isConnected ? "Connected" : "Selected")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.white.opacity(0.10)))
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isSelected ? Color.white.opacity(0.08) : Color.white.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isSelected ? Color.white.opacity(0.14) : Color.white.opacity(0.06), lineWidth: 1)
        )
    }

    private var remotePanel: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 16) {
                    quickAppsSection
                    dpadSection
                    mediaSection
                    volumeSection
                }
                .padding(16)
            }
            .scrollIndicators(.never)

            Divider()
                .overlay(Color.white.opacity(0.08))

            textInputSection
                .padding(16)
                .background(Color.white.opacity(0.03))
        }
        .background(cardBackground)
        .overlay(cardStroke)
    }

    private var quickAppsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Quick Apps")

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) {
                ForEach(appCards) { app in
                    Button {
                        remoteStore.send(.launchApp(app.packageName))
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(hex: app.accent))
                                .frame(height: 46)
                                .overlay(
                                    Text(String(app.title.prefix(1)))
                                        .font(.system(size: 20, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                )
                            Text(app.title)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.9))
                                .lineLimit(1)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(innerCardBackground)
                    }
                    .buttonStyle(.plain)
                    .disabled(!isConnected)
                }
            }
        }
    }

    private var dpadSection: some View {
        VStack(spacing: 12) {
            sectionTitle("Navigation")

            VStack(spacing: 10) {
                remoteButton(symbol: "chevron.up", size: 56) {
                    remoteStore.send(.dpadUp)
                }

                HStack(spacing: 10) {
                    remoteButton(symbol: "chevron.left", size: 56) {
                        remoteStore.send(.dpadLeft)
                    }
                    remoteButton(symbol: "circle.inset.filled", title: "OK", size: 78) {
                        remoteStore.send(.select)
                    }
                    remoteButton(symbol: "chevron.right", size: 56) {
                        remoteStore.send(.dpadRight)
                    }
                }

                remoteButton(symbol: "chevron.down", size: 56) {
                    remoteStore.send(.dpadDown)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var mediaSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Remote Controls")

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                remoteTile(symbol: "arrowshape.turn.up.left", title: "Back") { remoteStore.send(.back) }
                remoteTile(symbol: "house.fill", title: "Home") { remoteStore.send(.home) }
                remoteTile(symbol: "playpause.fill", title: "Play") { remoteStore.send(.playPause) }
                remoteTile(symbol: "speaker.slash.fill", title: "Mute") { remoteStore.send(.mute) }
                remoteTile(symbol: "gearshape.fill", title: "TV Set") { remoteStore.send(.settings) }
            }
        }
    }

    private var volumeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Volume")

            HStack(spacing: 12) {
                remoteTile(symbol: "minus", title: "Down") {
                    remoteStore.send(.volumeDown)
                }
                .frame(width: 94)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Level")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.72))
                        Spacer()
                        if let level = remoteStore.volumeLevel,
                           let max = remoteStore.volumeMaximum {
                            Text("\(level)/\(max)")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                    }
                    ProgressView(value: currentVolumeProgress)
                        .tint(Color(red: 0.11, green: 0.54, blue: 0.96))
                }

                remoteTile(symbol: "plus", title: "Up") {
                    remoteStore.send(.volumeUp)
                }
                .frame(width: 94)
            }
        }
    }

    private var textInputSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Type to TV")

            HStack(spacing: 8) {
                TextField("Type text to TV", text: $remoteStore.textDraft)
                    .textFieldStyle(.roundedBorder)
                    .disabled(!isConnected)
                Button("Send") {
                    remoteStore.sendTextDraft()
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.11, green: 0.54, blue: 0.96))
                .disabled(!isConnected || remoteStore.textDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.56))
                .textCase(.uppercase)
            Spacer()
        }
    }

    private func infoPill(label: String, tint: Color) -> some View {
        HStack(spacing: 7) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Capsule().fill(Color.white.opacity(0.08)))
    }

    private func headerIconButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 46, height: 46)
                .background(
                    Circle()
                        .fill(Color.white.opacity(0.08))
                )
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.10), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }

    private func remoteTile(symbol: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(innerCardBackground)
        }
        .buttonStyle(.plain)
        .disabled(!isConnected)
    }

    private func remoteButton(symbol: String, title: String? = nil, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                if let title {
                    Text(title)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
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

    private var currentAppDisplayName: String {
        let trimmed = remoteStore.currentAppName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Home" : trimmed
    }

    private var currentVolumeProgress: Double {
        guard let level = remoteStore.volumeLevel,
              let max = remoteStore.volumeMaximum,
              max > 0 else {
            return 0
        }
        return Double(level) / Double(max)
    }

    private var statusAccent: Color {
        switch remoteStore.status {
        case .connected:
            return Color(red: 0.19, green: 0.84, blue: 0.62)
        case .connecting, .discovering, .awaitingCode:
            return Color(red: 0.11, green: 0.54, blue: 0.96)
        case .error:
            return Color(red: 1.0, green: 0.45, blue: 0.45)
        default:
            return Color.white.opacity(0.75)
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(Color.white.opacity(0.07))
    }

    private var cardStroke: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .stroke(Color.white.opacity(0.10), lineWidth: 1)
    }

    private var innerCardBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.white.opacity(0.05))
    }

    @ViewBuilder
    private var appSettingsControl: some View {
        if #available(macOS 14.0, *) {
            SettingsLink {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 46, height: 46)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(0.08))
                    )
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.10), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .accessibilityLabel("Open Settings")
        } else {
            Button {
                let opened = NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                if !opened {
                    _ = NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
                }
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 46, height: 46)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(0.08))
                    )
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.10), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .accessibilityLabel("Open Settings")
        }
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
