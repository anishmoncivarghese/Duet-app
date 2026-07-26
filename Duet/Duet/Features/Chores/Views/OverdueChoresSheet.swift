// Duet/Duet/Features/Chores/Views/OverdueChoresSheet.swift
// Opened from the orange warning badge on the Chores toolbar. Lists incomplete
// chores from the last 7 days with All/Mine/Partner's filtering. Each partner can
// act ONLY on their own chores: select rows (or Select all) and either complete
// them late (normal points) or discard them (no points). Partner rows are
// visible but locked.
import SwiftData
import SwiftUI

struct OverdueChoresSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Environment(ChoresCoordinator.self) private var coordinator: ChoresCoordinator?
    @Query private var allInstances: [ChoreInstance]

    @State private var filter = ChoreFilter.all
    @State private var selected = Set<UUID>()
    @State private var confirmDiscard = false
    @State private var isWorking = false

    private var iAmPartnerA: Bool { appState.partnership?.iAmPartnerA ?? true }
    private var partnerName: String {
        guard let p = appState.partnership else { return "Partner" }
        return (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "Partner"
    }

    /// Incomplete instances from the last 7 days (excluding today), oldest first.
    private var overdue: [ChoreInstance] {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        guard let todayUTC = utcCal.date(from: comps),
              let cutoff = utcCal.date(byAdding: .day, value: -7, to: todayUTC) else { return [] }
        let base = allInstances.filter {
            $0.dueDate < todayUTC && $0.dueDate >= cutoff && $0.completedAt == nil &&
            !$0.choreTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.sorted { $0.dueDate < $1.dueDate }
        switch filter {
        case .all: return base
        case .mine: return base.filter { $0.assignedToPartnerA == iAmPartnerA }
        case .partner: return base.filter { $0.assignedToPartnerA != iAmPartnerA }
        }
    }

    private func isMine(_ instance: ChoreInstance) -> Bool {
        instance.assignedToPartnerA == iAmPartnerA
    }

    /// Only my own chores can be selected/acted on — partner's are read-only here.
    private var selectableIDs: [UUID] { overdue.filter(isMine).map(\.id) }
    private var allSelected: Bool { !selectableIDs.isEmpty && selected.isSuperset(of: selectableIDs) }
    private var selectedInstances: [ChoreInstance] {
        overdue.filter { selected.contains($0.id) && isMine($0) }
    }

    private static let dueDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.setLocalizedDateFormatFromTemplate("EEEd")
        return f
    }()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Filter", selection: $filter) {
                    ForEach(ChoreFilter.allCases, id: \.rawValue) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, DSpacing.l)
                .padding(.vertical, DSpacing.s)

                Text("You can complete or discard only your own chores.")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, DSpacing.l)
                    .padding(.bottom, DSpacing.s)

                if overdue.isEmpty {
                    EmptyStateView(
                        systemImage: "checkmark.seal",
                        title: "All caught up",
                        message: "No overdue chores here.",
                        primaryCTA: nil
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(Array(overdue.enumerated()), id: \.element.id) { index, instance in
                                row(instance)
                                if index < overdue.count - 1 {
                                    Divider().padding(.leading, 56)
                                }
                            }
                        }
                        .background(DColor.Surface.card)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(DColor.Border.subtle, lineWidth: 1)
                        )
                        .padding(.horizontal, DSpacing.l)
                        .padding(.bottom, DSpacing.l)
                    }
                }
            }
            .background(DColor.Surface.base)
            .navigationTitle("Overdue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                if !selectableIDs.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(allSelected ? "Deselect all" : "Select all") {
                            selected = allSelected ? [] : Set(selectableIDs)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !selectedInstances.isEmpty {
                    actionBar
                }
            }
            .confirmationDialog(
                "Discard \(selectedInstances.count) chore\(selectedInstances.count == 1 ? "" : "s")?",
                isPresented: $confirmDiscard,
                titleVisibility: .visible
            ) {
                Button("Discard — no points", role: .destructive) {
                    Task { await discardSelected() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Discarded chores are removed from the overdue list on both phones. No points are awarded.")
            }
        }
    }

    private func row(_ instance: ChoreInstance) -> some View {
        let mine = isMine(instance)
        let isSelected = selected.contains(instance.id)
        return Button {
            guard mine else { return }
            if isSelected { selected.remove(instance.id) } else { selected.insert(instance.id) }
        } label: {
            HStack(spacing: 12) {
                if mine {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 24))
                        .foregroundStyle(isSelected ? DColor.Brand.primary : DColor.Text.secondary.opacity(0.5))
                } else {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(DColor.Text.secondary.opacity(0.4))
                        .frame(width: 24)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(instance.choreTitle)
                        .font(DType.body).fontWeight(.semibold)
                        .foregroundStyle(DColor.Text.primary)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text("Pending · \(Self.dueDayFormatter.string(from: instance.dueDate))")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.orange)
                        Text("·").font(DType.caption).foregroundStyle(DColor.Text.secondary)
                        Text("\(instance.difficulty.points) pts")
                            .font(DType.caption).foregroundStyle(DColor.Text.secondary)
                    }
                }
                Spacer()
                ZStack {
                    Circle().fill(mine ? Color.blue : Color.purple).frame(width: 30, height: 30)
                    Text(String((mine ? "You" : partnerName).prefix(1)).uppercased())
                        .foregroundStyle(.white).font(.system(size: 13, weight: .bold))
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .contentShape(Rectangle())
            .opacity(mine ? 1.0 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(!mine)
    }

    private var actionBar: some View {
        HStack(spacing: DSpacing.s) {
            Button {
                confirmDiscard = true
            } label: {
                Text("Discard (\(selectedInstances.count))")
                    .font(DType.subheadline.weight(.semibold))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DSpacing.m)
                    .background(Color.red.opacity(0.10), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.red.opacity(0.4), lineWidth: 1))
            }
            Button {
                Task { await completeSelected() }
            } label: {
                Text("Complete (\(selectedInstances.count))")
                    .font(DType.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DSpacing.m)
                    .background(Color.green, in: Capsule())
            }
        }
        .buttonStyle(.plain)
        .disabled(isWorking)
        .padding(.horizontal, DSpacing.l)
        .padding(.vertical, DSpacing.s)
        .background(.bar)
    }

    private func completeSelected() async {
        isWorking = true
        for instance in selectedInstances {
            try? await coordinator?.markComplete(instance)
        }
        selected.removeAll()
        isWorking = false
    }

    private func discardSelected() async {
        isWorking = true
        for instance in selectedInstances {
            try? await coordinator?.discardOverdue(instance)
        }
        selected.removeAll()
        isWorking = false
    }
}
