// Duet/Duet/Features/Chores/Views/ChoreActionSheet.swift
import SwiftUI
import SwiftData
import PhotosUI

struct ChoreActionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(ChoresCoordinator.self) private var choresCoordinator: ChoresCoordinator?

    let instance: ChoreInstance
    let iAmPartnerA: Bool
    let partnerName: String

    @State private var photoItem: PhotosPickerItem? = nil
    @State private var showPhotosPicker = false
    @State private var editingChore: Chore? = nil

    private var isMyTask: Bool { instance.assignedToPartnerA == iAmPartnerA }

    private var canNudge: Bool {
        guard let last = instance.lastNudgedAt else { return true }
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        return !utcCal.isDateInToday(last)
    }

    var body: some View {
        NavigationStack {
            List {
                if !instance.isCompleted {
                    if isMyTask {
                        myTaskActions
                        Section {
                            Button(role: .destructive) { deleteChore() } label: {
                                Label("Delete chore", systemImage: "trash")
                            }
                        }
                    } else {
                        partnerTaskActions
                    }
                } else {
                    Section {
                        Label("Completed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }
            }
            .navigationTitle(instance.choreTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .photosPicker(isPresented: $showPhotosPicker, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    guard let data = try? await item.loadTransferable(type: Data.self),
                          let uiImage = UIImage(data: data) else {
                        photoItem = nil
                        return
                    }
                    await markDone(proofPhoto: uiImage)
                    dismiss()
                }
            }
            .sheet(item: $editingChore) { chore in
                CreateChoreSheet(editingChore: chore)
            }
        }
        .presentationDetents([.medium])
    }

    @ViewBuilder
    private var myTaskActions: some View {
        Section("Complete") {
            Button {
                Task { await markDone(); dismiss() }
            } label: {
                Label("Mark as done — earn \(instance.difficulty.points) pts", systemImage: "checkmark.circle")
            }
            Button { showPhotosPicker = true } label: {
                Label("Done with photo proof — earn \(instance.difficulty.points) pts", systemImage: "camera")
            }
        }
        Section("Options") {
            Button { editChore() } label: {
                Label("Edit chore", systemImage: "pencil")
            }
        }
    }

    @ViewBuilder
    private var partnerTaskActions: some View {
        Section("Claim") {
            Button {
                Task { await markDone(); dismiss() }
            } label: {
                let bonus = Int((Double(instance.difficulty.points) * 1.5).rounded())
                Label("I'll do this instead — earn \(bonus) pts", systemImage: "hands.clap")
            }
        }
        Section("Remind") {
            Button {
                Task { await nudge(); dismiss() }
            } label: {
                Label("Nudge \(partnerName)", systemImage: "bell")
            }
            .disabled(!canNudge)
            if !canNudge {
                Text("Already nudged today")
                    .font(.caption)
                    .foregroundStyle(DColor.Text.secondary)
            }
        }
    }

    private func markDone(proofPhoto: UIImage? = nil) async {
        if let coord = choresCoordinator {
            try? await coord.markComplete(instance, proofPhoto: proofPhoto)
        } else {
            let service = ChoreCompletionService(context: context)
            try? service.markComplete(instance, iAmPartnerA: iAmPartnerA, proofPhoto: proofPhoto)
        }
    }

    private func nudge() async {
        if let coord = choresCoordinator {
            try? await coord.sendNudge(for: instance)
        } else {
            let service = ChoreNudgeService(context: context)
            try? service.sendNudge(for: instance, iAmPartnerA: iAmPartnerA)
        }
    }

    private func editChore() {
        let choreId = instance.choreId
        editingChore = try? context.fetch(FetchDescriptor<Chore>(
            predicate: #Predicate { $0.id == choreId }
        )).first
    }

    private func deleteChore() {
        let choreId = instance.choreId
        guard let chore = try? context.fetch(FetchDescriptor<Chore>(
            predicate: #Predicate { $0.id == choreId }
        )).first else { return }
        Task { try? await choresCoordinator?.deleteChore(chore) }
        dismiss()
    }
}
