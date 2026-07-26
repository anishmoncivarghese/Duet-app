import Foundation
import Testing
@testable import Duet

/// Source-scanning guard for Issue 5: fails if a NEW custom CloudKit record type is written
/// somewhere in `Features/` but never added to `CloudKitSchemaManifest`. This is exactly the
/// failure mode that broke calendar sync — `DuetCalendarEvent` shipped in code without being
/// deployed to the Production CloudKit schema (issues.md 2026-07-08).
///
/// Design: rather than referencing each gateway's `static let recordType` (which would require
/// editing every gateway file just to make the constant visible to the test target), this scans
/// the actual Swift source under `Duet/Duet/Features` for record-type string literals and
/// compares the set found against the manifest. Zero edits to gateway files.
struct CloudKitSchemaGuardTests {
    /// Types that are intentionally NOT in `CloudKitSchemaManifest.customRecordTypes`.
    /// Documented per Task 2's audit:
    /// - `CD_CalendarEvent`: legacy CD_* mirror type. `LiveCalendarGateway` only READS this
    ///   (via `legacyRecordType`) to detect/hide ghost rows from the old gateway; it never
    ///   writes a NEW record of this type, so it needs no manifest/schema entry.
    /// - `CD_ExpenseCategory`: appears only in `CalendarExpenseSchemaInit` (dev-only schema
    ///   bootstrap, `#if DEBUG`), never written by any live gateway at runtime.
    private static let allowlist: Set<String> = [
        "CD_CalendarEvent",
        "CD_ExpenseCategory",
    ]

    /// Recursively scans `Duet/Duet/Features` for custom CloudKit record-type string literals.
    /// Returns the set of matches (filtered to those that look like custom record types, i.e.
    /// starting with "CD_" or "Duet") to avoid picking up unrelated string literals.
    private static func scanRecordTypesInFeatures() throws -> Set<String> {
        let thisFile = URL(fileURLWithPath: #filePath)
        // .../Duet/DuetTests/CloudKitSchemaGuardTests.swift
        //   -> .../Duet/DuetTests
        //   -> .../Duet                (outer repo-clone dir containing the Xcode project)
        //   -> .../Duet/Duet/Features  (app sources)
        let duetTestsDir = thisFile.deletingLastPathComponent()
        let outerDuetDir = duetTestsDir.deletingLastPathComponent()
        let featuresDir = outerDuetDir
            .appendingPathComponent("Duet")
            .appendingPathComponent("Features")

        #expect(
            FileManager.default.fileExists(atPath: featuresDir.path),
            "Computed Features dir does not exist: \(featuresDir.path)"
        )

        let recordTypePattern = try NSRegularExpression(pattern: #"recordType:\s*"([^"]+)""#)
        let typeConstantPattern = try NSRegularExpression(
            pattern: #"(?:let|var)\s+\w*[Tt]ype\w*\s*=\s*"([^"]+)""#
        )

        var found = Set<String>()

        guard let enumerator = FileManager.default.enumerator(
            at: featuresDir,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return found
        }

        for case let fileURL as URL in enumerator where fileURL.pathExtension == "swift" {
            guard let contents = try? String(contentsOf: fileURL, encoding: .utf8) else { continue }
            let nsRange = NSRange(contents.startIndex..<contents.endIndex, in: contents)

            for pattern in [recordTypePattern, typeConstantPattern] {
                pattern.enumerateMatches(in: contents, range: nsRange) { match, _, _ in
                    guard let match, match.numberOfRanges > 1,
                          let range = Range(match.range(at: 1), in: contents) else { return }
                    let candidate = String(contents[range])
                    if candidate.hasPrefix("CD_") || candidate.hasPrefix("Duet") {
                        found.insert(candidate)
                    }
                }
            }
        }

        return found
    }

    @Test func scanFindsKnownRecordTypes() throws {
        let found = try Self.scanRecordTypesInFeatures()
        // Guards against a broken scan (e.g. unreadable path) silently passing with an empty set.
        #expect(found.contains("DuetCalendarEvent"), "Scan found nothing — source path unreadable?")
    }

    @Test func everyWrittenRecordTypeIsInManifestOrAllowlisted() throws {
        let found = try Self.scanRecordTypesInFeatures()
        let missing = found.subtracting(CloudKitSchemaManifest.customRecordTypes)
            .subtracting(Self.allowlist)
        let message: Comment = """
            Record type(s) written in code but missing from CloudKitSchemaManifest: \(missing). \
            Add them to the manifest AND deploy to Production (see docs/release-checklist.md).
            """
        #expect(missing.isEmpty, message)
    }
}
