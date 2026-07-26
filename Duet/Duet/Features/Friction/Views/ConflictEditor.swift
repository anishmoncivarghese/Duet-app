import SwiftUI

struct ConflictEditor: View {
    enum Mode { case create, addSide(Conflict) }
    let mode: Mode
    let coordinator: FrictionCoordinator
    var onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var topic: ConflictTopic = .other
    @State private var severity: ConflictSeverity = .fight
    @State private var trigger: ConflictTrigger?
    @State private var myText = ""
    @State private var mood: ConflictMood?
    @State private var saving = false

    private var isCreate: Bool { if case .create = mode { return true }; return false }

    var body: some View {
        NavigationStack {
            Form {
                if isCreate {
                    Section("What happened") {
                        TextField("Short title (e.g. The dishes thing)", text: $title)
                    }
                    .listRowBackground(DColor.Surface.card)
                    Section("Topic") {
                        Picker("Topic", selection: $topic) {
                            ForEach(ConflictTopic.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                    }
                    .listRowBackground(DColor.Surface.card)
                    Section("Severity") {
                        Picker("Severity", selection: $severity) {
                            ForEach(ConflictSeverity.allCases, id: \.self) { Text($0.label).tag($0) }
                        }.pickerStyle(.segmented)
                    }
                    .listRowBackground(DColor.Surface.card)
                    Section("Trigger (optional)") {
                        Picker("Trigger", selection: $trigger) {
                            Text("None").tag(ConflictTrigger?.none)
                            ForEach(ConflictTrigger.allCases, id: \.self) { Text($0.label).tag(ConflictTrigger?.some($0)) }
                        }
                    }
                    .listRowBackground(DColor.Surface.card)
                }
                Section("Your side") {
                    TextField("How you saw it…", text: $myText, axis: .vertical).lineLimit(4...10)
                }
                .listRowBackground(DColor.Surface.card)
            }
            .scrollContentBackground(.hidden)
            .background(DColor.Surface.base)
            .navigationTitle(isCreate ? "Log a conflict" : "Add your side")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(saving || myText.isEmpty || (isCreate && title.isEmpty))
                }
            }
        }
    }

    private func save() async {
        saving = true
        do {
            switch mode {
            case .create:
                _ = try await coordinator.createConflict(title: title, topic: topic, severity: severity, trigger: trigger, myText: myText)
            case .addSide(let c):
                try await coordinator.addMyPerspective(text: myText, mood: mood, to: c)
            }
            onDone(); dismiss()
        } catch { saving = false }
    }
}
