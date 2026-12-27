import SwiftUI
import xLib6000

struct FlagOverlay: View {
    let model: PanadapterModel

    struct Placement: Identifiable {
        let flag: SliceFlagModel
        let frame: CGRect
        let isSplit: Bool
        var id: ObjectIdentifier { ObjectIdentifier(flag) }
    }

    var body: some View {
        GeometryReader { geometry in
            ForEach(placements(in: geometry.size)) { placement in
                SliceFlag(flag: placement.flag, canCollapse: true, isSplit: placement.isSplit)
                    .frame(width: placement.frame.width, height: placement.frame.height)
                    .position(x: placement.frame.midX, y: placement.frame.midY)
            }
        }
        .clipped()
    }

    // Use the same rectangles for SwiftUI placement and AppKit event routing.
    func placements(in size: CGSize) -> [Placement] {
        let range = model.range
        guard range.end > range.start, size.width > 0 else { return [] }
        let scale = size.width / CGFloat(range.end - range.start)
        let flags = model.flags.values.sorted {
            let left = $0.receiver
            let right = $1.receiver
            if left.frequency == right.frequency { return left.slice.id < right.slice.id }
            return left.frequency < right.frequency
        }
        let splitIDs = Set(flags.compactMap { $0.receiver.split.splitID })
        let offset: CGFloat = 7.5
        let gap: CGFloat = 10
        var result: [Placement] = []
        for flag in flags {
            let anchor = CGFloat(flag.receiver.frequency - range.start) * scale
            guard anchor >= 0, anchor <= size.width else { continue }
            let width = flag.state.width
            let height = flag.state.height
            let left = anchor - offset - width
            let right = anchor + offset
            let limit = max(0, size.width - width)
            // Prefer the left side, then the right. Stack crowded flags only when
            // neither side has room and the full panel fits below an existing flag.
            let candidates = [left, right].filter { $0 >= 0 && $0 <= limit }
            let positions = candidates.isEmpty ? [min(limit, max(0, left))] : candidates
            var frame = CGRect(x: positions[0], y: 0, width: width, height: height)
            let rows = [CGFloat.zero] + result.map { $0.frame.maxY + gap }.sorted()
            search: for y in rows where y == 0 || y + height <= size.height {
                for x in positions {
                    let candidate = CGRect(x: x, y: y, width: width, height: height)
                    if !result.contains(where: { $0.frame.insetBy(dx: -gap, dy: -gap).intersects(candidate) }) {
                        frame = candidate
                        break search
                    }
                }
            }
            result.append(Placement(flag: flag, frame: frame, isSplit: splitIDs.contains(flag.receiver.slice.id)))
        }
        return result
    }
}

final class FlagOverlayHost: NSHostingView<FlagOverlay> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        var local = convert(point, from: superview)
        if !isFlipped { local.y = bounds.height - local.y }
        guard bounds.contains(local),
              rootView.placements(in: bounds.size).contains(where: { $0.frame.contains(local) }) else { return nil }
        return super.hitTest(point)
    }
}
