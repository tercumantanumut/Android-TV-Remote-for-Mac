import Foundation

enum RemoteStatus: Equatable {
    case idle
    case discovering
    case noDevices
    case connecting(String)
    case awaitingCode(String)
    case connected(String)
    case error(String)

    var title: String {
        switch self {
        case .idle:
            return "Ready to scan"
        case .discovering:
            return "Scanning nearby TVs"
        case .noDevices:
            return "No Android TV devices found"
        case .connecting(let name):
            return "Connecting to \(name)"
        case .awaitingCode(let name):
            return "Pairing with \(name)"
        case .connected(let name):
            return "Connected to \(name)"
        case .error:
            return "Connection issue"
        }
    }

    var message: String {
        switch self {
        case .idle:
            return "Search your local network to find Android TV and Google TV devices."
        case .discovering:
            return "Make sure the TV and this Mac are on the same network."
        case .noDevices:
            return "Open the TV settings, ensure Android TV Remote Service is enabled, then scan again."
        case .connecting:
            return "Establishing a secure TLS session with the TV remote service."
        case .awaitingCode:
            return "Enter the six-digit hex code shown on the TV screen to finish pairing."
        case .connected:
            return "Remote commands are live and the app attempts reconnect if the session drops."
        case .error(let description):
            return description
        }
    }

    var isBusy: Bool {
        switch self {
        case .discovering, .connecting:
            return true
        default:
            return false
        }
    }
}
