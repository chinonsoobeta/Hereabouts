import Foundation
import StoreKit
import SwiftUI

/// Asking for an App Store rating (owner, 7 December). The system's own prompt, with nothing of ours in front of it,
/// only right after a happy moment ("It's back", "Found it"), only from someone with 10 things written down who has
/// opened the app on 3 separate days, and at most once per version. The system decides whether it actually shows,
/// and caps it at three times a year. Settings › Rate Hereabouts is always there for anyone who wants to.
enum ReviewPrompt {
    static let minimumThings = 10
    static let minimumDays = 3
    private static let daysKey = "review.activeDays"
    private static let lastDayKey = "review.lastActiveDay"
    private static let askedVersionKey = "review.askedVersion"

    static var writeReviewURL: URL { URL(string: "https://apps.apple.com/app/id\(Support.appStoreID)?action=write-review")! }

    static func activeDays(in defaults: UserDefaults = .standard) -> Int { defaults.integer(forKey: daysKey) }

    /// Counts the day the app is opened on, once per day.
    static func noteActiveDay(_ date: Date = .now, calendar: Calendar = .current, defaults: UserDefaults = .standard) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let today = "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
        guard defaults.string(forKey: lastDayKey) != today else { return }
        defaults.set(today, forKey: lastDayKey)
        defaults.set(activeDays(in: defaults) + 1, forKey: daysKey)
    }

    static func shouldAsk(thingCount: Int, version: String = Support.shortVersion, defaults: UserDefaults = .standard) -> Bool {
        thingCount >= minimumThings && activeDays(in: defaults) >= minimumDays && defaults.string(forKey: askedVersionKey) != version
    }

    static func markAsked(version: String = Support.shortVersion, defaults: UserDefaults = .standard) {
        defaults.set(version, forKey: askedVersionKey)
    }

    /// Never during UI tests or store screenshots, where the system sheet would cover the screen.
    static var suppressed: Bool { ProcessInfo.processInfo.arguments.contains("--ui-test-library") }

    /// Call right after a happy moment. Waits a moment so the change shows first.
    @MainActor static func askIfDue(thingCount: Int, using requestReview: RequestReviewAction) {
        guard !suppressed, shouldAsk(thingCount: thingCount) else { return }
        markAsked()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            requestReview()
        }
    }
}
