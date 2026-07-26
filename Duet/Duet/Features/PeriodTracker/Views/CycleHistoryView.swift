// Duet/Duet/Duet/Features/PeriodTracker/Views/CycleHistoryView.swift
import SwiftUI

struct CycleHistoryView: View {
    let coordinator: CycleCoordinator

    private var predictions: CyclePredictions? { coordinator.predictions(for: coordinator.myUserID) }

    private var cycles: [(start: Date, length: Int?)] {
        let cal = Calendar.current
        let starts = coordinator.myEvents()
            .filter { $0.typeRaw == CycleEventType.periodStart.rawValue }
            .map { cal.startOfDay(for: $0.eventDate) }
            .sorted(by: >)
        return starts.enumerated().map { idx, start in
            let prev = idx + 1 < starts.count ? starts[idx + 1] : nil
            let len = prev.flatMap { cal.dateComponents([.day], from: $0, to: start).day }
            return (start, len)
        }
    }

    var body: some View {
        List {
            if let p = predictions {
                Section {
                    VStack(alignment: .leading, spacing: DSpacing.xs) {
                        Text("Avg cycle \(p.averageCycleLength)d · Avg period \(p.averagePeriodLength)d · \(p.confirmedCycleCount) tracked")
                            .font(DType.subheadline)
                        Text("Confidence: \(p.confidence.rawValue.capitalized)")
                            .font(DType.caption).foregroundStyle(DColor.Text.secondary)
                    }
                }
            }
            Section("Past cycles") {
                if cycles.isEmpty {
                    Text("No cycles logged yet.")
                        .font(DType.body).foregroundStyle(DColor.Text.secondary)
                } else {
                    ForEach(cycles, id: \.start) { cycle in
                        HStack {
                            Text(cycle.start, style: .date).font(DType.body)
                            Spacer()
                            if let len = cycle.length {
                                Text("\(len)d cycle")
                                    .font(DType.caption).foregroundStyle(DColor.Text.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
    }
}
