import SwiftUI

struct IdentityEntryModel {
    var displayName: String

    init(initialDisplayName: String) {
        self.displayName = initialDisplayName
    }

    var normalizedName: String { displayName.trimmingCharacters(in: .whitespacesAndNewlines) }
    var canSave: Bool { !normalizedName.isEmpty }
}

struct IdentityEntrySheet: View {
    @State private var model: IdentityEntryModel
    var onConfirm: (_ name: String) -> Void
    var onCancel: () -> Void

    init(initialDisplayName: String, onConfirm: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        _model = State(initialValue: IdentityEntryModel(initialDisplayName: initialDisplayName))
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Your name") {
                    TextField("What should your partner see you as?", text: $model.displayName)
                        .textInputAutocapitalization(.words)
                }
            }
            .navigationTitle("Almost paired")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { onConfirm(model.normalizedName) }
                    .disabled(!model.canSave)
                }
            }
        }
    }
}
