import Foundation

enum RemoteCommand {
    case dpadUp
    case dpadDown
    case dpadLeft
    case dpadRight
    case select
    case back
    case home
    case playPause
    case volumeUp
    case volumeDown
    case mute
    case power
    case settings
    case launchApp(String)
}