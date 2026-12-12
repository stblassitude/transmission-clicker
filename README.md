# Transmission Remote

A SwiftUI remote control for the [Transmission](https://transmissionbt.com) BitTorrent daemon,
modelled on [Transmission Remote GUI (transgui)](https://github.com/transmission-remote-gui/transgui).
It runs on iPhone and iPad (iOS/iPadOS 26 or later), and on Apple Silicon Macs as an iPad app.

See [PLAN.md](PLAN.md) for the feature inventory and roadmap.

## Layout

| Path | Contents |
|---|---|
| `TransmissionRemote/` | The app (SwiftUI). This is a synchronized folder: files added here are part of the app target automatically. |
| `Config/` | Build settings (`*.xcconfig`) and the extra Info.plist keys. |
| `Design/` | Source artwork. `AppIcon.svg` is the app icon; after changing it, regenerate the PNG with `rsvg-convert -w 1024 -h 1024 Design/AppIcon.svg \| magick - -alpha off PNG24:TransmissionRemote/Assets.xcassets/AppIcon.appiconset/AppIcon.png`. |
| `Packages/TransmissionKit/` | Local Swift package, with three parts:<br>• `TransmissionKit`: RPC client, models and the polling store.<br>• `TransmissionMock`: a simulated daemon.<br>• `MockServer`: a command-line wrapper around the simulated daemon. |

## Building

Open `TransmissionRemote.xcodeproj` in Xcode 26 or later and run the `TransmissionRemote` scheme.

To sign for a device, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and set your
`DEVELOPMENT_TEAM`. That file is not committed.

## Mock server

The mock server simulates a Transmission 4 daemon with about 30 sample torrents. Downloads
progress, speeds change and queues advance while it runs.

```sh
cd Packages/TransmissionKit
swift run MockServer                     # http://127.0.0.1:9091/transmission/rpc
swift run MockServer --host 0.0.0.0      # reachable from a real iPhone/iPad on the LAN
swift run MockServer --user admin --password secret --latency 300 --fail-rate 0.1 --rotate-session 30
swift run MockServer --help
```

In the iOS Simulator, add a connection to host `127.0.0.1`, port `9091`.

Debug builds accept a `-debugOpen <screen>` launch argument that opens a screen right after
connecting, which helps when taking screenshots. `<screen>` is one of `general`, `trackers`,
`peers`, `files`, `pieces` (the details panel for a sample torrent), `add`, `addFile` (with
`-debugFile <path to .torrent>`), `properties`, `location`, `settings` or `statistics`.

## Tests

```sh
cd Packages/TransmissionKit && swift test
```

The tests run the RPC client and the store against the mock server, started in-process on a free
port. In Xcode, open `Packages/TransmissionKit/Package.swift` (or select the `TransmissionKit` scheme) to run them.
