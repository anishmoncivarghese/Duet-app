import SwiftUI
import UIKit

struct ICloudGateView: View {
    let readiness: ICloudReadiness
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: DSpacing.l) {
            Spacer()
            Image("LogoMark").resizable().scaledToFit().frame(width: 72, height: 72)
            Image(systemName: icon)
                .font(.system(size: 56))
                .foregroundStyle(DColor.Brand.primary.opacity(0.6))
            Text(title)
                .font(DType.title2)
                .foregroundStyle(DColor.Text.primary)
                .multilineTextAlignment(.center)
            Text(bodyText)
                .font(DType.body)
                .foregroundStyle(DColor.Text.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, DSpacing.xl)
            Spacer()
            PrimaryButton(title: cta, action: ctaAction)
                .padding(.horizontal, DSpacing.xl)
                .padding(.bottom, DSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
    }

    private var icon: String {
        switch readiness {
        case .notSignedIn:   "icloud.slash"
        case .driveDisabled: "externaldrive.badge.icloud"
        case .restricted:    "lock.icloud"
        case .unknown:       "icloud"
        case .ready:         "checkmark.icloud"
        }
    }

    private var title: String {
        switch readiness {
        case .notSignedIn:   "Sign in to iCloud"
        case .driveDisabled: "Turn on iCloud Drive"
        case .restricted:    "iCloud is restricted"
        case .unknown:       "Checking iCloud…"
        case .ready:         ""
        }
    }

    private var bodyText: String {
        switch readiness {
        case .notSignedIn:   "MyDuet keeps your data in sync between you and your partner through iCloud."
        case .driveDisabled: "MyDuet needs iCloud Drive to keep your partnership in sync."
        case .restricted:    "Your iCloud account has restrictions that prevent MyDuet from running."
        case .unknown:       "We're having trouble reaching iCloud. We'll try again in a moment."
        case .ready:         ""
        }
    }

    private var cta: String {
        switch readiness {
        case .notSignedIn, .driveDisabled: "Open Settings"
        case .restricted:                  "Learn more"
        case .unknown:                     "Retry now"
        case .ready:                       ""
        }
    }

    private func ctaAction() {
        switch readiness {
        case .notSignedIn, .driveDisabled:
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        case .restricted:
            break
        case .unknown:
            onRetry()
        case .ready:
            break
        }
    }
}

#Preview("notSignedIn") {
    ICloudGateView(readiness: .notSignedIn, onRetry: { })
}

#Preview("driveDisabled") {
    ICloudGateView(readiness: .driveDisabled, onRetry: { })
}

#Preview("unknown") {
    ICloudGateView(readiness: .unknown, onRetry: { })
}
