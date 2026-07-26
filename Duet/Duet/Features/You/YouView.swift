import SwiftData
import SwiftUI

struct YouView: View {
    @Environment(AppState.self) private var state
    @Environment(PairingCoordinator.self) private var coordinator
    @Environment(RulesCoordinator.self) private var rulesCoordinator: RulesCoordinator?
    @Environment(\.modelContext) private var modelContext
    // Single sheet selector — multiple `.sheet(isPresented:)` modifiers on one view
    // trigger a SwiftUI runtime warning ("only a single sheet is supported") and can
    // race during dismiss/present transitions.
    @State private var activeSheet: ActiveSheet?
    /// Confirmation dialogs live here (not in `PartnershipSectionView`) because nesting
    /// `.confirmationDialog` inside a `List` row alongside the parent's `.sheet(item:)`
    /// caused two real bugs in iOS 26:
    /// 1. First-tap on Edit my display name → sheet opens then immediately self-dismisses.
    /// 2. Tap on Unpair → the `editName` sheet opens instead of the unpair confirmation.
    /// Lifting the dialogs to the same hierarchy level as `.sheet(item:)` resolves both.
    @State private var showUnpairConfirm: Bool = false
    @State private var showUnpairPermanentlyConfirm: Bool = false
    @State private var showStartFreshConfirm = false
    @State private var showLocationDeniedAlert = false
    @State private var versionTapCount = 0
    /// Diagnostics row is hidden from App Store users; 5 taps on the version row toggles it.
    @AppStorage("duet.diagnosticsUnlocked") private var diagnosticsUnlocked = false

    private var diagnosticsVisible: Bool {
        #if DEBUG
        return true
        #else
        return diagnosticsUnlocked
        #endif
    }

    enum ActiveSheet: Identifiable {
        case pairing, editName
        var id: Self { self }
    }

    /// Cached partner-name for the dialog text — recomputed on render from the local
    /// partnership so the confirmation always shows the correct name regardless of role.
    private var partnerNameForDialog: String {
        guard let p = state.partnership else { return "your partner" }
        return (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "your partner"
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    private func appearanceIcon(_ mode: AppearanceMode) -> String {
        switch mode {
        case .system: "gearshape.fill"
        case .light:  "sun.max.fill"
        case .dark:   "moon.fill"
        }
    }

    private var appearanceControl: some View {
        HStack(spacing: 4) {
            ForEach(AppearanceMode.allCases, id: \.self) { mode in
                let selected = state.appearanceMode == mode
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { state.appearanceMode = mode }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: appearanceIcon(mode)).font(.system(size: 13, weight: .semibold))
                        Text(mode.label).font(DType.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(selected ? DColor.Text.primary : DColor.Text.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(selected ? DColor.Surface.elevated : Color.clear, in: Capsule())
                    .overlay(selected ? Capsule().stroke(DColor.Border.subtle, lineWidth: 1) : nil)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(DColor.Surface.card, in: Capsule())
        .overlay(Capsule().stroke(DColor.Border.subtle, lineWidth: 1))
    }

    private func settingRow(icon: String, tint: Color, title: String,
                            subtitle: String?, titleColor: Color = DColor.Text.primary) -> some View {
        HStack(spacing: DSpacing.m) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.16))
                .frame(width: 38, height: 38)
                .overlay(Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(tint))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(DType.body).foregroundStyle(titleColor)
                if let subtitle {
                    Text(subtitle).font(DType.caption).foregroundStyle(DColor.Text.secondary)
                }
            }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Appearance") {
                    appearanceControl
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                }
                Section("Calendar") {
                    Toggle(isOn: Binding(
                        get: { CalendarExportService.isEnabled() },
                        set: { enabled in
                            Task {
                                if enabled {
                                    try? await CalendarExportService.enable(context: modelContext)
                                } else {
                                    try? await CalendarExportService.disable(context: modelContext)
                                }
                            }
                        }
                    )) {
                        settingRow(icon: "calendar", tint: .red,
                                   title: "Sync with Apple Calendar",
                                   subtitle: "Exports shared events to your iOS Calendar")
                    }
                    Toggle(isOn: Binding(
                        get: { UserDefaults.standard.object(forKey: "cal.notifyPartnerAdded") as? Bool ?? true },
                        set: { UserDefaults.standard.set($0, forKey: "cal.notifyPartnerAdded") }
                    )) {
                        settingRow(icon: "bell.badge.fill", tint: .purple,
                                   title: "Notify when partner adds event", subtitle: nil)
                    }
                }
                .tint(DColor.Brand.primary)
                .listRowBackground(DColor.Surface.card)
                Section("Location") {
                    // Reads OFF until the user has granted OS location permission — showing
                    // it ON with no consent prompt is what Apple rejected under 5.1.5
                    // (v1.1 build 2). Flipping it on drives the proper consent flow.
                    Toggle(isOn: Binding(
                        get: {
                            LocationSharingToggleHelper.isOn(
                                authStatus: LocationUploadService.shared.authStatus,
                                sharingEnabled: LocationUploadService.shared.sharingEnabled
                            )
                        },
                        set: { newValue in
                            switch LocationSharingToggleHelper.actionForFlip(
                                to: newValue,
                                authStatus: LocationUploadService.shared.authStatus
                            ) {
                            case .requestPermission:
                                LocationUploadService.shared.setSharingEnabled(true)
                                LocationUploadService.shared.requestAlwaysAuthorization()
                            case .openSettings:
                                showLocationDeniedAlert = true
                            case .setSharing(let enabled):
                                LocationUploadService.shared.setSharingEnabled(enabled)
                            }
                        }
                    )) {
                        settingRow(icon: "location.fill", tint: .blue,
                                   title: "Share my location",
                                   subtitle: "Turn off to save battery — your partner will see that sharing is off")
                    }
                    .alert("Location access is off", isPresented: $showLocationDeniedAlert) {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("To share your location, allow location access for MyDuet in Settings.")
                    }
                }
                .tint(DColor.Brand.primary)
                .listRowBackground(DColor.Surface.card)
                Section("Your pairing") {
                    PartnershipSectionView(
                        partnership: state.partnership,
                        coordinatorPhase: coordinator.phase,
                        onPair: { activeSheet = .pairing },
                        onReinvite: { Task { await coordinator.reinvite(); activeSheet = .pairing } },
                        onRequestUnpair: { showUnpairConfirm = true },
                        onEditName: { activeSheet = .editName },
                        onCancelPending: { Task { await coordinator.cancel() } },
                        onRequestUnpairPermanently: { showUnpairPermanentlyConfirm = true }
                    )
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                }
                Section("Data") {
                    Button(role: .destructive) { showStartFreshConfirm = true } label: {
                        settingRow(icon: "trash.fill", tint: .red,
                                   title: "Start fresh — delete my data", subtitle: nil,
                                   titleColor: DColor.Semantic.error)
                    }
                    // Read-only troubleshooting screen. Hidden from App Store users:
                    // unlocked by tapping the version row 5 times (always visible in DEBUG).
                    if diagnosticsVisible {
                        NavigationLink {
                            PairingDiagnosticsView(partnership: state.partnership)
                        } label: {
                            settingRow(icon: "waveform.path.ecg", tint: DColor.Text.secondary,
                                       title: "Pairing diagnostics",
                                       subtitle: "Troubleshooting info for support")
                        }
                    }
                }
                .listRowBackground(DColor.Surface.card)

                Section {
                    Text("MyDuet · v\(appVersion)")
                        .font(DType.caption)
                        .foregroundStyle(DColor.Text.secondary)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            versionTapCount += 1
                            if versionTapCount >= 5 {
                                versionTapCount = 0
                                diagnosticsUnlocked.toggle()
                            }
                        }
                }
            }
            .scrollContentBackground(.hidden)
            .background(DColor.Surface.base)
            .navigationTitle("You")
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .pairing: PairingFlowView()
                case .editName: EditMyNameView(onClose: { activeSheet = nil })
                }
            }
            .confirmationDialog(
                "Unpair from \(partnerNameForDialog)?",
                isPresented: $showUnpairConfirm,
                titleVisibility: .visible
            ) {
                Button("Unpair", role: .destructive) {
                    Task { await coordinator.unpair() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You'll have 30 days to re-pair before your shared data is deleted.")
            }
            .confirmationDialog(
                "Permanently unpair from \(partnerNameForDialog)?",
                isPresented: $showUnpairPermanentlyConfirm,
                titleVisibility: .visible
            ) {
                Button("Unpair permanently", role: .destructive) {
                    Task { await coordinator.unpairPermanently() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This deletes all your shared history with \(partnerNameForDialog) from iCloud — messages, rules, expenses, everything. It CANNOT be recovered, even if you re-pair.\n\nWant to keep your history? Use plain \"Unpair\" instead — it gives you 30 days to re-pair with everything intact.")
            }
            .confirmationDialog(
                "Delete all data on this phone?",
                isPresented: $showStartFreshConfirm,
                titleVisibility: .visible
            ) {
                Button("Delete everything", role: .destructive) {
                    // Local-only purge. We deliberately do NOT delete iCloud zones here: doing
                    // so out from under the live NSPersistentCloudKitContainer is unreliable
                    // (it re-creates + re-uploads) and the async teardown can race a fresh
                    // re-pair and nuke the new share. Instead, re-pairing now SELF-HEALS past
                    // any stale/resurrected state (inviter retries internally; acceptor has
                    // one-tap "Unpair and continue"). See issues.md 2026-06-10 build 219.
                    SharedDataPurge.purgeLocal(context: modelContext)
                    // Route back through onboarding so the name screen re-collects a display
                    // name (otherwise the app lands on the tabs with an empty name → pairs as
                    // "Partner"). Clearing the refs sends RootRoute.decide to .onboarding.
                    state.partnership = nil
                    state.hasCompletedOnboarding = false
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This erases all data on THIS phone and resets pairing here. It CANNOT be recovered — re-pairing starts a fresh history, it does not bring your old data back. Your partner's phone is not affected.\n\nIf you just want to detach and keep your history, use \"Unpair\" instead (30 days to re-pair).")
            }
            // Re-fetch the shared snapshot on tab appearance so a partner-side display
            // name write that hadn't synced at finalize-time shows up. Cheap, idempotent.
            .task(id: state.partnership?.pairingStatus.rawValue) {
                if state.partnership?.pairingStatus == .active {
                    await coordinator.refreshSharedSnapshot()
                }
            }
            // Poll for incoming rule changes while the You tab is visible (30s cadence).
            .task(id: rulesCoordinator == nil) {
                guard let rc = rulesCoordinator else { return }
                await rc.handleIncomingZoneChange()
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30))
                    await rc.handleIncomingZoneChange()
                }
            }
        }
    }
}

@MainActor
@Observable
final class EditMyNameViewModel {
    /// Mirrors `SaveResult` but tagged for view-layer rendering. `idle` and `saving`
    /// are UI-only; `savedOK` / `shareNotFound` / `offline` / `cloudFailed` map 1:1
    /// from the coordinator's `SaveResult`.
    enum SaveState: Sendable {
        case idle
        case saving
        case savedOK
        case shareNotFound
        case offline
        case cloudFailed(Error)
    }

    private(set) var saveState: SaveState = .idle

    func beginSave() { saveState = .saving }
    func recordResult(_ result: SaveResult) {
        switch result {
        case .ok: saveState = .savedOK
        case .shareNotFound: saveState = .shareNotFound
        case .offline: saveState = .offline
        case .cloudFailed(let error): saveState = .cloudFailed(error)
        }
    }
    func resetToIdle() { saveState = .idle }

    /// True for any state where the save attempt failed (UI uses to show "Retry" label).
    var isFailed: Bool {
        switch saveState {
        case .shareNotFound, .offline, .cloudFailed: return true
        default: return false
        }
    }
}

struct EditMyNameView: View {
    @Environment(PairingCoordinator.self) private var coordinator
    @Environment(AppState.self) private var state
    @State private var name: String = ""
    @State private var model = EditMyNameViewModel()
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: DSpacing.l) {
            Text("Edit your display name").font(DType.title3).padding(.top, DSpacing.xl)
            DisplayNameField(text: $name).padding(.horizontal, DSpacing.xl)
            statusRow
            Spacer()
            primaryButton
            secondaryButton
        }
        .onAppear {
            if let p = state.partnership {
                let asA = p.iAmPartnerA
                name = (asA ? p.partnerADisplayName : p.partnerBDisplayName) ?? ""
            }
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        switch model.saveState {
        case .idle, .saving, .savedOK:
            EmptyView()
        case .offline:
            errorMessage(
                title: "No internet — saved on this phone.",
                detail: "Tap Retry once you're back online, or Done — your partner will see it on next sync."
            )
        case .shareNotFound:
            errorMessage(
                title: "Couldn't find your shared partnership on iCloud.",
                detail: "This sometimes fixes itself in a minute — tap Retry. If it keeps failing, unpair and re-pair to recover."
            )
        case .cloudFailed:
            errorMessage(
                title: "Saved on this phone — couldn't sync to your partner yet.",
                detail: "Tap Retry to try again, or Done — it'll sync next time iCloud reconnects."
            )
        }
    }

    @ViewBuilder
    private func errorMessage(title: String, detail: String) -> some View {
        VStack(spacing: DSpacing.xs) {
            Text(title)
                .font(DType.subheadline)
                .foregroundStyle(DColor.Semantic.error)
                .multilineTextAlignment(.center)
            Text(detail)
                .font(DType.caption)
                .foregroundStyle(DColor.Text.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, DSpacing.xl)
    }

    @ViewBuilder
    private var primaryButton: some View {
        switch model.saveState {
        case .idle, .shareNotFound, .offline, .cloudFailed:
            PrimaryButton(title: model.isFailed ? "Retry" : "Save") {
                Task { await save() }
            }
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .padding(.horizontal, DSpacing.xl)
        case .saving:
            HStack(spacing: DSpacing.s) {
                ProgressView()
                Text("Saving…").font(DType.body).foregroundStyle(DColor.Text.secondary)
            }
            .padding(.horizontal, DSpacing.xl)
        case .savedOK:
            HStack(spacing: DSpacing.s) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(DColor.Semantic.success)
                Text("Saved").font(DType.body).foregroundStyle(DColor.Text.secondary)
            }
            .padding(.horizontal, DSpacing.xl)
        }
    }

    @ViewBuilder
    private var secondaryButton: some View {
        switch model.saveState {
        case .idle, .saving, .savedOK:
            SecondaryButton(title: "Cancel", action: onClose)
                .padding(.horizontal, DSpacing.xl).padding(.bottom, DSpacing.xl)
        case .shareNotFound, .offline, .cloudFailed:
            SecondaryButton(title: "Done", action: onClose)
                .padding(.horizontal, DSpacing.xl).padding(.bottom, DSpacing.xl)
        }
    }

    private func save() async {
        let asA = (state.partnership?.iAmPartnerA ?? true)
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        model.beginSave()
        let result = await coordinator.updateMyDisplayName(trimmed, asPartnerA: asA)
        model.recordResult(result)
        if case .savedOK = model.saveState {
            try? await Task.sleep(nanoseconds: 600_000_000)
            onClose()
        }
    }
}

