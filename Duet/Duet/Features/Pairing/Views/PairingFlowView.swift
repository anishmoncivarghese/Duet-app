import SwiftUI

struct PairingFlowView: View {
    @Environment(PairingCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    /// True once the user has scanned/submitted a code, so `.connecting` shows
    /// "Pairing…" instead of the inviter-side "Generating pair code…".
    @State private var isAccepting: Bool = false
    /// True when the current error originated from a scan or code-entry attempt.
    /// Used to show the "Enter code instead" secondary button on the error screen,
    /// since coordinator.phase is always .error by the time the button is evaluated.
    @State private var originatedFromScan: Bool = false

    var body: some View {
        Group {
            switch coordinator.phase {
            case .idle, .preflight, .choosingRole:
                if case .preflight = coordinator.phase {
                    PairingProgressView(message: "Checking iCloud…", showCancel: false, onCancel: {})
                } else {
                    PairRoleChooserView(
                        initialName: coordinator.myDisplayNameForPairing,
                        onShowMyQR: { name in
                            coordinator.stageMyDisplayName(name)
                            Task { await coordinator.beginInvite() }
                        },
                        onScanPartner: { name in
                            coordinator.stageMyDisplayName(name)
                            Task { await coordinator.beginScan() }
                        },
                        onCancel: dismissFlow
                    )
                }
            case .inviting(let state):
                InviterQRView(state: state, onCancel: dismissFlow)
            case .scanning:
                ScannerView(
                    onDecoded: { url in
                        isAccepting = true
                        originatedFromScan = true
                        Task { await coordinator.handleScannedShareURL(url) }
                    },
                    onUseCode: { Task { await coordinator.beginCodeEntry() } },
                    onCancel: dismissFlow
                )
            case .enteringCode:
                ManualCodeEntryView(
                    onSubmit: { code in
                        isAccepting = true
                        originatedFromScan = true
                        Task { await coordinator.submitCode(code) }
                    },
                    onCancel: dismissFlow
                )
            case .connecting:
                PairingProgressView(
                    message: isAccepting ? "Pairing…" : "Generating pair code…",
                    onCancel: dismissFlow
                )
            case .exchangingNames:
                // Both sides now pass through this phase silently. Inviter is push-driven;
                // acceptor finalizes automatically via .task below — both use the name
                // already on the local Partnership (set during onboarding).
                PairingProgressView(message: "Finishing up…", showCancel: false, onCancel: {})
                    .task {
                        if isAccepting {
                            await coordinator.finalizeAsAcceptor()
                        }
                    }
            case .paired:
                PairedDoneView(onDone: dismissFlow)
                    .task {
                        // Propagation gap: the inviter writes their display name to the
                        // shared CloudKit record, but the acceptor may read the snapshot
                        // before that write has propagated (especially on role-swap re-pairs
                        // where the old name is still cached on the record). A 2-second
                        // refresh while the success screen is visible corrects this so the
                        // You tab shows the right names by the time the user taps Done.
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        await coordinator.refreshSharedSnapshot()
                    }
            case .error(let err):
                PairingErrorView(
                    error: err,
                    showSecondary: err.recovery == .retry && originatedFromScan,
                    onPrimary: { Task { await primaryAction(for: err) } },
                    onSecondary: { Task { await coordinator.beginCodeEntry() } },
                    onDismiss: dismissFlow
                )
            }
        }
        .task { if case .idle = coordinator.phase { await coordinator.beginPairing() } }
        // Sheet teardown cleanup. The coordinator outlives the sheet (it's an @Environment
        // injected from the app root), so without this, stale .phase from a prior
        // presentation bleeds into the next one — the source of the "Try again" / stale
        // .inviting / "Something went wrong on retap" symptoms. Ensures phase is .idle
        // whenever the sheet is gone, regardless of dismissal route (in-sheet button,
        // swipe-down, parent navigation, app backgrounding).
        .onDisappear { Task { await coordinator.cancel() } }
    }

    private func primaryAction(for err: PairingError) async {
        switch err.recovery {
        case .retry: await coordinator.retry()
        case .regenerate: await coordinator.retry()
        case .openSettings:
            if let url = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(url) }
        case .dismiss: dismissFlow()
        case .unpairAndContinue:
            await coordinator.unpairAndContinue()
        }
    }

    private func dismissFlow() {
        originatedFromScan = false
        dismiss()
    }
}

private struct PairedDoneView: View {
    let onDone: () -> Void
    var body: some View {
        VStack(spacing: DSpacing.l) {
            Spacer()
            Image(systemName: "checkmark.circle.fill").font(.system(size: 72)).foregroundStyle(DColor.Semantic.success)
            Text("You're paired!").font(DType.title2).foregroundStyle(DColor.Text.primary)
            Spacer()
            PrimaryButton(title: "Done", action: onDone)
                .padding(.horizontal, DSpacing.xl)
                .padding(.bottom, DSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
    }
}
