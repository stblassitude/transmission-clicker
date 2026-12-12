# Transmission Clicker for iPadOS and iOS: implementation plan

## Decisions (2026-12-12)

- **Platforms:** iPhone and iPad, iOS/iPadOS 26 or later. On the Mac it runs as the iPad app
  ("Designed for iPad" on Apple Silicon). There is no native macOS or Catalyst target.
- **Protocol:** classic Transmission RPC only, for now.
- **Country flags:** not supported.
- **Mock server:** Swift executable with no dependencies.
- **Project:** Xcode synchronized folders, a local Swift package, build settings in `.xcconfig`.
- **Languages:** English and German.
- **Name:** Transmission Clicker, as the combinations of "Transmission Remote" were taken on the App Store.
- **Bundle ID:** `de.lassitu.TransmissionRemote`, from the earlier name; it stays, as App Store Connect knows the app by it.
- **iCloud sync:** none.
- **Not supported:** menu bar/tray icon, clipboard watcher, local path mappings, update checker,
  GeoIP. Proxy support and client certificates come in Phase 3.

The goal is a SwiftUI client for the Transmission daemon's RPC API that does everything
[transgui](https://github.com/transmission-remote-gui/transgui) does. Each platform gets the
layout that suits it, rather than a copy of the desktop UI.

## 1. Feature inventory (taken from transgui)

| Area | transgui feature | Swift app |
|---|---|---|
| **Connections** | Multiple named connections: host, port, RPC path, SSL, user and password, "ask for password", auto-reconnect | Same. Passwords go in the Keychain. |
| | Client certificate and private key | Phase 3 (URLSession client-identity challenge) |
| | HTTP/SOCKS5 proxy | Phase 3, using a per-session `connectionProxyDictionary` |
| | Remote-to-local path mappings, "open containing folder" | Not supported (no local file access). |
| | Folder history for download dirs | Yes, kept per connection |
| **Torrent list** | Configurable, sortable columns: name, size, done, status, seeds, peers, down/up speed, ETA, ratio, downloaded, uploaded, size left, tracker, path, added, completed, last active, queue position, priority, seeding time, private, labels | iPad (regular width): two-line rows, the name across the full width and the chosen details below it (View Options → Show Details), since `Table` columns can't be resized on iPadOS. iPhone: compact rows. Both have a sort menu. |
| | Name search | `.searchable` |
| | Filter pane: status (All, Downloading, Completed, Active, Inactive, Stopped, Error, Waiting), trackers, folders, labels, with counts | Sidebar in a `NavigationSplitView` |
| | Multi-select, select all | Yes |
| **Torrent actions** | Start, force start, stop, verify, reannounce, remove, remove with data | Toolbar, context menu, swipe actions, keyboard shortcuts |
| | Start all, stop all | Yes |
| | Queue: top, up, down, bottom | Yes |
| | Set data location (move), rename | Yes |
| | Set labels | Yes |
| | Copy magnet link(s) | Yes |
| | Properties: up/down limits, peer limit, seed ratio mode and limit, idle limit, bandwidth priority, trackers | Properties sheet |
| **Details pane** | General: hash, comment, creator, dates, pieces, wasted, error, ratio, and so on | Inspector (iPad) or pushed view (iPhone) |
| | Trackers: list with status, add, edit, remove | Yes (`trackerList` or `trackerAdd/Remove/Replace`, depending on RPC version) |
| | Peers: address, client, flags, progress, speeds, country flag | Yes. Country resolution is an open question (see Q6). |
| | Files: tree, size, done, priority, wanted, rename | `OutlineGroup` tree; set priority and wanted in bulk |
| | Pieces map | Canvas drawing from the `pieces` bitfield |
| **Adding torrents** | From a .torrent file or a link/magnet; destination folder plus free space; per-file selection; start or paused; peer limit | Same, plus file import, drag and drop, `magnet:` URL scheme, a `.torrent` document type and a Share Extension (Phase 3) |
| | Parse .torrent locally to pick files before upload | Small bencode parser in Swift |
| **Global** | Alternate speed ("turtle") toggle; speed-limit quick menu | Toolbar button and menu |
| | Daemon options: download dir, incomplete dir, .part suffix, disk cache, seed ratio and idle limits, port and port test, random port, port forwarding, encryption, peer limits, PEX, DHT, LPD, µTP, blocklist enable/URL/update, global and alternate speed limits, alt-speed schedule (time and days), download/seed queue sizes, stalled detection | Settings form (`session-get` / `session-set`, `port-test`, `blocklist-update`) |
| | Statistics: current and cumulative | Sheet |
| | Status bar: speeds, free space, totals, connection state | Bottom bar (iPad); compact header (iPhone) |
| **App options** | Refresh interval (foreground and minimized), speed averaging, prompt-on-add, notifications on completion | Settings. Notifications are local and only fire while the app is running or refreshing in the background. |
| | Tray icon, clipboard link watcher | Not supported. |
| | Export/import settings | Connection export as JSON, no secrets (Phase 3) |
| | GeoIP update, check for updates, translations | Updates: no (App Store/TestFlight). Translations: String Catalogs. |

## 2. Architecture

```
TransmissionClicker/            Xcode project (iOS app target, iPhone + iPad; runs on Apple Silicon Macs)
├─ App/                        SwiftUI app, scenes, commands (menus/keyboard shortcuts)
├─ Features/                   TorrentList, Sidebar, Detail(General/Trackers/Peers/Files/Pieces),
│                              AddTorrent, Properties, SessionSettings, Connections, Stats
Packages/TransmissionKit/      Swift package, no UI, fully unit-tested
├─ RPC/                        TransmissionClient (actor): HTTP transport, X-Transmission-Session-Id
│                              409 handshake, Basic auth, request/response Codable types per method
├─ Models/                     Torrent, Session, SessionStats, Peer, Tracker, File, enums
├─ Bencode/                    .torrent parser (name, files, sizes, info-hash → magnet)
└─ Store/                      TorrentStore (@Observable, @MainActor): polling, delta updates via
                               "recently-active", derived filters/counts, optimistic actions
MockServer/                    Mock Transmission daemon (see §4)
```

- **Swift 6 strict concurrency.** The client is an `actor`. Each connection gets one
  `@MainActor @Observable` store. No third-party dependencies in the app.
- **Polling.** The first fetch is a full `torrent-get`. After that, `ids: "recently-active"` returns
  only changed torrents plus a `removed` list (the same incremental approach transgui uses). Detail
  fields (peers, files, trackers) are fetched only for the selected torrent. Separate timers run
  `session-stats` and `free-space`. Polling pauses in the background on iOS.
- **Protocol versions.** The target is the classic Transmission RPC (rpc-version 15+, Transmission
  3.x and 4.x). `labels`, `trackerList`, `group` and `sequential download` are enabled based on the
  reported `rpc-version`. A transport protocol keeps the door open for the JSON-RPC 2.0 /
  snake_case dialect that Transmission 4.1 introduced (see Q5).
- **Persistence.** Connection profiles and UI state (columns, sort, filters) live in a JSON file in
  Application Support. Secrets live in the Keychain.
- **Adaptive UI.** There is one `NavigationSplitView` (sidebar → list, with a resizable details
  panel across the bottom like transgui's info pane) that collapses to a stack on iPhone, where
  details are pushed. iPad gets keyboard shortcuts and menu-bar `Commands` (iPadOS 26), which
  also show in the Mac menu bar when the app runs on a Mac.

## 3. Phases

1. **Foundation** (done 2026-12-12). Set up the project skeleton, TransmissionKit RPC client, models and unit tests
   against the mock. Then: the connection manager, a torrent list with status filters and search,
   start/stop/remove, the status bar and the turtle toggle.
2. **transgui parity, core** (done 2026-12-12). Add the details panel (all five tabs), adding torrents (file and
   magnet, file selection, destination, free space), properties, set location and rename, the queue
   actions, tracker/folder/label filters, daemon options, statistics and the configurable columns.
3. **Platform polish.** Add the URL scheme and document type, a Share Extension, keyboard
   shortcuts and menus, local notifications, proxy and client certs, settings export,
   localization (en and de), accessibility and a UI-test suite driven by the mock.

## 4. Mock server

The mock is a standalone process that the app connects to like a real daemon:
`http://localhost:9091/transmission/rpc`.

- It implements the 409 session-id handshake and optional Basic auth (`--user/--password`), and
  can inject latency and errors (`--latency`, `--fail-rate`) to exercise error handling.
- **Methods:** session-get/set, session-stats, torrent-get (fields, ids, recently-active, table
  format), torrent-set, torrent-add (metainfo/filename/magnet), torrent-remove, torrent-start/-now,
  -stop, -verify, -reannounce, torrent-set-location, torrent-rename-path, queue-move-*,
  free-space, port-test, blocklist-update.
- **Simulation.** On each tick it advances progress, varies speeds, creates and drops peers, runs
  through verifying, queued and seeding states, and can produce an error torrent. It starts with
  about 30 varied sample torrents across several trackers, folders and labels.
- The unit tests can run the same server in-process.

## 5. Testing

- **TransmissionKit unit tests (Swift Testing).** These cover Codable round-trips against recorded
  real daemon responses, the 409 retry, auth failure, delta merging and the bencode parser.
- **Integration tests.** These run the client against the mock server.
- **UI tests (XCUITest).** The app launches with `-mockServer` and the tests cover the main flows.
