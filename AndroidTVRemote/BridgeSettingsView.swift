import AppKit
import Security
import SwiftUI

struct BridgeSettingsView: View {
    @AppStorage("bridge.enabled") private var bridgeEnabled = false
    @AppStorage("bridge.port") private var bridgePort = 6468
    @AppStorage("bridge.token") private var bridgeToken = ""

    @State private var lastError = ""
    @State private var showingGenerateTokenConfirmation = false

    var body: some View {
        Form {
            Section("Agent Bridge") {
                Toggle("Enable Local HTTP Bridge", isOn: $bridgeEnabled)
                    .onChange(of: bridgeEnabled) { _ in
                        applyBridgeState()
                    }

                HStack {
                    Text("Port")
                    Spacer()
                    TextField("6468", value: $bridgePort, format: .number)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                        .onSubmit {
                            applyBridgeState()
                        }
                }

                HStack(spacing: 8) {
                    SecureField("Bridge Token (required)", text: $bridgeToken)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            applyBridgeState()
                        }

                    Button("Generate") {
                        let trimmed = bridgeToken.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty {
                            bridgeToken = generateStrongToken()
                            applyBridgeState()
                        } else {
                            showingGenerateTokenConfirmation = true
                        }
                    }
                    .buttonStyle(.bordered)

                    Button("Copy") {
                        copyTokenToClipboard()
                    }
                    .buttonStyle(.bordered)
                    .disabled(bridgeToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                HStack {
                    Spacer()

                    Button("Copy Full Agent Instructions") {
                        copyAgentInstructionsToClipboard()
                    }
                    .buttonStyle(.borderedProminent)
                }

                if LocalBridgeServer.shared.isRunning {
                    Text("Bridge is running at http://127.0.0.1:\(bridgePort)")
                        .font(.footnote)
                        .foregroundStyle(.green)
                } else {
                    Text("Bridge is stopped")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if !lastError.isEmpty {
                    Text(lastError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section("Quick Start") {
                guideCard(
                    title: "1. Enable the bridge",
                    body: "Turn on the local bridge, keep the default localhost port unless you have a reason to change it, and generate a strong token."
                )

                guideCard(
                    title: "2. Discover devices",
                    body: "Ask your agent to call `GET /bridge/devices` first, then connect using the returned `deviceId`."
                )

                guideCard(
                    title: "3. Reuse one session",
                    body: "Agents should reuse the same connection lifecycle: discover -> connect -> submit pairing code if needed -> send commands -> disconnect when finished."
                )
            }

            Section("Agent-Friendly Notes") {
                Text("This bridge is designed to work well with tool-using agents. Recent tool-use guidance across OpenAI and Anthropic-style interfaces favors typed actions, explicit auth, discoverable endpoints, and reusable prompts or `skills.md` instructions.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 6) {
                    bullet("Typed actions instead of free-form commands whenever possible")
                    bullet("Short, discoverable endpoints such as health/config/devices/state")
                    bullet("Local-only operation with explicit authentication")
                    bullet("Shared state between UI and automation so commands reflect real connection status")
                    bullet("Clear request shapes so agents can recover from errors predictably")
                }
                .font(.footnote)
            }

            Section("API") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Base URL")
                        .font(.footnote.weight(.semibold))
                    codeBlock("http://127.0.0.1:\(bridgePort)")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Auth Header")
                        .font(.footnote.weight(.semibold))
                    codeBlock("x-bridge-token: <your-token>")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Endpoints")
                        .font(.footnote.weight(.semibold))
                    endpointLine("GET", "/bridge/health")
                    endpointLine("GET", "/bridge/config")
                    endpointLine("GET", "/bridge/devices")
                    endpointLine("GET", "/bridge/state")
                    endpointLine("POST", "/bridge/action")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Actions")
                        .font(.footnote.weight(.semibold))
                    Text("`start_discovery`, `connect`, `submit_pairing_code`, `send_command`, `send_key`, `launch_app`, `send_text`, `disconnect`")
                        .font(.footnote.monospaced())
                }
            }

            Section("Examples") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Health check")
                        .font(.footnote.weight(.semibold))
                    codeBlock("curl -H 'x-bridge-token: <token>' http://127.0.0.1:\(bridgePort)/bridge/health")

                    Text("List TVs")
                        .font(.footnote.weight(.semibold))
                    codeBlock("curl -H 'x-bridge-token: <token>' http://127.0.0.1:\(bridgePort)/bridge/devices")

                    Text("Send Home")
                        .font(.footnote.weight(.semibold))
                    codeBlock("curl -X POST http://127.0.0.1:\(bridgePort)/bridge/action \\\n  -H 'Content-Type: application/json' \\\n  -H 'x-bridge-token: <token>' \\\n  -d '{\"action\":\"send_command\",\"command\":\"home\"}'")

                    Text("Send text")
                        .font(.footnote.weight(.semibold))
                    codeBlock("curl -X POST http://127.0.0.1:\(bridgePort)/bridge/action \\\n  -H 'Content-Type: application/json' \\\n  -H 'x-bridge-token: <token>' \\\n  -d '{\"action\":\"send_text\",\"text\":\"Hello TV\"}'")
                }
            }
        }
        .textSelection(.enabled)
        .formStyle(.grouped)
        .frame(width: 620, height: 760)
        .padding()
        .onAppear {
            applyBridgeState()
        }
        .alert("Generate a new bridge token?", isPresented: $showingGenerateTokenConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Generate", role: .destructive) {
                bridgeToken = generateStrongToken()
                applyBridgeState()
            }
        } message: {
            Text("This replaces the current token. Connected agents must use the new token.")
        }
    }

    private func applyBridgeState() {
        lastError = ""

        guard bridgeEnabled else {
            LocalBridgeServer.shared.stop()
            return
        }

        guard bridgePort > 0 && bridgePort <= 65535 else {
            lastError = "Port must be between 1 and 65535."
            LocalBridgeServer.shared.stop()
            return
        }

        guard !bridgeToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            lastError = "Bridge token is required."
            LocalBridgeServer.shared.stop()
            return
        }

        do {
            try LocalBridgeServer.shared.start(
                port: UInt16(bridgePort),
                requiredToken: bridgeToken.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        } catch {
            lastError = error.localizedDescription
            LocalBridgeServer.shared.stop()
        }
    }

    private func generateStrongToken() -> String {
        let bytesCount = 32
        var bytes = [UInt8](repeating: 0, count: bytesCount)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytesCount, &bytes)

        if status == errSecSuccess {
            return bytes.map { String(format: "%02x", $0) }.joined()
        }

        let fallback = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        return fallback.lowercased()
    }

    private func copyTokenToClipboard() {
        let token = bridgeToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(token, forType: .string)
    }

    private func copyAgentInstructionsToClipboard() {
        let trimmedToken = bridgeToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let tokenValue = trimmedToken.isEmpty ? "<your-token>" : trimmedToken

        let instructions = """
Android TV Remote for Mac - Agent Instructions

Base URL: http://127.0.0.1:\(bridgePort)
Auth Header: x-bridge-token: \(tokenValue)

Recommended flow:
1. Check /bridge/health
2. Check /bridge/config
3. Discover TVs with /bridge/devices
4. Connect with POST /bridge/action using action=connect and deviceId
5. If state shows awaitingPairingCode, submit it with action=submit_pairing_code
6. Reuse the same session for commands
7. Disconnect when done

Endpoints:
- GET /bridge/health
- GET /bridge/config
- GET /bridge/devices
- GET /bridge/state
- POST /bridge/action

Actions:
- start_discovery
- connect { deviceId }
- submit_pairing_code { pairingCode }
- send_command { command }
- send_key { keyCode, direction? }
- launch_app { appLink }
- send_text { text }
- disconnect

Useful command aliases:
- home
- back
- up
- down
- left
- right
- select
- play_pause
- volume_up
- volume_down
- mute
- power
- settings
- text:<value>
- numeric keycode string via send_command

Examples:
curl -H 'x-bridge-token: \(tokenValue)' http://127.0.0.1:\(bridgePort)/bridge/health

curl -H 'x-bridge-token: \(tokenValue)' http://127.0.0.1:\(bridgePort)/bridge/devices

curl -X POST http://127.0.0.1:\(bridgePort)/bridge/action \
  -H 'Content-Type: application/json' \
  -H 'x-bridge-token: \(tokenValue)' \
  -d '{"action":"send_command","command":"home"}'

curl -X POST http://127.0.0.1:\(bridgePort)/bridge/action \
  -H 'Content-Type: application/json' \
  -H 'x-bridge-token: \(tokenValue)' \
  -d '{"action":"send_text","text":"Hello TV"}'

Agent usage notes:
- Prefer typed actions over ambiguous free-form instructions.
- Reuse one connection lifecycle instead of reconnecting per command.
- Read /bridge/state before and after important actions.
- Keep the bridge local-only and never expose the token publicly.
- If a request fails, inspect state and retry from the last valid step.
"""

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(instructions, forType: .string)
    }

    private func guideCard(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.footnote.weight(.semibold))
            Text(body)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.secondary.opacity(0.08))
        )
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text("•")
            Text(text)
        }
    }

    private func endpointLine(_ method: String, _ path: String) -> some View {
        HStack(spacing: 8) {
            Text(method)
                .font(.footnote.monospaced())
                .foregroundStyle(.blue)
            Text(path)
                .font(.footnote.monospaced())
        }
    }

    private func codeBlock(_ text: String) -> some View {
        Text(text)
            .font(.footnote.monospaced())
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.secondary.opacity(0.08))
            )
    }
}
