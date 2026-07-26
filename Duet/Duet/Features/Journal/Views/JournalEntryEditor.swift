// Duet/Duet/Features/Journal/Views/JournalEntryEditor.swift
import SwiftUI

/// Renders journal body text in the editorial serif style. In edit mode: a TextEditor
/// (optionally focusable from the parent's Edit button). In read-only mode: renders
/// time separators (lines like "— 9:42 PM —") centred and dimmed, regular text left-aligned.
struct JournalEntryEditor: View {
    @Binding var text: String
    let isEditable: Bool
    var focus: FocusState<Bool>.Binding?

    init(text: Binding<String>, isEditable: Bool, focus: FocusState<Bool>.Binding? = nil) {
        self._text = text
        self.isEditable = isEditable
        self.focus = focus
    }

    var body: some View {
        if isEditable {
            Group {
                if let focus {
                    TextEditor(text: $text).focused(focus)
                } else {
                    TextEditor(text: $text)
                }
            }
            .font(DType.journalBody)
            .lineSpacing(6)
            .foregroundStyle(DColor.Text.primary)
            .scrollContentBackground(.hidden)
            .background(Color.clear)
        } else {
            VStack(alignment: .leading, spacing: DSpacing.s) {
                ForEach(Array(segments(of: text).enumerated()), id: \.offset) { _, segment in
                    if isTimeSeparator(segment) {
                        Text(segment)
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                    } else {
                        Text(segment)
                            .font(DType.journalBody)
                            .lineSpacing(6)
                            .foregroundStyle(DColor.Text.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private func segments(of body: String) -> [String] {
        body.components(separatedBy: "\n").filter { !$0.isEmpty }
    }

    private func isTimeSeparator(_ s: String) -> Bool {
        let trimmed = s.trimmingCharacters(in: .whitespaces)
        return trimmed.hasPrefix("—") && trimmed.hasSuffix("—") && trimmed.contains(":")
    }
}
