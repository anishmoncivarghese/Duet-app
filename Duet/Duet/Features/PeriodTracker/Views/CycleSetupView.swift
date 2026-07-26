// Duet/Duet/Duet/Features/PeriodTracker/Views/CycleSetupView.swift
import SwiftUI

struct CycleSetupView: View {
    let coordinator: CycleCoordinator
    var onComplete: () -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var step = 0
    @State private var settings: CycleSettings?
    @State private var tracks = true
    @State private var cycleLength = 28.0
    @State private var periodLength = 5.0
    @State private var notifyPeriodStart = true
    @State private var notifyFertile = false

    var body: some View {
        VStack {
            switch step {
            case 0: trackingQuestion
            case 1: lengths
            case 2: sharingNotice
            case 3: notifications
            default: Color.clear
            }
        }
        .padding(DSpacing.l)
        .task { settings = try? coordinator.setupIfNeeded() }
    }

    private var trackingQuestion: some View {
        VStack(spacing: DSpacing.l) {
            Spacer()
            Text("Do you track a menstrual cycle?")
                .font(DType.headline).bold().multilineTextAlignment(.center)
            Text("Only you two. Encrypted. Never sold.")
                .font(DType.caption).foregroundStyle(DColor.Text.secondary)
            HStack(spacing: DSpacing.m) {
                Button("No") { tracks = false; finish() }
                    .buttonStyle(.bordered)
                Button("Yes") { tracks = true; step = 1 }
                    .buttonStyle(.borderedProminent)
            }
            Spacer()
        }
    }

    private var lengths: some View {
        VStack(spacing: DSpacing.l) {
            Text("Your typical cycle").font(DType.subheadline).bold()
            VStack(alignment: .leading) {
                Text("Cycle length: \(Int(cycleLength)) days").font(DType.body)
                Slider(value: $cycleLength, in: 21...40, step: 1)
            }
            VStack(alignment: .leading) {
                Text("Period length: \(Int(periodLength)) days").font(DType.body)
                Slider(value: $periodLength, in: 2...10, step: 1)
            }
            Button("Continue") { step = 2 }.buttonStyle(.borderedProminent)
        }
    }

    private var sharingNotice: some View {
        VStack(spacing: DSpacing.l) {
            Spacer()
            Text("Your partner will see your cycle by default. You can turn this off anytime in Settings.")
                .font(DType.body).multilineTextAlignment(.center)
            Button("Continue") { step = 3 }.buttonStyle(.borderedProminent)
            Spacer()
        }
    }

    private var notifications: some View {
        VStack(spacing: DSpacing.l) {
            Text("Notifications").font(DType.subheadline).bold()
            Toggle("Tell my partner when my period starts", isOn: $notifyPeriodStart)
            Toggle("Tell my partner when my fertile window opens", isOn: $notifyFertile)
            Button("Done") { finish() }.buttonStyle(.borderedProminent)
        }
    }

    private func finish() {
        let s: CycleSettings
        if let existing = settings {
            s = existing
        } else if let created = try? coordinator.setupIfNeeded() {
            s = created
        } else {
            dismiss(); return
        }
        s.tracksOwnCycle = tracks
        s.setupCompleted = true
        s.averageCycleLength = Int(cycleLength)
        s.averagePeriodLength = Int(periodLength)
        s.partnerNotifyPeriodStart = notifyPeriodStart
        s.partnerNotifyFertileWindow = notifyFertile
        // Save to SwiftData synchronously so the next screen sees setupCompleted = true
        // immediately. Do NOT wait for the CloudKit gateway — that was causing a visible
        // delay and a race where zone-change delivery could overwrite the flag before
        // dismiss finished.
        try? coordinator.saveSettingsLocally(s)
        onComplete()
        dismiss()
        // Push to partner's CloudKit zone in background (best-effort).
        Task { try? await coordinator.pushSettingsToGateway(s) }
    }
}
