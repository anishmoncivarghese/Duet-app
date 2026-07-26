import CloudKit
import CoreLocation
import Foundation

// MARK: - Data

struct LocationEnv: Sendable {
    let userRecordName: String
    let latitude: Double
    let longitude: Double
    let accuracy: Double
    let updatedAt: Date
    let batteryLevel: Float?
    let isCharging: Bool?
    /// Whether this device's owner currently has location sharing turned on. Defaults
    /// to true when absent (records written before this field existed) so old records
    /// and existing users see no behavior change.
    let sharingEnabled: Bool

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var isStale: Bool { Date().timeIntervalSince(updatedAt) > 3600 }
}

/// An on-demand "please upload a fresh fix" signal written by the requester to the
/// target's request slot. The target's device is woken by a CloudKit subscription.
struct LocationRequestEnv: Sendable, Equatable {
    let requesterUserRecordName: String
    let requestedAt: Date
    let requestID: String
}

// MARK: - Protocol

protocol LocationGateway: Sendable {
    func saveMyLocation(_ env: LocationEnv, slotKey: String) async throws
    func fetchPartnerLocation(slotKey: String) async throws -> LocationEnv?
    // On-demand "Request location" round-trip.
    func writeLocationRequest(_ env: LocationRequestEnv, requestKey: String) async throws
    func deleteLocationRequest(requestKey: String) async throws
    func fetchLocationRequest(requestKey: String) async throws -> LocationRequestEnv?
    /// Subscribe THIS device to its own request slot so the partner's request wakes it.
    func ensureLocationRequestSubscription(requestKey: String) async throws
}

// MARK: - Live

final class LiveLocationGateway: LocationGateway {
    private let db: CKDatabase

    init(container: CKContainer) {
        // Public database: any authenticated iCloud user can read/write without
        // sharing ceremony. Slot keys are namespaced by the zone owner's record
        // name so they're unguessable by outsiders but derivable by both partners.
        self.db = container.publicCloudDatabase
    }

    func saveMyLocation(_ env: LocationEnv, slotKey: String) async throws {
        let recordID = CKRecord.ID(recordName: slotKey)
        let record: CKRecord
        do {
            record = try await db.record(for: recordID)
        } catch let ckErr as CKError where ckErr.code == .unknownItem {
            record = CKRecord(recordType: "CD_PartnerLocation", recordID: recordID)
        } catch {
            throw error
        }
        record["userRecordName"] = env.userRecordName as CKRecordValue
        record["latitude"] = env.latitude as CKRecordValue
        record["longitude"] = env.longitude as CKRecordValue
        record["accuracy"] = env.accuracy as CKRecordValue
        record["updatedAt"] = env.updatedAt as CKRecordValue
        if let bat = env.batteryLevel { record["batteryLevel"] = bat as CKRecordValue }
        if let chg = env.isCharging { record["isCharging"] = (chg ? 1 : 0) as CKRecordValue }
        record["sharingEnabled"] = (env.sharingEnabled ? 1 : 0) as CKRecordValue
        _ = try await db.save(record)
    }

    func fetchPartnerLocation(slotKey: String) async throws -> LocationEnv? {
        let recordID = CKRecord.ID(recordName: slotKey)
        guard let record = try? await db.record(for: recordID) else { return nil }
        return Self.env(from: record)
    }

    // MARK: - Location request (on-demand refresh)

    func writeLocationRequest(_ env: LocationRequestEnv, requestKey: String) async throws {
        let recordID = CKRecord.ID(recordName: requestKey)
        let record: CKRecord
        do {
            record = try await db.record(for: recordID)
        } catch let ckErr as CKError where ckErr.code == .unknownItem {
            record = CKRecord(recordType: "CD_LocationRequest", recordID: recordID)
        }
        record["requesterUserRecordName"] = env.requesterUserRecordName as CKRecordValue
        record["requestedAt"] = env.requestedAt as CKRecordValue
        record["requestID"] = env.requestID as CKRecordValue
        _ = try await db.save(record)
    }

    func deleteLocationRequest(requestKey: String) async throws {
        _ = try? await db.deleteRecord(withID: CKRecord.ID(recordName: requestKey))
    }

    func fetchLocationRequest(requestKey: String) async throws -> LocationRequestEnv? {
        guard let record = try? await db.record(for: CKRecord.ID(recordName: requestKey)),
              let requester = record["requesterUserRecordName"] as? String, !requester.isEmpty,
              let requestedAt = record["requestedAt"] as? Date,
              let requestID = record["requestID"] as? String
        else { return nil }
        return LocationRequestEnv(requesterUserRecordName: requester, requestedAt: requestedAt, requestID: requestID)
    }

    func ensureLocationRequestSubscription(requestKey: String) async throws {
        let subID = CKSubscription.ID("locreq.\(requestKey)")
        let predicate = NSPredicate(format: "recordID == %@", CKRecord.ID(recordName: requestKey))
        let sub = CKQuerySubscription(
            recordType: "CD_LocationRequest",
            predicate: predicate,
            subscriptionID: subID,
            options: [.firesOnRecordCreation, .firesOnRecordUpdate]
        )
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true   // silent push → background wake
        sub.notificationInfo = info
        do {
            _ = try await db.save(sub)
        } catch let ckErr as CKError where ckErr.code == .serverRejectedRequest {
            // Already exists — idempotent, like the other ensure*Subscription paths.
        }
    }

    static func env(from record: CKRecord) -> LocationEnv? {
        guard
            let userRecordName = record["userRecordName"] as? String,
            !userRecordName.isEmpty,
            let lat = record["latitude"] as? Double,
            let lng = record["longitude"] as? Double,
            let accuracy = record["accuracy"] as? Double,
            let updatedAt = record["updatedAt"] as? Date
        else { return nil }
        let batteryLevel = record["batteryLevel"] as? Float
        let isChargingInt = record["isCharging"] as? Int
        let isCharging: Bool? = isChargingInt.map { $0 != 0 }
        let sharingEnabled = (record["sharingEnabled"] as? Int).map { $0 != 0 } ?? true
        return LocationEnv(
            userRecordName: userRecordName,
            latitude: lat,
            longitude: lng,
            accuracy: accuracy,
            updatedAt: updatedAt,
            batteryLevel: batteryLevel,
            isCharging: isCharging,
            sharingEnabled: sharingEnabled
        )
    }
}
