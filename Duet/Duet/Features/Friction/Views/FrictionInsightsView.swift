import SwiftUI

struct FrictionInsightsView: View {
    let coordinator: FrictionCoordinator
    @State private var data: FrictionInsightsData = .empty

    var body: some View {
        ScrollView {
            VStack(spacing: DSpacing.l) {
                if data.total == 0 {
                    ContentUnavailableView("No data yet", systemImage: "chart.bar",
                                           description: Text("Log a few conflicts to see your patterns."))
                        .padding(.top, 80)
                } else {
                    statsRow
                    topicCard
                    severityCard
                    if !sortedTriggers.isEmpty { triggerCard }
                    moodCard
                }
            }
            .padding(DSpacing.l)
        }
        .background(DColor.Surface.base)
        .navigationTitle("Patterns")
        .navigationBarTitleDisplayMode(.large)
        .task { data = (try? coordinator.insights()) ?? .empty }
    }

    // MARK: - Summary stats

    private var statsRow: some View {
        HStack(spacing: DSpacing.m) {
            statCard("\(data.total)", "logged")
            statCard("\(data.openCount)", "open")
            statCard("\(data.total - data.openCount)", "resolved")
        }
    }

    private func statCard(_ value: String, _ label: String) -> some View {
        VStack(spacing: DSpacing.xxs) {
            Text(value).font(DType.title1).foregroundStyle(DColor.Text.primary)
            Text(label).font(DType.caption).foregroundStyle(DColor.Text.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DSpacing.l)
        .background(cardBackground)
    }

    // MARK: - What you fight about most

    private var sortedTopics: [(ConflictTopic, Int)] {
        ConflictTopic.allCases
            .compactMap { t in (data.byTopic[t] ?? 0) > 0 ? (t, data.byTopic[t] ?? 0) : nil }
            .sorted { $0.1 > $1.1 }
    }

    private var topicCard: some View {
        card("What you fight about most") {
            let maxCount = max(1, sortedTopics.map(\.1).max() ?? 1)
            VStack(spacing: DSpacing.m) {
                ForEach(sortedTopics, id: \.0) { topic, count in
                    HStack(spacing: DSpacing.s) {
                        FrictionTopicBadge(topic: topic, size: 28)
                        Text(topic.label)
                            .font(DType.subheadline)
                            .foregroundStyle(DColor.Text.primary)
                            .lineLimit(1)
                            .frame(width: 92, alignment: .leading)
                        progressBar(fraction: Double(count) / Double(maxCount), tint: topic.tint)
                        Text("\(count)")
                            .font(DType.subheadline.weight(.bold))
                            .foregroundStyle(DColor.Text.primary)
                            .frame(width: 18, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func progressBar(fraction: Double, tint: Color) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(DColor.Border.subtle.opacity(0.5)).frame(height: 16)
                Capsule().fill(tint)
                    .frame(width: max(16, geo.size.width * fraction), height: 16)
            }
        }
        .frame(height: 16)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Severity mix (vertical bars)

    private var severityCard: some View {
        card("Severity mix") {
            let maxCount = max(1, ConflictSeverity.allCases.map { data.bySeverity[$0] ?? 0 }.max() ?? 1)
            HStack(alignment: .bottom, spacing: DSpacing.l) {
                ForEach(ConflictSeverity.allCases, id: \.self) { s in
                    verticalBar(count: data.bySeverity[s] ?? 0, maxCount: maxCount,
                                tint: s.tint, label: s.label, footer: nil)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 150, alignment: .bottom)
        }
    }

    // MARK: - Common triggers (horizontal bars)

    private var sortedTriggers: [(ConflictTrigger, Int)] {
        ConflictTrigger.allCases
            .compactMap { t in (data.byTrigger[t] ?? 0) > 0 ? (t, data.byTrigger[t] ?? 0) : nil }
            .sorted { $0.1 > $1.1 }
    }

    private var triggerCard: some View {
        card("Common triggers") {
            let maxCount = max(1, sortedTriggers.map(\.1).max() ?? 1)
            VStack(spacing: DSpacing.m) {
                ForEach(sortedTriggers, id: \.0) { trigger, count in
                    HStack(spacing: DSpacing.s) {
                        Text(trigger.label)
                            .font(DType.subheadline)
                            .foregroundStyle(DColor.Text.primary)
                            .frame(width: 92, alignment: .leading)
                        progressBar(fraction: Double(count) / Double(maxCount), tint: trigger.tint)
                        Text("\(count)")
                            .font(DType.subheadline.weight(.bold))
                            .foregroundStyle(DColor.Text.primary)
                            .frame(width: 18, alignment: .trailing)
                    }
                }
            }
        }
    }

    // MARK: - How fights end (mood bars)

    private var moodCard: some View {
        card("How fights end") {
            let maxCount = max(1, ConflictMood.allCases.map { data.byMood[$0] ?? 0 }.max() ?? 1)
            HStack(alignment: .bottom, spacing: DSpacing.l) {
                ForEach(ConflictMood.allCases, id: \.self) { m in
                    verticalBar(count: data.byMood[m] ?? 0, maxCount: maxCount,
                                tint: m.tint, label: m.label, footer: m.emoji)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 150, alignment: .bottom)
        }
    }

    // MARK: - Shared bits

    private func verticalBar(count: Int, maxCount: Int, tint: Color,
                             label: String, footer: String?) -> some View {
        let height = count == 0 ? 0 : 30 + (Double(count) / Double(maxCount)) * 80
        return VStack(spacing: DSpacing.xs) {
            Text("\(count)")
                .font(DType.subheadline.weight(.bold))
                .foregroundStyle(count == 0 ? DColor.Text.secondary : DColor.Text.primary)
            if count == 0 {
                Rectangle().fill(DColor.Border.subtle).frame(height: 2)
            } else {
                RoundedRectangle(cornerRadius: DRadius.sm, style: .continuous)
                    .fill(tint)
                    .frame(height: height)
            }
            if let footer {
                Text(footer).font(.system(size: 18))
            }
            Text(label)
                .font(DType.caption)
                .foregroundStyle(DColor.Text.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func card(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: DSpacing.m) {
            Text(title).font(DType.headline).foregroundStyle(DColor.Text.primary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DSpacing.l)
        .background(cardBackground)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous)
            .fill(DColor.Surface.card)
            .overlay(RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous)
                .stroke(DColor.Border.subtle, lineWidth: 1))
    }
}
