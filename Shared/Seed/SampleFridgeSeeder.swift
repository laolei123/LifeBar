//
//  SampleFridgeSeeder.swift
//  LifeBar — Shared
//
//  First-launch "Sample Fridge": 4 items at specific HP levels so the
//  dashboard is never empty. Samples are flagged `isSample = true` so they're
//  excluded from stats and removed by "Clear & Start".
//

import Foundation
import SwiftData
import WidgetKit

@MainActor
enum SampleFridgeSeeder {

    struct Sample {
        let name: String
        let category: ItemCategory
        let icon: String
        let cycleDays: Int
        let targetHP: Double
        let price: Double
    }

    static let samples: [Sample] = [
        Sample(name: "Organic Spinach", category: .food, icon: "leafy",      cycleDays: 5,  targetHP: 0.15, price: 3.99),
        Sample(name: "Oat Milk",        category: .food, icon: "milk",       cycleDays: 10, targetHP: 0.75, price: 4.49),
        Sample(name: "Toothbrush Head", category: .gear, icon: "toothbrush", cycleDays: 90, targetHP: 0.20, price: 8.99),
        Sample(name: "HVAC Air Filter", category: .gear, icon: "air_filter", cycleDays: 90, targetHP: 0.60, price: 24.99),
    ]

    /// Call once from the root view. Idempotent via a shared-defaults flag.
    static func seedIfNeeded(in context: ModelContext, defaults: UserDefaults = .appGroup) throws {
        guard !defaults.bool(forKey: DefaultsKey.didSeedSampleFridge) else { return }

        // Safety: never seed over real data (e.g. flag lost after a restore).
        let existing = try context.fetchCount(FetchDescriptor<TrackedItem>())
        guard existing == 0 else {
            defaults.set(true, forKey: DefaultsKey.didSeedSampleFridge)
            return
        }

        try insertSamples(into: context)
        defaults.set(true, forKey: DefaultsKey.didSeedSampleFridge)
        defaults.set(true, forKey: DefaultsKey.isExploringSampleFridge)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Inserts the samples, back-dating `createdAt` so HP lands on `targetHP`.
    static func insertSamples(into context: ModelContext, now: Date = .now) throws {
        for s in samples {
            let total = Double(s.cycleDays) * TrackedItem.secondsPerDay
            let expiry = now.addingTimeInterval(total * s.targetHP)
            let created = expiry.addingTimeInterval(-total)
            let item = TrackedItem(
                name: s.name,
                category: s.category,
                icon: s.icon,
                lifeBarType: s.category == .gear ? .cycle : .expiry,
                createdAt: created,
                expiryDate: expiry,
                cycleDays: s.cycleDays,
                estimatedPrice: s.price,
                isSample: true
            )
            var record = LifecycleRecord(kind: s.category == .gear ? .cycle : .expiry)
            let evidence = Evidence(source: .user, verification: .estimated, reference: "Demonstration data only")
            if record.kind == .cycle {
                record.recurrence.intervalDays = Sourced(value: s.cycleDays, evidence: evidence)
                record.recurrence.lastCompleted = Sourced(value: created, evidence: evidence)
            } else {
                record.estimatedDateRange = Sourced(value: DateRange(earliest: expiry, latest: expiry.addingDays(2)), evidence: evidence)
            }
            try item.setLifecycleRecord(record)
            context.insert(item)
        }
        do { try context.save() } catch { context.rollback(); throw error }
    }

    /// "Clear & Start": deletes every sample item (active or resolved) and hides the banner.
    static func clearSamples(in context: ModelContext, defaults: UserDefaults = .appGroup) throws {
        do {
            try context.delete(model: TrackedItem.self, where: TrackedItem.samplePredicate)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        defaults.set(false, forKey: DefaultsKey.isExploringSampleFridge)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
