import CoreLocation
import MapKit
import SwiftData
import SwiftUI

struct FindView: View {
    @Environment(FindCoordinator.self) private var coordinator
    @Query private var partnerships: [Partnership]
    private var partnership: Partnership? {
        partnerships.first(where: { $0.pairingStatus == .active })
    }

    // Access the singleton directly so SwiftUI observation tracks both objects.
    private var uploadService: LocationUploadService { LocationUploadService.shared }

    @State private var cameraPosition: MapCameraPosition = .userLocation(fallback: .automatic)
    /// Frame the two of you exactly once per open — later location refreshes must never
    /// yank the camera while the user is looking around.
    @State private var didFrameBothOnOpen = false

    var body: some View {
        Group {
            if partnership == nil {
                PairingPromptView(
                    icon: "location.fill",
                    iconColor: .blue,
                    title: "Find Your Partner",
                    description: "See where your partner is in real-time. Never wonder if they've left work or are on their way home.",
                    partnerBenefit: "Both partners share live location with each other"
                )
            } else {
                switch uploadService.authStatus {
                case .notDetermined:
                    consentView
                case .denied, .restricted:
                    deniedView
                default:
                    mapView
                }
            }
        }
        .navigationTitle("Find Partner")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let p = partnership {
                coordinator.setupIfNeeded(partnership: p)
            }
        }
        .task(id: uploadService.authStatus) {
            if uploadService.authStatus == .authorizedAlways
                || uploadService.authStatus == .authorizedWhenInUse {
                await coordinator.refreshPartnerLocation()
            }
        }
    }

    // MARK: - Map

    private var partnerDisplayState: FindPartnerDisplayState {
        FindPartnerDisplayHelper.state(for: coordinator.partnerLocation)
    }

    @ViewBuilder
    private var mapView: some View {
        ZStack(alignment: .bottom) {
            Map(position: $cameraPosition) {
                UserAnnotation()
                if case .showingLocation(let loc) = partnerDisplayState {
                    Annotation("Partner", coordinate: loc.coordinate) {
                        partnerPin
                    }
                }
            }
            .mapControls {
                MapUserLocationButton()
                MapCompass()
            }
            .ignoresSafeArea(edges: .top)

            VStack(alignment: .trailing, spacing: DSpacing.s) {
                if case .showingLocation = partnerDisplayState {
                    goToPartnerButton
                }
                partnerInfoPanel
            }
            .padding()
        }
        .task { frameBothOnOpenIfNeeded() }
        .onChange(of: coordinator.partnerLocation != nil) { _, hasPartner in
            if hasPartner { frameBothOnOpenIfNeeded() }
        }
    }

    private var partnerName: String {
        partnership.flatMap { $0.iAmPartnerA ? $0.partnerBDisplayName : $0.partnerADisplayName } ?? "P"
    }

    private var partnerPin: some View {
        InitialsAvatarView(name: partnerName, size: 40)
            .shadow(color: DColor.Brand.primary.opacity(0.4), radius: 8, y: 4)
    }

    /// Flies the camera to the partner's pin — no more hunting for them by panning.
    private var goToPartnerButton: some View {
        Button {
            guard let loc = coordinator.partnerLocation else { return }
            withAnimation {
                cameraPosition = .region(FindCameraHelper.region(partner: loc.coordinate, me: nil))
            }
        } label: {
            InitialsAvatarView(name: partnerName, size: 36)
                .padding(5)
                .background(.ultraThinMaterial, in: Circle())
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
        }
        .accessibilityLabel("Go to \(partnerName)'s location")
    }

    /// On open (once the partner's location is known) frame BOTH pins so the map answers
    /// "where are they relative to me" without any panning. Never re-fires on refreshes.
    private func frameBothOnOpenIfNeeded() {
        guard !didFrameBothOnOpen, case .showingLocation(let loc) = partnerDisplayState else { return }
        didFrameBothOnOpen = true
        withAnimation {
            cameraPosition = .region(FindCameraHelper.region(
                partner: loc.coordinate,
                me: uploadService.lastLocation?.coordinate
            ))
        }
    }

    @ViewBuilder
    private var partnerInfoPanel: some View {
        Card {
            VStack(alignment: .leading, spacing: DSpacing.s) {
                switch partnerDisplayState {
                case .sharingOff:
                    HStack {
                        Image(systemName: "location.slash.fill")
                            .foregroundStyle(DColor.Text.secondary)
                        Text("\(partnerName) has turned off location sharing")
                            .font(DType.subheadline)
                            .foregroundStyle(DColor.Text.secondary)
                    }
                case .showingLocation(let loc):
                    HStack {
                        Image(systemName: "location.fill")
                            .foregroundStyle(DColor.Brand.primary)
                        Text("Partner's location")
                            .font(DType.headline)
                            .foregroundStyle(DColor.Text.primary)
                        Spacer()
                        Text(relativeTime(loc.updatedAt))
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                    }

                    if let myLoc = uploadService.lastLocation {
                        let dist = distanceString(from: myLoc.coordinate, to: loc.coordinate)
                        Text(dist + " away")
                            .font(DType.subheadline)
                            .foregroundStyle(DColor.Text.secondary)
                    }

                    if let bat = loc.batteryLevel {
                        Label("\(Int((bat * 100).rounded()))%\(loc.isCharging == true ? " · charging" : "")",
                              systemImage: loc.isCharging == true ? "battery.100.bolt" : "battery.50")
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                    }

                    if loc.isStale {
                        Text("Location may be outdated")
                            .font(DType.caption)
                            .foregroundStyle(DColor.Semantic.warning)
                    }

                    directionsButton(to: loc.coordinate)
                    requestLocationButton
                case .searching:
                    HStack(spacing: DSpacing.s) {
                        ProgressView()
                        Text("Looking for partner…")
                            .font(DType.subheadline)
                            .foregroundStyle(DColor.Text.secondary)
                    }
                    requestLocationButton
                }

                if !uploadService.isSharingLocation {
                    VStack(alignment: .leading, spacing: DSpacing.xxs) {
                        Text(uploadService.lastLocation != nil ? "Uploading location…" : "Waiting for GPS fix…")
                            .font(DType.caption)
                            .foregroundStyle(DColor.Semantic.warning)
                        if let err = uploadService.uploadError {
                            Text("Error: \(err)")
                                .font(DType.caption)
                                .foregroundStyle(DColor.Semantic.error)
                        }
                    }
                }
            }
        }
    }

    /// "Request location" (on-demand fresh fix) is HIDDEN for v1: it relied on a public-DB
    /// `CKQuerySubscription` to wake the partner, which CloudKit rejects in Production
    /// ("attempting to create a subscription in a production container" — same wall the message
    /// ping hit, see issues.md 2026-06-11 build 223). Basic location sharing (background upload
    /// + pull on view) still works. The request coordinator/gateway code is left dormant so this
    /// can be rebuilt on the shared-zone silent-push mechanism if on-demand requests are wanted.
    @ViewBuilder private var requestLocationButton: some View {
        EmptyView()
    }

    private func directionsButton(to coordinate: CLLocationCoordinate2D) -> some View {
        HStack(spacing: DSpacing.m) {
            Button {
                openInMaps(coordinate: coordinate, useGoogle: false)
            } label: {
                Label("Apple Maps", systemImage: "map.fill")
                    .font(DType.footnote).fontWeight(.medium)
            }
            .buttonStyle(.bordered)
            .tint(DColor.Brand.primary)

            if UIApplication.shared.canOpenURL(URL(string: "comgooglemaps://")!) {
                Button {
                    openInMaps(coordinate: coordinate, useGoogle: true)
                } label: {
                    Label("Google Maps", systemImage: "location.fill")
                        .font(DType.footnote).fontWeight(.medium)
                }
                .buttonStyle(.bordered)
                .tint(DColor.Brand.accent)
            }
        }
    }

    // MARK: - Consent

    private var consentView: some View {
        ScrollView {
            VStack(spacing: DSpacing.xl) {
                Spacer(minLength: DSpacing.xxxl)

                Image(systemName: "location.circle.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(DColor.Brand.primary)

                VStack(spacing: DSpacing.m) {
                    Text("Find Your Partner")
                        .font(DType.title2)
                        .foregroundStyle(DColor.Text.primary)
                        .multilineTextAlignment(.center)

                    Text("See each other's location on a map. Your location is shared only with your partner and never stored on our servers — it goes directly through your iCloud.")
                        .font(DType.body)
                        .foregroundStyle(DColor.Text.secondary)
                        .multilineTextAlignment(.center)
                }

                VStack(alignment: .leading, spacing: DSpacing.m) {
                    featureRow(icon: "location.fill", color: DColor.Brand.primary,
                               title: "Precise location",
                               description: "See exactly where your partner is on the map.")
                    featureRow(icon: "icloud.fill", color: .blue,
                               title: "Private by design",
                               description: "Stored in your shared iCloud, visible only to you two.")
                    featureRow(icon: "battery.100", color: DColor.Semantic.success,
                               title: "Battery-friendly",
                               description: "Works in background using iOS significant-change monitoring.")
                }
                .padding(DSpacing.l)
                .background(DColor.Surface.card)
                .clipShape(RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous))
                .padding(.horizontal, DSpacing.l)

                PrimaryButton(title: "Continue") {
                    uploadService.requestAlwaysAuthorization()
                }
                .padding(.horizontal, DSpacing.l)

                Text("You can turn this off anytime in Settings → Privacy → Location Services → MyDuet.")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, DSpacing.l)

                Spacer(minLength: DSpacing.xl)
            }
            .padding(.vertical, DSpacing.l)
        }
        .background(DColor.Surface.base)
    }

    private func featureRow(icon: String, color: Color, title: String, description: String) -> some View {
        HStack(alignment: .top, spacing: DSpacing.m) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(color)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: DSpacing.xxs) {
                Text(title).font(DType.subheadline).fontWeight(.medium)
                    .foregroundStyle(DColor.Text.primary)
                Text(description).font(DType.footnote)
                    .foregroundStyle(DColor.Text.secondary)
            }
        }
    }

    // MARK: - Denied

    private var deniedView: some View {
        VStack(spacing: DSpacing.xl) {
            Spacer()
            Image(systemName: "location.slash.fill")
                .font(.system(size: 60))
                .foregroundStyle(DColor.Semantic.error)
            VStack(spacing: DSpacing.m) {
                Text("Location Access Required")
                    .font(DType.title3).foregroundStyle(DColor.Text.primary)
                Text("Enable location access for MyDuet in Settings to use Find.")
                    .font(DType.body).foregroundStyle(DColor.Text.secondary)
                    .multilineTextAlignment(.center)
            }
            PrimaryButton(title: "Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .padding(.horizontal, DSpacing.l)
            Spacer()
        }
        .padding(DSpacing.l)
        .background(DColor.Surface.base)
    }

    // MARK: - Helpers

    private func relativeTime(_ date: Date) -> String {
        let interval = Date().timeIntervalSince(date)
        switch interval {
        case ..<60: return "Just now"
        case ..<3600: return "\(Int(interval / 60))m ago"
        default: return "\(Int(interval / 3600))h ago"
        }
    }

    private func distanceString(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> String {
        let meters = CLLocation(latitude: from.latitude, longitude: from.longitude)
            .distance(from: CLLocation(latitude: to.latitude, longitude: to.longitude))
        return meters < 1000 ? "\(Int(meters))m" : String(format: "%.1f km", meters / 1000)
    }

    private func openInMaps(coordinate: CLLocationCoordinate2D, useGoogle: Bool) {
        let lat = coordinate.latitude, lng = coordinate.longitude
        if useGoogle,
           let url = URL(string: "comgooglemaps://?daddr=\(lat),\(lng)&directionsmode=driving"),
           UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
            item.name = "Partner"
            item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
        }
    }
}
