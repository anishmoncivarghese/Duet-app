// Duet/Duet/Duet/Features/PeriodTracker/Views/CycleCalendarView.swift
import SwiftUI

struct CycleCalendarView: View {
    let coordinator: CycleCoordinator

    @State private var displayedMonth = Date()
    @State private var viewingPartner = false
    @State private var didApplyDefaultOwner = false
    @State private var showLogSheet = false
    @State private var showSettings = false
    @State private var logDate = Date()
    @State private var isLoggingPeriod = false

    private let cal = Calendar.current
    private let cellSize: CGFloat = 42

    /// Solid dark red — days the user actually logged as a period.
    private let actualPeriodColor = Color(red: 0.78, green: 0.18, blue: 0.32)
    /// Light red — projected/predicted future period days (not yet logged).
    private var predictedPeriodColor: Color { actualPeriodColor.opacity(0.40) }

    private var ownerID: String {
        viewingPartner ? coordinator.resolvedPartnerUserID : coordinator.myUserID
    }
    private var predictions: CyclePredictions? { coordinator.predictions(for: ownerID) }
    private var phase: CyclePhase? { coordinator.currentPhase(for: ownerID) }

    private var showPeriodStartButton: Bool {
        guard !viewingPartner else { return false }
        let events = coordinator.myEvents()
        let lastPeriod = events
            .filter { $0.typeRaw == CycleEventType.periodStart.rawValue }
            .map { cal.startOfDay(for: $0.eventDate) }
            .sorted().last
        if let next = predictions?.predictedNextPeriod {
            let diff = abs(cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: next).day ?? 99)
            if diff <= 3 { return true }
        }
        if let lp = lastPeriod {
            let daysSince = cal.dateComponents([.day], from: lp, to: Date()).day ?? 0
            return daysSince >= 25
        }
        return lastPeriod == nil
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if let p = phase, !viewingPartner {
                    heroCard(phase: p)
                        .padding(.horizontal, DSpacing.l)
                        .padding(.top, DSpacing.s)
                }
                monthHeader
                    .padding(.top, DSpacing.s)
                if !coordinator.resolvedPartnerUserID.isEmpty {
                    ownerToggle
                        .padding(.horizontal, DSpacing.m)
                        .padding(.top, DSpacing.s)
                }
                calendarGrid
                    .padding(DSpacing.m)
                    .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.xl, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: DRadius.xl, style: .continuous)
                        .stroke(DColor.Border.subtle, lineWidth: 1))
                    .dShadow(DShadow.low)
                    .padding(.horizontal, DSpacing.l)
                    .padding(.top, DSpacing.s)
                legend
                    .padding(.top, DSpacing.m)
            }
            .padding(.bottom, DSpacing.l)
        }
        .background(DColor.Surface.base)
        .safeAreaInset(edge: .bottom) { bottomBar }
        .navigationTitle("Period Tracker")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                        .foregroundStyle(DColor.Brand.primary)
                }
            }
        }
        .sheet(isPresented: $showLogSheet) {
            CycleLogSheet(coordinator: coordinator, date: logDate)
        }
        .sheet(isPresented: $showSettings) {
            CycleSettingsSheet(coordinator: coordinator)
        }
        .task {
            try? coordinator.setupIfNeeded()
            // Push my CycleSettings so my partner's device learns my owner ID and can VIEW my
            // cycle (this is what populates `resolvedPartnerUserID` on their side → shows the
            // Mine/Partner toggle). Previously setupIfNeeded only saved locally, so a logged
            // period never became visible to the partner. Idempotent; low-traffic screen.
            if let s = coordinator.mySettings() {
                try? await coordinator.pushSettingsToGateway(s)
            }
            await coordinator.handleIncomingZoneChange()
            applyDefaultOwnerView()
        }
    }

    /// If I don't track my own cycle (no period logged) but my partner does, open straight to
    /// their cycle — so "logged by one partner, viewable by the other" just works without a tap.
    /// Runs once; never overrides a manual toggle afterwards.
    private func applyDefaultOwnerView() {
        guard !didApplyDefaultOwner else { return }
        let periodStart = CycleEventType.periodStart.rawValue
        let iHaveCycle = coordinator.myEvents().contains { $0.typeRaw == periodStart }
        let partnerHasCycle = coordinator.partnerEvents().contains { $0.typeRaw == periodStart }
        if !iHaveCycle, partnerHasCycle, !coordinator.resolvedPartnerUserID.isEmpty {
            viewingPartner = true
        }
        didApplyDefaultOwner = true
    }

    // MARK: - Month header

    private var monthHeader: some View {
        HStack {
            Button { shiftMonth(-1) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DColor.Brand.primary)
                    .frame(width: 36, height: 36)
            }
            Spacer()
            Text(displayedMonth.formatted(.dateTime.month(.wide).year()))
                .font(DType.headline)
            Spacer()
            Button { shiftMonth(1) } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DColor.Brand.primary)
                    .frame(width: 36, height: 36)
            }
        }
        .padding(.horizontal, DSpacing.l)
        .padding(.vertical, DSpacing.s)
    }

    private var ownerToggle: some View {
        Picker("", selection: $viewingPartner) {
            Text("✦ Mine").tag(false)
            Text(coordinator.partnerDisplayName).tag(true)
        }
        .pickerStyle(.segmented)
    }

    // MARK: - Calendar grid (LazyVGrid — uniform cell sizes)

    private var calendarGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
        let days = monthDays()
        return VStack(spacing: 4) {
            // Day-of-week header
            HStack(spacing: 0) {
                ForEach(["S","M","T","W","T","F","S"], id: \.self) { label in
                    Text(label)
                        .font(DType.caption)
                        .foregroundStyle(DColor.Text.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            // Uniform grid
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, date in
                    if let d = date {
                        dayCell(d)
                    } else {
                        Color.clear.frame(height: cellSize)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func dayCell(_ date: Date) -> some View {
        let isToday = cal.isDateInToday(date)
        let bg = dayIndicatorColor(date)
        let isOvu = isOvulationDay(date)

        Button {
            logDate = date
            if !viewingPartner { showLogSheet = true }
        } label: {
            Text("\(cal.component(.day, from: date))")
                .font(DType.caption)
                .fontWeight(isToday ? .bold : .regular)
                .foregroundStyle(
                    bg != nil ? Color.white :
                    isToday ? DColor.Brand.primary :
                    DColor.Text.primary
                )
                .frame(width: cellSize - 4, height: cellSize - 4)
                .background(
                    bg ?? (isToday ? DColor.Brand.primary.opacity(0.18) : Color.clear),
                    in: Circle()
                )
                .overlay(
                    Circle()
                        .stroke(isToday && bg == nil ? DColor.Brand.primary : Color.clear, lineWidth: 1.5)
                )
                .frame(width: cellSize, height: cellSize)
        }
        .buttonStyle(.plain)
    }

    private func dayIndicatorColor(_ date: Date) -> Color? {
        let day = cal.startOfDay(for: date)
        let events = viewingPartner ? coordinator.partnerEvents() : coordinator.myEvents()

        let periodStarts = events
            .filter { $0.typeRaw == CycleEventType.periodStart.rawValue }
            .map { cal.startOfDay(for: $0.eventDate) }
            .sorted()
        let periodEnds = events
            .filter { $0.typeRaw == CycleEventType.periodEnd.rawValue }
            .map { cal.startOfDay(for: $0.eventDate) }
            .sorted()
        let avgPeriodLen = max(1, predictions?.averagePeriodLength ?? 5)

        // ACTUAL period windows (dark red) — check EVERY logged start (not just the
        // last) so past months render too. Pair each start with the first end on/after
        // it, else fall back to the average period length.
        for ps in periodStarts where ps <= day {
            let pe = periodEnds.first { $0 >= ps }
                ?? (cal.date(byAdding: .day, value: avgPeriodLen - 1, to: ps) ?? ps)
            if day >= ps && day <= pe { return actualPeriodColor }
        }

        // PREDICTED future period windows (light red) — projected forward every cycle.
        if isPredictedPeriodDay(day) { return predictedPeriodColor }

        // Ovulation day
        if isOvulationDay(date) { return Color.teal }

        // Fertile window
        if let fs = predictions?.fertileWindowStart,
           let fe = predictions?.fertileWindowEnd,
           day >= fs && day <= fe {
            return Color.green
        }

        return nil
    }

    /// True if `day` falls in a projected future period. The engine only computes the
    /// single next period; we step it forward by the average cycle length so future
    /// months (July onward) show light-red predicted windows.
    private func isPredictedPeriodDay(_ day: Date) -> Bool {
        guard let preds = predictions, let first = preds.predictedNextPeriod else { return false }
        let periodLen = max(1, preds.averagePeriodLength)
        let cycleLen = max(7, preds.averageCycleLength)
        let horizon = cal.date(byAdding: .month, value: 18, to: Date()) ?? day
        var start = cal.startOfDay(for: first)
        while start <= horizon {
            let end = cal.date(byAdding: .day, value: periodLen - 1, to: start) ?? start
            if day >= start && day <= end { return true }
            start = cal.date(byAdding: .day, value: cycleLen, to: start) ?? start
        }
        return false
    }

    private func isOvulationDay(_ date: Date) -> Bool {
        guard let ov = predictions?.predictedOvulation else { return false }
        return cal.isDate(cal.startOfDay(for: date), inSameDayAs: ov)
    }

    // MARK: - Legend

    private var legend: some View {
        HStack(spacing: DSpacing.m) {
            legendItem(color: actualPeriodColor, label: "Period")
            legendItem(color: Color.green, label: "Fertile")
            legendItem(color: Color.teal, label: "Ovulation")
            legendItem(color: predictedPeriodColor, label: "Predicted")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, DSpacing.m)
    }

    private func legendItem(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
                .font(DType.caption)
                .foregroundStyle(DColor.Text.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    // MARK: - Hero card

    /// Day index within the current cycle (1-based), derived from the last logged
    /// period start. Falls back to 1 when nothing is logged yet.
    private var cycleDay: Int {
        guard let start = predictions?.lastPeriodStart else { return 1 }
        let len = max(7, predictions?.averageCycleLength ?? 28)
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: Date())).day ?? 0
        return (days % len + len) % len + 1
    }

    /// Short, friendly line under the headline — what's coming next in the cycle.
    private var fertileHint: String? {
        guard let preds = predictions else { return nil }
        let today = cal.startOfDay(for: Date())
        if let ov = preds.predictedOvulation, cal.isDate(today, inSameDayAs: ov) {
            return "Ovulation today ✨"
        }
        if let fs = preds.fertileWindowStart, let fe = preds.fertileWindowEnd, today >= fs, today <= fe {
            return "You're in your fertile window"
        }
        if let fs = preds.fertileWindowStart, fs > today {
            let d = cal.dateComponents([.day], from: today, to: fs).day ?? 0
            return "Fertile window in ~\(d) day\(d == 1 ? "" : "s")"
        }
        if let next = preds.predictedNextPeriod {
            let d = cal.dateComponents([.day], from: today, to: next).day ?? 0
            if d > 0 { return "Next period in ~\(d) day\(d == 1 ? "" : "s")" }
            if d == 0 { return "Period expected today" }
        }
        return nil
    }

    private func heroCard(phase: CyclePhase) -> some View {
        let len = max(7, predictions?.averageCycleLength ?? 28)
        return HStack(spacing: DSpacing.m) {
            cycleRing(phase: phase, cycleLen: len)
                .frame(width: 104, height: 104)

            VStack(alignment: .leading, spacing: DSpacing.xs) {
                HStack(spacing: 5) {
                    Image(systemName: phase.pillIcon)
                        .font(.system(size: 10, weight: .semibold))
                    Text(phase.pillLabel)
                        .font(DType.caption.weight(.bold))
                }
                .foregroundStyle(phase.tint)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(phase.tint.opacity(0.14), in: Capsule())

                Text(phase.headline)
                    .font(.system(size: 22, weight: .semibold, design: .serif))
                    .foregroundStyle(DColor.Text.primary)
                    .fixedSize(horizontal: false, vertical: true)

                if let hint = fertileHint {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkle")
                            .font(.system(size: 10))
                            .foregroundStyle(.green)
                        Text(hint)
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(DSpacing.m)
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.xl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DRadius.xl, style: .continuous)
            .stroke(DColor.Border.subtle, lineWidth: 1))
        .dShadow(DShadow.low)
    }

    /// Segmented progress ring: grey track + red period arc + green fertile arc +
    /// teal ovulation tick, with a knob marking today's position in the cycle.
    private func cycleRing(phase: CyclePhase, cycleLen: Int) -> some View {
        let periodLen = max(1, predictions?.averagePeriodLength ?? 5)
        let ovIndex = max(0, cycleLen - 14)           // days from cycle start to ovulation
        let fertileStart = max(0, ovIndex - 5)
        let fertileEnd = min(cycleLen, ovIndex + 1)
        let frac = { (i: Int) in CGFloat(i) / CGFloat(cycleLen) }
        let progress = CGFloat(cycleDay - 1) / CGFloat(cycleLen)

        return ZStack {
            Circle().stroke(DColor.Border.subtle.opacity(0.55), lineWidth: 8)
            ringArc(from: 0, to: frac(periodLen), color: actualPeriodColor)
            ringArc(from: frac(fertileStart), to: frac(fertileEnd), color: .green)
            ringArc(from: frac(ovIndex), to: frac(ovIndex + 1), color: .teal)
            // Today knob
            Circle()
                .fill(DColor.Surface.card)
                .frame(width: 18, height: 18)
                .overlay(Circle().stroke(phase.tint, lineWidth: 4))
                .offset(y: -48)
                .rotationEffect(.degrees(Double(progress) * 360))

            VStack(spacing: 0) {
                Text("DAY").font(.system(size: 11, weight: .semibold)).foregroundStyle(DColor.Text.secondary)
                Text("\(cycleDay)").font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(DColor.Text.primary)
                Text("of \(cycleLen)").font(.system(size: 11)).foregroundStyle(DColor.Text.secondary)
            }
        }
    }

    private func ringArc(from: CGFloat, to: CGFloat, color: Color) -> some View {
        Circle()
            .trim(from: from, to: to)
            .stroke(color, style: StrokeStyle(lineWidth: 8, lineCap: .round))
            .rotationEffect(.degrees(-90))
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        VStack(spacing: DSpacing.s) {
            if showPeriodStartButton && !viewingPartner {
                Button {
                    guard !isLoggingPeriod else { return }
                    isLoggingPeriod = true
                    Task {
                        try? await coordinator.logPeriodStart(date: Date())
                        isLoggingPeriod = false
                    }
                } label: {
                    HStack(spacing: DSpacing.s) {
                        if isLoggingPeriod { ProgressView().tint(actualPeriodColor) }
                        Text(isLoggingPeriod ? "Logging…" : "Log Period Start")
                            .font(DType.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(actualPeriodColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DSpacing.m)
                    .background(actualPeriodColor.opacity(0.12), in: RoundedRectangle(cornerRadius: DRadius.lg))
                }
                .disabled(isLoggingPeriod)
            }
            if !viewingPartner {
                Button {
                    logDate = Date(); showLogSheet = true
                } label: {
                    Label("Log today", systemImage: "plus")
                        .font(DType.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DSpacing.m)
                        .background(DColor.Brand.primary, in: RoundedRectangle(cornerRadius: DRadius.lg))
                        .dShadow(DShadow.medium)
                }
            }
        }
        .padding(.horizontal, DSpacing.l)
        .padding(.top, DSpacing.s)
        .padding(.bottom, DSpacing.s)
        .background(.ultraThinMaterial)
    }

    // MARK: - Helpers

    private func shiftMonth(_ delta: Int) {
        displayedMonth = cal.date(byAdding: .month, value: delta, to: displayedMonth) ?? displayedMonth
    }

    private func monthDays() -> [Date?] {
        guard let interval = cal.dateInterval(of: .month, for: displayedMonth) else { return [] }
        let firstWeekday = cal.component(.weekday, from: interval.start) - cal.firstWeekday
        let lead = (firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: lead)
        var current = interval.start
        while current < interval.end {
            days.append(current)
            current = cal.date(byAdding: .day, value: 1, to: current) ?? current
        }
        while days.count % 7 != 0 { days.append(nil) }
        return days
    }
}
