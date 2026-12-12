# Transmission Clicker

A SwiftUI remote control for the [Transmission](https://transmissionbt.com) BitTorrent daemon,
modelled on [Transmission Remote GUI (transgui)](https://github.com/transmission-remote-gui/transgui).
It runs on iPhone and iPad (iOS/iPadOS 26 or later), and on Apple Silicon Macs as an iPad app.

See [PLAN.md](PLAN.md) for the feature inventory and roadmap.

## Layout

| Path | Contents |
|---|---|
| `TransmissionClicker/` | The app (SwiftUI). This is a synchronized folder: files added here are part of the app target automatically. |
| `Config/` | Build settings (`*.xcconfig`) and the extra Info.plist keys. |
| `Design/` | Source artwork. `AppIcon.svg` is the app icon; after changing it, regenerate the PNG with `rsvg-convert -w 1024 -h 1024 Design/AppIcon.svg \| magick - -alpha off PNG24:TransmissionClicker/Assets.xcassets/AppIcon.appiconset/AppIcon.png`. |
| `Packages/TransmissionKit/` | Local Swift package, with three parts:<br>• `TransmissionKit`: RPC client, models and the polling store.<br>• `TransmissionMock`: a simulated daemon.<br>• `MockServer`: a command-line wrapper around the simulated daemon. |

## Building

Open `TransmissionClicker.xcodeproj` in Xcode 26 or later and run the `TransmissionClicker` scheme.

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

GitHub Actions runs the same tests and a simulator build of the app for every push to `main`
and every pull request (`.github/workflows/ci.yml`).

## Releasing

```sh
./release 1.2.0
```

`release` sets `MARKETING_VERSION` in `Config/App.xcconfig`, commits, tags `v1.2.0` and pushes,
from an up-to-date `main` without local changes. The tag runs
`.github/workflows/apple-testflight.yml`, which archives the app and uploads it to App Store
Connect with the settings in `Config/ExportOptions.plist`. After Apple has processed it
(usually 10 to 30 minutes), the build appears in TestFlight. The build number is the number of
commits, so every upload has a higher one. The same build serves iPhone, iPad and Apple
Silicon Macs ("Designed for iPad").

### One-time setup

1. **App ID.** Under [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list),
   check that the identifier `de.lassitu.TransmissionRemote` exists. Xcode registers it the first
   time it signs the app for a device or the Mac; otherwise add it as an App ID, with no
   capabilities.
2. **App record.** In [App Store Connect](https://appstoreconnect.apple.com), add a new app:
   name "Transmission Clicker", platform iOS, bundle ID `de.lassitu.TransmissionRemote` (from
   the app's earlier name, Transmission Remote, which was taken on the App Store), any SKU.
   Under Pricing and Availability, leave "Make this app available" on for Apple Silicon Macs,
   so it can be tested and installed on the Mac too.
3. **API key.** Under Users and Access → Integrations → App Store Connect API, create a team key
   with the **Admin** role, which automatic signing needs to create certificates and profiles.
   The `.p8` file can be downloaded only once. Store it in three repository secrets:

   ```sh
   gh secret set APP_STORE_CONNECT_KEY < AuthKey_XXXXXXXXXX.p8
   gh secret set APP_STORE_CONNECT_KEY_ID --body XXXXXXXXXX
   gh secret set APP_STORE_CONNECT_ISSUER_ID --body 00000000-0000-0000-0000-000000000000
   ```

4. **Signing certificate.** Automatic signing archives with an Apple Development certificate
   and creates one if the keychain has none. Each job starts with an empty keychain, so without
   one it would create a new certificate on every release, until the account reaches Apple's
   limit. Any Apple Development certificate of the team will do, e.g. your own: in Keychain
   Access, under My Certificates, export "Apple Development: …" with its key as a `.p12` with a
   password. It is valid for a year; export the renewed one then. The upload itself is signed
   for the App Store with Apple's cloud signing.

   ```sh
   base64 -i Certificates.p12 | gh secret set APPLE_SIGNING_CERTIFICATE
   gh secret set APPLE_SIGNING_CERTIFICATE_PASSWORD
   ```

The same API key and certificate can be shared with other apps of the team, e.g. as
organization secrets.

To upload from a Mac instead, archive in Xcode (destination Any iOS Device, then Product →
Archive) and choose Distribute App → TestFlight & App Store in the Organizer.
