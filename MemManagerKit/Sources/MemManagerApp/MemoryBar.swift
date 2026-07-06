import SwiftUI
import MemManagerKit

/// A single horizontal stacked bar of the physical-RAM breakdown, sized by bytes.
struct MemoryBar: View {
    let snapshot: MemorySnapshot

    private var segments: [(color: Color, bytes: UInt64)] {
        [
            (MemColor.app, snapshot.appMemory),
            (MemColor.wired, snapshot.wired),
            (MemColor.compressed, snapshot.compressed),
            (MemColor.cached, snapshot.cachedFiles),
            (MemColor.free, remainingFree),
        ]
    }

    /// Whatever the categories above don't account for is shown as free headroom,
    /// so the bar always fills exactly the physical total.
    private var remainingFree: UInt64 {
        let accounted = snapshot.appMemory &+ snapshot.wired
            &+ snapshot.compressed &+ snapshot.cachedFiles
        return snapshot.total > accounted ? snapshot.total - accounted : 0
    }

    var body: some View {
        GeometryReader { geo in
            let total = max(1, Double(snapshot.total))
            HStack(spacing: 1) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                    Rectangle()
                        .fill(seg.color)
                        .frame(width: geo.size.width * (Double(seg.bytes) / total))
                }
            }
        }
        .frame(height: 22)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(.separator, lineWidth: 0.5)
        )
    }
}
