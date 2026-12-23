import Foundation

/// The device-local reminder choice of one account. Weekdays are ISO 8601 (1 = Monday ... 7 = Sunday),
/// the numbering of `shared/workout-reminders-v1.json`.
struct WorkoutReminderSettings: Equatable {
    var enabled: Bool
    var weekdays: [Int]
    var hour: Int
    var minute: Int

    /// The settings after the reminders were turned on. A saved choice is kept as it is. A first
    /// enable takes the weekdays of the active training program, else the shared default for the
    /// weekly target; a later program change never touches the saved weekdays.
    static func enabling(
        _ existing: WorkoutReminderSettings?,
        program: TrainingProgram?,
        workoutsPerWeek: Int
    ) -> WorkoutReminderSettings {
        if var settings = existing {
            settings.enabled = true
            return settings
        }
        return WorkoutReminderSettings(
            enabled: true,
            weekdays: WorkoutReminderSchedule.defaultWeekdays(program: program, workoutsPerWeek: workoutsPerWeek),
            hour: WorkoutReminderSchedule.defaultHour,
            minute: WorkoutReminderSchedule.defaultMinute
        )
    }

    /// Adds or removes a day. The last selected day cannot be cleared.
    func toggling(weekday: Int) -> WorkoutReminderSettings {
        var next = self
        if weekdays.contains(weekday) {
            guard weekdays.count > 1 else { return self }
            next.weekdays.removeAll { $0 == weekday }
        } else if (1 ... 7).contains(weekday) {
            next.weekdays = (weekdays + [weekday]).sorted()
        }
        return next
    }
}

/// The pure reminder schedule of `shared/workout-reminders-v1.json`.
enum WorkoutReminderSchedule {
    static let horizonDays = 28
    static let defaultHour = 18
    static let defaultMinute = 0
    static let defaultWeekdaysByWorkoutsPerWeek: [Int: [Int]] = [
        1: [1],
        2: [1, 4],
        3: [1, 3, 5],
        4: [1, 2, 4, 5],
        5: [1, 2, 3, 4, 5],
        6: [1, 2, 3, 4, 5, 6],
        7: [1, 2, 3, 4, 5, 6, 7]
    ]

    /// `Calendar` weekdays count from Sunday = 1; ISO counts from Monday = 1.
    static func isoWeekday(calendarWeekday: Int) -> Int {
        (calendarWeekday + 5) % 7 + 1
    }

    static func calendarWeekday(isoWeekday: Int) -> Int {
        isoWeekday % 7 + 1
    }

    static func defaultWeekdays(program: TrainingProgram?, workoutsPerWeek: Int) -> [Int] {
        if let program, program.status == "active" {
            let days = Set(program.selectedWeekdays.filter { (1 ... 7).contains($0) }
                .map { isoWeekday(calendarWeekday: $0) })
            if !days.isEmpty { return days.sorted() }
        }
        return defaultWeekdaysByWorkoutsPerWeek[min(max(workoutsPerWeek, 1), 7)] ?? [1, 3, 5]
    }

    /// Wall-clock reminder dates within the horizon, strictly after `now`, today left out after training.
    static func dates(
        weekdays: [Int],
        hour: Int,
        minute: Int,
        now: Date,
        trainedToday: Bool,
        calendar: Calendar
    ) -> [Date] {
        let selected = Set(weekdays)
        let today = calendar.startOfDay(for: now)
        return (0 ..< horizonDays).compactMap { offset -> Date? in
            if offset == 0, trainedToday { return nil }
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  selected.contains(isoWeekday(calendarWeekday: calendar.component(.weekday, from: day))),
                  let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  fire > now else { return nil }
            return fire
        }
    }
}
