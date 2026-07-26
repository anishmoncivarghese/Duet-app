import SwiftData
import SwiftUI

struct OnboardingView: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var modelContext
    @Environment(PairingCoordinator.self) private var coordinator
    @State private var page = 0
    @State private var pairingSheet = false
    @State private var galleryPresented = false
    var onFinish: () -> Void

    private struct Content: Identifiable {
        let id: Int
        let systemImage: String
        let title: String
        let body: String
    }

    private let pages: [Content] = [
        .init(id: 0, systemImage: "person.2", title: "MyDuet is for two.", body: "Designed for couples — but you can start solo today. Partner features unlock when you pair, and everything you've added comes with you."),
        .init(id: 1, systemImage: "icloud.fill", title: "Your data lives in your iCloud.", body: "Everything you and your partner share is stored privately in your own iCloud, end-to-end encrypted. Keep iCloud turned on and your storage from filling up so things sync smoothly."),
        .init(id: 2, systemImage: "fork.knife.circle", title: "Coordinate every day.", body: "Chores, meals, shopping — handled together, with fewer moving parts."),
        .init(id: 3, systemImage: "lock.shield", title: "Private by design.", body: "The AI runs entirely on your iPhone, and what you share is end-to-end encrypted. Nothing passes through our servers.")
    ]

    /// Index of the combined name + photo page, rendered after the intro pages.
    private var profilePageIndex: Int { pages.count }

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(pages) { content in
                    OnboardingPage(systemImage: content.systemImage, title: content.title, bodyText: content.body)
                        .tag(content.id)
                }
                NameCollectionPage(
                    state: state,
                    onPair: { typed in
                        NameCollectionPage.writeName(typed, to: state)
                        // Stage Partnership with the typed name BEFORE opening the pairing
                        // sheet so PairingCoordinator reads the correct name at pair time.
                        AppState.ensurePartnership(in: modelContext, displayName: state.displayName)
                        pairingSheet = true
                    },
                    onSolo: { typed in
                        NameCollectionPage.writeName(typed, to: state)
                        onFinish()
                    }
                )
                .tag(profilePageIndex)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            if page < profilePageIndex {
                VStack(spacing: DSpacing.s) {
                    HStack(spacing: 6) {
                        ForEach(0..<pages.count, id: \.self) { i in
                            Circle()
                                .fill(i == page ? DColor.Text.primary : DColor.Text.secondary.opacity(0.4))
                                .frame(width: 7, height: 7)
                        }
                    }
                    PrimaryButton(title: "Continue") {
                        withAnimation { page += 1 }
                    }
                }
                .padding(.horizontal, DSpacing.xl)
                .padding(.bottom, DSpacing.xl)
                .background(DColor.Surface.base)
            }
            // On the profile page, the page itself owns its CTAs. No bottom-bar buttons here.
        }
        .background(DColor.Surface.base)
        .sheet(isPresented: $pairingSheet, onDismiss: onFinish) {
            PairingFlowView()
        }
        // Fire onFinish eagerly when pairing succeeds — this flips
        // hasCompletedOnboarding=true and the route advances to .tabs BEFORE
        // the sheet animates out, so the underlying NameCollectionPage doesn't
        // briefly flash between sheet dismiss-completion and onDismiss firing.
        // Also re-bind state.partnership: when the user takes the
        // onboarding-direct-pair path, the .bootstrapping route's fetch never
        // ran, so state.partnership stays nil — without this, the route
        // re-evaluates to .bootstrapping and the user lands on a transient
        // ProgressView before reaching tabs.
        .onChange(of: coordinator.phase) { _, newPhase in
            if case .paired(let pairedPartnership) = newPhase {
                if state.partnership == nil {
                    state.partnership = pairedPartnership
                }
                onFinish()
            }
        }
        .onTapGesture(count: 3) {
            #if DEBUG
            galleryPresented = true
            #endif
        }
        .sheet(isPresented: $galleryPresented) {
            #if DEBUG
            TokenGalleryView()
            #endif
        }
    }
}

/// Final page of the onboarding carousel: name field + Pair/Solo CTAs.
/// CTAs disabled until name is non-empty (post-trim). When a CTA is tapped,
/// the trimmed name is passed to the parent via the closure — the parent
/// invokes `writeName(_:to:)` to persist before advancing the route.
struct NameCollectionPage: View {
    let state: AppState
    let onPair: (String) -> Void
    let onSolo: (String) -> Void

    /// Pre-filled value when the view first appears.
    var initialName: String {
        if let existing = state.partnership?.partnerADisplayName, !existing.isEmpty {
            return existing
        }
        return state.displayName
    }

    /// Single source of truth for "the user typed a name; persist it before
    /// the route advances." Both `OnboardingView`'s closure paths and the
    /// `commit(_:)` test surface delegate here. Routes to the partnership's
    /// `partnerADisplayName` when one already exists (rehydrate scenario);
    /// otherwise to `state.displayName` (the UserDefaults bridge that
    /// `ensurePartnership` reads at bootstrap time).
    static func writeName(_ raw: String, to state: AppState) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let p = state.partnership {
            p.partnerADisplayName = trimmed
        } else {
            state.displayName = trimmed
        }
    }

    /// Test-friendly hook. Delegates to `writeName(_:to:)`.
    func commit(_ raw: String) {
        Self.writeName(raw, to: state)
    }

    @State private var name: String = ""

    var body: some View {
        VStack(spacing: DSpacing.l) {
            Spacer()
            Image("LogoMark")
                .resizable().scaledToFit()
                .frame(width: 72, height: 72)
            Text("What should we call you?")
                .font(DType.title1)
                .foregroundStyle(DColor.Text.primary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, DSpacing.xl)
            Text("Your partner will see this name when you pair.")
                .font(DType.body)
                .foregroundStyle(DColor.Text.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, DSpacing.xl)
            DisplayNameField(text: $name)
                .padding(.horizontal, DSpacing.xl)
            Spacer()
            VStack(spacing: DSpacing.s) {
                PrimaryButton(title: "Pair with partner") {
                    onPair(name)
                }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Continue solo for now") {
                    onSolo(name)
                }
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.secondary)
                .padding(.top, DSpacing.xs)
            }
            .padding(.horizontal, DSpacing.xl)
            .padding(.bottom, DSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
        .onAppear { name = initialName }
    }
}

#Preview {
    OnboardingView(onFinish: { })
        .environment(AppState())
}
