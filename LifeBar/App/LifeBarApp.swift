//
//  LifeBarApp.swift
//  LifeBar
//

import SwiftUI
import SwiftData

@main
@MainActor
struct LifeBarApp: App {

    private let container = SharedModelContainer.shared

    var body: some Scene {
        WindowGroup {
            switch container {
            case .success(let store):
                RootView().modelContainer(store)
            case .failure:
                ContentUnavailableView("Storage unavailable", systemImage: "externaldrive.badge.exclamationmark",
                    description: Text("LifeBar could not open its shared storage. Check the App Group entitlement and available device storage, then relaunch."))
            }
        }
    }
}
