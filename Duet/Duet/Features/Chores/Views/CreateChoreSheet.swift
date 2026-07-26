// Duet/Duet/Features/Chores/Views/CreateChoreSheet.swift
import SwiftUI
import SwiftData

struct CreateChoreSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Environment(ChoresCoordinator.self) private var choresCoordinator: ChoresCoordinator?

    var editingChore: Chore? = nil

    @State private var title = ""
    @State private var cadence = ChoreCadence.daily
    @State private var timeOfDay = ChoreTimeOfDay.anytime
    @State private var assignedToPartnerA = true
    @State private var altStartsWithPartnerA = true
    @State private var difficulty = ChoreDifficulty.medium
    @State private var reminderOn = false
    @State private var reminderTime = Date()

    private var iAmPartnerA: Bool { appState.partnership?.iAmPartnerA ?? true }
    /// Alternating days needs a partner — hidden while solo.
    private var availableCadences: [ChoreCadence] {
        appState.isSolo ? ChoreCadence.allCases.filter { $0 != .alternatingDays } : ChoreCadence.allCases
    }
    private var partnerName: String {
        guard let p = appState.partnership else { return "Partner" }
        return (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "Partner"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Chore") {
                    TextField("e.g. Wash dishes", text: $title)
                }
                .listRowBackground(DColor.Surface.card)

                Section("Cadence") {
                    Picker("Cadence", selection: $cadence) {
                        ForEach(availableCadences) { c in
                            Text(c.displayName).tag(c)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                }
                .listRowBackground(DColor.Surface.card)

                Section("Time of day") {
                    Picker("Time", selection: $timeOfDay) {
                        ForEach(ChoreTimeOfDay.allCases) { t in
                            Text(t.displayName).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                }
                .listRowBackground(DColor.Surface.card)

                if !appState.isSolo {
                Section(cadence == .alternatingDays ? "Starting with" : "Assigned to") {
                    if cadence == .alternatingDays {
                        Picker("Starting with", selection: $altStartsWithPartnerA) {
                            Text("You").tag(iAmPartnerA)
                            Text(partnerName).tag(!iAmPartnerA)
                        }
                        .pickerStyle(.segmented)
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    } else {
                        Picker("Assignee", selection: $assignedToPartnerA) {
                            Text("You").tag(iAmPartnerA)
                            Text(partnerName).tag(!iAmPartnerA)
                        }
                        .pickerStyle(.segmented)
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    }
                }
                .listRowBackground(DColor.Surface.card)
                }

                Section("Difficulty") {
                    Picker("Difficulty", selection: $difficulty) {
                        ForEach(ChoreDifficulty.allCases) { d in
                            Text(d.displayName).tag(d)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                }
                .listRowBackground(DColor.Surface.card)

                Section("Reminder") {
                    Toggle("Set reminder", isOn: $reminderOn)
                    if reminderOn {
                        DatePicker("Time", selection: $reminderTime, displayedComponents: .hourAndMinute)
                    }
                }
                .listRowBackground(DColor.Surface.card)
            }
            .scrollContentBackground(.hidden)
            .background(DColor.Surface.base)
            .navigationTitle(editingChore == nil ? "New Chore" : "Edit Chore")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { populateIfEditing() }
        }
    }

    private func populateIfEditing() {
        guard let chore = editingChore else {
            assignedToPartnerA = iAmPartnerA
            altStartsWithPartnerA = iAmPartnerA
            return
        }
        title = chore.title
        cadence = chore.cadence
        timeOfDay = chore.timeOfDay
        assignedToPartnerA = chore.assignedToPartnerA
        altStartsWithPartnerA = chore.altStartsWithPartnerA
        difficulty = chore.difficulty
        if chore.reminderMinutesSinceMidnight >= 0 {
            reminderOn = true
            var comps = DateComponents()
            comps.hour = chore.reminderMinutesSinceMidnight / 60
            comps.minute = chore.reminderMinutesSinceMidnight % 60
            reminderTime = Calendar.current.date(from: comps) ?? Date()
        }
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        let cal = Calendar.current
        let reminderMins = reminderOn
            ? (cal.component(.hour, from: reminderTime) * 60 + cal.component(.minute, from: reminderTime))
            : -1
        if reminderOn { NotificationPermission.requestIfNeeded() }

        Task {
            do {
                if let coord = choresCoordinator {
                    if let existing = editingChore {
                        try await coord.editChore(
                            existing,
                            title: trimmed, cadence: cadence, timeOfDay: timeOfDay,
                            assignedToPartnerA: assignedToPartnerA,
                            altStartsWithPartnerA: altStartsWithPartnerA,
                            difficulty: difficulty,
                            reminderMinutesSinceMidnight: reminderMins
                        )
                    } else {
                        try await coord.createChore(
                            title: trimmed, cadence: cadence, timeOfDay: timeOfDay,
                            assignedToPartnerA: assignedToPartnerA,
                            altStartsWithPartnerA: altStartsWithPartnerA,
                            difficulty: difficulty,
                            reminderMinutesSinceMidnight: reminderMins
                        )
                    }
                } else {
                    // Coordinator not yet available (partnership still loading) — save locally only
                    directSave(trimmedTitle: trimmed, reminderMins: reminderMins)
                }
            } catch {
                // Gateway error — the chore is saved locally and queued in the coordinator's
                // pending-push list, which re-uploads it on the next zone change / screen open.
            }
            dismiss()
        }
    }

    /// Local-only save used when ChoresCoordinator is not yet available.
    private func directSave(trimmedTitle: String, reminderMins: Int) {
        let cal = Calendar.current
        let now = Date()
        let chore: Chore
        if let existing = editingChore {
            chore = existing
            let choreId = chore.id
            let today = cal.startOfDay(for: now)
            let futureIncomplete = (try? context.fetch(FetchDescriptor<ChoreInstance>(
                predicate: #Predicate { $0.choreId == choreId && $0.dueDate >= today && $0.completedAt == nil }
            ))) ?? []
            futureIncomplete.forEach { context.delete($0) }
        } else {
            chore = Chore()
            context.insert(chore)
        }
        chore.title = trimmedTitle
        chore.cadenceRaw = cadence.rawValue
        chore.difficultyRaw = difficulty.rawValue
        chore.timeOfDayRaw = timeOfDay.rawValue
        chore.assignedToPartnerA = assignedToPartnerA
        chore.altStartsWithPartnerA = altStartsWithPartnerA
        if editingChore == nil {
            var utcCal = Calendar(identifier: .gregorian)
            utcCal.timeZone = TimeZone(identifier: "UTC")!
            let localComps = cal.dateComponents([.year, .month, .day], from: now)
            chore.altReferenceDate = utcCal.date(from: localComps) ?? Date()
            chore.weekday = cal.component(.weekday, from: now)
            chore.monthDay = cal.component(.day, from: now)
        }
        chore.reminderMinutesSinceMidnight = reminderMins
        try? context.save()
        try? ChoreScheduler(context: context).run()
    }
}
