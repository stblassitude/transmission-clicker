import SwiftUI
import TransmissionKit

/// transgui's "Transmission options": the daemon's settings (`session-get` / `session-set`).
struct SessionSettingsView: View {
    let store: TorrentStore

    @Environment(\.dismiss) private var dismiss
    @State private var original: Session?
    @State private var draft: Session?
    @State private var isSaving = false
    @State private var error: String?
    @State private var portTest: String?
    @State private var blocklistResult: String?

    var body: some View {
        Group {
            if let draft = Binding($draft) {
                form(draft)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Transmission Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                if isSaving {
                    ProgressView()
                } else {
                    Button("Save") { Task { await save() } }
                        .disabled(draft == nil)
                }
            }
        }
        .task {
            // Start from fresh values rather than the possibly outdated polled copy.
            do {
                try await store.updateSession(SessionUpdate())
            } catch {
                self.error = error.localizedDescription
            }
            original = store.session
            draft = store.session
        }
    }

    private func form(_ s: Binding<Session>) -> some View {
        Form {
            Section("Downloading") {
                LabeledContent("Download Folder") {
                    TextField("Download Folder", text: s.downloadDir)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Toggle("Separate Folder for Incomplete Files", isOn: s.incompleteDirEnabled)
                if s.wrappedValue.incompleteDirEnabled {
                    LabeledContent("Incomplete Folder") {
                        TextField("Incomplete Folder", text: s.incompleteDir)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }
                Toggle("Add .part to Incomplete Files", isOn: s.renamePartialFiles)
                Toggle("Start Added Torrents", isOn: s.startAddedTorrents)
                NumberField(title: "Disk Cache", unit: "MB", value: s.cacheSizeMB)
            }

            Section("Seeding") {
                Toggle("Stop Seeding at Ratio", isOn: s.seedRatioLimited)
                if s.wrappedValue.seedRatioLimited {
                    LabeledContent("Ratio") {
                        TextField("Ratio", value: s.seedRatioLimit, format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Toggle("Stop Seeding When Inactive", isOn: s.idleSeedingLimitEnabled)
                if s.wrappedValue.idleSeedingLimitEnabled {
                    NumberField(title: "Inactive For", unit: "min", value: s.idleSeedingLimit)
                }
            }

            Section("Network") {
                NumberField(title: "Incoming Port", unit: nil, value: s.peerPort, grouping: false)
                Button {
                    Task { await testPort() }
                } label: {
                    LabeledContent("Test Port", value: portTest ?? "")
                }
                Toggle("Random Port on Start", isOn: s.peerPortRandomOnStart)
                Toggle("Port Forwarding (UPnP/NAT-PMP)", isOn: s.portForwardingEnabled)
                Picker("Encryption", selection: s.encryption) {
                    Text("Required").tag("required")
                    Text("Preferred").tag("preferred")
                    Text("Tolerated").tag("tolerated")
                }
                NumberField(title: "Global Peer Limit", unit: nil, value: s.peerLimitGlobal)
                NumberField(title: "Peer Limit per Torrent", unit: nil, value: s.peerLimitPerTorrent)
                Toggle("Peer Exchange (PEX)", isOn: s.pexEnabled)
                Toggle("Distributed Hash Table (DHT)", isOn: s.dhtEnabled)
                Toggle("Local Peer Discovery", isOn: s.lpdEnabled)
                Toggle("µTP", isOn: s.utpEnabled)
            }

            Section {
                Toggle("Enable Blocklist", isOn: s.blocklistEnabled)
                if s.wrappedValue.blocklistEnabled {
                    TextField("Blocklist URL", text: s.blocklistURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        Task { await updateBlocklist() }
                    } label: {
                        LabeledContent("Update Blocklist", value: blocklistResult ?? String(localized: "\(s.wrappedValue.blocklistSize) rules"))
                    }
                }
            } header: {
                Text("Blocklist")
            }

            Section("Bandwidth") {
                Toggle("Limit Download Speed", isOn: s.speedLimitDownEnabled)
                if s.wrappedValue.speedLimitDownEnabled {
                    SpeedField(title: "Download Limit", value: s.speedLimitDown)
                }
                Toggle("Limit Upload Speed", isOn: s.speedLimitUpEnabled)
                if s.wrappedValue.speedLimitUpEnabled {
                    SpeedField(title: "Upload Limit", value: s.speedLimitUp)
                }
            }

            Section {
                SpeedField(title: "Download Limit", value: s.altSpeedDown)
                SpeedField(title: "Upload Limit", value: s.altSpeedUp)
                Toggle("Use Alternative Limits Now", isOn: s.altSpeedEnabled)
                Toggle("Scheduled", isOn: s.altSpeedTimeEnabled)
                if s.wrappedValue.altSpeedTimeEnabled {
                    DatePicker("From", selection: minutes(s.altSpeedTimeBegin), displayedComponents: .hourAndMinute)
                    DatePicker("To", selection: minutes(s.altSpeedTimeEnd), displayedComponents: .hourAndMinute)
                    WeekdayPicker(mask: s.altSpeedTimeDay)
                }
            } header: {
                Label("Alternative Speed Limits", systemImage: "tortoise")
            }

            Section("Queue") {
                Toggle("Limit Active Downloads", isOn: s.downloadQueueEnabled)
                if s.wrappedValue.downloadQueueEnabled {
                    NumberField(title: "Download Queue Size", unit: nil, value: s.downloadQueueSize)
                }
                Toggle("Limit Active Seeds", isOn: s.seedQueueEnabled)
                if s.wrappedValue.seedQueueEnabled {
                    NumberField(title: "Seed Queue Size", unit: nil, value: s.seedQueueSize)
                }
                Toggle("Treat Idle Torrents as Stalled", isOn: s.queueStalledEnabled)
                if s.wrappedValue.queueStalledEnabled {
                    NumberField(title: "Idle For", unit: "min", value: s.queueStalledMinutes)
                }
            }

            Section("Server") {
                LabeledContent("Version", value: s.wrappedValue.version)
                LabeledContent("RPC Version", value: "\(s.wrappedValue.rpcVersion)")
            }

            if let error {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
    }

    /// Bridges "minutes after midnight" to a `Date` for `DatePicker`.
    private func minutes(_ binding: Binding<Int>) -> Binding<Date> {
        Binding {
            Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(binding.wrappedValue * 60))
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            binding.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
    }

    private func testPort() async {
        portTest = String(localized: "Testing…")
        do {
            portTest = try await store.client.portTest() ? String(localized: "Open") : String(localized: "Closed")
        } catch {
            portTest = String(localized: "Failed")
        }
    }

    private func updateBlocklist() async {
        blocklistResult = String(localized: "Updating…")
        do {
            let size = try await store.client.blocklistUpdate()
            blocklistResult = String(localized: "\(size) rules")
        } catch {
            blocklistResult = String(localized: "Failed")
        }
    }

    private func save() async {
        guard let original, let draft else { return }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            try await store.updateSession(SessionUpdate(from: original, to: draft))
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct NumberField: View {
    let title: LocalizedStringKey
    let unit: String?
    @Binding var value: Int
    var grouping = true

    var body: some View {
        LabeledContent(title) {
            HStack {
                TextField(title, value: $value, format: grouping ? .number : .number.grouping(.never))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                if let unit {
                    Text(unit).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Toggles for the days of Transmission's `alt-speed-time-day` bit mask (Sunday = 1 … Saturday = 64).
private struct WeekdayPicker: View {
    @Binding var mask: Int

    var body: some View {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        let first = Calendar.current.firstWeekday - 1
        HStack {
            Text("Days")
            Spacer()
            ForEach(0..<7, id: \.self) { offset in
                let day = (first + offset) % 7
                let bit = 1 << day
                Button(symbols[day]) {
                    mask ^= bit
                }
                .buttonStyle(.bordered)
                .tint(mask & bit != 0 ? .accentColor : .secondary)
                .accessibilityAddTraits(mask & bit != 0 ? .isSelected : [])
            }
        }
    }
}
