import SwiftUI
import UIKit
import WidgetKit

struct HomeWidgetEntry: TimelineEntry {
    let date: Date
    let language: String
    let display: HomeWidgetDisplay
    /// 1 (Monday) to 7 (Sunday).
    let todayWeekday: Int

    init(date: Date, snapshot: HomeWidgetSnapshot?) {
        let day = HomeWidgetCalendar.epochDay(for: date)
        self.date = date
        language = HomeWidgetText.language(snapshot?.language)
        display = HomeWidgetDisplay.make(week: snapshot?.week, todayEpochDay: day)
        todayWeekday = HomeWidgetCalendar.isoWeekday(epochDay: day)
    }

    /// Placeholder and widget gallery only; never real data.
    static func sample(date: Date) -> HomeWidgetEntry {
        let day = HomeWidgetCalendar.epochDay(for: date)
        let monday = day - Int64(HomeWidgetCalendar.isoWeekday(epochDay: day) - 1)
        return HomeWidgetEntry(date: date, snapshot: HomeWidgetSnapshot(
            language: HomeWidgetText.language(nil),
            week: .init(
                trainedEpochDays: [monday, monday + 2].filter { $0 != day },
                weeklyTarget: 4,
                nextTitle: nil,
                active: false,
                savedEpochDay: day
            )
        ))
    }
}

/// Reads the app's snapshot file and nothing else: no database, network or account.
struct HomeWidgetProvider: TimelineProvider {
    private func snapshot() -> HomeWidgetSnapshot? {
        HomeWidgetStore.load(directory: HomeWidgetStore.containerDirectory())
    }

    func placeholder(in context: Context) -> HomeWidgetEntry {
        .sample(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (HomeWidgetEntry) -> Void) {
        let entry = HomeWidgetEntry(date: Date(), snapshot: snapshot())
        completion(context.isPreview && entry.display == .signedOut ? .sample(date: Date()) : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HomeWidgetEntry>) -> Void) {
        let current = snapshot()
        let entries = HomeWidgetCalendar.timelineDates(now: Date(), calendar: HomeWidgetCalendar.gregorian())
            .map { HomeWidgetEntry(date: $0, snapshot: current) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct GymAppHomeWidget: Widget {
    var body: some WidgetConfiguration {
        let language = HomeWidgetText.language(
            HomeWidgetStore.load(directory: HomeWidgetStore.containerDirectory())?.language
        )
        return StaticConfiguration(kind: HomeWidgetStore.widgetKind, provider: HomeWidgetProvider()) { entry in
            HomeWidgetView(entry: entry)
        }
        .configurationDisplayName(HomeWidgetText.galleryName(language))
        .description(HomeWidgetText.galleryDescription(language))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private enum HomeWidgetColor {
    /// `GymTheme.secondary`: the trained day on Today's week strip.
    static let trainedDay = adaptive(light: 0x1C7430, dark: 0x30D158)
    /// `GymTheme.outline`: visible on the white and on the dark widget surface.
    static let emptyDay = adaptive(light: 0xC6C6C8, dark: 0x545458)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        func ui(_ rgb: UInt32) -> UIColor {
            UIColor(
                red: CGFloat((rgb >> 16) & 0xFF) / 255,
                green: CGFloat((rgb >> 8) & 0xFF) / 255,
                blue: CGFloat(rgb & 0xFF) / 255,
                alpha: 1
            )
        }
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }
}

struct HomeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: HomeWidgetEntry

    private var language: String { entry.language }
    private var isFullColor: Bool { renderingMode == .fullColor }

    private var destination: URL? {
        if case .active = entry.display { return URL(string: HomeWidgetDeepLink.activeWorkout) }
        return URL(string: HomeWidgetDeepLink.today)
    }

    var body: some View {
        content
            // A widget has a fixed size, so very large text is capped rather than clipped.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .containerBackground(for: .widget) { LiveActivityColor.surface }
            .widgetURL(destination)
    }

    @ViewBuilder
    private var content: some View {
        switch entry.display {
        case .signedOut:
            Text(HomeWidgetText.openApp(language))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .active(weekdays, target):
            layout(weekdays: weekdays, target: target) { level in
                VStack(alignment: .leading, spacing: level == 0 ? 6 : 2) {
                    title(HomeWidgetText.inProgress(language), lines: level < 2 ? 2 : 1)
                    continueLabel(compact: level > 0)
                }
            }
        case let .week(weekdays, target, next):
            let value = nextValue(next)
            // "Next" only names something still ahead, never today's state.
            let showsNextLabel = switch next {
            case .title, .unknown: true
            case .doneToday, .todayOnly: false
            }
            layout(weekdays: weekdays, target: target) { level in
                VStack(alignment: .leading, spacing: 4) {
                    // Small drops the label first when space is short, then the second title line.
                    if showsNextLabel, family == .systemMedium || level == 0 {
                        caption(HomeWidgetText.next(language))
                    }
                    title(value, lines: level < 2 ? 2 : 1)
                        .privacySensitive()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(showsNextLabel ? "\(HomeWidgetText.next(language)): \(value)" : value)
            }
        }
    }

    private func nextValue(_ next: HomeWidgetNext) -> String {
        switch next {
        case .doneToday: HomeWidgetText.workoutComplete(language)
        case .todayOnly(let value), .title(let value): value
        case .unknown: HomeWidgetText.startWorkout(language)
        }
    }

    /// Medium: week and next workout side by side over the named days. Small: week, dots, next.
    /// `level` 0 is the full layout; 1 and 2 give up space when large text does not fit.
    private func layout<Next: View>(
        weekdays: [Int],
        target: Int,
        @ViewBuilder next: @escaping (_ level: Int) -> Next
    ) -> some View {
        ViewThatFits(in: .vertical) {
            ForEach(0 ..< 3, id: \.self) { level in
                if family == .systemMedium {
                    medium(weekdays: weekdays, target: target, level: level, next: next)
                } else {
                    small(weekdays: weekdays, target: target, level: level, next: next)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func medium<Next: View>(
        weekdays: [Int],
        target: Int,
        level: Int,
        next: (_ level: Int) -> Next
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                week(weekdays: weekdays, target: target, level: level)
                    .frame(maxWidth: .infinity, alignment: .leading)
                next(level)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 4)
            dayStrip(weekdays: weekdays, showsNames: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func small<Next: View>(
        weekdays: [Int],
        target: Int,
        level: Int,
        next: (_ level: Int) -> Next
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            week(weekdays: weekdays, target: target, level: level)
            dayStrip(weekdays: weekdays, showsNames: false)
                .padding(.top, level < 2 ? 6 : 2)
            Spacer(minLength: level < 2 ? 6 : 2)
            next(level)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func week(weekdays: [Int], target: Int, level: Int) -> some View {
        let count = HomeWidgetText.count(weekdays.count, of: target, language: language)
        return VStack(alignment: .leading, spacing: level < 2 ? 4 : 1) {
            caption(HomeWidgetText.thisWeek(language))
            Text(count)
                .font(level < 2 ? .title2.bold() : .headline)
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(HomeWidgetText.thisWeek(language)): \(count)")
    }

    /// Monday to Sunday across the full width. The count above already says it aloud.
    private func dayStrip(weekdays: [Int], showsNames: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(1 ... 7, id: \.self) { day in
                let isToday = day == entry.todayWeekday
                VStack(spacing: 4) {
                    if showsNames {
                        Text(HomeWidgetText.weekdayName(isoWeekday: day, language: language))
                            .font(isToday ? .caption.weight(.semibold) : .caption)
                            .foregroundStyle(dayNameColor(isToday: isToday))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    dot(trained: weekdays.contains(day), isToday: isToday)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func dayNameColor(isToday: Bool) -> Color {
        guard isToday else { return .secondary }
        return isFullColor ? LiveActivityColor.actionText : .primary
    }

    /// The colors of Today's week strip, with a stronger empty neutral for the widget surface.
    private func dot(trained: Bool, isToday: Bool) -> some View {
        // Tinted and clear modes keep only opacity, so an empty day must be faint there.
        let empty = isFullColor ? HomeWidgetColor.emptyDay : Color.primary.opacity(0.3)
        let done = isFullColor ? HomeWidgetColor.trainedDay : Color.primary
        return ZStack {
            Circle()
                .fill(trained ? done : empty)
                .frame(width: 10, height: 10)
                .widgetAccentable(trained)
            if isToday {
                Circle()
                    .strokeBorder(isFullColor ? LiveActivityColor.actionText : Color.primary, lineWidth: 1.5)
                    .widgetAccentable()
            }
        }
        .frame(width: 15, height: 15)
    }

    private func caption(_ value: String) -> some View {
        Text(value)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    @ViewBuilder
    private func title(_ value: String, lines: Int) -> some View {
        let font: Font = family == .systemMedium ? .headline : .subheadline.weight(.semibold)
        if lines > 1 {
            titleText(value, font: font, lines: lines)
        } else {
            // One line: a smaller style instead of an ellipsis.
            ViewThatFits(in: .horizontal) {
                titleText(value, font: font, lines: 1)
                titleText(value, font: .footnote.weight(.semibold), lines: 1)
                titleText(value, font: .caption2.weight(.semibold), lines: 1)
            }
        }
    }

    private func titleText(_ value: String, font: Font, lines: Int) -> some View {
        Text(value)
            .font(font)
            .foregroundStyle(.primary)
            .lineLimit(lines)
            .minimumScaleFactor(0.8)
    }

    @ViewBuilder
    private func continueLabel(compact: Bool) -> some View {
        let label = Text(HomeWidgetText.continueWorkout(language))
            .font(.footnote.weight(.semibold))
            .lineLimit(1)
        if compact {
            label
                .foregroundStyle(isFullColor ? LiveActivityColor.actionText : Color.primary)
                .widgetAccentable()
        } else if isFullColor {
            label
                .foregroundStyle(LiveActivityColor.onFill)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(LiveActivityColor.fill, in: Capsule())
        } else {
            label
                .foregroundStyle(.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .overlay { Capsule().strokeBorder(Color.primary.opacity(0.5), lineWidth: 1) }
                .widgetAccentable()
        }
    }
}
