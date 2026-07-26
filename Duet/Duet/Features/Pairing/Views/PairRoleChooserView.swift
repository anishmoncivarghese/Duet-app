import SwiftUI

struct PairRoleChooserView: View {
    /// Pre-fill for the name field — the user's current display name (role-aware).
    let initialName: String
    /// Called with the confirmed name when the user chooses to show their QR.
    let onShowMyQR: (String) -> Void
    /// Called with the confirmed name when the user chooses to scan.
    let onScanPartner: (String) -> Void
    let onCancel: () -> Void

    @State private var name: String = ""

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canProceed: Bool { !trimmedName.isEmpty }

    var body: some View {
        VStack(spacing: DSpacing.l) {
            VStack(spacing: DSpacing.xs) {
                Text("Pair with your partner").font(DType.title2).foregroundStyle(DColor.Text.primary)
                Text("Only one of you needs to start.")
                    .font(DType.subheadline).foregroundStyle(DColor.Text.secondary)
            }
            .padding(.top, DSpacing.xl)
            .padding(.horizontal, DSpacing.xl)

            // Name confirmation — the field your partner will see. Pre-filled with
            // your current name; required before pairing so a blank name (after
            // Start-fresh or a skipped onboarding) can never silently pair as "Partner".
            VStack(alignment: .leading, spacing: DSpacing.xs) {
                Text("Your name").font(DType.subheadline).foregroundStyle(DColor.Text.secondary)
                DisplayNameField(text: $name)
                Text("Your partner will see this name.")
                    .font(DType.caption).foregroundStyle(DColor.Text.secondary)
            }
            .padding(.horizontal, DSpacing.xl)

            roleCard(
                icon: "qrcode", title: "Show my QR",
                subtitle: "Your partner scans it.",
                action: { Haptics.impactMedium(); onShowMyQR(trimmedName) }
            )
            roleCard(
                icon: "qrcode.viewfinder", title: "Scan partner's QR",
                subtitle: "They've already started.",
                action: { Haptics.impactMedium(); onScanPartner(trimmedName) }
            )
            Spacer()
            SecondaryButton(title: "Cancel") { onCancel() }
                .padding(.horizontal, DSpacing.xl)
                .padding(.bottom, DSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
        .onAppear { if name.isEmpty { name = initialName } }
    }

    private func roleCard(icon: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Card {
                HStack(spacing: DSpacing.m) {
                    Image(systemName: icon)
                        .font(.system(size: 28))
                        .foregroundStyle(canProceed ? DColor.Brand.primary : DColor.Text.secondary)
                    VStack(alignment: .leading, spacing: DSpacing.xxs) {
                        Text(title).font(DType.headline).foregroundStyle(DColor.Text.primary)
                        Text(subtitle).font(DType.subheadline).foregroundStyle(DColor.Text.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DColor.Text.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!canProceed)
        .opacity(canProceed ? 1 : 0.5)
        .padding(.horizontal, DSpacing.l)
    }
}
