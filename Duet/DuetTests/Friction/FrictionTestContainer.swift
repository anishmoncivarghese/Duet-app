// Duet/Duet/DuetTests/Friction/FrictionTestContainer.swift
@testable import Duet
import Foundation
import SwiftData

let sharedFrictionTestContainer: ModelContainer = {
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    do {
        return try ModelContainer(for: Conflict.self, configurations: config)
    } catch {
        fatalError("Friction test ModelContainer failed: \(error)")
    }
}()
