// Duet/Duet/Duet/Features/Shopping/Views/NewShoppingListSheet.swift
import SwiftUI

struct NewShoppingListSheet: View {
    @Environment(ShoppingCoordinator.self) private var coordinator: ShoppingCoordinator?
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var name: String = ""
    @State private var isCreating = false
    @State private var errorMessage: String?

    init() {
        _name = State(initialValue: Date().formatted(.dateTime.day().month(.wide).year()))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("List name") {
                    TextField("e.g. Weekly Groceries", text: $name)
                }
                .listRowBackground(DColor.Surface.card)
                if !state.shouldShowPairedUI {
                    Section {
                        Text("Pair with a partner to create shared lists.")
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                    }
                    .listRowBackground(DColor.Surface.card)
                }
                if let msg = errorMessage {
                    Section {
                        Text(msg)
                            .font(DType.caption)
                            .foregroundStyle(DColor.Semantic.error)
                    }
                    .listRowBackground(DColor.Surface.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(DColor.Surface.base)
            .navigationTitle("New List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isCreating {
                        ProgressView().tint(DColor.Brand.primary)
                    } else {
                        Button("Create") {
                            Task { await create() }
                        }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || coordinator == nil)
                    }
                }
            }
        }
    }

    private func create() async {
        guard let coord = coordinator else { return }
        isCreating = true
        defer { isCreating = false }
        let p = state.partnership
        let myID = UserDefaults.standard.string(forKey: "duet.userRecordName") ?? ""
        let myName = p?.iAmPartnerA == true ? (p?.partnerADisplayName ?? "") : (p?.partnerBDisplayName ?? "")
        do {
            try await coord.createList(
                name: name.trimmingCharacters(in: .whitespaces),
                byUserID: myID,
                byName: myName
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
