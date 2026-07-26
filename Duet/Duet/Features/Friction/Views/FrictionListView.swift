import SwiftData
import SwiftUI

struct FrictionListView: View {
    let coordinator: FrictionCoordinator
    @Query(sort: \Conflict.occurredOn, order: .reverse) private var conflicts: [Conflict]
    @State private var showResolved = false
    @State private var showCreate = false

    private var filtered: [Conflict] {
        // Ghost rows (blank title) stay in the store but never render (spec Fix B).
        conflicts.filter {
            $0.isResolved == showResolved &&
            !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Filter", selection: $showResolved) {
                Text("Open").tag(false)
                Text("Resolved").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            if filtered.isEmpty {
                emptyState
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { index, c in
                            NavigationLink {
                                ConflictDetailView(conflict: c, coordinator: coordinator)
                            } label: {
                                row(c)
                                    .padding(.horizontal, DSpacing.l)
                            }
                            .buttonStyle(.plain)

                            if index < filtered.count - 1 {
                                Divider().padding(.leading, DSpacing.l + 44 + DSpacing.m)
                            }
                        }
                    }
                    .background(DColor.Surface.card)
                    .clipShape(RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous)
                        .stroke(DColor.Border.subtle, lineWidth: 1))
                    .dShadow(DShadow.low)
                    .padding(.horizontal, DSpacing.l)
                    .padding(.top, DSpacing.l)

                    if showResolved {
                        Text("Resolved together. Nice work. 🤎")
                            .font(DType.subheadline)
                            .foregroundStyle(DColor.Text.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, DSpacing.xl)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
        .navigationTitle("Friction")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    FrictionInsightsView(coordinator: coordinator)
                } label: {
                    Image(systemName: "chart.bar.fill")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showCreate = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showCreate) {
            ConflictEditor(mode: .create, coordinator: coordinator) {}
        }
        .task {
            await coordinator.handleIncomingZoneChange()
            coordinator.logGhostConflicts()
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "bolt.heart")
                .font(.system(size: 48))
                .foregroundStyle(DColor.Text.secondary)
            Text(showResolved ? "Nothing resolved yet" : "No open conflicts")
                .font(DType.headline)
                .foregroundStyle(DColor.Text.primary)
            Text(showResolved
                 ? "Resolved conflicts will show up here."
                 : "Log it when something comes up — you'll each add your side.")
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.secondary)
                .multilineTextAlignment(.center)
            if !showResolved {
                Button("Log a conflict") { showCreate = true }
                    .font(DType.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(DColor.Brand.primary, in: RoundedRectangle(cornerRadius: 12))
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 32)
    }

    private func row(_ c: Conflict) -> some View {
        HStack(alignment: .top, spacing: DSpacing.m) {
            FrictionTopicBadge(topic: c.topic, size: 44)

            VStack(alignment: .leading, spacing: DSpacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: DSpacing.s) {
                    Text(c.title)
                        .font(DType.headline)
                        .foregroundStyle(DColor.Text.primary)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    if c.isResolved {
                        resolvedPill
                    }
                }

                HStack(spacing: 6) {
                    Text(c.topic.label)
                        .foregroundStyle(DColor.Text.secondary)
                    Text("·").foregroundStyle(DColor.Text.secondary)
                    SeverityDots(severity: c.severity)
                    Text(c.severity.label)
                        .foregroundStyle(DColor.Text.secondary)
                }
                .font(DType.subheadline)

                if !c.hasPartnerPerspective && !c.isResolved {
                    AwaitingPartnerPill()
                        .padding(.top, DSpacing.xxs)
                }
            }

            if !c.isResolved {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DColor.Text.secondary)
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, DSpacing.s)
    }

    private var resolvedPill: some View {
        HStack(spacing: 5) {
            Image(systemName: "heart.fill").font(.system(size: 10, weight: .semibold))
            Text("Resolved").font(DType.caption.weight(.semibold))
        }
        .foregroundStyle(.green)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.green.opacity(0.14), in: Capsule())
    }
}
