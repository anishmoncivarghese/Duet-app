import SwiftUI

struct DisplayNameField: View {
    @Binding var text: String
    var placeholder: String = "Your display name"

    var body: some View {
        TextField(placeholder, text: $text)
            .font(DType.body)
            .textInputAutocapitalization(.words)
            .disableAutocorrection(true)
            .padding(.horizontal, DSpacing.m)
            .padding(.vertical, DSpacing.s)
            .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.md))
            .overlay(
                RoundedRectangle(cornerRadius: DRadius.md)
                    .stroke(DColor.Border.subtle, lineWidth: 1)
            )
    }
}
