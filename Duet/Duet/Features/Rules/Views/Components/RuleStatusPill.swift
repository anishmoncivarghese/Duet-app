import SwiftUI

struct RuleStatusPill: View {
    let state: RuleVersionState

    var body: some View {
        Text(label)
            .font(.caption.weight(.medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(background, in: Capsule())
    }

    private var label: String {
        switch state {
        case .active: "Active"
        case .superseded: "Superseded"
        }
    }

    private var foreground: Color {
        switch state {
        case .active: .green
        case .superseded: .secondary
        }
    }

    private var background: Color {
        switch state {
        case .active: Color.green.opacity(0.15)
        case .superseded: Color.secondary.opacity(0.1)
        }
    }
}

#Preview {
    VStack {
        ForEach(RuleVersionState.allCases, id: \.self) { state in
            RuleStatusPill(state: state)
        }
    }
    .padding()
}
