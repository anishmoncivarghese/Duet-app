import SwiftUI

struct ManualCodeEntryView: View {
    @State private var code: String = ""
    let onSubmit: (String) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: DSpacing.l) {
            VStack(spacing: DSpacing.xs) {
                Text("Enter pair code").font(DType.title2).foregroundStyle(DColor.Text.primary)
                Text("Type the 9 characters from your partner's screen.")
                    .font(DType.subheadline).foregroundStyle(DColor.Text.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, DSpacing.xl)
            }
            .padding(.top, DSpacing.xl)

            TextField("A7K 3M2 P9Q", text: Binding(
                get: { format(code) },
                set: { code = String(ManualCode.normalize($0).prefix(PairingConstants.manualCodeLength)) }
            ))
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .font(.system(size: 32, weight: .semibold, design: .monospaced))
            .multilineTextAlignment(.center)
            .padding(DSpacing.l)
            .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.md))

            Spacer()

            PrimaryButton(title: "Submit") { onSubmit(code) }
                .disabled(code.count != PairingConstants.manualCodeLength)
                .padding(.horizontal, DSpacing.xl)

            SecondaryButton(title: "Cancel") { onCancel() }
                .padding(.horizontal, DSpacing.xl)
                .padding(.bottom, DSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
    }

    private func format(_ input: String) -> String {
        let chars = Array(input)
        switch chars.count {
        case 0...3: return String(chars)
        case 4...6: return "\(String(chars[0..<3])) \(String(chars[3..<min(chars.count, 6)]))"
        default: return "\(String(chars[0..<3])) \(String(chars[3..<6])) \(String(chars[6..<min(chars.count, 9)]))"
        }
    }
}
