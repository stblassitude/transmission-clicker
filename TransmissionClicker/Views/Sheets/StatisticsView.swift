import SwiftUI
import TransmissionKit

/// Transfer statistics of the current session and of all time (`session-stats`).
struct StatisticsView: View {
    let store: TorrentStore

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            if let stats = store.stats {
                Section("Now") {
                    LabeledContent("Torrents", value: stats.torrentCount.formatted())
                    LabeledContent("Active", value: stats.activeTorrentCount.formatted())
                    LabeledContent("Paused", value: stats.pausedTorrentCount.formatted())
                    LabeledContent("Download Speed", value: Format.speed(stats.downloadSpeed))
                    LabeledContent("Upload Speed", value: Format.speed(stats.uploadSpeed))
                }
                if let current = stats.current {
                    totals(current, title: "Current Session")
                }
                if let cumulative = stats.cumulative {
                    totals(cumulative, title: "All Time")
                }
            } else {
                ProgressView()
            }
        }
        .monospacedDigit()
        .navigationTitle("Statistics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func totals(_ totals: SessionStats.Totals, title: LocalizedStringKey) -> some View {
        Section(title) {
            LabeledContent("Downloaded", value: Format.bytes(totals.downloadedBytes))
            LabeledContent("Uploaded", value: Format.bytes(totals.uploadedBytes))
            LabeledContent("Ratio", value: totals.downloadedBytes > 0
                ? Format.ratio(Double(totals.uploadedBytes) / Double(totals.downloadedBytes))
                : "–")
            LabeledContent("Files Added", value: totals.filesAdded.formatted())
            LabeledContent("Sessions", value: totals.sessionCount.formatted())
            LabeledContent("Running Time", value: Format.duration(totals.secondsActive))
        }
    }
}
