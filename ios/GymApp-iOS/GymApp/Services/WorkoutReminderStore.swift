import Foundation

/// Workout reminder settings per account (`accountStorageKey`), in UserDefaults on this device only:
/// never synced, exported or backed up through GymApp. Kept on sign-out; wiped by account deletion.
/// Anything unreadable or out of range reads as "no settings", so reminders stay off.
struct WorkoutReminderStore {
    static let keyPrefix = "gymapp.workout-reminders.v1."
    private static let version = 1
    private static let maximumBytes = 512

    private let defaults: UserDefaults

    private struct Envelope: Codable {
        let version: Int
        let enabled: Bool
        let weekdays: [Int]
        let hour: Int
        let minute: Int
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load(accountStorageKey: String) -> WorkoutReminderSettings? {
        guard Self.isUsableAccount(accountStorageKey),
              let data = defaults.data(forKey: Self.keyPrefix + accountStorageKey),
              data.count <= Self.maximumBytes,
              let value = try? JSONDecoder().decode(Envelope.self, from: data),
              value.version == Self.version else { return nil }
        let settings = WorkoutReminderSettings(
            enabled: value.enabled,
            weekdays: value.weekdays,
            hour: value.hour,
            minute: value.minute
        )
        return Self.isValid(settings) ? settings : nil
    }

    @discardableResult
    func save(_ settings: WorkoutReminderSettings, accountStorageKey: String) -> Bool {
        guard Self.isUsableAccount(accountStorageKey), Self.isValid(settings),
              let data = try? JSONEncoder().encode(Envelope(
                  version: Self.version,
                  enabled: settings.enabled,
                  weekdays: settings.weekdays,
                  hour: settings.hour,
                  minute: settings.minute
              )),
              data.count <= Self.maximumBytes else { return false }
        let key = Self.keyPrefix + accountStorageKey
        defaults.set(data, forKey: key)
        return defaults.data(forKey: key) == data
    }

    func clear(accountStorageKey: String) {
        defaults.removeObject(forKey: Self.keyPrefix + accountStorageKey)
    }

    private static func isValid(_ settings: WorkoutReminderSettings) -> Bool {
        (1 ... 7).contains(settings.weekdays.count)
            && Set(settings.weekdays).count == settings.weekdays.count
            && settings.weekdays.allSatisfy { (1 ... 7).contains($0) }
            && (0 ... 23).contains(settings.hour)
            && (0 ... 59).contains(settings.minute)
    }

    private static func isUsableAccount(_ key: String) -> Bool {
        !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && key.count <= 512
            && !key.unicodeScalars.contains { $0.properties.generalCategory == .control }
    }
}
