# Android TV Remote for Mac

A native macOS SwiftUI app that turns your Mac into an Android TV / Google TV remote on your local network.

## Built with Selene Agents

This project was completed on the **Selene platform** using Selene agents for end-to-end delivery:

- Starting from an early Xcode scaffold
- Implementing app structure, UI, discovery, pairing, and remote control logic
- Diagnosing and fixing real-device issues (including TLS/pairing loop behavior)
- Producing a working build and shipping-ready repository state

In short: the app was built and stabilized through an agent-driven workflow on Selene.

## What the app does

- Discovers nearby Android TV / Google TV devices over Bonjour
  - `_androidtvremote._tcp`
  - `_androidtvremote2._tcp`
- Connects over the Android TV Remote v2 transport (TLS)
- Supports pairing flow with TV-displayed code
- Sends remote commands from macOS UI

## Remote controls included

- D-pad: up / down / left / right
- Select (OK)
- Back
- Home
- Play/Pause
- Volume up / down
- Mute
- Power
- Settings
- App launch shortcuts
- Basic text input sending

## App architecture

High-level modules:

- `ContentView.swift`
  - Main desktop remote-style UI and interaction layout
- `DeviceDiscoveryService.swift`
  - Bonjour discovery + device list updates
- `RemoteControlStore.swift`
  - UI state, status transitions, reconnect behavior
- `AndroidTVSession.swift`
  - Session orchestration (connect, pair, command dispatch)
- `RemoteProtocolSupport/`
  - Pairing and command transport internals (TLS, message encoding/decoding, protocol helpers)
- `RemoteIdentityStore.swift`
  - Local client identity generation/loading used for TLS pairing/auth flow

## Pairing + connection notes

- Typical ports used by Android TV Remote Service:
  - `6467` for pairing
  - `6466` for remote commands
- The app handles a previously observed `NWError -9825 (bad certificate)` loop by guarding pairing state transitions and preventing re-entrant pairing attempts.

## macOS permissions / configuration

Configured in project settings:

- App Sandbox enabled
- Network client entitlement enabled
- Local network usage description set
- Bonjour service entries configured in generated app Info.plist keys

## Branding / assets

The existing asset catalog structure was kept and extended:

- `AccentColor.colorset` updated
- `AppIcon.appiconset` populated with macOS icon variants

## Requirements

- macOS 13+
- Xcode 17+
- Android TV / Google TV on the same local network
- Android TV Remote Service enabled on the TV

## Run locally

```bash
xcodebuild -project AndroidTVRemote.xcodeproj \
  -scheme AndroidTVRemote \
  -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO \
  build
```

Or open `AndroidTVRemote.xcodeproj` in Xcode and run the `AndroidTVRemote` scheme.

## Repository layout (top level)

- `AndroidTVRemote/` - app source, services, protocol support, assets
- `AndroidTVRemote.xcodeproj/` - Xcode project
- `AndroidTVRemoteTests/` - unit test target scaffold
- `AndroidTVRemoteUITests/` - UI test target scaffold

## Troubleshooting

If no TV appears:

1. Ensure Mac and TV are on the same network
2. Ensure Android TV Remote Service is enabled
3. Re-scan from the app

If pairing keeps refreshing on TV:

1. Re-run pairing once
2. Confirm app is the latest version from this repository
3. Disconnect and reconnect device selection in app

---

Built with Selene agents on the Selene platform.