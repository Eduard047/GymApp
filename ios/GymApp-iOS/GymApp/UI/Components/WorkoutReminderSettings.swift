import SwiftUI
import UIKit
import UserNotifications

/// The "Workout reminders" group of the Training settings screen.
struct WorkoutReminderSettingsSection: View {
    let workoutsPerWeek: Int

    @EnvironmentObject private var appState: AppState
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("app-language") private var languageCode = AppLanguage.firstRunDefault.rawValue

    @State private var settings: WorkoutReminderSettings?
    @State private var ownerKey = ""
    @State private var authorization = UNAuthorizationStatus.notDetermined
    /// The toggle was tapped on in this visit; a refusal then keeps the notice visible.
    @State private var triedToEnable = false
    @State private var isRequesting = false

    private var isOn: Bool { settings?.enabled == true }
    private var showsDeniedNotice: Bool { authorization == .denied && (isOn || triedToEnable) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text("Workout reminders", "Нагадування про тренування", "Напоминания о тренировках"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GymTheme.textSecondary)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            GymPanel(contentPadding: EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16)) {
                VStack(alignment: .leading, spacing: 0) {
                    Toggle(isOn: Binding(get: { isOn }, set: setEnabled)) {
                        Text(text("Remind me to train", "Нагадувати про тренування", "Напоминать о тренировках"))
                            .foregroundStyle(GymTheme.textPrimary)
                    }
                    .toggleStyle(GymSwitchToggleStyle())
                    .frame(minHeight: 44)
                    .disabled(isRequesting)
                    .accessibilityIdentifier("workout-reminders-toggle")

                    if let settings, settings.enabled {
                        Divider().overlay(GymTheme.outlineSoft)
                        days(settings)
                        Divider().overlay(GymTheme.outlineSoft)
                        DatePicker(
                            text("Time", "Час", "Время"),
                            selection: timeBinding(settings),
                            displayedComponents: .hourAndMinute
                        )
                        .datePickerStyle(.compact)
                        .foregroundStyle(GymTheme.textPrimary)
                        .frame(minHeight: 44)
                    }
                }
            }
            Text(text(
                "No reminder on a day you have already trained.",
                "У день, коли тренування вже було, нагадування не буде.",
                "В день, когда тренировка уже была, напоминания не будет."
            ))
            .font(.footnote)
            .foregroundStyle(GymTheme.textSecondary)
            .padding(.horizontal, 4)

            if showsDeniedNotice {
                VStack(alignment: .leading, spacing: 0) {
                    Text(text(
                        "Notifications are off for GymApp.",
                        "Сповіщення для GymApp вимкнено.",
                        "Уведомления для GymApp выключены."
                    ))
                    .font(.footnote)
                    .foregroundStyle(GymTheme.textPrimary)
                    Button(action: openNotificationSettings) {
                        Text(text("Open Settings", "Відкрити Параметри", "Открыть Настройки"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(GymTheme.primary)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 4)
            }
        }
        .onAppear(perform: load)
        .task { await refreshAuthorization() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await refreshAuthorization() }
        }
    }

    private func days(_ settings: WorkoutReminderSettings) -> some View {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = gymAppLocale(languageCode: languageCode)
        // The user's first day of the week (region or "First Day of Week" setting).
        let first = WorkoutReminderSchedule.isoWeekday(calendarWeekday: Calendar.current.firstWeekday)
        let ordered = (0 ..< 7).map { (first - 1 + $0) % 7 + 1 }
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4))
            : AnyLayout(HStackLayout(spacing: 4))
        return VStack(alignment: .leading, spacing: 6) {
            Text(text("Days", "Дні", "Дни"))
                .foregroundStyle(GymTheme.textPrimary)
            layout {
                ForEach(ordered, id: \.self) { day in
                    let index = WorkoutReminderSchedule.calendarWeekday(isoWeekday: day) - 1
                    let isSelected = settings.weekdays.contains(day)
                    Button {
                        apply(settings.toggling(weekday: day))
                    } label: {
                        Text(calendar.shortStandaloneWeekdaySymbols[index])
                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(isSelected ? GymTheme.primary : GymTheme.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(
                                Capsule().fill(
                                    isSelected ? GymTheme.brandFill.opacity(0.16) : GymTheme.surfaceVariant
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(calendar.standaloneWeekdaySymbols[index])
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .padding(.vertical, 8)
    }

    private func timeBinding(_ settings: WorkoutReminderSettings) -> Binding<Date> {
        // A fixed winter day, so no clock change can shift the picked time.
        let calendar = Calendar.current
        return Binding(
            get: {
                calendar.date(from: DateComponents(
                    year: 2001, month: 1, day: 15, hour: settings.hour, minute: settings.minute
                )) ?? Date()
            },
            set: { picked in
                var next = settings
                next.hour = calendar.component(.hour, from: picked)
                next.minute = calendar.component(.minute, from: picked)
                apply(next)
            }
        )
    }

    private func load() {
        ownerKey = appState.workoutStore.accountStorageKey
        settings = appState.workoutReminderSettings(accountStorageKey: ownerKey)
    }

    private func apply(_ next: WorkoutReminderSettings) {
        guard next != settings,
              appState.saveWorkoutReminderSettings(next, accountStorageKey: ownerKey) else { return }
        settings = next
    }

    private func setEnabled(_ enabled: Bool) {
        guard enabled else {
            triedToEnable = false
            if var next = settings {
                next.enabled = false
                apply(next)
            }
            return
        }
        guard !isRequesting else { return }
        isRequesting = true
        triedToEnable = true
        Task {
            defer { isRequesting = false }
            guard await appState.requestWorkoutReminderPermission() else {
                await refreshAuthorization()
                return
            }
            await refreshAuthorization()
            apply(appState.enabledWorkoutReminderSettings(
                accountStorageKey: ownerKey,
                workoutsPerWeek: workoutsPerWeek
            ))
        }
    }

    private func refreshAuthorization() async {
        authorization = await appState.workoutReminderAuthorizationStatus()
    }

    private func openNotificationSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    private func text(_ english: String, _ ukrainian: String, _ russian: String) -> String {
        gymText(english, ukrainian, russian, languageCode: languageCode)
    }
}
