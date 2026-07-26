// Duet/Duet/Duet/Features/Shared/PairedSyncingView.swift
import SwiftUI

/// Shown when the user IS paired but a feature's coordinator hasn't finished
/// building yet (CloudKit/keys still syncing right after launch). Replaces the
/// old behaviour of flashing the full "pair with partner" prompt during that
/// window — see `AppState.shouldShowPairedUI`.
struct PairedSyncingView: View {
    var title: String = "Syncing…"

    var body: some View {
        VStack(spacing: DSpacing.m) {
            ProgressView()
            Text(title)
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
    }
}
