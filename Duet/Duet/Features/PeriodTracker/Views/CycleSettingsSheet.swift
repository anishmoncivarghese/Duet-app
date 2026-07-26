// Duet/Duet/Duet/Features/PeriodTracker/Views/CycleSettingsSheet.swift
import SwiftUI

struct CycleSettingsSheet: View {
    let coordinator: CycleCoordinator

    @State private var cycleLength: Double = 28
    @State private var periodLength: Double = 5
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: DSpacing.s) {
                        Text("Cycle length: \(Int(cycleLength)) days")
                            .font(DType.body)
                        Slider(value: $cycleLength, in: 21...40, step: 1)
                            .tint(DColor.Brand.primary)
                    }
                    .padding(.vertical, DSpacing.xs)

                    VStack(alignment: .leading, spacing: DSpacing.s) {
                        Text("Period length: \(Int(periodLength)) days")
                            .font(DType.body)
                        Slider(value: $periodLength, in: 2...10, step: 1)
                            .tint(Color(red: 0.78, green: 0.18, blue: 0.32))
                    }
                    .padding(.vertical, DSpacing.xs)
                } header: {
                    Text("Cycle")
                } footer: {
                    Text("Used to predict your next period, fertile window, and ovulation day.")
                        .font(DType.caption)
                }
                .listRowBackground(DColor.Surface.card)
            }
            .scrollContentBackground(.hidden)
            .background(DColor.Surface.base)
            .navigationTitle("Cycle Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                }
            }
        }
        .onAppear { load() }
    }

    private func load() {
        if let s = coordinator.mySettings() {
            cycleLength = Double(s.averageCycleLength)
            periodLength = Double(s.averagePeriodLength)
        }
    }

    private func save() {
        let s: CycleSettings
        if let existing = coordinator.mySettings() {
            s = existing
        } else if let created = try? coordinator.setupIfNeeded() {
            s = created
        } else {
            dismiss(); return
        }
        s.averageCycleLength = Int(cycleLength)
        s.averagePeriodLength = Int(periodLength)
        try? coordinator.saveSettingsLocally(s)
        Task { try? await coordinator.pushSettingsToGateway(s) }
        dismiss()
    }
}
