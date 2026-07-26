// Duet/Duet/Duet/DesignSystem/Components/PartnerAvatarsView.swift
import SwiftUI

/// Two overlapping initial-avatars (you + partner) — a small pairing-confirmation
/// badge for the Home header, e.g. "A" and "T" for Anish & Teenu.
struct PartnerAvatarsView: View {
    let myName: String
    let partnerName: String
    var size: CGFloat = 30

    var body: some View {
        HStack(spacing: -size * 0.35) {
            avatar(myName, tint: DColor.Brand.primary)   // you = rose
            avatar(partnerName, tint: DColor.Brand.accent) // partner = coral
        }
    }

    private func avatar(_ name: String, tint: Color) -> some View {
        InitialsAvatarView(name: name, size: size, tint: tint)
            .overlay(Circle().stroke(DColor.Surface.base, lineWidth: 2))
    }
}
