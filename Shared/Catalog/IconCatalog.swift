//
//  IconCatalog.swift
//  LifeBar — Shared
//
//  Maps semantic icon keys (from presets and the AI backend, e.g. "vegetable")
//  to SF Symbols. Each key has an ordered list of candidates; the first symbol
//  that exists on the running OS wins, so newer symbols degrade gracefully.
//  Custom asset-catalog icons can be added later by checking UIImage(named:)
//  first.
//

import Foundation
#if canImport(UIKit)
import UIKit
#endif

enum IconCatalog {

    private static let candidates: [String: [String]] = [
        // Food
        "vegetable":   ["carrot.fill", "leaf.fill"],
        "leafy":       ["leaf.fill"],
        "herb":        ["leaf.fill"],
        "fruit":       ["basket.fill", "leaf.circle.fill"],
        "berries":     ["circle.grid.2x2.fill", "basket.fill"],
        "avocado":     ["oval.portrait.fill", "leaf.fill"],
        "mushroom":    ["umbrella.fill", "leaf.fill"],
        "milk":        ["waterbottle.fill", "drop.fill"],
        "dairy":       ["waterbottle.fill", "drop.fill"],
        "yogurt":      ["cup.and.saucer.fill"],
        "cheese":      ["triangle.fill"],
        "egg":         ["oval.portrait.fill", "circle.fill"],
        "meat":        ["fork.knife"],
        "poultry":     ["fork.knife"],
        "deli":        ["fork.knife"],
        "fish":        ["fish.fill"],
        "bread":       ["birthday.cake.fill", "takeoutbag.and.cup.and.straw.fill"],
        "sauce":       ["cylinder.fill", "takeoutbag.and.cup.and.straw.fill"],
        "dip":         ["cylinder.fill"],
        "tofu":        ["square.fill"],
        "juice":       ["cup.and.saucer.fill", "mug.fill"],
        "drink":       ["cup.and.saucer.fill", "mug.fill"],
        "leftover":    ["takeoutbag.and.cup.and.straw.fill", "fork.knife"],
        "frozen":      ["snowflake"],
        "food":        ["fork.knife"],

        // Gear
        "air_filter":    ["air.purifier.fill", "wind"],
        "water_filter":  ["drop.triangle.fill", "drop.fill"],
        "toothbrush":    ["mouth.fill"],
        "contacts":      ["eye.fill"],
        "skincare":      ["sparkles"],
        "makeup":        ["paintbrush.pointed.fill", "paintbrush.fill"],
        "sunscreen":     ["sun.max.fill"],
        "bedding":       ["bed.double.fill"],
        "cleaning":      ["bubbles.and.sparkles.fill", "sparkles"],
        "razor":         ["scissors"],
        "battery":       ["battery.100", "bolt.fill"],
        "shower":        ["shower.fill", "drop.fill"],
        "shoes":         ["shoeprints.fill", "figure.run"],
        "humidifier":    ["humidifier.and.droplets.fill", "humidity.fill"],
        "dishwasher":    ["dishwasher.fill", "sink.fill"],
        "medicine":      ["pills.fill"],
        "pet":           ["pawprint.fill"],
        "gear":          ["wrench.and.screwdriver.fill"],
    ]

    /// Loose synonyms the AI might return.
    private static let aliases: [String: String] = [
        "produce": "vegetable", "veggie": "vegetable", "greens": "leafy", "salad": "leafy",
        "chicken": "poultry", "beef": "meat", "pork": "meat", "seafood": "fish",
        "bakery": "bread", "beverage": "drink", "coffee": "drink",
        "condiment": "sauce", "jar": "sauce", "filter": "air_filter",
        "personal_care": "skincare", "beauty": "skincare", "household": "cleaning",
    ]

    private static let fallback: [ItemCategory: String] = [
        .food: "fork.knife",
        .gear: "wrench.and.screwdriver.fill",
    ]

    /// Resolve an icon key (or raw SF Symbol name) into a renderable SF Symbol.
    static func symbolName(for key: String, category: ItemCategory) -> String {
        let normalized = key.lowercased()
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: " ", with: "_")
        let resolvedKey = aliases[normalized] ?? normalized

        if let list = candidates[resolvedKey], let hit = list.first(where: symbolExists) {
            return hit
        }
        // Allow raw SF Symbol names to pass through.
        if symbolExists(key) { return key }
        return fallback[category] ?? "questionmark.square"
    }

    /// Normalizes an AI-provided key into one we know (stored on the model).
    static func normalizedKey(_ key: String, category: ItemCategory) -> String {
        let normalized = key.lowercased()
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: " ", with: "_")
        let resolved = aliases[normalized] ?? normalized
        if candidates[resolved] != nil { return resolved }
        return category == .food ? "food" : "gear"
    }

    private static func symbolExists(_ name: String) -> Bool {
        #if canImport(UIKit)
        return UIImage(systemName: name) != nil
        #else
        return true
        #endif
    }
}
