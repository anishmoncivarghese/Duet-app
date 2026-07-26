// Duet/Duet/Duet/Features/PeriodTracker/Views/CyclePartnerView.swift
import SwiftUI

struct CyclePartnerView: View {
    let coordinator: CycleCoordinator

    private let cal = Calendar.current
    private var phase: CyclePhase? {
        guard !coordinator.resolvedPartnerUserID.isEmpty else { return nil }
        return coordinator.currentPhase(for: coordinator.resolvedPartnerUserID)
    }
    private var setupDone: Bool { coordinator.partnerSettings()?.setupCompleted ?? false }
    private var careCard: CareCard? { coordinator.partnerCareCard(for: Date()) }

    var body: some View {
        Group {
            if !coordinator.partnerSharingEnabled {
                emptyState("Your partner has cycle sharing turned off.")
            } else if !setupDone {
                emptyState("Your partner hasn't set up cycle tracking yet.")
            } else {
                content
            }
        }
        .navigationTitle("\(coordinator.partnerDisplayName)'s Cycle")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: DSpacing.l) {
                if let phase { phaseContextCard(phase) }
                if let card = careCard { careActionsCard(card) }
            }
            .padding(DSpacing.m)
        }
    }

    private func phaseContextCard(_ phase: CyclePhase) -> some View {
        HStack(alignment: .top, spacing: DSpacing.m) {
            Text(phase.emoji).font(.largeTitle)
            VStack(alignment: .leading, spacing: DSpacing.xs) {
                Text("\(phase.displayName) Phase")
                    .font(DType.subheadline.weight(.semibold))
                    .foregroundStyle(DColor.Text.primary)
                Text(phaseCopy(phase))
                    .font(DType.body)
                    .foregroundStyle(DColor.Text.secondary)
            }
            Spacer()
        }
        .padding(DSpacing.m)
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.lg))
    }

    private func careActionsCard(_ card: CareCard) -> some View {
        VStack(alignment: .leading, spacing: DSpacing.m) {
            VStack(alignment: .leading, spacing: DSpacing.xs) {
                Text(card.title)
                    .font(DType.subheadline.weight(.semibold))
                    .foregroundStyle(DColor.Text.primary)
                Text(card.subtitle)
                    .font(DType.body)
                    .foregroundStyle(DColor.Text.secondary)
            }
            VStack(alignment: .leading, spacing: DSpacing.s) {
                ForEach(Array(card.actions.enumerated()), id: \.offset) { _, action in
                    Button {
                        // Cross-feature navigation wired in Task 9 / future polish.
                        // Buttons are rendered and tappable; full wiring follows.
                    } label: {
                        Label(actionLabel(action), systemImage: actionIcon(action))
                            .font(DType.subheadline)
                            .foregroundStyle(DColor.Brand.primary)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(DSpacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.lg))
    }

    private func emptyState(_ message: String) -> some View {
        VStack(spacing: DSpacing.l) {
            Image(systemName: "heart.text.square")
                .font(.system(size: 48))
                .foregroundStyle(DColor.Text.secondary)
            Text(message)
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, DSpacing.xl)
        .frame(maxHeight: .infinity)
    }

    private func phaseCopy(_ phase: CyclePhase) -> String {
        switch phase {
        case .menstrual:  return "Her period started. Be gentle and present."
        case .follicular: return "Energy and mood tend to rise. Good week for shared plans."
        case .ovulatory:  return "Peak energy and confidence. She'll likely feel great."
        case .luteal:     return "May feel more tired. Small acts of care go a long way."
        }
    }

    private func actionLabel(_ action: CareAction) -> String {
        switch action.type {
        case .message:     return "Send a message"
        case .addSupplies: return "Add supplies to list"
        case .takeChore:   return "Take a chore"
        }
    }

    private func actionIcon(_ action: CareAction) -> String {
        switch action.type {
        case .message:     return "envelope.fill"
        case .addSupplies: return "cart.fill"
        case .takeChore:   return "checkmark.circle.fill"
        }
    }
}
