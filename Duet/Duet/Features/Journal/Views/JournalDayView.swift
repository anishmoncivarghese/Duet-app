// Duet/Duet/Duet/Features/Journal/Views/JournalDayView.swift
import SwiftUI
import UIKit

struct JournalDayView: View {
    let coordinator: JournalCoordinator
    @State private var currentDate: Date

    @State private var selectedAuthorIsMe = true
    @State private var myEntry: JournalEntry?
    @State private var partnerEntry: JournalEntry?
    @State private var myBodyText = ""
    @State private var showCalendar = false
    @State private var sttService = SpeechToTextService()
    @State private var showPermissionAlert = false
    @State private var isPromptDismissed = false
    @State private var isSavePending = false
    @State private var autosaveTask: Task<Void, Never>?
    @FocusState private var editorFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    init(date: Date, coordinator: JournalCoordinator) {
        self.coordinator = coordinator
        self._currentDate = State(initialValue: date)
    }

    private let calendar = Calendar.current

    private var dateTitle: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "MMMM d"
        return fmt.string(from: currentDate)
    }

    private var weekdayTitle: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "EEEE"
        let day = fmt.string(from: currentDate)
        return calendar.isDateInToday(currentDate) ? "\(day) · Today" : day
    }

    private var myName: String {
        guard let p = appState.partnership else { return "" }
        return (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? ""
    }

    private var partnerName: String {
        partnerEntry?.authorName ?? "Partner"
    }

    private var canEditMyEntry: Bool {
        guard selectedAuthorIsMe else { return false }
        return myEntry?.isEditable ?? calendar.isDateInToday(currentDate)
    }

    private var isRecording: Bool { sttService.state == .recording }

    private var wordCount: Int {
        myBodyText.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    private var lockDateString: String? {
        guard let entry = myEntry, !entry.isEditable else { return nil }
        guard let lockDay = calendar.date(byAdding: .day, value: 1, to: entry.createdAt) else { return nil }
        let fmt = DateFormatter()
        fmt.dateFormat = "MMM d"
        return fmt.string(from: lockDay)
    }

    private var onThisDayEntry: JournalEntry? {
        try? coordinator.onThisDayEntry(for: currentDate)
    }

    private var onThisDayDate: Date? {
        calendar.date(byAdding: .year, value: -1, to: currentDate)
    }

    private var onThisDayTeaser: String? {
        guard let entry = onThisDayEntry else { return nil }
        let body = coordinator.decryptedBody(for: entry)
        guard !body.isEmpty else { return nil }
        let prefix = String(body.prefix(80))
        return body.count > 80 ? prefix + "..." : prefix
    }

    private func navigateToDate(_ newDate: Date) {
        // Save current entry first
        autosaveTask?.cancel()
        Task {
            if let entry = myEntry {
                try? await coordinator.saveFullBody(myBodyText, to: entry)
            }
        }
        // Reset state for the new date
        myEntry = nil
        partnerEntry = nil
        myBodyText = ""
        selectedAuthorIsMe = true
        isPromptDismissed = false
        isSavePending = false
        currentDate = newDate
    }

    var body: some View {
        VStack(spacing: 0) {
            authorTabs
            if !selectedAuthorIsMe {
                readOnlyBanner
                    .padding(.horizontal, DSpacing.m)
                    .padding(.bottom, DSpacing.s)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: DSpacing.m) {
                    if let entry = myEntry, entry.isRetroactive, selectedAuthorIsMe {
                        retroactiveStamp(entry: entry)
                    }
                    if selectedAuthorIsMe {
                        MoodPickerCard(
                            selected: myEntry?.mood,
                            enabled: canEditMyEntry && myEntry != nil
                        ) { mood in
                            guard let entry = myEntry else { return }
                            Task {
                                let newMood: Mood? = entry.mood == mood ? nil : mood
                                try? await coordinator.setMood(newMood, on: entry)
                            }
                        }
                    } else if let mood = partnerEntry?.mood {
                        MoodSummaryPill(mood: mood)
                    }
                    if isRecording, selectedAuthorIsMe {
                        RecordingTranscriptCard(
                            transcript: sttService.liveTranscript,
                            seconds: sttService.recordingSeconds,
                            remaining: SpeechToTextService.maxRecordingSeconds - sttService.recordingSeconds
                        )
                    } else {
                        entryBody
                    }
                    if let teaser = onThisDayTeaser, let targetDate = onThisDayDate {
                        onThisDayBanner(teaser: teaser, targetDate: targetDate)
                    }
                }
                .padding(DSpacing.m)
            }
            // Swipe down on the entry to drop the keyboard — one of two dismissal
            // paths (the other is the keyboard-toolbar "Done" button below). Without
            // either, the editor had no way to close the keyboard except Back/Home.
            .scrollDismissesKeyboard(.interactively)
            bottomBar
        }
        .background(DColor.Surface.base)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text(dateTitle)
                        .font(.system(size: 21, weight: .bold, design: .serif))
                        .foregroundStyle(DColor.Text.primary)
                    Text(weekdayTitle).font(DType.caption).foregroundStyle(DColor.Text.secondary)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    // Drop the keyboard first. While the editor is first responder iOS
                    // consumes the first tap to resign it, so without this the Home
                    // button needed two taps (and recurred after returning from
                    // background, which refocuses the editor).
                    dismissKeyboard()
                    dismiss()
                } label: {
                    Image(systemName: "house.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(DColor.Text.secondary)
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { dismissKeyboard() }
            }
        }
        .sheet(isPresented: $showCalendar) {
            NavigationStack { CalendarView() }
        }
        .alert("Permission Required", isPresented: $showPermissionAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("MyDuet needs microphone and speech recognition access for voice journaling.")
        }
        .task(id: currentDate) {
            await coordinator.handleIncomingZoneChange()
            await loadEntries()
        }
    }

    // MARK: - Author pills

    private var authorTabs: some View {
        HStack(spacing: DSpacing.s) {
            authorPill(isSelected: selectedAuthorIsMe, color: DColor.Brand.primary, label: {
                Text("✦ Mine")
            }, action: { selectedAuthorIsMe = true })
            authorPill(isSelected: !selectedAuthorIsMe, color: .blue, label: {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").font(.system(size: 13, weight: .semibold))
                    Text("Partner")
                }
            }, action: { selectedAuthorIsMe = false })
        }
        .padding(.horizontal, DSpacing.m)
        .padding(.vertical, DSpacing.s)
    }

    private func authorPill(
        isSelected: Bool, color: Color,
        @ViewBuilder label: () -> some View, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            label()
                .font(DType.headline)
                .foregroundStyle(isSelected ? color : DColor.Text.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, DSpacing.m)
                .background(
                    isSelected ? color.opacity(0.10) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(isSelected ? color : DColor.Border.subtle, lineWidth: 1.5)
                )
        }
        .buttonStyle(.plain)
    }

    private var readOnlyBanner: some View {
        HStack(spacing: DSpacing.s) {
            Image(systemName: "lock.fill").font(.system(size: 14, weight: .semibold))
            Text("\(partnerName)'s entry · read only")
                .font(DType.subheadline.weight(.semibold))
            Spacer()
            Image(systemName: "eye").font(.system(size: 15))
        }
        .foregroundStyle(.blue)
        .padding(.horizontal, DSpacing.m)
        .padding(.vertical, DSpacing.s)
        .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.blue.opacity(0.35), lineWidth: 1)
        )
    }

    private func retroactiveStamp(entry: JournalEntry) -> some View {
        let writtenFmt = DateFormatter()
        writtenFmt.dateFormat = "MMM d"
        let aboutFmt = DateFormatter()
        aboutFmt.dateFormat = "MMM d"
        return Text("Written \(writtenFmt.string(from: entry.createdAt)) · about \(aboutFmt.string(from: entry.entryDate))")
            .font(DType.caption)
            .foregroundStyle(DColor.Text.secondary)
            .italic()
    }

    // MARK: - Entry body

    @ViewBuilder
    private var entryBody: some View {
        if canEditMyEntry {
            ZStack(alignment: .topLeading) {
                if myBodyText.isEmpty {
                    Text("How was your day\(myName.isEmpty ? "" : ", \(myName)")?")
                        .font(DType.journalBody)
                        .italic()
                        .foregroundStyle(DColor.Text.secondary.opacity(0.65))
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                JournalEntryEditor(text: $myBodyText, isEditable: true, focus: $editorFocused)
                    .frame(minHeight: 180)
            }
            .onChange(of: myBodyText) { _, newText in
                // Keep the coordinator cache in sync so STT appendText reads current text.
                if let entry = myEntry {
                    coordinator.updateDecryptedBodyCache(for: entry, body: newText)
                }
                scheduleAutosave()
            }
            .onDisappear {
                autosaveTask?.cancel()
                Task {
                    if let entry = myEntry {
                        try? await coordinator.saveFullBody(myBodyText, to: entry)
                    }
                }
            }
            if myBodyText.isEmpty && !isPromptDismissed && !DailyPromptProvider.isDismissed(for: currentDate) {
                promptBanner
            }
        } else if selectedAuthorIsMe {
            let body = myEntry.map { coordinator.decryptedBody(for: $0) } ?? ""
            if body.isEmpty {
                Text("No entry for this day.")
                    .font(DType.body)
                    .foregroundStyle(DColor.Text.secondary)
            } else {
                JournalEntryEditor(text: .constant(body), isEditable: false)
            }
        } else {
            let body = partnerEntry.map { coordinator.decryptedBody(for: $0) } ?? ""
            if body.isEmpty {
                if appState.isSolo {
                    VStack(spacing: DSpacing.m) {
                        Circle()
                            .fill(Color.blue.opacity(0.10))
                            .frame(width: 92, height: 92)
                            .overlay(Image(systemName: "lock.open")
                                .font(.system(size: 32, weight: .medium)).foregroundStyle(.blue))
                        Text("Pair to share journals")
                            .font(DType.serifTitle)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(DColor.Text.primary)
                        Text("Your entries stay private to you. Pair with your partner from the You tab to read each other's days.")
                            .font(DType.subheadline)
                            .foregroundStyle(DColor.Text.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, DSpacing.l)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 72)
                } else {
                    JournalPartnerEmptyState(
                        partnerName: partnerName,
                        isToday: calendar.isDateInToday(currentDate)
                    )
                }
            } else {
                JournalEntryEditor(text: .constant(body), isEditable: false)
                if let entry = partnerEntry {
                    partnerFooter(entry: entry)
                }
            }
        }
    }

    private func partnerFooter(entry: JournalEntry) -> some View {
        let fmt = DateFormatter()
        fmt.timeStyle = .short
        return HStack(spacing: 6) {
            Image(systemName: "lock").font(.system(size: 12))
            Text("Written at \(fmt.string(from: entry.lastEditedAt)) · you can read but not edit")
        }
        .font(DType.caption)
        .foregroundStyle(DColor.Text.secondary)
        .padding(.top, DSpacing.s)
    }

    private var promptBanner: some View {
        VStack(alignment: .leading, spacing: DSpacing.xxs) {
            HStack {
                Label("Writing prompt", systemImage: "sparkles")
                    .font(DType.caption.weight(.semibold))
                    .foregroundStyle(DColor.Brand.primary)
                Spacer()
                Button {
                    DailyPromptProvider.dismiss(for: currentDate)
                    isPromptDismissed = true
                } label: {
                    Image(systemName: "xmark")
                        .font(DType.caption)
                        .foregroundStyle(DColor.Text.secondary)
                }
            }
            Text(DailyPromptProvider.prompt(for: currentDate))
                .font(DType.body)
                .foregroundStyle(DColor.Text.secondary)
                .italic()
        }
        .padding(DSpacing.m)
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: 12))
    }

    private func onThisDayBanner(teaser: String, targetDate: Date) -> some View {
        Button {
            navigateToDate(targetDate)
        } label: {
            VStack(alignment: .leading, spacing: DSpacing.xxs) {
                Text("✦ On This Day · 1 year ago")
                    .font(DType.caption.weight(.bold))
                    .foregroundStyle(.orange)
                Text("\"\(teaser)\"")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
                    .italic()
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DSpacing.s)
            .background(
                LinearGradient(
                    colors: [Color.orange.opacity(0.12), Color.pink.opacity(0.08)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.orange.opacity(0.25)))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Divider()
            if isRecording {
                stopRecordingButton
                    .padding(.horizontal, DSpacing.l)
                    .padding(.vertical, DSpacing.m)
            } else if canEditMyEntry {
                HStack(spacing: DSpacing.s) {
                    savedStatus
                    Spacer()
                    speakPill
                    editPill
                }
                .padding(.horizontal, DSpacing.l)
                .padding(.vertical, DSpacing.s)
            } else if let lockDate = lockDateString {
                HStack {
                    Image(systemName: "lock.fill")
                    Text("Locked · \(lockDate)")
                        .font(DType.subheadline)
                }
                .foregroundStyle(DColor.Text.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, DSpacing.m)
            }
            Divider()
            dayNavigation
                .padding(.vertical, DSpacing.s)
        }
        .background(DColor.Surface.base)
    }

    private var savedStatus: some View {
        HStack(spacing: 5) {
            if isSavePending {
                Text("Saving…")
            } else {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.green)
                Text("Saved · \(wordCount) \(wordCount == 1 ? "word" : "words")")
            }
        }
        .font(DType.caption)
        .foregroundStyle(DColor.Text.secondary)
    }

    private var speakPill: some View {
        Button { handleMicTap() } label: {
            HStack(spacing: 6) {
                Image(systemName: "mic.fill").font(.system(size: 14, weight: .semibold))
                Text("Speak").font(DType.subheadline.weight(.semibold))
            }
            .foregroundStyle(DColor.Brand.primary)
            .padding(.horizontal, DSpacing.l)
            .padding(.vertical, DSpacing.s)
            .background(DColor.Brand.primary.opacity(0.12), in: Capsule())
        }
        .disabled(sttService.state == .unavailable)
    }

    private var editPill: some View {
        Button { editorFocused = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "pencil").font(.system(size: 14, weight: .semibold))
                Text("Edit").font(DType.subheadline.weight(.semibold))
            }
            .foregroundStyle(DColor.Text.primary)
            .padding(.horizontal, DSpacing.l)
            .padding(.vertical, DSpacing.s)
            .background(DColor.Surface.elevated, in: Capsule())
            .overlay(Capsule().strokeBorder(DColor.Border.subtle, lineWidth: 1))
        }
    }

    private var stopRecordingButton: some View {
        Button { handleMicTap() } label: {
            HStack(spacing: DSpacing.s) {
                Image(systemName: "stop.circle.fill").font(.system(size: 20, weight: .semibold))
                Text("Tap to stop recording").font(DType.headline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, DSpacing.m)
            .background(Color(red: 1.0, green: 0.45, blue: 0.40), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var dayNavigation: some View {
        HStack(spacing: 0) {
            // Previous day — in-place, no stack push
            Button {
                if let prev = calendar.date(byAdding: .day, value: -1, to: currentDate) {
                    navigateToDate(prev)
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            // Calendar picker
            Button { showCalendar = true } label: {
                Image(systemName: "calendar")
                    .font(.system(size: 20))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            // Next day — in-place, no stack push
            Button {
                if let next = calendar.date(byAdding: .day, value: 1, to: currentDate) {
                    navigateToDate(next)
                }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .foregroundStyle(DColor.Text.primary)
        .padding(.horizontal, DSpacing.l)
    }

    // MARK: - Actions

    /// Resigns the current first responder, dropping the keyboard regardless of
    /// which text input holds focus. Used by the keyboard "Done" button and the
    /// Home button (so it dismisses in a single tap).
    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    /// Debounced autosave so the bottom bar can honestly say "Saved": 3 s after the
    /// last keystroke the body is encrypted, persisted, and pushed. Navigation away
    /// still force-saves (navigateToDate / onDisappear), same as before.
    private func scheduleAutosave() {
        isSavePending = true
        autosaveTask?.cancel()
        autosaveTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            if let entry = myEntry {
                try? await coordinator.saveFullBody(myBodyText, to: entry)
            }
            isSavePending = false
        }
    }

    private func loadEntries() async {
        let entries = (try? coordinator.fetchEntries(for: currentDate)) ?? []
        myEntry = entries.first { $0.authorUserID == coordinator.myUserID }
        partnerEntry = entries.first { $0.authorUserID != coordinator.myUserID }
        if let entry = myEntry {
            myBodyText = coordinator.decryptedBody(for: entry)
        } else if calendar.isDateInToday(currentDate) {
            myEntry = try? coordinator.createOrOpenEntry(for: currentDate)
            myBodyText = myEntry.map { coordinator.decryptedBody(for: $0) } ?? ""
        }
        isSavePending = false
    }

    private func handleMicTap() {
        if sttService.state == .recording {
            sttService.stopRecording()
            return
        }
        Task {
            let granted = await sttService.requestPermissions()
            guard granted else { showPermissionAlert = true; return }
            sttService.startRecording(
                onTranscript: { transcript in
                    Task { @MainActor in
                        guard let entry = self.myEntry else { return }
                        try? await self.coordinator.appendText(transcript, to: entry)
                        self.myBodyText = self.coordinator.decryptedBody(for: entry)
                    }
                },
                onError: { _ in }
            )
        }
    }
}
