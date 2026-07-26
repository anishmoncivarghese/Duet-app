// Duet/Duet/Duet/Features/Health/Views/HealthView.swift
import SwiftUI

struct HealthView: View {
    @Environment(StepCoordinator.self) private var stepCoordinator: StepCoordinator?
    @Environment(CycleCoordinator.self) private var cycleCoordinator: CycleCoordinator?
    @Environment(AppState.self) private var appState

    // Use isPresented so the destination is evaluated lazily at tap time, not
    // eagerly at render time. NavigationLink { destination } caches the destination
    // when the body renders — if settings change after render, the stale setup
    // screen is shown again even after setup completed.
    @State private var showPeriodTracker = false

    var body: some View {
        ScrollView {
            VStack(spacing: DSpacing.l) {
                NavigationLink {
                    StepCounterView()
                } label: {
                    hubCard(
                        icon: "figure.walk",
                        iconColor: Color(red: 0.2, green: 0.7, blue: 0.4),
                        title: "Step Counter",
                        subtitle: "Track your daily steps and earn points."
                    )
                }
                .buttonStyle(.plain)

                Button {
                    showPeriodTracker = true
                } label: {
                    hubCard(
                        icon: "heart.fill",
                        iconColor: Color(red: 0.9, green: 0.3, blue: 0.4),
                        title: "Period Tracker",
                        subtitle: "Cycle tracking with caring partner awareness."
                    )
                }
                .buttonStyle(.plain)
                .navigationDestination(isPresented: $showPeriodTracker) {
                    periodDestination
                }

            }
            .padding(DSpacing.l)
        }
        .background(DColor.Surface.base)
        .navigationTitle("Health")
    }

    @ViewBuilder
    private var periodDestination: some View {
        if cycleCoordinator == nil && !appState.shouldShowPairedUI {
            PairingPromptView(
                icon: "heart.fill",
                iconColor: Color(red: 0.9, green: 0.3, blue: 0.4),
                title: "Period Tracker",
                description: "Cycle tracking with meaningful partner awareness — encrypted, just for you two.",
                partnerBenefit: "Your partner sees helpful context and care suggestions"
            )
            .navigationTitle("Period Tracker")
            .navigationBarTitleDisplayMode(.inline)
        } else if let cyc = cycleCoordinator {
            // No setup gate — both partners go straight to the calendar.
            // setupIfNeeded() is called in CycleCalendarView to ensure a settings
            // record exists with sensible defaults (28-day cycle etc.).
            CycleCalendarView(coordinator: cyc)
        } else {
            // Paired, but coordinator still building (CloudKit/keys syncing).
            PairedSyncingView()
                .navigationTitle("Period Tracker")
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func hubCard(icon: String, iconColor: Color, title: String, subtitle: String) -> some View {
        Card {
            HStack(spacing: DSpacing.m) {
                Image(systemName: icon)
                    .font(.system(size: 28))
                    .foregroundStyle(iconColor)
                    .frame(width: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(DType.headline)
                        .foregroundStyle(DColor.Text.primary)
                    Text(subtitle)
                        .font(DType.subheadline)
                        .foregroundStyle(DColor.Text.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(DColor.Text.secondary)
            }
        }
    }
}
