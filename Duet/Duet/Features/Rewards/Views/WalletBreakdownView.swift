// Duet/Duet/Duet/Features/Rewards/Views/WalletBreakdownView.swift
import SwiftUI

/// Read-only audit timeline for one partner's wallet: a reconciliation header
/// (Earned − Redeemed = Net, which equals the wallet-card number) plus every
/// `+` earning and `−` redemption, newest first, grouped by month.
struct WalletBreakdownView: View {
    let coordinator: RewardsCoordinator
    let forPartnerA: Bool
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let bd = coordinator.breakdown(forPartnerA: forPartnerA)
        NavigationStack {
            ScrollView {
                VStack(spacing: DSpacing.l) {
                    reconciliationHeader(bd)
                    if bd.entries.isEmpty {
                        ContentUnavailableView(
                            "No activity yet",
                            systemImage: "sparkles",
                            description: Text("Points earned and redeemed will show up here.")
                        )
                        .padding(.top, DSpacing.xl)
                    } else {
                        timeline(bd)
                    }
                }
                .padding(.horizontal, DSpacing.l)
                .padding(.vertical, DSpacing.m)
            }
            .background(DColor.Surface.base)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    // MARK: - Header

    private func reconciliationHeader(_ bd: WalletBreakdown) -> some View {
        Card {
            VStack(spacing: DSpacing.s) {
                summaryRow("Earned", "+\(bd.totalEarned) pts", color: DColor.Semantic.success)
                summaryRow("Redeemed", "−\(bd.totalRedeemed) pts", color: DColor.Semantic.error)
                Divider()
                HStack {
                    Text("Net (wallet)")
                        .font(DType.subheadline.weight(.semibold))
                        .foregroundStyle(DColor.Text.primary)
                    Spacer()
                    Text("\(bd.net) pts")
                        .font(DType.title3).fontWeight(.bold)
                        .foregroundStyle(DColor.Text.primary)
                }
            }
        }
    }

    private func summaryRow(_ label: String, _ value: String, color: Color) -> some View {
        HStack {
            Text(label).font(DType.subheadline).foregroundStyle(DColor.Text.secondary)
            Spacer()
            Text(value).font(DType.subheadline.weight(.semibold)).foregroundStyle(color)
        }
    }

    // MARK: - Timeline

    private func timeline(_ bd: WalletBreakdown) -> some View {
        VStack(spacing: DSpacing.l) {
            ForEach(groupedByMonth(bd.entries), id: \.key) { group in
                VStack(alignment: .leading, spacing: DSpacing.xs) {
                    Text(monthLabel(group.key))
                        .font(DType.caption).foregroundStyle(DColor.Text.secondary)
                    Card {
                        VStack(spacing: DSpacing.s) {
                            ForEach(group.entries) { entry in
                                row(entry)
                                if entry.id != group.entries.last?.id { Divider() }
                            }
                        }
                    }
                }
            }
        }
    }

    private func row(_ e: WalletBreakdownEntry) -> some View {
        HStack(spacing: DSpacing.m) {
            Image(systemName: e.kind == .earn ? "plus.circle.fill" : (e.iconName ?? "gift.fill"))
                .foregroundStyle(e.kind == .earn ? DColor.Semantic.success : DColor.Brand.primary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(e.title).font(DType.body).foregroundStyle(DColor.Text.primary).lineLimit(2)
                HStack(spacing: DSpacing.xs) {
                    Text(e.date.formatted(date: .abbreviated, time: .omitted))
                        .font(DType.caption).foregroundStyle(DColor.Text.secondary)
                    if e.isBonus { badge("Bonus", color: DColor.Brand.primary) }
                    if let s = e.status {
                        badge(s == .pending ? "pending" : "fulfilled",
                              color: s == .pending ? .orange : DColor.Semantic.success)
                    }
                }
            }
            Spacer()
            Text(e.signedPoints >= 0 ? "+\(e.signedPoints) pts" : "−\(abs(e.signedPoints)) pts")
                .font(DType.body.weight(.semibold))
                .foregroundStyle(e.signedPoints >= 0 ? DColor.Semantic.success : DColor.Semantic.error)
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
    }

    // MARK: - Month grouping

    private func groupedByMonth(_ entries: [WalletBreakdownEntry]) -> [(key: String, entries: [WalletBreakdownEntry])] {
        let dict = Dictionary(grouping: entries, by: { $0.monthKey })
        return dict.keys.sorted(by: >).map { (key: $0, entries: dict[$0] ?? []) }
    }

    private func monthLabel(_ monthKey: String) -> String {
        let parts = monthKey.split(separator: "-")
        guard parts.count == 2, let y = Int(parts[0]), let m = Int(parts[1]) else { return monthKey }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        var comps = DateComponents(); comps.year = y; comps.month = m
        guard let date = cal.date(from: comps) else { return monthKey }
        let fmt = DateFormatter()
        fmt.timeZone = TimeZone(identifier: "UTC")
        fmt.dateFormat = "LLLL yyyy"
        return fmt.string(from: date)
    }
}
