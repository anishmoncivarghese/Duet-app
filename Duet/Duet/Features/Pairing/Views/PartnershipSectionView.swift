// swiftlint:disable identifier_name
import SwiftUI

struct PartnershipSectionView: View {
    let partnership: Partnership?
    let coordinatorPhase: PairingPhase
    let onPair: () -> Void
    let onReinvite: () -> Void
    /// Request to unpair (from the active state). Parent owns the confirmation dialog —
    /// see `YouView` — because nesting `.confirmationDialog` inside a `List` row in
    /// SwiftUI on iOS 26 races with the parent's `.sheet(item:)` and produces sheet
    /// flashing + button hit-test swapping (Edit-Save formerly opening Unpair, etc.).
    /// Lifting the dialogs to the same hierarchy level as `.sheet(item:)` resolves both.
    let onRequestUnpair: () -> Void
    let onEditName: () -> Void
    var onCancelPending: (() -> Void)?
    /// Request to unpair permanently (from the unpaired-window state). Same parent-owned
    /// confirmation pattern as `onRequestUnpair`.
    var onRequestUnpairPermanently: (() -> Void)?

    var body: some View {
        switch derivedState {
        case .solo:
            soloView
        case .pendingInviter:
            pendingView
        case .active(let p):
            activeView(p)
        case .unpairedWithinWindow(let p):
            unpairedView(p)
        case .unpairedExpired:
            soloView
        }
    }

    // MARK: - Derived state

    /// Renamed from `State` to avoid colliding with SwiftUI's `@State` attribute now
    /// that the view holds local `@State` properties.
    enum DerivedState {
        case solo
        case pendingInviter
        case active(Partnership)
        case unpairedWithinWindow(Partnership)
        case unpairedExpired
    }

    var derivedState: DerivedState {
        if case .inviting = coordinatorPhase { return .pendingInviter }
        guard let p = partnership else { return .solo }
        switch p.pairingStatus {
        case .solo: return .solo
        case .pending: return .pendingInviter
        case .active: return .active(p)
        case .unpaired:
            if let u = p.unpairedAt,
               Date().timeIntervalSince(u) <= TimeInterval(PairingConstants.rePairWindowDays * 24 * 3600) {
                return .unpairedWithinWindow(p)
            }
            return .unpairedExpired
        case .migrating: return .active(p)
        }
    }

    // MARK: - Subviews
    private var soloView: some View {
        Card {
            VStack(alignment: .leading, spacing: DSpacing.m) {
                Text("You don't have a partner yet.").font(DType.body).foregroundStyle(DColor.Text.secondary)
                PrimaryButton(title: "Pair with partner", action: onPair)
            }
        }
    }

    private var pendingView: some View {
        Card {
            VStack(alignment: .leading, spacing: DSpacing.s) {
                Text("Waiting for partner to accept…").font(DType.headline)
                SecondaryButton(title: "Cancel", action: { (onCancelPending ?? onRequestUnpair)() })
            }
        }
    }

    private func activeView(_ p: Partnership) -> some View {
        // Names live in partnerA/B fields by ROLE, not by which device this is. The
        // local user's own name is partnerA's field if they're the inviter, partnerB's
        // if they're the acceptor — same swap on the partner row.
        let myName = (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? "You"
        let partnerName = (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "Partner"
        return Card {
            VStack(alignment: .leading, spacing: DSpacing.m) {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").font(.system(size: 12, weight: .semibold))
                    Text("End-to-end encrypted").font(DType.caption.weight(.semibold))
                }
                .foregroundStyle(.green)
                .padding(.horizontal, DSpacing.s).padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: DRadius.sm))

                row(name: myName, subtitle: "You", tint: Color(red: 0.91, green: 0.27, blue: 0.43), paired: false)
                Divider()
                row(name: partnerName, subtitle: "Partner", tint: Color(red: 0.66, green: 0.33, blue: 0.97), paired: true)
                Divider()
                Button(action: onEditName) {
                    HStack {
                        Text("Edit my display name")
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DColor.Text.secondary)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(DColor.Text.primary)
                Divider()
                Button(action: onRequestUnpair) {
                    HStack(spacing: 6) {
                        Image(systemName: "heart.slash.fill").font(.system(size: 14, weight: .semibold))
                        Text("Unpair")
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(DColor.Semantic.error)
            }
        }
    }

    private func unpairedView(_ p: Partnership) -> some View {
        // Same role-aware lookup as activeView — the partner is always "the other side".
        let partnerName = (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "your partner"
        return Card {
            VStack(alignment: .leading, spacing: DSpacing.m) {
                Text("Recently unpaired with \(partnerName).").font(DType.body)
                if let u = p.unpairedAt {
                    let deadline = u.addingTimeInterval(TimeInterval(PairingConstants.rePairWindowDays * 24 * 3600))
                    Text("Your shared data is safe until \(deadline.formatted(date: .abbreviated, time: .omitted)).")
                        .font(DType.subheadline).foregroundStyle(DColor.Text.secondary)
                }
                PrimaryButton(title: "Re-invite \(partnerName)", action: onReinvite)
                Button("Unpair permanently") {
                    (onRequestUnpairPermanently ?? onRequestUnpair)()
                }
                .buttonStyle(.plain)
                .foregroundStyle(DColor.Semantic.error).font(DType.callout)
            }
        }
    }

    private func row(name: String, subtitle: String, tint: Color, paired: Bool) -> some View {
        HStack(spacing: DSpacing.m) {
            InitialsAvatarView(name: name, size: 44, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(DType.headline).foregroundStyle(DColor.Text.primary)
                HStack(spacing: 6) {
                    Text(subtitle).font(DType.subheadline).foregroundStyle(DColor.Text.secondary)
                    if paired {
                        HStack(spacing: 4) {
                            Image(systemName: "heart.fill").font(.system(size: 9, weight: .bold))
                            Text("Paired").font(DType.caption.weight(.semibold))
                        }
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.green.opacity(0.14), in: Capsule())
                    }
                }
            }
            Spacer()
        }
    }
}
