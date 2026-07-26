import SwiftUI

struct EditRuleSheet: View {
    @Environment(RulesCoordinator.self) private var coordinator: RulesCoordinator?
    @Environment(\.dismiss) private var dismiss
    let rule: Rule
    @State private var ruleText: String
    @State private var ruleDescription: String
    @State private var selectedTag: RuleTag
    @State private var isSending = false
    @State private var errorMessage: String?

    private let maxChars = 280
    private let maxDescChars = 120

    init(rule: Rule, currentBody: String, currentDescription: String? = nil) {
        self.rule = rule
        _ruleText = State(initialValue: currentBody)
        _ruleDescription = State(initialValue: currentDescription ?? "")
        _selectedTag = State(initialValue: RuleTag(rawValue: rule.tagRaw) ?? .misc)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tag") {
                    Picker("Category", selection: $selectedTag) {
                        ForEach(RuleTag.allCases, id: \.self) { tag in
                            Text(tag.displayName).tag(tag)
                        }
                    }
                    .pickerStyle(.menu)
                }
                .listRowBackground(DColor.Surface.card)
                Section {
                    VStack(alignment: .trailing, spacing: 4) {
                        TextField("Updated rule…", text: $ruleText, axis: .vertical)
                            .lineLimit(4...8)
                            .onChange(of: ruleText) { _, new in
                                if new.count > maxChars { ruleText = String(new.prefix(maxChars)) }
                            }
                        Text("\(ruleText.count)/\(maxChars)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } header: { Text("Rule") }
                .listRowBackground(DColor.Surface.card)
                Section {
                    TextField("Add a short note (optional)", text: $ruleDescription, axis: .vertical)
                        .lineLimit(1...3)
                        .onChange(of: ruleDescription) { _, new in
                            if new.count > maxDescChars { ruleDescription = String(new.prefix(maxDescChars)) }
                        }
                } header: { Text("Description") }
                .listRowBackground(DColor.Surface.card)
                if let error = errorMessage {
                    Section { Text(error).foregroundStyle(.red).font(.caption) }
                        .listRowBackground(DColor.Surface.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(DColor.Surface.base)
            .navigationTitle("Edit rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(isSending)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSending {
                        ProgressView()
                    } else {
                        Button("Save") {
                            guard let coord = coordinator else { return }
                            isSending = true
                            Task {
                                do {
                                    _ = try await coord.editRule(rule, newBody: ruleText, newDescription: ruleDescription, newTag: selectedTag)
                                    dismiss()
                                } catch {
                                    errorMessage = String(describing: error)
                                }
                                isSending = false
                            }
                        }
                        .disabled(ruleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }
}
