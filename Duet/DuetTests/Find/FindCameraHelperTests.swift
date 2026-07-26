import CoreLocation
import MapKit
import Testing
@testable import Duet

struct FindCameraHelperTests {

    @Test func partnerOnlyGivesCloseUpCenteredOnPartner() {
        let partner = CLLocationCoordinate2D(latitude: 10, longitude: 76)
        let region = FindCameraHelper.region(partner: partner, me: nil)
        #expect(region.center.latitude == 10)
        #expect(region.center.longitude == 76)
        #expect(region.span.latitudeDelta == 0.01)
        #expect(region.span.longitudeDelta == 0.01)
    }

    @Test func bothCoordinatesFitInsideTheRegionWithPadding() {
        let partner = CLLocationCoordinate2D(latitude: 10.00, longitude: 76.00)
        let me = CLLocationCoordinate2D(latitude: 10.10, longitude: 76.20)
        let region = FindCameraHelper.region(partner: partner, me: me)
        #expect(abs(region.center.latitude - 10.05) < 0.0001)   // midpoint
        #expect(abs(region.center.longitude - 76.10) < 0.0001)
        // Padded span keeps both pins inside the frame, not on the exact edge.
        #expect(region.span.latitudeDelta / 2 > abs(partner.latitude - region.center.latitude))
        #expect(region.span.longitudeDelta / 2 > abs(partner.longitude - region.center.longitude))
        #expect(region.span.latitudeDelta / 2 > abs(me.latitude - region.center.latitude))
        #expect(region.span.longitudeDelta / 2 > abs(me.longitude - region.center.longitude))
    }

    @Test func veryClosePartnersDoNotOverZoom() {
        let partner = CLLocationCoordinate2D(latitude: 10.0000, longitude: 76.0000)
        let me = CLLocationCoordinate2D(latitude: 10.0001, longitude: 76.0001)
        let region = FindCameraHelper.region(partner: partner, me: me)
        #expect(region.span.latitudeDelta >= 0.01)
        #expect(region.span.longitudeDelta >= 0.01)
    }
}
