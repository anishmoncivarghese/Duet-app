import SwiftUI

struct ConflictDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let conflict: Conflict
    let coordinator: FrictionCoordinator
    @State private var showAddSide = false
    @State private var showResolveMood = false
    @State private var isResolving = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSpacing.l) {
                topicPill
                Text(conflict.title)
                    .font(DType.serifTitle)
                    .foregroundStyle(DColor.Text.primary)
                metaLine
                perspectivesRow
                if !conflict.hasPartnerPerspective && !conflict.isResolved {
                    Text("\(coordinator.partnerDisplayName) will be nudged to add how they saw it. You'll both see each other's side once they do.")
                        .font(DType.subheadline)
                        .foregroundStyle(DColor.Text.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DSpacing.xs)
                }
                if !coordinator.iHaveWrittenMySide(conflict) {
                    Button { showAddSide = true } label: {
                        Label("Add your side", systemImage: "square.and.pencil")
                            .font(DType.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, DSpacing.m)
                    }
                    .foregroundStyle(.white)
                    .background(DColor.Brand.primary, in: RoundedRectangle(cornerRadius: DRadius.md))
                }
                if !conflict.isResolved {
                    resolveButton
                } else {
                    resolvedBanner
                }
            }
            .padding(DSpacing.l)
        }
        .background(DColor.Surface.base)
        .overlay {
            if isResolving {
                ProgressView("Resolving…")
                    .padding(24)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAddSide) {
            ConflictEditor(mode: .addSide(conflict), coordinator: coordinator) {}
        }
        .confirmationDialog("How do you feel now?", isPresented: $showResolveMood, titleVisibility: .visible) {
            ForEach(ConflictMood.allCases, id: \.self) { m in
                Button("\(m.emoji) \(m.label)") { resolveAndDismiss(mood: m) }
            }
            Button("Skip") { resolveAndDismiss(mood: nil) }
        }
    }

    private var topicPill: some View {
        HStack(spacing: 6) {
            Image(systemName: conflict.topic.systemImage)
                .font(.system(size: 13, weight: .semibold))
            Text(conflict.topic.label)
                .font(DType.subheadline.weight(.semibold))
        }
        .foregroundStyle(conflict.topic.tint)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(conflict.topic.tint.opacity(0.14), in: Capsule())
    }

    private var metaLine: some View {
        HStack(spacing: DSpacing.s) {
            SeverityDots(severity: conflict.severity)
            Text(conflict.severity.label)
                .foregroundStyle(DColor.Text.secondary)
            Text("·").foregroundStyle(DColor.Text.secondary)
            Text(conflict.occurredOn.formatted(date: .abbreviated, time: .omitted))
                .foregroundStyle(DColor.Text.secondary)
        }
        .font(DType.subheadline)
    }

    private var resolveButton: some View {
        Button { showResolveMood = true } label: {
            Label("Mark resolved together", systemImage: "heart.fill")
                .font(DType.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, DSpacing.m)
        }
        .foregroundStyle(.green)
        .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: DRadius.md))
        .overlay(RoundedRectangle(cornerRadius: DRadius.md).stroke(Color.green.opacity(0.5), lineWidth: 1))
    }

    /// Resolve, then pop back to the Friction list — with a spinner so it's clear something
    /// is happening (previously it silently stayed on this screen until the user went back).
    private func resolveAndDismiss(mood: ConflictMood?) {
        isResolving = true
        Task {
            try? await coordinator.resolve(conflict, myMood: mood)
            isResolving = false
            dismiss()
        }
    }

    private var perspectivesRow: some View {
        HStack(alignment: .top, spacing: DSpacing.m) {
            perspectiveCard(
                title: "You",
                tint: .blue,
                text: coordinator.myText(in: conflict),
                waiting: false
            )
            perspectiveCard(
                title: coordinator.partnerDisplayName,
                tint: .purple,
                text: coordinator.partnerText(in: conflict),
                waiting: !conflict.hasPartnerPerspective
            )
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func perspectiveCard(title: String, tint: Color, text: String, waiting: Bool) -> some View {
        VStack(alignment: .leading, spacing: DSpacing.s) {
            HStack(spacing: DSpacing.s) {
                InitialsAvatarView(name: title, size: 36, tint: tint)
                Text(title)
                    .font(DType.headline)
                    .foregroundStyle(DColor.Text.primary)
            }
            if waiting {
                Image(systemName: "hourglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.orange)
                Text("Waiting for their side…")
                    .font(DType.callout)
                    .foregroundStyle(DColor.Text.secondary)
            } else {
                Text(text.isEmpty ? "Not written yet" : text)
                    .font(DType.callout)
                    .foregroundStyle(text.isEmpty ? DColor.Text.secondary : DColor.Text.primary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .padding(DSpacing.m)
        .background(waiting ? Color.clear : DColor.Surface.card,
                    in: RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous)
                .strokeBorder(waiting ? AnyShapeStyle(Color.orange.opacity(0.5)) : AnyShapeStyle(DColor.Border.subtle),
                              style: waiting
                              ? StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                              : StrokeStyle(lineWidth: 1))
        )
    }

    private var resolvedBanner: some View {
        Label("Resolved \(conflict.resolvedAt?.formatted(date: .abbreviated, time: .omitted) ?? "")",
              systemImage: "checkmark.seal.fill")
            .font(.subheadline).foregroundStyle(.green)
    }
}
