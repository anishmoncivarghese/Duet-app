// Duet/Duet/Features/Journal/Views/JournalDayComponents.swift
// Presentational pieces for the redesigned journal day screen (build 262):
// mood picker with full-colour emoji, partner empty state, mood summary pill,
// live-recording transcript card with a decorative waveform.
import SwiftUI

// MARK: - Mood presentation

extension Mood {
    /// Tint for the mood cell / summary pill. View-layer only.
    var tint: Color {
        switch self {
        case .happy:   .green
        case .neutral: .yellow
        case .sad:     .blue
        case .angry:   .red
        case .tired:   .indigo
        }
    }

    /// Short phrase shown on the partner's read-only mood pill.
    var phrase: String {
        switch self {
        case .happy:   "Felt good today"
        case .neutral: "An okay day"
        case .sad:     "Felt low today"
        case .angry:   "Frustrated today"
        case .tired:   "Tired today"
        }
    }
}

/// "MOOD  😊 😐 😢 😤 😴" card — full-colour emoji in rounded cells; the selected
/// one gets a tinted cell with a ring.
struct MoodPickerCard: View {
    let selected: Mood?
    let enabled: Bool
    let onSelect: (Mood) -> Void

    var body: some View {
        HStack(spacing: DSpacing.s) {
            Text("MOOD")
                .font(.caption2.weight(.bold)).kerning(1)
                .foregroundStyle(DColor.Text.secondary)
            Spacer(minLength: 0)
            ForEach(Mood.allCases, id: \.self) { mood in
                Button { onSelect(mood) } label: {
                    Text(mood.emoji)
                        .font(.system(size: 26))
                        .frame(width: 46, height: 46)
                        .background(
                            selected == mood ? mood.tint.opacity(0.18) : DColor.Surface.elevated,
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .strokeBorder(selected == mood ? mood.tint : .clear, lineWidth: 2)
                        )
                        .scaleEffect(selected == mood ? 1.06 : 1.0)
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
                .accessibilityLabel(Text(mood.phrase))
                .accessibilityAddTraits(selected == mood ? .isSelected : [])
            }
        }
        .animation(.spring(duration: 0.25), value: selected)
        .padding(DSpacing.m)
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.lg))
        .overlay(RoundedRectangle(cornerRadius: DRadius.lg).stroke(DColor.Border.subtle, lineWidth: 1))
    }
}

/// Read-only mood pill on the partner's entry — "😊 Felt good today".
struct MoodSummaryPill: View {
    let mood: Mood

    var body: some View {
        HStack(spacing: 6) {
            Text(mood.emoji).font(.subheadline)
            Text(mood.phrase).font(DType.subheadline.weight(.semibold))
        }
        .foregroundStyle(mood.tint)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(mood.tint.opacity(0.13), in: Capsule())
    }
}

/// Centered empty state when the partner hasn't written for the selected day.
struct JournalPartnerEmptyState: View {
    let partnerName: String
    let isToday: Bool

    var body: some View {
        VStack(spacing: DSpacing.m) {
            Circle()
                .fill(Color.blue.opacity(0.10))
                .frame(width: 92, height: 92)
                .overlay(
                    Image(systemName: "book")
                        .font(.system(size: 34, weight: .medium))
                        .foregroundStyle(.blue)
                )
            Text("\(partnerName) hasn't\nwritten yet")
                .font(DType.serifTitle)
                .multilineTextAlignment(.center)
                .foregroundStyle(DColor.Text.primary)
            Text("You'll see \(isToday ? "today's" : "the") entry here once it's shared.")
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 72)
    }
}

/// Live transcription card shown while recording: status row with a pulsing dot
/// and timer, the streaming transcript in journal serif, and a waveform.
struct RecordingTranscriptCard: View {
    let transcript: String
    let seconds: Int
    let remaining: Int

    private var timeString: String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSpacing.s) {
            HStack(spacing: 8) {
                PulsingDot()
                Text("RECORDING · TRANSCRIBING")
                    .font(.caption.weight(.bold)).kerning(1)
                    .foregroundStyle(.red)
                Spacer()
                Text(remaining <= 15 ? "\(remaining)s left" : timeString)
                    .font(DType.subheadline.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(remaining <= 15 ? .orange : DColor.Text.primary)
            }
            VStack(alignment: .leading, spacing: DSpacing.m) {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        Text(transcript.isEmpty ? "Listening…" : transcript + "…")
                            .font(DType.journalBody)
                            .lineSpacing(5)
                            .foregroundStyle(transcript.isEmpty ? DColor.Text.secondary : DColor.Text.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id("transcript")
                    }
                    .frame(maxHeight: 220)
                    .onChange(of: transcript) { _, _ in
                        proxy.scrollTo("transcript", anchor: .bottom)
                    }
                }
                WaveformView()
            }
            .padding(DSpacing.m)
            .background(Color.pink.opacity(0.07), in: RoundedRectangle(cornerRadius: DRadius.lg))
            .overlay(RoundedRectangle(cornerRadius: DRadius.lg).stroke(Color.pink.opacity(0.25), lineWidth: 1))
        }
    }
}

/// Small red dot that pulses while recording.
private struct PulsingDot: View {
    @State private var dim = false

    var body: some View {
        Circle()
            .fill(.red)
            .frame(width: 10, height: 10)
            .opacity(dim ? 0.25 : 1.0)
            .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: dim)
            .onAppear { dim = true }
    }
}

/// Decorative animated waveform — purely visual feedback that recording is live
/// (the speech service doesn't expose per-sample audio levels).
struct WaveformView: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<30, id: \.self) { i in
                    let height = 6 + 22 * abs(sin(t * 2.1 + Double(i) * 0.55))
                    Capsule()
                        .fill(i < 18 ? Color.pink : Color.pink.opacity(0.35))
                        .frame(width: 3, height: height)
                }
            }
        }
        .frame(height: 32, alignment: .center)
        .accessibilityHidden(true)
    }
}
