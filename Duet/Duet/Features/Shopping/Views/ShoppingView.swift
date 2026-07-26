// Duet/Duet/Duet/Features/Shopping/Views/ShoppingView.swift
import SwiftData
import SwiftUI

struct ShoppingView: View {
    @Environment(ShoppingCoordinator.self) private var coordinator: ShoppingCoordinator?
    @Environment(AppState.self) private var appState
    @Query(filter: #Predicate<ShoppingList> { $0.statusRaw == "active" })
    private var activeLists: [ShoppingList]
    @Query(filter: #Predicate<ShoppingList> { $0.statusRaw == "archived" },
           sort: \ShoppingList.archivedAt, order: .reverse)
    private var archivedLists: [ShoppingList]

    @State private var tab: Tab = .active
    @State private var showNewListSheet = false
    /// Archived list selected for viewing — shown as a sheet (no NavigationLink needed).
    @State private var archivedListToShow: ShoppingList?

    enum Tab { case active, archived }

    private var activeList: ShoppingList? { activeLists.first }

    var body: some View {
        if coordinator == nil && !appState.shouldShowPairedUI {
            // No coordinator at all (bootstrapping) — show prompt, no tabs
            PairingPromptView(
                icon: "checklist",
                iconColor: .orange,
                title: "Shared Lists",
                description: "Build shared lists that sync instantly — your partner adds milk, you see it before you leave the store. Check off items as you shop.",
                partnerBenefit: "Both partners can add, check off, and see items in real-time"
            )
            .navigationTitle("Lists")
            .navigationBarTitleDisplayMode(.inline)
        } else if coordinator == nil {
            // Paired, but coordinator still building (CloudKit/keys syncing).
            PairedSyncingView()
                .navigationTitle("Lists")
                .navigationBarTitleDisplayMode(.inline)
        } else {
            VStack(spacing: 0) {
                Picker("Tab", selection: $tab) {
                    Text("Active").tag(Tab.active)
                    Text("Archived").tag(Tab.archived)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider()

                if tab == .active {
                    activeTabContent
                } else {
                    archivedTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DColor.Surface.base)
            .navigationTitle("Lists")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                // Pull partner changes from the shared zone on open (not just on app launch).
                await coordinator?.handleIncomingZoneChange()
            }
            .sheet(isPresented: $showNewListSheet) {
                NewShoppingListSheet()
                    .environment(coordinator)
            }
            .sheet(item: $archivedListToShow) { list in
                NavigationStack {
                    ShoppingListDetailView(list: list, readOnly: true)
                        .environment(coordinator)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { archivedListToShow = nil }
                            }
                        }
                }
            }
        }
    }

    @ViewBuilder
    private var activeTabContent: some View {
        if let list = activeList {
            ShoppingListDetailView(list: list)
                .environment(coordinator)
        } else {
            VStack(spacing: 20) {
                Spacer()
                Image(systemName: "checklist")
                    .font(.system(size: 48))
                    .foregroundStyle(DColor.Text.secondary)
                Text("No active list")
                    .font(DType.headline)
                    .foregroundStyle(DColor.Text.primary)
                Text("Start a list to begin shopping together.")
                    .font(DType.subheadline)
                    .foregroundStyle(DColor.Text.secondary)
                    .multilineTextAlignment(.center)
                Button("Start a list") { showNewListSheet = true }
                    .font(DType.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(DColor.Brand.primary, in: RoundedRectangle(cornerRadius: 12))
                Spacer()
            }
            .padding(.horizontal, 32)
        }
    }

    @ViewBuilder
    private var archivedTabContent: some View {
        if archivedLists.isEmpty {
            VStack(spacing: 16) {
                Spacer()
                Text("No archived lists yet.")
                    .font(DType.subheadline)
                    .foregroundStyle(DColor.Text.secondary)
                Spacer()
            }
        } else {
            List {
                ForEach(archivedLists) { list in
                    Button {
                        archivedListToShow = list
                    } label: {
                        HStack {
                            archivedListRow(list)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(DColor.Text.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(DColor.Surface.card)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            Task { try? await coordinator?.deleteArchivedList(list) }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }

    @ViewBuilder
    private func archivedListRow(_ list: ShoppingList) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(list.name)
                .font(DType.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(DColor.Text.primary)
            if let archivedAt = list.archivedAt {
                Text(archivedAt.formatted(.dateTime.day().month(.wide)))
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
