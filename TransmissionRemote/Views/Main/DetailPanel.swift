import SwiftUI

/// A panel across the bottom of the torrent list, like transgui's info pane. Drag the handle on
/// its top edge to resize it; the height is remembered.
struct DetailPanel<Content: View>: View {
    /// Height of the area the panel lives in, to keep some of the list visible.
    let availableHeight: CGFloat
    @ViewBuilder let content: Content

    @AppStorage("detailPanelHeight") private var storedHeight = 320.0
    @State private var dragStartHeight: Double?

    private static var minHeight: Double { 180 }

    private var maxHeight: Double {
        max(Self.minHeight, availableHeight - 160)
    }

    private var height: Double {
        min(max(storedHeight, Self.minHeight), maxHeight)
    }

    var body: some View {
        VStack(spacing: 0) {
            handle
            content
        }
        .frame(height: height)
        .background(.background)
    }

    private var handle: some View {
        ZStack {
            Divider()
                .frame(maxHeight: .infinity, alignment: .top)
            Capsule()
                .fill(.tertiary)
                .frame(width: 36, height: 5)
        }
        .frame(height: 14)
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let start = dragStartHeight ?? height
                    dragStartHeight = start
                    storedHeight = min(max(start - value.translation.height, Self.minHeight), maxHeight)
                }
                .onEnded { _ in dragStartHeight = nil }
        )
        .accessibilityElement()
        .accessibilityLabel("Resize Details")
        .accessibilityValue(Text(height.formatted(.number.precision(.fractionLength(0)))))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: storedHeight = min(height + 60, maxHeight)
            case .decrement: storedHeight = max(height - 60, Self.minHeight)
            @unknown default: break
            }
        }
    }
}
