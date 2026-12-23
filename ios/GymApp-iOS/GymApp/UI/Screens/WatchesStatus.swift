import Foundation

/// The one-line statuses of the Profile "Devices" rows. "Watches" lists every connected
/// watch joined by " · " in the Android order (Garmin · Wear OS): Garmin · Apple Watch.
/// "Apple Health" has its own row, so health is never listed under Watches.
/// Pure so it can be unit-tested without any service.
enum WatchesStatus {
    static let separator = " · "

    /// - Parameters:
    ///   - garminPaired: a Garmin watch is paired for the active account.
    ///   - appleWatchLinked: an Apple Watch is paired and has GymApp installed.
    static func summary(
        garminPaired: Bool,
        appleWatchLinked: Bool = false,
        languageCode: String
    ) -> String {
        var sources: [String] = []
        if garminPaired {
            sources.append("Garmin")
        }
        if appleWatchLinked {
            sources.append("Apple Watch")
        }
        if sources.isEmpty {
            return notConnected(languageCode)
        }
        return sources.joined(separator: separator)
    }

    /// The "Apple Health" row: whether the import is enabled for the active account.
    static func health(connected: Bool, languageCode: String) -> String {
        connected
            ? gymText("Connected", "Підключено", "Подключено", languageCode: languageCode)
            : notConnected(languageCode)
    }

    private static func notConnected(_ languageCode: String) -> String {
        gymText("Not connected", "Не підключено", "Не подключено", languageCode: languageCode)
    }
}
