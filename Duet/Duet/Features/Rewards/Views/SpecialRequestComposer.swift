// Duet/Duet/Duet/Features/Rewards/Views/SpecialRequestComposer.swift
import SwiftUI

struct SpecialRequestComposer: View {
    let coordinator: RewardsCoordinator
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var sending = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Your request (\(RewardsSeed.specialRequestCost) pts)") {
                    TextField("What would you like to ask for?", text: $text, axis: .vertical).lineLimit(3...8)
                }
            }
            .navigationTitle("Special Request")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") {
                        sending = true
                        Task {
                            try? await coordinator.sendSpecialRequest(text: text)
                            dismiss()
                        }
                    }.disabled(text.trimmingCharacters(in: .whitespaces).isEmpty || sending)
                }
            }
        }
    }
}
