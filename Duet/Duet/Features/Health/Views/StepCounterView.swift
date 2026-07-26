// Duet/Duet/Duet/Features/Health/Views/StepCounterView.swift
import Charts
import HealthKit
import SwiftData
import SwiftUI

struct StepCounterView: View {
    @Environment(StepCoordinator.self) private var coordinator: StepCoordinator?
    @Environment(AppState.self) private var appState
    @Query private var allEntries: [StepEntry]

    @State private var phase: Phase = .checking
    @State private var showGoalSheet = false
    @State private var goalText = ""

    private enum Phase { case checking, unavailable, denied, loading, ready }

    private let stepGreen = Color(red: 0.18, green: 0.80, blue: 0.52)
    private let partnerPurple = Color(red: 0.66, green: 0.33, blue: 0.97)

    private var myUserID: String { coordinator?.myUserID ?? "" }
    private var partnerName: String { coordinator?.partnerDisplayName ?? "Partner" }

    private let cal = Calendar.current

    /// Last 7 calendar days, oldest → today.
    private var last7: [Date] {
        let today = cal.startOfDay(for: Date())
        return (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
    }

    private func steps(mine: Bool, on day: Date) -> Int {
        allEntries.first { e in
            cal.isDate(e.date, inSameDayAs: day) &&
            (mine ? e.ownerUserID == myUserID
                  : (e.ownerUserID != myUserID && !e.ownerUserID.isEmpty))
        }?.stepCount ?? 0
    }

    private var myWeek: [Int] { last7.map { steps(mine: true, on: $0) } }
    private var partnerWeek: [Int] { last7.map { steps(mine: false, on: $0) } }

    private func avg(_ vals: [Int]) -> Int? {
        let nonzero = vals.filter { $0 > 0 }
        guard !nonzero.isEmpty else { return nil }
        return nonzero.reduce(0, +) / nonzero.count
    }

    private var myBestDay: String? {
        let pairs = zip(last7, myWeek).filter { $0.1 > 0 }
        guard let best = pairs.max(by: { $0.1 < $1.1 }) else { return nil }
        return best.0.formatted(.dateTime.weekday(.abbreviated))
    }

    private var teamTotalWeek: Int { (myWeek + partnerWeek).reduce(0, +) }

    var body: some View {
        Group {
            switch phase {
            case .checking, .loading:
                PairedSyncingView()
            case .unavailable:
                StepPermissionView(mode: .unavailable)
            case .denied:
                StepPermissionView(mode: .denied)
            case .ready:
                content
            }
        }
        .background(DColor.Surface.base)
        .navigationTitle("Step Counter")
        // Re-run onAppear when coordinator transitions from nil → non-nil
        // so the view doesn't stay stuck on .checking or show "unavailable" incorrectly.
        .task(id: coordinator != nil) { await onAppear() }
        .sheet(isPresented: $showGoalSheet) { goalSheet }
    }

    private func onAppear() async {
        guard let coordinator else { return } // stay on .checking spinner — coordinator not yet built
        // Pull the partner's latest entries from the shared zone every time the screen opens.
        // Previously this only fetched MY HealthKit steps and relied on the background
        // launch-sync/push having already delivered the partner's data — so if this phone
        // hadn't synced yet, the partner's column/avg showed blank even though their data
        // was in the zone.
        await coordinator.handleIncomingZoneChange()
        if !HKHealthStore.isHealthDataAvailable() { phase = .unavailable; return }
        if (coordinator.mySettings()?.stepCount ?? 0) > 0 { phase = .ready }
        else { phase = .loading }
        let granted = await coordinator.requestHealthKitPermission()
        if !granted {
            await coordinator.fetchTodaySteps()
            phase = (coordinator.mySettings()?.stepCount ?? 0) > 0 ? .ready : .denied
            return
        }
        coordinator.startObserver()
        await coordinator.fetchTodaySteps()
        phase = .ready
    }

    @ViewBuilder
    private var content: some View {
        ScrollView {
            VStack(spacing: DSpacing.l) {
                if let mine = coordinator?.mySettings() {
                    heroCard(mine)
                }
                togetherCard
                weeklyTrendCard
                statCardsRow
                if let card = coordinator?.partnerCareCard() {
                    careCardView(card)
                }
            }
            .padding(DSpacing.l)
        }
    }

    // MARK: - Hero card (ring + goal)

    private func heroCard(_ e: StepEntry) -> some View {
        let goal = max(e.stepGoal, 1)
        let toGo = max(0, e.stepGoal - e.stepCount)
        let frac = min(Double(e.stepCount) / Double(goal), 1.0)
        return Card {
            HStack(spacing: DSpacing.m) {
                ZStack {
                    Circle().stroke(DColor.Border.subtle.opacity(0.55), lineWidth: 9)
                    Circle()
                        .trim(from: 0, to: frac)
                        .stroke(stepGreen, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut, value: frac)
                    VStack(spacing: 0) {
                        Text(e.stepCount.formatted())
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(DColor.Text.primary)
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                        Text("steps today")
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                    }
                    .padding(.horizontal, 8)
                }
                .frame(width: 104, height: 104)

                VStack(alignment: .leading, spacing: DSpacing.xxs) {
                    Text("Daily goal")
                        .font(DType.caption)
                        .foregroundStyle(DColor.Text.secondary)
                    Text(e.stepGoal.formatted())
                        .font(DType.title3.weight(.bold))
                        .foregroundStyle(DColor.Text.primary)
                    Text(toGo > 0 ? "\(toGo.formatted()) to go" : "Goal reached 🎉")
                        .font(DType.caption.weight(.semibold))
                        .foregroundStyle(stepGreen)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(stepGreen.opacity(0.15), in: Capsule())
                    Button("Edit goal") {
                        goalText = String(e.stepGoal)
                        showGoalSheet = true
                    }
                    .font(DType.subheadline.weight(.semibold))
                    .foregroundStyle(DColor.Brand.primary)
                    .padding(.top, 1)
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Today, together

    private var togetherCard: some View {
        let mineToday = steps(mine: true, on: cal.startOfDay(for: Date()))
        let partnerToday = steps(mine: false, on: cal.startOfDay(for: Date()))
        let goal = max(coordinator?.mySettings()?.stepGoal ?? 10_000, 1)
        return Card {
            VStack(alignment: .leading, spacing: DSpacing.m) {
                Text("TODAY, TOGETHER")
                    .font(DType.caption.weight(.semibold))
                    .foregroundStyle(DColor.Text.secondary)
                    .kerning(0.5)
                personRow(name: "You", initial: "Y", tint: stepGreen,
                          steps: mineToday, goal: goal, barTint: stepGreen)
                if appState.isSolo {
                    HStack(spacing: DSpacing.s) {
                        Image(systemName: "lock.open")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(partnerPurple)
                        Text("Pair with your partner to compare steps together.")
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                    }
                } else {
                    personRow(name: partnerName, initial: String(partnerName.prefix(1)).uppercased(),
                              tint: partnerPurple, steps: partnerToday, goal: goal, barTint: partnerPurple)
                }
            }
        }
    }

    private func personRow(name: String, initial: String, tint: Color,
                           steps: Int, goal: Int, barTint: Color) -> some View {
        HStack(spacing: DSpacing.m) {
            Text(initial)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(tint, in: Circle())
            VStack(alignment: .leading, spacing: DSpacing.xs) {
                HStack {
                    Text(name)
                        .font(DType.headline)
                        .foregroundStyle(DColor.Text.primary)
                    Spacer()
                    Text(steps.formatted())
                        .font(DType.numericBody)
                        .foregroundStyle(steps > 0 ? DColor.Text.primary : DColor.Text.secondary)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DColor.Border.subtle.opacity(0.5)).frame(height: 7)
                        Capsule().fill(barTint)
                            .frame(width: geo.size.width * min(Double(steps) / Double(goal), 1.0), height: 7)
                    }
                }
                .frame(height: 7)
            }
        }
    }

    // MARK: - Weekly trend

    private var weeklyTrendCard: some View {
        Card {
            VStack(alignment: .leading, spacing: DSpacing.m) {
                HStack {
                    Text("Weekly trend")
                        .font(DType.headline)
                        .foregroundStyle(DColor.Text.primary)
                    Spacer()
                    legendDot(stepGreen, "You")
                    if !appState.isSolo { legendDot(partnerPurple, partnerName) }
                }
                Chart {
                    ForEach(Array(last7.enumerated()), id: \.offset) { idx, day in
                        LineMark(x: .value("Day", day, unit: .day),
                                 y: .value("Steps", myWeek[idx]),
                                 series: .value("Who", "You"))
                            .foregroundStyle(stepGreen)
                            .interpolationMethod(.catmullRom)
                            .symbol { Circle().fill(stepGreen).frame(width: 7, height: 7) }
                    }
                    ForEach(Array(last7.enumerated()), id: \.offset) { idx, day in
                        LineMark(x: .value("Day", day, unit: .day),
                                 y: .value("Steps", partnerWeek[idx]),
                                 series: .value("Who", partnerName))
                            .foregroundStyle(partnerPurple)
                            .interpolationMethod(.catmullRom)
                            .symbol { Circle().fill(partnerPurple).frame(width: 7, height: 7) }
                    }
                }
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks(values: last7) { value in
                        AxisValueLabel(format: .dateTime.weekday(.narrow))
                            .foregroundStyle(DColor.Text.secondary)
                    }
                }
                .chartLegend(.hidden)
                .frame(height: 180)
            }
        }
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 12, height: 12)
            Text(label).font(DType.subheadline).foregroundStyle(DColor.Text.primary)
        }
    }

    // MARK: - Stat cards

    private var statCardsRow: some View {
        HStack(spacing: DSpacing.m) {
            statCard(value: avg(partnerWeek).map { $0.formatted() } ?? "—", label: "\(partnerName) avg")
            statCard(value: avg(myWeek).map { $0.formatted() } ?? "—", label: "Your daily avg")
            statCard(value: myBestDay ?? "—", label: "Your best day")
        }
    }

    private func statCard(value: String, label: String) -> some View {
        VStack(spacing: DSpacing.xxs) {
            Text(value)
                .font(DType.numericBody)
                .foregroundStyle(DColor.Text.primary)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label)
                .font(DType.caption)
                .foregroundStyle(DColor.Text.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DSpacing.m)
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.md, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DRadius.md, style: .continuous)
            .stroke(DColor.Border.subtle, lineWidth: 1))
    }

    private func careCardView(_ card: StepCareCard) -> some View {
        Card {
            VStack(alignment: .leading, spacing: DSpacing.s) {
                Text("💪 \(card.partnerName) is \(card.stepsRemaining) steps from their goal")
                    .font(DType.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(DColor.Text.primary)
                Text("Send some encouragement.")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
            }
        }
    }

    private var goalSheet: some View {
        NavigationStack {
            Form {
                Section("Daily step goal") {
                    TextField("Goal", text: $goalText)
                        .keyboardType(.numberPad)
                }
                .listRowBackground(DColor.Surface.card)
                Text("Between 1,000 and 50,000 steps.")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
                    .listRowBackground(DColor.Surface.card)
            }
            .scrollContentBackground(.hidden)
            .background(DColor.Surface.base)
            .navigationTitle("Edit Goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showGoalSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveGoal() }
                        .disabled(!isGoalValid)
                }
            }
        }
    }

    private var parsedGoal: Int? { Int(goalText.trimmingCharacters(in: .whitespaces)) }
    private var isGoalValid: Bool {
        guard let g = parsedGoal else { return false }
        return g >= 1000 && g <= 50_000
    }

    private func saveGoal() {
        guard let g = parsedGoal, isGoalValid, let coordinator else { return }
        Task {
            try? await coordinator.updateGoal(g)
            showGoalSheet = false
        }
    }
}
