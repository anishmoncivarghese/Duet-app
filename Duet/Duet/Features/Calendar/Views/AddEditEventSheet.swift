import Foundation
import SwiftData
import SwiftUI

struct AddEditEventSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(CalendarCoordinator.self) private var calendarCoordinator: CalendarCoordinator?

    let existingEvent: CalendarEvent?    // nil = create new
    let prefilledDate: Date

    @State private var title = ""
    @State private var isAllDay = false
    @State private var startDate = Date()
    @State private var endDate = Date().addingTimeInterval(3600)
    @State private var location = ""
    @State private var note = ""
    @State private var repeatsYearly = false
    @State private var reminderMinutesBefore = -1

    private let reminderOptions: [(label: String, minutes: Int)] = [
        ("None", -1),
        ("At time of event", 0),
        ("15 minutes before", 15),
        ("30 minutes before", 30),
        ("1 hour before", 60),
        ("1 day before", 1440),
    ]

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
            && endDate >= startDate
            && !(UserDefaults.standard.string(forKey: "duet.userRecordName") ?? "").isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                    TextField("Location (optional)", text: $location)
                }
                .listRowBackground(DColor.Surface.card)

                Section {
                    Toggle("All day", isOn: $isAllDay)
                    if !isAllDay {
                        DatePicker("Starts", selection: $startDate, displayedComponents: [.date, .hourAndMinute])
                            .onChange(of: startDate) { _, new in
                                if endDate < new { endDate = new.addingTimeInterval(3600) }
                            }
                        DatePicker("Ends", selection: $endDate, in: startDate..., displayedComponents: [.date, .hourAndMinute])
                    } else {
                        DatePicker("Date", selection: $startDate, displayedComponents: .date)
                    }
                }
                .listRowBackground(DColor.Surface.card)

                Section {
                    Toggle("Annual event (birthday, anniversary…)", isOn: $repeatsYearly)
                }
                .listRowBackground(DColor.Surface.card)

                Section("Reminder") {
                    Picker("Alert", selection: $reminderMinutesBefore) {
                        ForEach(reminderOptions, id: \.minutes) { option in
                            Text(option.label).tag(option.minutes)
                        }
                    }
                    .pickerStyle(.menu)
                }
                .listRowBackground(DColor.Surface.card)

                Section("Note") {
                    TextEditor(text: $note)
                        .frame(minHeight: 60)
                        .scrollContentBackground(.hidden)
                }
                .listRowBackground(DColor.Surface.card)
            }
            .scrollContentBackground(.hidden)
            .background(DColor.Surface.base)
            .navigationTitle(existingEvent == nil ? "New Event" : "Edit Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
            .onAppear { populateFromExisting() }
        }
    }

    private func populateFromExisting() {
        if let e = existingEvent {
            title = e.title
            isAllDay = e.isAllDay
            startDate = e.startDate
            endDate = e.endDate
            location = e.location
            note = e.note
            repeatsYearly = e.repeatsYearly
            reminderMinutesBefore = e.reminderMinutesBefore
        } else {
            startDate = prefilledDate
            endDate = prefilledDate.addingTimeInterval(3600)
        }
    }

    private func save() {
        let userID = UserDefaults.standard.string(forKey: "duet.userRecordName") ?? ""
        let userName = UserDefaults.standard.string(forKey: "com.anishvarghese.Duet.displayName") ?? "Me"
        guard !userID.isEmpty else { return }
        if reminderMinutesBefore >= 0 { NotificationPermission.requestIfNeeded() }

        let event = existingEvent ?? CalendarEvent()
        event.title = title.trimmingCharacters(in: .whitespaces)
        event.isAllDay = isAllDay
        event.startDate = isAllDay
            ? Calendar.current.startOfDay(for: startDate)
            : startDate
        event.endDate = isAllDay
            ? (Calendar.current.date(byAdding: .day, value: 1,
                                      to: Calendar.current.startOfDay(for: startDate))
                ?? Calendar.current.startOfDay(for: startDate))
            : endDate
        event.location = location.trimmingCharacters(in: .whitespaces)
        event.note = note.trimmingCharacters(in: .whitespaces)
        event.repeatsYearly = repeatsYearly
        event.reminderMinutesBefore = reminderMinutesBefore
        if existingEvent == nil {
            event.addedByUserID = userID
            event.addedByName = userName
        }

        dismiss()

        Task {
            if let coordinator = calendarCoordinator {
                try? await coordinator.saveEvent(event)
            } else {
                if event.modelContext == nil { modelContext.insert(event) }
                try? modelContext.save()
                await CalendarNotificationService.schedule(event)
                Task { try? await CalendarExportService.export(event) }
            }
        }
    }
}
