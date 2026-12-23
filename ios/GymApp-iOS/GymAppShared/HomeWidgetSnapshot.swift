import Foundation

/// Everything the home-screen widget knows. Written by the app, only read by the widget.
/// It holds no account id, email, history or weights. Display rules: shared/home-widget-v1.json.
struct HomeWidgetSnapshot: Codable, Equatable {
    static let version = 1
    static let maximumTitleLength = 80

    struct Week: Codable, Equatable {
        /// Local civil days (days since 1970-01-01) with a workout in the week it was saved.
        var trainedEpochDays: [Int64]
        var weeklyTarget: Int
        var nextTitle: String?
        var active: Bool
        /// The day `nextTitle` was shown by Today (the write day when there is no title).
        var savedEpochDay: Int64
        /// The title speaks about the saved day only (rest or recovery).
        var titleTodayOnly = false
    }

    var version: Int = HomeWidgetSnapshot.version
    /// The in-app language: "en", "uk" or "ru".
    var language: String
    /// Nil when there is no signed-in owner.
    var week: Week?

    var isValid: Bool {
        guard version == Self.version, HomeWidgetText.supportedLanguages.contains(language) else { return false }
        guard let week else { return true }
        let days = Int64(0) ... 1_000_000
        if let title = week.nextTitle, title.isEmpty || title.count > Self.maximumTitleLength { return false }
        return week.trainedEpochDays.count <= 31
            && week.trainedEpochDays.allSatisfy(days.contains)
            && days.contains(week.savedEpochDay)
            && (1 ... 14).contains(week.weeklyTarget)
    }

    static func cappedTitle(_ title: String?) -> String? {
        guard let title, !title.isEmpty else { return nil }
        return String(title.prefix(maximumTitleLength))
    }
}

extension HomeWidgetSnapshot.Week {
    /// In an extension so the memberwise initializer stays.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        trainedEpochDays = try values.decode([Int64].self, forKey: .trainedEpochDays)
        weeklyTarget = try values.decode(Int.self, forKey: .weeklyTarget)
        nextTitle = try values.decodeIfPresent(String.self, forKey: .nextTitle)
        active = try values.decode(Bool.self, forKey: .active)
        savedEpochDay = try values.decode(Int64.self, forKey: .savedEpochDay)
        titleTodayOnly = try values.decodeIfPresent(Bool.self, forKey: .titleTodayOnly) ?? false
    }
}

/// The next-workout area of a week without a running workout.
enum HomeWidgetNext: Equatable {
    /// Today is already a training day.
    case doneToday
    /// A rest or recovery title about today, shown without the "Next" label.
    case todayOnly(String)
    case title(String)
    case unknown
}

/// What the widget draws on a given day.
enum HomeWidgetDisplay: Equatable {
    static let nextTitleMaximumAgeDays: Int64 = 7

    case signedOut
    /// Weekdays are 1 (Monday) to 7 (Sunday).
    case active(trainedWeekdays: [Int], target: Int)
    case week(trainedWeekdays: [Int], target: Int, next: HomeWidgetNext)

    static func make(week: HomeWidgetSnapshot.Week?, todayEpochDay: Int64) -> HomeWidgetDisplay {
        guard let week else { return .signedOut }
        let monday = todayEpochDay - Int64(HomeWidgetCalendar.isoWeekday(epochDay: todayEpochDay) - 1)
        let weekdays = Set(week.trainedEpochDays.filter { $0 >= monday && $0 < monday + 7 })
            .map { Int($0 - monday) + 1 }
            .sorted()
        if week.active {
            return .active(trainedWeekdays: weekdays, target: week.weeklyTarget)
        }
        return .week(
            trainedWeekdays: weekdays,
            target: week.weeklyTarget,
            next: next(week: week, todayEpochDay: todayEpochDay)
        )
    }

    private static func next(week: HomeWidgetSnapshot.Week, todayEpochDay: Int64) -> HomeWidgetNext {
        if week.trainedEpochDays.contains(todayEpochDay) { return .doneToday }
        guard let title = week.nextTitle else { return .unknown }
        if week.titleTodayOnly {
            return todayEpochDay == week.savedEpochDay ? .todayOnly(title) : .unknown
        }
        return todayEpochDay - week.savedEpochDay <= nextTitleMaximumAgeDays ? .title(title) : .unknown
    }
}

enum HomeWidgetCalendar {
    static func gregorian(timeZone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    static func epochDay(for date: Date, timeZone: TimeZone = .current) -> Int64 {
        let local = date.timeIntervalSince1970 + Double(timeZone.secondsFromGMT(for: date))
        return Int64((local / 86_400).rounded(.down))
    }

    /// 1 is Monday; epoch day 0 was a Thursday.
    static func isoWeekday(epochDay: Int64) -> Int {
        Int(((epochDay + 3) % 7 + 7) % 7) + 1
    }

    /// Now and the next `midnights` local midnights, so "today" and a new week redraw unaided.
    static func timelineDates(now: Date, calendar: Calendar, midnights: Int = 8) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return [now] + (1 ... midnights).compactMap {
            calendar.date(byAdding: .day, value: $0, to: today)
        }
    }
}

/// The snapshot file in the App Group container. Without the group (not provisioned) there is
/// no directory: nothing is written and the widget shows the signed-out line.
enum HomeWidgetStore {
    static let appGroupID = "group.com.setforge.gymapp.ios"
    static let widgetKind = "GymAppHomeWidget"
    static let fileName = "home-widget-v1.json"
    static let maximumBytes = 4_096

    static func containerDirectory() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    /// Bounded and validated: a missing, oversized or damaged file is nil.
    static func load(directory: URL?) -> HomeWidgetSnapshot? {
        guard let directory,
              let handle = try? FileHandle(forReadingFrom: directory.appendingPathComponent(fileName)) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: maximumBytes + 1),
              data.count <= maximumBytes,
              let snapshot = try? JSONDecoder().decode(HomeWidgetSnapshot.self, from: data),
              snapshot.isValid else { return nil }
        return snapshot
    }

    static func save(_ snapshot: HomeWidgetSnapshot, directory: URL) throws {
        var url = directory.appendingPathComponent(fileName)
        try JSONEncoder().encode(snapshot).write(
            to: url,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    static func remove(directory: URL) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(fileName))
    }
}

/// The widget's two destinations. Both reach the containing app through `widgetURL`;
/// anything but these exact strings is ignored.
enum HomeWidgetDeepLink {
    static let today = "com.setforge.gymapp.ios://today"
    /// The same link the Live Activity uses (`ActiveWorkoutDeepLink`).
    static let activeWorkout = "com.setforge.gymapp.ios://active-workout"

    static func isTodayURL(_ url: URL) -> Bool {
        url.absoluteString == today
    }
}

enum HomeWidgetText {
    static let supportedLanguages: Set<String> = ["en", "uk", "ru"]

    /// The snapshot's language, or the device's when there is none yet.
    static func language(_ code: String?, preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        if let code, supportedLanguages.contains(code) { return code }
        return preferredLanguages.lazy
            .compactMap { Locale(identifier: $0).language.languageCode?.identifier }
            .first(where: supportedLanguages.contains) ?? "en"
    }

    private static func pick(_ language: String, _ english: String, _ ukrainian: String, _ russian: String) -> String {
        switch language {
        case "uk": ukrainian
        case "ru": russian
        default: english
        }
    }

    static func galleryName(_ language: String) -> String {
        pick(language, "Workouts", "Тренування", "Тренировки")
    }
    static func galleryDescription(_ language: String) -> String {
        pick(language, "This week and your next workout.", "Цей тиждень і наступне тренування.", "Эта неделя и следующая тренировка.")
    }
    static func thisWeek(_ language: String) -> String {
        pick(language, "This week", "Цього тижня", "На этой неделе")
    }
    static func count(_ trained: Int, of target: Int, language: String) -> String {
        pick(language, "\(trained) of \(target)", "\(trained) з \(target)", "\(trained) из \(target)")
    }
    /// Short weekday name; 1 is Monday.
    static func weekdayName(isoWeekday: Int, language: String) -> String {
        let names = pick(
            language,
            "Mon Tue Wed Thu Fri Sat Sun",
            "Пн Вт Ср Чт Пт Сб Нд",
            "Пн Вт Ср Чт Пт Сб Вс"
        ).split(separator: " ")
        return names.indices.contains(isoWeekday - 1) ? String(names[isoWeekday - 1]) : ""
    }
    static func next(_ language: String) -> String {
        pick(language, "Next", "Далі", "Дальше")
    }
    static func startWorkout(_ language: String) -> String {
        pick(language, "Start a workout", "Почати тренування", "Начать тренировку")
    }
    /// Today's card wording; the card uses this too.
    static func workoutComplete(_ language: String) -> String {
        pick(language, "Workout complete", "Тренування завершено", "Тренировка завершена")
    }
    static func inProgress(_ language: String) -> String {
        pick(language, "Workout in progress", "Тренування триває", "Тренировка идёт")
    }
    static func continueWorkout(_ language: String) -> String {
        pick(language, "Continue", "Продовжити", "Продолжить")
    }
    static func openApp(_ language: String) -> String {
        pick(
            language,
            "Open GymApp to see your week.",
            "Відкрийте GymApp, щоб побачити свій тиждень.",
            "Откройте GymApp, чтобы увидеть свою неделю."
        )
    }
}
