import CoreLocation
import MapKit

/// Camera-framing math for the Find map. Pure so the framing behavior stays testable
/// (the "open showing both partners" / "fly to partner" feature, 2026-07-03).
enum FindCameraHelper {

    /// Region framing the partner and, when known, me: centered on the midpoint with a
    /// padded span so neither pin sits on the frame's edge. With no own-location fix yet,
    /// falls back to a ~1 km close-up of the partner.
    static func region(partner: CLLocationCoordinate2D, me: CLLocationCoordinate2D?) -> MKCoordinateRegion {
        let minSpan = 0.01   // ~1 km — never zoom in tighter than this
        guard let me else {
            return MKCoordinateRegion(
                center: partner,
                span: MKCoordinateSpan(latitudeDelta: minSpan, longitudeDelta: minSpan)
            )
        }
        let center = CLLocationCoordinate2D(
            latitude: (partner.latitude + me.latitude) / 2,
            longitude: (partner.longitude + me.longitude) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max(abs(partner.latitude - me.latitude) * 1.6, minSpan),
            longitudeDelta: max(abs(partner.longitude - me.longitude) * 1.6, minSpan)
        )
        return MKCoordinateRegion(center: center, span: span)
    }
}
