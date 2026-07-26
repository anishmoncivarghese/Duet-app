// Duet/Duet/Features/Chores/Views/ManageChoresSheet.swift
// Lists every active chore definition so it can be edited (same form as creation)
// or deleted (with confirmation). Mirrors the Rewards "Edit menu" layout so both
// management screens feel the same.
import SwiftData
import SwiftUI

struct ManageChoresSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ChoresCoordinator.self) private var coordinator: ChoresCoordinator?
    @Query(filter: #Predicate<Chore> { $0.isActive }, sort: \Chore.title)
    private var chores: [Chore]
    @State private var editingChore: Chore?
    @State private var choreToDelete: Chore?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DSpacing.s) {
                    if chores.isEmpty {
                        Text("No chores yet — add one with + on the Chores screen.")
                            .font(DType.subheadline).foregroundStyle(DColor.Text.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(chores.enumerated()), id: \.element.id) { idx, chore in
                                choreRow(chore)
                                if idx < chores.count - 1 {
                                    Divider().padding(.leading, 56)
                                }
                            }
                        }
                        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.lg))
                        .overlay(RoundedRectangle(cornerRadius: DRadius.lg)
                            .stroke(DColor.Border.subtle, lineWidth: 1))
                    }
                }
                .padding(DSpacing.l)
            }
            .background(DColor.Surface.base)
            .navigationTitle("Manage chores")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(item: $editingChore) { chore in
                CreateChoreSheet(editingChore: chore)
            }
            .alert(
                "Delete chore?",
                isPresented: Binding(
                    get: { choreToDelete != nil },
                    set: { if !$0 { choreToDelete = nil } }
                ),
                presenting: choreToDelete
            ) { chore in
                Button("Delete", role: .destructive) {
                    Task { try? await coordinator?.deleteChore(chore) }
                    choreToDelete = nil
                }
                Button("Cancel", role: .cancel) { choreToDelete = nil }
            } message: { chore in
                Text("This removes “\(chore.title)” and its upcoming occurrences from both phones. Completed chores and earned points are kept.")
            }
        }
    }

    private func choreRow(_ chore: Chore) -> some View {
        HStack(spacing: DSpacing.s) {
            Button { choreToDelete = chore } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            Button { editingChore = chore } label: {
                HStack(spacing: DSpacing.s) {
                    Image(systemName: chore.timeOfDay.iconName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(DColor.Brand.primary)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(chore.title)
                            .font(DType.headline).foregroundStyle(DColor.Text.primary)
                            .lineLimit(1)
                        Text("\(chore.cadence.displayName) · \(chore.timeOfDay.displayName) · \(chore.difficulty.points) pts")
                            .font(DType.caption).foregroundStyle(DColor.Text.secondary)
                    }
                    Spacer(minLength: DSpacing.s)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DColor.Text.secondary.opacity(0.6))
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, DSpacing.m)
        .padding(.vertical, DSpacing.s)
    }
}
