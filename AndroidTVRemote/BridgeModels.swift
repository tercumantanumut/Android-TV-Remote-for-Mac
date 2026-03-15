import Foundation

struct BridgeDevice: Codable {
    let id: String
    let name: String
    let host: String
    let serviceType: String
}

struct BridgeState: Codable {
    let status: String
    let statusTitle: String
    let statusMessage: String
    let connectedDeviceName: String?
    let currentAppName: String
    let volumeLevel: Int?
    let volumeMaximum: Int?
    let lastError: String?
    let awaitingPairingCode: Bool
}

struct BridgeConfig: Codable {
    let enabled: Bool
    let port: Int
    let tokenConfigured: Bool
}

struct BridgeActionRequest: Codable {
    let action: String
    let deviceId: String?
    let command: String?
    let text: String?
    let pairingCode: String?
    let keyCode: UInt?
    let direction: String?
    let appLink: String?
}

extension RemoteCommand {
    init?(bridgeCommand: String) {
        switch bridgeCommand.lowercased() {
        case "up", "dpad_up":
            self = .dpadUp
        case "down", "dpad_down":
            self = .dpadDown
        case "left", "dpad_left":
            self = .dpadLeft
        case "right", "dpad_right":
            self = .dpadRight
        case "ok", "select", "enter":
            self = .select
        case "back":
            self = .back
        case "home":
            self = .home
        case "play_pause", "playpause":
            self = .playPause
        case "volume_up", "vol_up":
            self = .volumeUp
        case "volume_down", "vol_down":
            self = .volumeDown
        case "mute":
            self = .mute
        case "power":
            self = .power
        case "settings":
            self = .settings
        default:
            return nil
        }
    }
}

extension Direction {
    init?(bridgeDirection: String?) {
        guard let bridgeDirection else {
            self = .SHORT
            return
        }

        switch bridgeDirection.lowercased() {
        case "short":
            self = .SHORT
        case "start_long", "long_start":
            self = .START_LONG
        case "end_long", "long_end":
            self = .END_LONG
        default:
            return nil
        }
    }
}
