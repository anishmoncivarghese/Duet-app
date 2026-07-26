// Duet/Duet/Duet/Features/Rewards/RewardsView.swift
import SwiftData
import SwiftUI

struct RewardsView: View {
    @Environment(RewardsCoordinator.self) private var coordinator: RewardsCoordinator?
    @Environment(AppState.self) private var appState
    @Query private var items: [RewardItem]
    @Query private var redemptions: [RewardRedemption]

    @State private var showSpecial = false
    @State private var showEditMenu = false
    @State private var redeemError = false
    @State private var breakdownTarget: BreakdownTarget?

    /// Identifies which partner's points breakdown to present. `id` is the role
    /// so re-tapping the same side doesn't thrash the sheet.
    private struct BreakdownTarget: Identifiable {
        let forPartnerA: Bool
        let title: String
        var id: Bool { forPartnerA }
    }

    var body: some View {
        NavigationStack {
            Group {
                if coordinator == nil && !appState.shouldShowPairedUI {
                    // No coordinator at all (bootstrapping).
                    ContentUnavailableView("Pair to use Rewards", systemImage: "gift")
                } else if let c = coordinator {
                    content(c)
                } else {
                    // Paired, but the coordinator is still building (CloudKit/keys syncing
                    // right after a cold launch). Show "Syncing…" instead of the false
                    // "Pair to use Rewards" prompt. Matches Rules/Shopping/Health.
                    PairedSyncingView()
                }
            }
            .background(DColor.Surface.base)
            .navigationTitle("Rewards")
        }
        .task {
            await coordinator?.handleIncomingZoneChange()
            try? coordinator?.seedIfNeeded()
            await coordinator?.migrateDefaultCostsIfNeeded()
            coordinator?.logGhostRewardItems()
            coordinator?.logMenuDiagnostics()
        }
    }

    @ViewBuilder private func content(_ c: RewardsCoordinator) -> some View {
        ScrollView {
            VStack(spacing: DSpacing.l) {
                walletCard(c)
                pendingSection(c)
                menuSection(c)
                specialRequestCard(c)
            }
            .padding(.horizontal, DSpacing.l)
            .padding(.vertical, DSpacing.m)
        }
        .sheet(isPresented: $showSpecial) { SpecialRequestComposer(coordinator: c) }
        .sheet(isPresented: $showEditMenu) { EditMenuView(coordinator: c) }
        .sheet(item: $breakdownTarget) { t in
            WalletBreakdownView(coordinator: c, forPartnerA: t.forPartnerA, title: t.title)
        }
        .alert("Not enough points", isPresented: $redeemError) {
            Button("OK", role: .cancel) {}
        } message: { Text("Keep earning points to redeem this.") }
    }

    private func walletCard(_ c: RewardsCoordinator) -> some View {
        Card {
            VStack(spacing: DSpacing.m) {
                HStack(alignment: .top, spacing: DSpacing.s) {
                    InitialsAvatarView(name: "You", size: 40, tint: Color(red: 0.91, green: 0.27, blue: 0.43))
                    VStack(alignment: .leading, spacing: DSpacing.xxs) {
                        walletStat("Your wallet", c.myWallet(), align: .leading)
                        breakdownButton(forPartnerA: c.iAmPartnerA, title: "Your points")
                    }
                    Spacer(minLength: DSpacing.s)
                    VStack(alignment: .trailing, spacing: DSpacing.xxs) {
                        walletStat(c.partnerDisplayName, c.partnerWallet(), align: .trailing)
                        breakdownButton(forPartnerA: !c.iAmPartnerA, title: "\(c.partnerDisplayName)'s points")
                    }
                    InitialsAvatarView(name: c.partnerDisplayName, size: 40,
                                       tint: Color(red: 0.66, green: 0.33, blue: 0.97))
                }
                PointsBalanceBar(myPoints: c.earnedThisMonth(forPartnerA: c.iAmPartnerA),
                                 partnerPoints: c.earnedThisMonth(forPartnerA: !c.iAmPartnerA),
                                 myName: "You", partnerName: c.partnerDisplayName)
                    .padding(.horizontal, -DSpacing.m)
                Text("Earned this month").font(DType.caption).foregroundStyle(DColor.Text.secondary)
            }
        }
    }

    private func walletStat(_ label: String, _ pts: Int, align: HorizontalAlignment) -> some View {
        VStack(alignment: align, spacing: 2) {
            Text(label).font(DType.caption).foregroundStyle(DColor.Text.secondary).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(pts)").font(DType.title2.weight(.bold)).foregroundStyle(DColor.Text.primary)
                Text("pts").font(DType.caption).foregroundStyle(DColor.Text.secondary)
            }
        }
    }

    private func breakdownButton(forPartnerA: Bool, title: String) -> some View {
        Button {
            breakdownTarget = BreakdownTarget(forPartnerA: forPartnerA, title: title)
        } label: {
            HStack(spacing: 2) {
                Text("View breakdown").font(DType.caption)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(DColor.Brand.primary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func pendingSection(_ c: RewardsCoordinator) -> some View {
        let toFulfill = (try? c.requestsToFulfill()) ?? []
        let waiting = (try? c.requestsWaitingOnPartner()) ?? []
        if !toFulfill.isEmpty || !waiting.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: DSpacing.s) {
                    Text("Pending").font(DType.headline).foregroundStyle(DColor.Text.primary)
                    ForEach(toFulfill) { r in
                        VStack(alignment: .leading, spacing: DSpacing.s) {
                            reqLabel(r, prefix: "\(c.partnerDisplayName) wants")
                            HStack(spacing: DSpacing.s) {
                                Button("Approve") { Task { try? await c.fulfill(r) } }
                                    .font(DType.caption).fontWeight(.semibold)
                                    .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 6)
                                    .background(DColor.Brand.primary, in: Capsule())
                                Button("Decline") { Task { try? await c.decline(r) } }
                                    .font(DType.caption).fontWeight(.semibold)
                                    .foregroundStyle(DColor.Text.secondary).padding(.horizontal, 16).padding(.vertical, 6)
                                    .background(DColor.Surface.elevated, in: Capsule())
                                Spacer()
                            }
                        }
                    }
                    ForEach(waiting) { r in
                        HStack {
                            reqLabel(r, prefix: "You asked")
                            Spacer()
                            Text("waiting").font(DType.caption).foregroundStyle(.orange)
                        }
                    }
                }
            }
        }
    }

    private func reqLabel(_ r: RewardRedemption, prefix: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(r.isSpecialRequest ? (r.customText ?? "Special Request") : r.itemTitle)
                .font(DType.body).foregroundStyle(DColor.Text.primary)
            Text("\(prefix) · \(r.cost) pts").font(DType.caption).foregroundStyle(DColor.Text.secondary)
        }
    }

    private func menuSection(_ c: RewardsCoordinator) -> some View {
        Card {
            VStack(alignment: .leading, spacing: DSpacing.s) {
                HStack {
                    Text("Reward menu").font(DType.headline).foregroundStyle(DColor.Text.primary)
                    Spacer()
                    Button("Edit") { showEditMenu = true }.font(DType.caption)
                }
                let items = (try? c.menu()) ?? []
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    RewardMenuRow(item: item, canAfford: c.myWallet() >= item.cost) {
                        Task {
                            do { try await c.redeem(itemTitle: item.title, iconName: item.iconName, cost: item.cost) }
                            catch { redeemError = true }
                        }
                    }
                    if idx < items.count - 1 {
                        Divider().padding(.leading, 44 + DSpacing.m)
                    }
                }
            }
        }
    }

    private func specialRequestCard(_ c: RewardsCoordinator) -> some View {
        let cost = RewardsSeed.specialRequestCost
        let afford = c.myWallet() >= cost
        let frac = min(Double(c.myWallet()) / Double(cost), 1.0)
        return Card {
            VStack(alignment: .leading, spacing: DSpacing.m) {
                HStack(spacing: DSpacing.s) {
                    RewardIconBadge(iconName: "sparkles", size: 40)
                    Text("Special Request").font(DType.headline).foregroundStyle(DColor.Text.primary)
                    Spacer()
                    Text("\(cost.formatted()) pts")
                        .font(DType.headline.weight(.bold))
                        .foregroundStyle(.orange)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DColor.Border.subtle.opacity(0.5)).frame(height: 8)
                        Capsule()
                            .fill(LinearGradient(colors: [.orange, .yellow], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(8, geo.size.width * frac), height: 8)
                    }
                }
                .frame(height: 8)
                HStack(spacing: 5) {
                    Image(systemName: "lock.fill").font(.system(size: 11))
                    Text(afford ? "Ask your partner for anything — your call."
                                : "Save \((cost - c.myWallet()).formatted()) more points to unlock.")
                }
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.secondary)
                Button {
                    showSpecial = true
                } label: {
                    HStack(spacing: 6) {
                        if !afford { Image(systemName: "lock.fill").font(.system(size: 13, weight: .semibold)) }
                        Text("Send a Special Request")
                    }
                    .font(DType.subheadline.weight(.semibold))
                    .foregroundStyle(afford ? .white : DColor.Text.secondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(afford ? DColor.Brand.primary : DColor.Surface.elevated,
                                in: RoundedRectangle(cornerRadius: DRadius.md))
                }
                .disabled(!afford)
            }
        }
    }
}
