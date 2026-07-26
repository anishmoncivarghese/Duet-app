// Duet/Duet/Duet/Features/AppUpdate/Views/UpdateAvailableHomeTile.swift
import SwiftUI

/// Carousel card shown as the FIRST page when a newer App Store version exists.
/// Tapping opens the App Store. Hidden entirely when the app is up to date.
struct UpdateAvailableHomeTile: View {
    let version: String
    let notes: String?
    let url: URL?
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            if let url { openURL(url) }
        } label: {
            Card {
                HStack(spacing: DSpacing.m) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(DColor.Brand.primary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Update available")
                            .font(DType.headline)
                            .foregroundStyle(DColor.Text.primary)
                        Text(subtitle)
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DColor.Text.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var subtitle: String {
        if let n = notes?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty {
            return "v\(version) · \(n)"
        }
        return "v\(version) · Tap to update"
    }
}
