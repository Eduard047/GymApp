import Foundation
import UserNotifications

/// Owns every pending GymApp workout reminder: one-off calendar requests under one identifier prefix.
///
/// Each call replaces the whole set. Calls run one after another, and a call overtaken by a newer one
/// stops before (or undoes) its next `add`, so a slow refresh for a previous owner can never leave
/// requests behind after an owner change.
@MainActor
final class WorkoutReminderScheduler {
    static let identifierPrefix = "gymapp.reminder."

    private let center: any RestNotificationCenterClient
    private var generation: UInt64 = 0
    private var tail: Task<Void, Never>?
    /// Sticky until a run performs it, so a newer call cannot drop a requested removal.
    private var removesDelivered = false

    init(center: (any RestNotificationCenterClient)? = nil) {
        self.center = center ?? SystemRestNotificationCenterClient()
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.authorizationStatus()
    }

    func requestAuthorization() async -> Bool {
        await center.requestAuthorization()
    }

    /// One request per date. The trigger holds wall-clock components only, so a time zone change
    /// keeps the chosen hour. The text carries no workout data.
    static func requests(dates: [Date], calendar: Calendar, languageCode: String) -> [UNNotificationRequest] {
        dates.map { date in
            var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            components.calendar = Calendar(identifier: .gregorian)
            let content = UNMutableNotificationContent()
            content.title = gymText(
                "Workout day", "Сьогодні тренування", "Сегодня тренировка",
                languageCode: languageCode
            )
            content.body = gymText(
                "Open the app when you’re ready to start.",
                "Відкрийте застосунок, коли будете готові почати.",
                "Откройте приложение, когда будете готовы начать.",
                languageCode: languageCode
            )
            content.sound = .default
            let day = String(
                format: "%04d-%02d-%02d",
                components.year ?? 0, components.month ?? 0, components.day ?? 0
            )
            return UNNotificationRequest(
                identifier: identifierPrefix + day,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            )
        }
    }

    /// Removes every pending reminder, then adds `requests` when notifications are allowed.
    /// `removeDelivered` also clears reminders already shown.
    @discardableResult
    func replace(with requests: [UNNotificationRequest], removeDelivered: Bool = false) -> Task<Void, Never> {
        generation &+= 1
        removesDelivered = removesDelivered || removeDelivered
        let current = generation
        let previous = tail
        let task = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            await self.run(requests, generation: current)
        }
        tail = task
        return task
    }

    /// Owner change, sign-out and account deletion.
    @discardableResult
    func cancelAll() -> Task<Void, Never> {
        replace(with: [], removeDelivered: true)
    }

    private func run(_ requests: [UNNotificationRequest], generation current: UInt64) async {
        guard current == generation else { return }
        let pending = await center.pendingNotificationIdentifiers()
        guard current == generation else { return }
        let stale = pending.filter { $0.hasPrefix(Self.identifierPrefix) }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }

        if removesDelivered {
            let delivered = await center.deliveredNotificationIdentifiers()
            guard current == generation else { return }
            removesDelivered = false
            let shown = delivered.filter { $0.hasPrefix(Self.identifierPrefix) }
            if !shown.isEmpty { center.removeDeliveredNotifications(withIdentifiers: shown) }
        }

        guard !requests.isEmpty else { return }
        let status = await center.authorizationStatus()
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }
        for request in requests.prefix(WorkoutReminderSchedule.horizonDays) {
            guard current == generation else { return }
            try? await center.add(request)
            if current != generation {
                center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
                return
            }
        }
    }
}

/// What the notification delegate needs to know about a reminder.
enum WorkoutReminderRouting {
    static let tapRequested = Notification.Name("GymApp.workoutReminderTapRequested")

    /// Only a locally scheduled calendar request qualifies; a remote push never does.
    static func isReminder(identifier: String, trigger: UNNotificationTrigger?) -> Bool {
        identifier.hasPrefix(WorkoutReminderScheduler.identifierPrefix) && trigger is UNCalendarNotificationTrigger
    }

    static func presentationOptions(hasActiveWorkout: Bool) -> UNNotificationPresentationOptions {
        hasActiveWorkout ? [] : [.banner, .list, .sound]
    }

    /// Set by `AppState`; read when a reminder fires while the app is in the foreground.
    @MainActor static var hasActiveWorkout: () -> Bool = { false }

    @MainActor private static let tapStash = ActiveWorkoutDeepLink.NotificationTapStash()

    /// Stashes a reminder tap (cold launch: the UI does not exist yet) and wakes any listener.
    @MainActor static func noteTap(now: Date = Date()) {
        tapStash.note(now: now)
        NotificationCenter.default.post(name: tapRequested, object: nil)
    }

    /// Returns true once for a fresh stashed tap and clears it.
    @MainActor static func takeTap(now: Date = Date()) -> Bool {
        tapStash.take(now: now)
    }
}
