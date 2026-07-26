import SwiftUI

struct NewMemorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(MessagingCoordinator.self) private var coordinator: MessagingCoordinator?
    @State private var title: String = ""
    @State private var selectedEmoji: String = "💭"
    @State private var showingEmojiPicker = false
    @State private var isCreating = false
    @State private var createError: String?
    var onCreated: (Memory) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    // Emoji tap row
                    Button {
                        showingEmojiPicker = true
                    } label: {
                        HStack {
                            Text("Emoji")
                                .foregroundStyle(DColor.Text.primary)
                            Spacer()
                            Text(selectedEmoji)
                                .font(.system(size: 28))
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)

                    TextField("Title", text: $title).textInputAutocapitalization(.sentences)
                } footer: {
                    Text("A memory anchors a thread. Add messages, photos, voice notes — they all stay with this title.")
                }
            }
            .navigationTitle("New Memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(isCreating)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isCreating {
                        ProgressView()
                    } else {
                        Button("Create") { create() }
                            .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .alert("Couldn't create memory", isPresented: Binding(
                get: { createError != nil }, set: { if !$0 { createError = nil } }
            )) {
                Button("OK") {}
            } message: {
                Text(createError ?? "")
            }
            .sheet(isPresented: $showingEmojiPicker) {
                NavigationStack {
                    EmojiPicker(selection: $selectedEmoji)
                        .navigationTitle("Pick an Emoji")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showingEmojiPicker = false }
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
        }
    }

    private func create() {
        guard let coordinator else { dismiss(); return }
        guard !isCreating else { return }   // guard against double-submit creating duplicates
        isCreating = true
        let t = title
        let e = selectedEmoji
        Task {
            do {
                let memory = try await coordinator.createMemory(title: t, emoji: e)
                dismiss()
                await Task.yield()
                onCreated(memory)
            } catch {
                isCreating = false
                createError = "Something went wrong saving this memory. Please try again."
            }
        }
    }
}
