// Duet/Duet/Duet/Features/Expenses/Views/CategoryFlowLayout.swift
import SwiftUI

/// A simple flow layout that arranges subviews left-to-right, wrapping to a new
/// row when the next subview would overflow the available width. Used for the
/// expense category chip picker so all categories are visible without horizontal
/// scrolling.
struct CategoryFlowLayout: Layout {
    var spacing: CGFloat = 8
    var rowSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = computeRows(maxWidth: maxWidth, subviews: subviews)
        var height: CGFloat = 0
        for (index, row) in rows.enumerated() {
            let rowHeight = row.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
            height += rowHeight
            if index < rows.count - 1 { height += rowSpacing }
        }
        return CGSize(width: maxWidth == .infinity ? widestRow(rows) : maxWidth, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let rows = computeRows(maxWidth: bounds.width, subviews: subviews)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX
            let rowHeight = row.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
            for subview in row {
                let size = subview.sizeThatFits(.unspecified)
                subview.place(
                    at: CGPoint(x: x, y: y + (rowHeight - size.height) / 2),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += rowHeight + rowSpacing
        }
    }

    // MARK: - Row computation

    private func computeRows(maxWidth: CGFloat, subviews: Subviews) -> [[LayoutSubviews.Element]] {
        var rows: [[LayoutSubviews.Element]] = [[]]
        var currentX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            let needed = currentX == 0 ? size.width : currentX + spacing + size.width
            if needed > maxWidth, !rows[rows.count - 1].isEmpty {
                rows.append([subview])
                currentX = size.width
            } else {
                rows[rows.count - 1].append(subview)
                currentX = needed
            }
        }
        return rows
    }

    private func widestRow(_ rows: [[LayoutSubviews.Element]]) -> CGFloat {
        rows.map { row in
            row.reduce(0) { $0 + $1.sizeThatFits(.unspecified).width } +
            CGFloat(max(0, row.count - 1)) * spacing
        }.max() ?? 0
    }
}
