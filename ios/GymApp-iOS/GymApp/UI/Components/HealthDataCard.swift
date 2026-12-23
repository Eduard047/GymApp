import SwiftUI
import UIKit

/// Read-only Apple Health import: connect, import now, disconnect. Self-contained and shown on the Apple Health screen.
struct HealthDataCard: View {
    @ObservedObject var service: HealthKitImportService
    @AppStorage("app-language") private var languageCode = AppLanguage.firstRunDefault.rawValue

    var body: some View {
        GymPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "heart.text.square")
                        .font(GymTheme.TypeScale.sectionTitle)
                        .foregroundStyle(GymTheme.textPrimary)
                        .accessibilityHidden(true)
                    GymSectionTitle(title: "Apple Health")
                }

                // Names HealthKit and says what is read before the user connects (App Review 2.5.1).
                Text(gymText(
                    "Uses Apple Health (HealthKit): reads workouts, heart rate and active energy to add gym workouts from Apple Watch and other watches to your history. GymApp never writes to Apple Health from this device.",
                    "Використовує Apple Health (HealthKit): читає тренування, пульс і активну енергію, щоб додавати в історію тренування в залі з Apple Watch та інших годинників. GymApp на цьому пристрої нічого не записує в Apple Health.",
                    "Использует Apple Health (HealthKit): читает тренировки, пульс и активную энергию, чтобы добавлять в историю тренировки в зале с Apple Watch и других часов. GymApp на этом устройстве ничего не записывает в Apple Health.",
                    languageCode: languageCode
                ))
                .font(.subheadline)
                .foregroundStyle(GymTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

                if !service.isAvailable {
                    GymInlineState(
                        gymText(
                            "Apple Health isn’t available on this device.",
                            "Apple Health недоступний на цьому пристрої.",
                            "Apple Health недоступен на этом устройстве.",
                            languageCode: languageCode
                        ),
                        systemImage: "heart.slash"
                    )
                } else if service.isConnected {
                    connectedContent
                } else {
                    notConnectedContent
                }
            }
        }
    }

    /// Status first, actions after: the failure banner always sits above the buttons.
    @ViewBuilder
    private var failureBanner: some View {
        if let failure = service.failure {
            GymStatusBanner(message: failureText(failure), isError: true)
        }
    }

    @ViewBuilder
    private var notConnectedContent: some View {
        failureBanner

        Button {
            Task { await service.connect() }
        } label: {
            Text(gymText(
                "Connect Apple Health",
                "Підключити Apple Health",
                "Подключить Apple Health",
                languageCode: languageCode
            ))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(GymPrimaryButtonStyle())

        if service.revokeRequiresSettings {
            settingsHint
        }
    }

    @ViewBuilder
    private var connectedContent: some View {
        Text(summaryText)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(GymTheme.textPrimary)
            .fixedSize(horizontal: false, vertical: true)

        failureBanner

        if let summary = service.lastSummary, summary.imported == 0, !service.isImporting {
            Text(gymText(
                "No new gym workouts found. If you expected some, allow access in Settings › Apps › Health › Data Access & Devices.",
                "Нових тренувань у залі не знайдено. Якщо ви очікували їх, дозвольте доступ: Параметри › Програми › Здоров’я › Доступ до даних і пристрої.",
                "Новых тренировок в зале не найдено. Если вы ожидали их, разрешите доступ: Настройки › Приложения › Здоровье › Доступ к данным и устройства.",
                languageCode: languageCode
            ))
            .font(.caption)
            .foregroundStyle(GymTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }

        Button {
            Task { await service.importNow() }
        } label: {
            if service.isImporting {
                HStack(spacing: 9) {
                    ProgressView()
                    Text(gymText("Importing…", "Імпорт…", "Импорт…", languageCode: languageCode))
                }
                .frame(maxWidth: .infinity)
            } else {
                Text(gymText("Import now", "Імпортувати зараз", "Импортировать сейчас", languageCode: languageCode))
                    .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(GymSecondaryButtonStyle())
        .disabled(service.isImporting)

        // Error-toned like the Android card's destructive Disconnect; the spoken label names
        // the source so "Disconnect" is not ambiguous in VoiceOver's button rotor.
        Button(role: .destructive) {
            service.disconnect()
        } label: {
            Text(gymText("Disconnect", "Відключити", "Отключить", languageCode: languageCode))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(GymSecondaryButtonStyle(destructive: true))
        .accessibilityLabel(gymText(
            "Disconnect Apple Health", "Відключити Apple Health", "Отключить Apple Health",
            languageCode: languageCode
        ))
        .disabled(service.isImporting)
    }

    private var settingsHint: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(gymText(
                "GymApp stopped importing. Apple Health keeps the permission until you remove it in Settings › Apps › Health › Data Access & Devices.",
                "GymApp припинив імпорт. Apple Health зберігає дозвіл, доки ви не приберете його: Параметри › Програми › Здоров’я › Доступ до даних і пристрої.",
                "GymApp перестал импортировать. Apple Health хранит разрешение, пока вы не уберёте его: Настройки › Приложения › Здоровье › Доступ к данным и устройства.",
                languageCode: languageCode
            ))
            .font(.caption)
            .foregroundStyle(GymTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text(gymText("Open Settings", "Відкрити Параметри", "Открыть Настройки", languageCode: languageCode))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(GymSecondaryButtonStyle())
        }
    }

    private var summaryText: String {
        let count = service.importedTotal
        let countText: String
        switch languageCode {
        case AppLanguage.ukrainian.rawValue:
            countText = "Імпортовано \(count) " + (gymPluralCategory(count, languageCode: languageCode) == .many ? "тренувань" : "тренування")
        case AppLanguage.russian.rawValue:
            switch gymPluralCategory(count, languageCode: languageCode) {
            case .one: countText = "Импортирована \(count) тренировка"
            case .few: countText = "Импортировано \(count) тренировки"
            default: countText = "Импортировано \(count) тренировок"
            }
        default:
            countText = "Imported \(count) " + (count == 1 ? "workout" : "workouts")
        }
        guard let last = service.lastImportAt else { return countText }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = gymAppLocale(languageCode: languageCode)
        formatter.unitsStyle = .full
        let relative = formatter.localizedString(for: last, relativeTo: Date())
        return countText + " · " + gymText(
            "last import \(relative)",
            "останній імпорт \(relative)",
            "последний импорт \(relative)",
            languageCode: languageCode
        )
    }

    private func failureText(_ failure: HealthImportFailure) -> String {
        switch failure {
        case .authorization, .query, .storage:
            gymText(
                "Couldn’t import. Try again.",
                "Не вдалося імпортувати. Спробуйте ще раз.",
                "Не удалось импортировать. Попробуйте ещё раз.",
                languageCode: languageCode
            )
        }
    }
}
