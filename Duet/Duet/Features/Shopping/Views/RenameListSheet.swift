// Duet/Duet/Duet/Features/Shopping/Views/RenameListSheet.swift
import SwiftUI

struct RenameListSheet: View {
    @Environment(ShoppingCoordinator.self) private var coordinator: ShoppingCoordinator?
    @Environment(\.dismiss) private var dismiss
    let list: ShoppingList
    @State private var name: String

    init(list: ShoppingList) {
        self.list = list
        _name = State(initialValue: list.name)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("List name") {
                    TextField("Name", text: $name)
                }
                .listRowBackground(DColor.Surface.card)
            }
            .scrollContentBackground(.hidden)
            .background(DColor.Surface.base)
            .navigationTitle("Rename List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            try? await coordinator?.renameList(list, name: name.trimmingCharacters(in: .whitespaces))
                            dismiss()
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
