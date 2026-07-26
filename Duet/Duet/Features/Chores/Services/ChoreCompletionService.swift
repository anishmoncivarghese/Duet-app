// Duet/Duet/Features/Chores/Services/ChoreCompletionService.swift
import Foundation
import SwiftData
import UIKit

@MainActor
final class ChoreCompletionService {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func markComplete(
        _ instance: ChoreInstance,
        iAmPartnerA: Bool,
        proofPhoto: UIImage? = nil
    ) throws {
        guard instance.completedAt == nil else { return }

        // Double-complete guard (offline conflict: second phone completing same task)
        let instanceId = instance.id
        let existing = try context.fetch(FetchDescriptor<PointsLedgerEntry>(
            predicate: #Predicate { $0.choreInstanceId == instanceId }
        ))
        guard existing.isEmpty else { return }

        instance.completedAt = Date()
        instance.completedByPartnerA = iAmPartnerA

        let isBonus = iAmPartnerA != instance.assignedToPartnerA
        let base = instance.difficulty.points
        instance.pointsAwarded = isBonus ? Int((Double(base) * 1.5).rounded()) : base

        if let photo = proofPhoto {
            instance.proofPhotoData = compressed(photo)
        }

        let entry = PointsLedgerEntry()
        entry.earnedByPartnerA = iAmPartnerA
        entry.points = instance.pointsAwarded
        entry.choreTitle = instance.choreTitle
        entry.choreInstanceId = instance.id
        entry.isBonus = isBonus
        entry.monthKey = PointsLedgerEntry.currentMonthKey()
        context.insert(entry)

        // Notify partner of completion via CloudKit-synced NudgeEvent (spec step 7)
        let nudge = NudgeEvent()
        nudge.consumed = false
        nudge.choreInstanceId = instance.id
        nudge.choreTitle = instance.choreTitle
        nudge.sentByPartnerA = iAmPartnerA
        nudge.isCompletion = true
        context.insert(nudge)

        try context.save()
    }

    private func compressed(_ photo: UIImage) -> Data {
        let scaled = photo.scaledToMaxDimension(1024)
        // Binary search JPEG quality from 0.8 down until data.count ≤ 500_000
        var lo: Double = 0.0
        var hi: Double = 0.8
        var result = scaled.jpegData(compressionQuality: hi) ?? Data()
        guard result.count > 500_000 else { return result }
        for _ in 0..<8 {  // 8 iterations gives quality precision of 0.8/2^8 ≈ 0.003
            let mid = (lo + hi) / 2
            let candidate = scaled.jpegData(compressionQuality: mid) ?? Data()
            if candidate.count <= 500_000 {
                lo = mid
                result = candidate
            } else {
                hi = mid
            }
        }
        return result
    }
}

private extension UIImage {
    func scaledToMaxDimension(_ maxDim: CGFloat) -> UIImage {
        let s = size
        guard s.width > maxDim || s.height > maxDim else { return self }
        let ratio = min(maxDim / s.width, maxDim / s.height)
        let newSize = CGSize(width: s.width * ratio, height: s.height * ratio)
        return UIGraphicsImageRenderer(size: newSize).image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
