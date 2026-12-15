import SwiftUI

/// Lays children out left to right and wraps to new lines, centring each line.
/// Children wider than the line are offered the full width, so long text wraps
/// instead of clipping.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 10

    private struct Row {
        var indices: [Int] = []
        var sizes: [CGSize] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = makeRows(maxWidth: maxWidth, subviews: subviews)
        let contentWidth = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(0, rows.count - 1))
        let width: CGFloat
        if let proposed = proposal.width, proposed.isFinite {
            width = proposed
        } else {
            width = contentWidth
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = makeRows(maxWidth: bounds.width, subviews: subviews)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX + max(0, (bounds.width - row.width) / 2)
            for (position, index) in row.indices.enumerated() {
                let size = row.sizes[position]
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private func makeRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        let widthProposal: CGFloat? = maxWidth.isFinite ? maxWidth : nil
        for index in subviews.indices {
            let measured = subviews[index].sizeThatFits(ProposedViewSize(width: widthProposal, height: nil))
            let width = min(measured.width, maxWidth)
            if !current.indices.isEmpty, current.width + spacing + width > maxWidth {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? width : current.width + spacing + width
            current.indices.append(index)
            current.sizes.append(CGSize(width: width, height: measured.height))
            current.height = max(current.height, measured.height)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
