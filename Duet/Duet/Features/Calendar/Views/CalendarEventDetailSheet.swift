import SwiftData
import SwiftUI

struct CalendarEventDetailSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(CalendarCoordinator.self) private var calendarCoordinator: CalendarCoordinator?
    @Environment(\.dismiss) private var dismiss

    let event: CalendarEvent

    @State private var showEdit = false
    @State private var showDeleteConfirm = false

    private var timeLabel: String {
        if event.isAllDay || event.repeatsYearly { return "All day" }
        let start = event.startDate.formatted(date: .omitted, time: .shortened)
        let end = event.endDate.formatted(date: .omitted, time: .shortened)
        return "\(start) – \(end)"
    }

    private var reminderLabel: String {
        switch event.reminderMinutesBefore {
        case -1: return "No reminder"
        case 0: return "At time of event"
        case 15: return "15 minutes before"
        case 30: return "30 minutes before"
        case 60: return "1 hour before"
        case 1440: return "1 day before"
        default: return "\(event.reminderMinutesBefore) minutes before"
        }
    }

    private var initials: String {
        let parts = event.addedByName.split(separator: " ")
        let letters = parts.prefix(2).compactMap { $0.first }.map(String.init).joined().uppercased()
        return letters.isEmpty ? String(event.addedByName.prefix(1)).uppercased() : letters
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(event.title)
                        .font(DType.headline)

                    Label(timeLabel, systemImage: "clock")
                    if event.repeatsYearly {
                        Label("★ Repeats every year", systemImage: "arrow.clockwise")
                            .foregroundStyle(.purple)
                    }
                }

                if !event.location.isEmpty {
                    Section {
                        Label(event.location, systemImage: "mappin")
                    }
                }

                if !event.note.isEmpty {
                    Section {
                        Label(event.note, systemImage: "note.text")
                    }
                }

                Section {
                    HStack(spacing: DSpacing.m) {
                        Text(initials.isEmpty ? "?" : initials)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(Color.blue, in: Circle())
                        Text("Added by \(event.addedByName)")
                            .font(DType.subheadline)
                            .foregroundStyle(DColor.Text.secondary)
                    }
                    Label(reminderLabel, systemImage: "bell")
                        .foregroundStyle(event.reminderMinutesBefore == -1 ? DColor.Text.secondary : DColor.Text.primary)
                }

                Section {
                    Button("Edit") { showEdit = true }
                    Button("Delete", role: .destructive) { showDeleteConfirm = true }
                }
            }
            .navigationTitle("Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showEdit) {
                AddEditEventSheet(existingEvent: event, prefilledDate: event.startDate)
            }
            .alert("Delete event?", isPresented: $showDeleteConfirm) {
                Button("Delete", role: .destructive) { deleteEvent() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will remove \"\(event.title)\" from the calendar.")
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func deleteEvent() {
        let ev = event
        if let coordinator = calendarCoordinator {
            dismiss()
            Task { try? await coordinator.deleteEvent(ev) }
        } else {
            CalendarNotificationService.cancel(eventID: ev.id)
            Task { try? await CalendarExportService.remove(eventID: ev.id) }
            modelContext.delete(ev)
            try? modelContext.save()
            dismiss()
        }
    }
}
