//
//  PresetCatalog.swift
//  LifeBar — Shared
//
//  44 built-in US/EU presets (28 food + 16 gear). The spec's priority items are
//  listed first in each group so they lead the Quick Add grid.
//  Prices are rough US supermarket averages (USD) used only for "$ Saved".
//

import Foundation

enum PresetCatalog {

    // MARK: Food (28)

    static let food: [ItemPreset] = [
        // — Priority —
        f("spinach",        "Spinach",            "leafy",     5,                price: 3.99),
        f("oat_milk",       "Oat Milk",           "milk",      10,               price: 4.49),
        f("eggs",           "Eggs (Dozen)",       "egg",       21,               price: 4.99),
        f("chicken_breast", "Chicken Breast",     "poultry",   3,                price: 9.99),
        f("avocado",        "Avocados",           "avocado",   4,                price: 4.00),
        f("berries",        "Berries",            "berries",   5,                price: 4.99),
        f("pasta_sauce",    "Pasta Sauce",        "sauce",     365, opened: 5,   price: 3.99),
        // — Everyday —
        f("milk",           "Milk",               "milk",      7,                price: 3.79),
        f("greek_yogurt",   "Greek Yogurt",       "yogurt",    14,               price: 5.49),
        f("ground_beef",    "Ground Beef",        "meat",      2,                price: 7.99),
        f("salmon",         "Salmon Fillet",      "fish",      2,                price: 11.99),
        f("bread",          "Bread Loaf",         "bread",     6,                price: 3.99),
        f("salad_mix",      "Bagged Salad Mix",   "leafy",     5,                price: 4.29),
        f("bananas",        "Bananas",            "fruit",     5,                price: 1.49),
        f("bell_peppers",   "Bell Peppers",       "vegetable", 7,                price: 3.99),
        f("mushrooms",      "Mushrooms",          "mushroom",  5,                price: 3.49),
        f("fresh_herbs",    "Fresh Herbs",        "herb",      7,                price: 2.49),
        f("fresh_salsa",    "Fresh Salsa",        "dip",       7,                price: 4.99),
        // — Pantry and freezer —
        f("rice",           "Dry Rice",           "food",      365,              price: 3.99),
        f("coffee",         "Ground Coffee",      "drink",     180,              price: 8.99),
        f("oats",           "Rolled Oats",        "food",      365,              price: 4.49),
        f("frozen_peas",    "Frozen Peas",        "frozen",    90,               price: 2.99),
        // — Sealed → opened countdown —
        f("deli_turkey",    "Deli Turkey",        "deli",      30,  opened: 5,   price: 6.49),
        f("hummus",         "Hummus",             "dip",       45,  opened: 7,   price: 4.49),
        f("shredded_cheese","Shredded Cheese",    "cheese",    60,  opened: 7,   price: 3.99),
        f("tofu",           "Tofu",               "tofu",      60,  opened: 4,   price: 2.99),
        f("heavy_cream",    "Heavy Cream",        "dairy",     30,  opened: 7,   price: 4.29),
        f("orange_juice",   "Orange Juice",       "juice",     21,  opened: 7,   price: 4.99),
    ]

    // MARK: Gear (16)

    static let gear: [ItemPreset] = [
        // — Priority —
        g("hvac_filter",     "HVAC Air Filter",       "air_filter",   90,              price: 24.99),
        g("fridge_filter",   "Fridge Water Filter",   "water_filter", 180,             price: 39.99),
        g("toothbrush_head", "Toothbrush Head",       "toothbrush",   90,              price: 8.99),
        g("brita_filter",    "Brita Filter",          "water_filter", 60,              price: 6.99),
        g("contact_lenses",  "Contact Lenses",        "contacts",     30,              price: 25.00),
        g("vitamin_c_serum", "Vitamin C Serum",       "skincare",     365, opened: 90, price: 29.99),
        g("bedsheets",       "Bedsheets (Wash)",      "bedding",      14,              price: 0.0),
        // — Household —
        g("kitchen_sponge",  "Kitchen Sponge",        "cleaning",     14,              price: 1.50),
        g("razor_blade",     "Razor Blade",           "razor",        10,              price: 4.99),
        g("smoke_battery",   "Smoke Detector Battery","battery",      365,             price: 5.99),
        g("mascara",         "Mascara",               "makeup",       730, opened: 90, price: 14.99),
        g("sunscreen",       "Sunscreen",             "sunscreen",    730, opened: 365,price: 12.99),
        g("loofah",          "Shower Loofah",         "shower",       30,              price: 4.99),
        g("running_shoes",   "Running Shoes",         "shoes",        180,             price: 120.00),
        g("humidifier_filter","Humidifier Filter",    "humidifier",   60,              price: 14.99),
        g("dishwasher_clean","Dishwasher Clean",      "dishwasher",   30,              price: 5.99),
    ]

    static let all: [ItemPreset] = food + gear

    static func presets(for category: ItemCategory?) -> [ItemPreset] {
        switch category {
        case .food: food
        case .gear: gear
        case nil:   all
        }
    }

    static func preset(id: String) -> ItemPreset? {
        all.first { $0.id == id }
    }

    // MARK: Builders

    private static func f(_ id: String, _ name: String, _ icon: String, _ days: Int,
                          opened: Int? = nil, price: Double) -> ItemPreset {
        ItemPreset(id: id, name: name, category: .food, icon: icon,
                   cycleDays: days, openedLifespanDays: opened, estimatedPrice: price)
    }

    private static func g(_ id: String, _ name: String, _ icon: String, _ days: Int,
                          opened: Int? = nil, price: Double) -> ItemPreset {
        ItemPreset(id: id, name: name, category: .gear, icon: icon,
                   cycleDays: days, openedLifespanDays: opened, estimatedPrice: price)
    }
}
