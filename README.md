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

## Settings and bridge (agent control)

The macOS app now has a real **Settings scene** and a local automation bridge.

Open Settings from:

- App menu: `AndroidTVRemote > Settings...`
- Gear button in app header

In Settings (`BridgeSettingsView`), you can configure:

- **Enable Local HTTP Bridge**
- **Bridge Port** (default `6468`)
- **Bridge Token** (required; sent as `x-bridge-token` header)

When enabled, agent clients can call the same session/control path as the UI.

## Programmatic interface (local HTTP bridge)

Base URL (default): `http://127.0.0.1:6468`

Auth header:

- `x-bridge-token: <your-token>`

Endpoints:

- `GET /bridge/health`
- `GET /bridge/config`
- `GET /bridge/devices`
- `GET /bridge/state`
- `POST /bridge/action`

### POST /bridge/action

JSON body supports:

- `start_discovery`
- `connect` (requires `deviceId`)
- `submit_pairing_code` (requires `pairingCode`)
- `send_command` (requires `command`; e.g. `home`, `back`, `play_pause`, `power`)
- `send_key` (requires `keyCode`; optional `direction`: `short`, `start_long`, `end_long`)
- `launch_app` (requires `appLink`, e.g. `market://launch?id=com.netflix.ninja`)
- `send_text` (requires `text`)
- `disconnect`

All bridge actions route into `RemoteControlStore` / `AndroidTVSession`, so agent and UI control share the same connection, pairing, and state behavior.

This interface is intended to be easy to drop into agent instructions or a `skills.md` file: health check first, discover devices, connect once, pair only when required, then reuse the same session for commands.

## Protocol alignment with reference implementation

The bridge/control path is aligned with the Android TV remote protocol references in:

- `AndroidTVRemote/Support/Reference/remote.py`
- `AndroidTVRemote/Support/Reference/pairing.py`

Key alignment points:

- Same pairing concept and PIN expectations (6-char hex)
- Same remote key injection shape (`key_code`, `direction` semantics)
- Same app-link launching pattern
- Same single-session behavior for status/state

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
- `LocalBridgeServer.swift`
  - Local HTTP bridge server for agent-driven commands
- `AgentBridgeService.swift`
  - Bridge-facing façade into discovery + remote store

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

If bridge requests return 401:

1. Confirm bridge is enabled in Settings
2. Confirm your request includes `x-bridge-token`
3. Confirm token matches configured value exactly

---

Built with Selene agents on the Selene platform.
