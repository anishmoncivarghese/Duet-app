// Duet/Duet/Duet/Features/Health/Views/StepPermissionView.swift
import SwiftUI
import UIKit

struct StepPermissionView: View {
    enum Mode { case denied, unavailable }
    let mode: Mode

    var body: some View {
        VStack(spacing: DSpacing.l) {
            Spacer()
            Image(systemName: "figure.walk.circle")
                .font(.system(size: 56))
                .foregroundStyle(DColor.Text.secondary)
            Text(title)
                .font(DType.headline)
                .foregroundStyle(DColor.Text.primary)
            Text(message)
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.secondary)
                .multilineTextAlignment(.center)
            if mode == .denied {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            Spacer()
        }
        .padding(DSpacing.xl)
        .background(DColor.Surface.base)
    }

    private var title: String {
        mode == .unavailable ? "Unavailable on this device" : "Health access needed"
    }
    private var message: String {
        switch mode {
        case .unavailable:
            return "This device doesn't provide step data. The step counter needs an iPhone with Health."
        case .denied:
            return "MyDuet needs permission to read your step count. Enable Health access in Settings to track your goal and earn points."
        }
    }
}
