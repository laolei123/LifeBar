//
//  Config.swift
//  LifeBar — Shared (App + Widget targets)
//
//  Central place for every swappable identifier / secret.
//  ⚠️ Anything in this file ships inside the app binary. The X-App-Secret is a
//  speed bump against casual abuse, not real security — keep rate limiting on
//  the Cloudflare Worker side too.
//

import Foundation
import CoreGraphics

enum Config {

    // MARK: App Group (SwiftData store + shared UserDefaults for App ⇄ Widget)
    static let appGroupID = "group.com.leisir.lifebar"

    // MARK: AI Backend (Cloudflare Worker)
    static let aiWorkerURL = URL(string: "https://lifebar-ai.YOUR-SUBDOMAIN.workers.dev/")
    static let aiAppSecret = "REPLACE_WITH_X_APP_SECRET"
    static let aiRequestTimeout: TimeInterval = 30

    // MARK: RevenueCat
    static let revenueCatAPIKey = "appl_REPLACE_WITH_REVENUECAT_PUBLIC_KEY"
    static let proEntitlementID = "pro"

    // MARK: Free tier limits
    enum FreeTier {
        static let maxActiveItems = 15
        static let maxAIScansPerMonth = 5
    }

    // MARK: Image compression (used by AI Scan in Phase 3)
    enum ImageCompression {
        static let receiptMaxDimension: CGFloat = 1600
        static let receiptJPEGQuality: CGFloat = 0.75
        static let photoMaxDimension: CGFloat = 1024
        static let photoJPEGQuality: CGFloat = 0.7
        static let thumbnailMaxDimension: CGFloat = 300
        static let thumbnailJPEGQuality: CGFloat = 0.6
    }

    // MARK: Notifications
    enum DailyDigest {
        static let defaultHour = 9
        static let defaultMinute = 0
        static let urgentThresholdDays = 2
    }

    // MARK: Legal links (required on the paywall)
    static let privacyPolicyURL = URL(string: "https://yourcompany.com/lifebar/privacy")
    static let termsURL = URL(string: "https://yourcompany.com/lifebar/terms")
}
