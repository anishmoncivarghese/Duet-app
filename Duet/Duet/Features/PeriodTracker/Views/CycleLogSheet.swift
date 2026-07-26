// Duet/Duet/Duet/Features/PeriodTracker/Views/CycleLogSheet.swift
import SwiftUI

struct CycleLogSheet: View {
    let coordinator: CycleCoordinator
    let date: Date
    @Environment(\.dismiss) private var dismiss

    @State private var flow: FlowIntensity?
    @State private var mood: CycleMood?
    @State private var symptoms: Set<CycleSymptom> = []
    @State private var opkResult: OPKResult?
    @State private var notes = ""

    private var hasPeriodThisCycle: Bool {
        let cal = Calendar.current
        return coordinator.myEvents()
            .filter { $0.typeRaw == CycleEventType.periodStart.rawValue }
            .contains { cal.isDate(cal.startOfDay(for: $0.eventDate), inSameDayAs: date) ||
                        $0.eventDate <= date }
    }

    private var ttcEnabled: Bool { coordinator.mySettings()?.ttcModeEnabled ?? false }

    private let accent = Color(red: 0.84, green: 0.22, blue: 0.34)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DSpacing.xl) {
                    if hasPeriodThisCycle {
                        section("Flow") {
                            HStack(spacing: DSpacing.s) {
                                ForEach(FlowIntensity.allCases, id: \.self) { f in
                                    flowTile(f)
                                }
                            }
                        }
                    }
                    section("Mood") {
                        HStack(spacing: DSpacing.s) {
                            ForEach(CycleMood.allCases, id: \.self) { m in
                                moodTile(m)
                            }
                        }
                    }
                    section("Symptoms") {
                        CategoryFlowLayout(spacing: DSpacing.s, rowSpacing: DSpacing.s) {
                            ForEach(CycleSymptom.allCases, id: \.self) { s in
                                symptomChip(s)
                            }
                        }
                    }
                    if ttcEnabled {
                        section("Ovulation test (OPK)") {
                            HStack(spacing: DSpacing.s) {
                                ForEach(OPKResult.allCases, id: \.self) { r in
                                    symptomChipLike(r.label, selected: opkResult == r) {
                                        opkResult = opkResult == r ? nil : r
                                    }
                                }
                            }
                        }
                    }
                    section("Notes") {
                        TextField("How are you feeling?", text: $notes, axis: .vertical)
                            .lineLimit(3...6)
                            .padding(DSpacing.m)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.md))
                            .overlay(RoundedRectangle(cornerRadius: DRadius.md).stroke(DColor.Border.subtle, lineWidth: 1))
                    }
                }
                .padding(DSpacing.l)
            }
            .background(DColor.Surface.base)
            .navigationTitle(date.formatted(.dateTime.day().month(.wide)))
            .navigationBarTitleDisplayMode(.inline)
            .task { loadExisting() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.bold()
                }
            }
        }
    }

    // MARK: - Section wrapper

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: DSpacing.s) {
            Text(title.uppercased())
                .font(DType.caption.weight(.semibold))
                .foregroundStyle(DColor.Text.secondary)
                .kerning(0.5)
            content()
        }
    }

    // MARK: - Flow tiles

    private func flowTile(_ f: FlowIntensity) -> some View {
        let selected = flow == f
        return Button { flow = selected ? nil : f } label: {
            VStack(spacing: DSpacing.xs) {
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: "drop.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(i < f.dropCount ? accent : DColor.Border.subtle)
                    }
                }
                Text(f.label)
                    .font(DType.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? accent : DColor.Text.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, DSpacing.m)
            .background(selected ? accent.opacity(0.14) : DColor.Surface.card,
                        in: RoundedRectangle(cornerRadius: DRadius.md))
            .overlay(RoundedRectangle(cornerRadius: DRadius.md)
                .stroke(selected ? accent : DColor.Border.subtle, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Mood tiles (real emoji)

    private func moodTile(_ m: CycleMood) -> some View {
        let selected = mood == m
        return Button { mood = selected ? nil : m } label: {
            Text(m.emoji)
                .font(.system(size: 26))
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(selected ? Color.orange.opacity(0.18) : DColor.Surface.card,
                            in: RoundedRectangle(cornerRadius: DRadius.md))
                .overlay(RoundedRectangle(cornerRadius: DRadius.md)
                    .stroke(selected ? Color.orange : DColor.Border.subtle, lineWidth: selected ? 2 : 1))
                .opacity(selected || mood == nil ? 1 : 0.5)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Symptom / chip

    private func symptomChip(_ s: CycleSymptom) -> some View {
        symptomChipLike(s.label, selected: symptoms.contains(s)) {
            if symptoms.contains(s) { symptoms.remove(s) } else { symptoms.insert(s) }
        }
    }

    private func symptomChipLike(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                }
                Text(label)
                    .font(DType.subheadline.weight(selected ? .semibold : .regular))
            }
            .foregroundStyle(selected ? accent : DColor.Text.primary)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(selected ? accent.opacity(0.14) : DColor.Surface.card, in: Capsule())
            .overlay(Capsule().stroke(selected ? accent : DColor.Border.subtle, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    /// Pre-fills the form from any existing daily log for `date`. Without this the
    /// sheet always opened blank, so a previously-saved log looked lost (the data
    /// was persisted — see CycleCoordinator.upsertDailyLog — just never re-read).
    private func loadExisting() {
        let cal = Calendar.current
        let startOfDay = cal.startOfDay(for: date)
        guard let event = coordinator.myEvents().first(where: {
            $0.typeRaw == CycleEventType.dailyLog.rawValue &&
            cal.isDate(cal.startOfDay(for: $0.eventDate), inSameDayAs: startOfDay)
        }) else { return }
        let payload = coordinator.decryptedPayload(for: event)
        flow = payload.flow
        mood = payload.mood
        symptoms = Set(payload.symptoms)
        opkResult = payload.opkResult
        notes = payload.notes
    }

    private func save() {
        let payload = CycleEventPayload(
            flowRaw: flow?.rawValue ?? "",
            moodRaw: mood?.rawValue ?? "",
            symptomsJSON: CycleEventPayload.symptomsJSON(from: Array(symptoms)),
            opkResultRaw: opkResult?.rawValue ?? "",
            intimacyLogged: false,
            notes: notes
        )
        Task { try? await coordinator.upsertDailyLog(date: date, payload: payload); dismiss() }
    }
}
