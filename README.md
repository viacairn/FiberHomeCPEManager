# FiberHome CPE Manager

A native macOS desktop utility for FiberHome 5G CPE routers, built with Swift, SwiftUI, and AppKit in a high-density Liquid Glass interface. Monitor live 5G NR / LTE RF telemetry, real-time throughput, connected LAN clients, and SMS messages, and configure cellular locks, Wi-Fi, DDNS, port forwarding, and hardware controls directly over your local network.

Current version **1.1** · Apple Silicon · macOS 14+ (native Liquid Glass on macOS 26+) · Apache-2.0

## Interface Preview

| Home | Cellular |
| --- | --- |
| <img src="docs/images/overview.png" width="460" alt="Home workspace with live RF telemetry and throughput waveforms"> | <img src="docs/images/cellular.png" width="460" alt="Cellular workspace with serving/neighbor cells and band/cell locking"> |
| Devices | Device Management |
| <img src="docs/images/devices.png" width="460" alt="Devices workspace with search, access filtering, icons, and DHCP static IP reservations"> | <img src="docs/images/controls.png" width="460" alt="Device Management workspace with uplink mode, Wi-Fi, hardware controls, DDNS, and port forwarding"> |
| Messages | Settings & Themes |
| <img src="docs/images/sms.png" width="460" alt="Two-pane SMS workspace"> | <img src="docs/images/settings.png" width="460" alt="Settings and About sheet with theme presets and manual color studio"> |

## What Is Included in Version 1.1

| Workspace / Area | Capabilities |
| --- | --- |
| Home | Carrier & dual-WAN ribbon, live download/upload rate waveforms, daily & monthly traffic budget, system vitals, full RF telemetry matrix (RSRP, RSRQ, SINR, RSSI, TAC, NCI, PCI, NR-ARFCN, TX Power, CQI, QCI, AMBR, carrier aggregation), and live serving/neighbor cell & LAN client tables |
| Messages | Two-pane split SMS inbox, conversation search, compose & inline reply, automatic background sync, and mark-as-read on visible threads |
| Cellular | Serving & neighbor cell scanner, mutually exclusive cell lock (up to 20 candidates) and 4G LTE / 5G NR band lock matrix, airplane mode, cellular data toggle, and external 5G NR antenna selector |
| Devices | Live LAN client inventory, search and access-type filters (All / 2.4 GHz / 5 GHz / Ethernet), device inspector, custom device icons, inline static DHCP IP assignment/removal, and one-click IP/MAC copy |
| Device Management | Uplink mode switching (Cellular / Ethernet / Dual-WAN Aggregation), Wi-Fi SSID toggle & inline rename, hardware LED toggle, active cooling fan mode, scheduled & immediate reboot with automatic reconnect, DDNS rules, and port forwarding rules |
| Appearance & Themes | Dedicated three-level Settings & About sheet with 4 built-in theme presets (Sky Glass, Mist Blue, Warm Oat, Quiet Quartz) plus a Manual Color Studio exposing all 14 Light and 14 Dark UI color tokens, and instant Chinese / English language switching |
| Desktop Architecture | Pure macOS desktop application with a flat full-height split sidebar, keyboard shortcuts (`⌘1`–`⌘5`, `⌘,`, `⌘R`, `⌘⌃S`), native Roman/Western-only password entry, and a companion macOS WidgetKit extension |

Telemetry refreshes every 3 seconds and automatically renews router sessions in the background. When the router goes offline or reboots, volatile data is cleared safely; unknown metrics render as `—` while confirmed zero throughput renders as `0`.

Traffic volumes follow the router WebUI convention (base-1024 with KB / MB / GB labels); throughput rates use decimal Kbps / Mbps / Gbps.

## Unimplemented Firmware Placeholders

| Feature | Status | Notes |
| --- | --- | --- |
| Wi-Fi 7 MLO Aggregation | Placeholder | Not implemented due to lack of Wi-Fi 7 test hardware |
| Cellular Priority Mode | Placeholder | Not implemented in current hardware test setup |
| Ethernet Priority Mode | Placeholder | Not implemented in current hardware test setup |

## Getting Started

1. Open the release DMG, drag **FiberHome CPE Manager** into `/Applications`, and launch it from Applications or Spotlight.
2. Enter your router gateway IP (auto-detected on first launch, or click **Detect Gateway**), admin username, and password. Password input automatically switches macOS to a Roman/Western keyboard layout.
3. Optionally enable **Save to Keychain**. Saved passwords are stored exclusively in the local macOS Keychain; SMS threads and session tokens remain in memory only, with zero cloud telemetry.

Signing into the router from another browser or client may invalidate the active session. When that happens, the app clears volatile data and returns to the sign-in view; you can also switch routers or sign in again from the top-right toolbar button or Settings.

Verified against **LG6851F / RP0112**. See [Compatibility](docs/COMPATIBILITY.md) for firmware and model coverage.

## Building and Packaging

Requires Swift 6 and a matching macOS SDK (currently verified with Swift 6.4 and `MacOSX26.5.sdk`; build scripts automatically prefer that SDK when present).

```sh
./script/build_and_run.sh              # Build, ad-hoc sign, and launch
./script/build_and_run.sh --build-only # Build and verify signature without launching
./script/build_dmg.sh                  # Build Apple Silicon Release DMG
```

App bundles are written to `build/FiberHomeCPEManager.app`; Release DMGs and `SHA256SUMS` are written to `build/release/`. Build artifacts are excluded from Git.

## Testing

Always run the project test wrapper rather than bare `swift test` so the macOS SDK and Swift Testing macro plugin paths are configured properly:

```sh
./script/test.sh
python3 -m unittest discover -s script -p 'test_*.py'
```

## Documentation

- [Development and Packaging](docs/DEVELOPMENT.md)
- [Testing Workflow](docs/TESTING.md)
- [UI Specification](docs/UI-SPEC.md)
- [Privacy and Local Data](docs/PRIVACY.md)
- [Compatibility](docs/COMPATIBILITY.md)

## License

Licensed under the [Apache License 2.0](LICENSE). See [NOTICE](NOTICE) for copyright and attribution details.
