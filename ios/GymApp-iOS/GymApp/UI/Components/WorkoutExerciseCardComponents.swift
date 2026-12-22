import SwiftUI

// Stateless exercise-card building blocks shared by the active workout screen
// and the saved-workout detail screen. Everything here takes plain values and
// closures, never a draft or a store, so both screens render the same design.

// MARK: - Copy and pure helpers

/// "82,5 kg × 8" — a set's weight and repetitions in the app language, shown
/// on every compact set row.
func gymSetWeightRepsSummary(weight: Double, reps: Int) -> String {
    "\(weight.formatted(.number.locale(gymAppLocale()))) \(gymLocalized("kg")) × \(reps)"
}

/// "Delete set" row action title (long-press menu and VoiceOver action).
func gymDeleteSetActionTitle(languageCode: String = gymCurrentLanguageCode()) -> String {
    gymText("Delete set", "Видалити підхід", "Удалить подход", languageCode: languageCode)
}

/// "Remove exercise" menu item title.
func gymRemoveExerciseActionTitle(languageCode: String = gymCurrentLanguageCode()) -> String {
    gymText("Remove exercise", "Видалити вправу", "Удалить упражнение", languageCode: languageCode)
}

/// "Move up" / "Move down" exercise reorder titles (overflow menu items and
/// VoiceOver custom actions).
func gymMoveExerciseUpActionTitle(languageCode: String = gymCurrentLanguageCode()) -> String {
    gymText("Move up", "Перемістити вище", "Переместить выше", languageCode: languageCode)
}

func gymMoveExerciseDownActionTitle(languageCode: String = gymCurrentLanguageCode()) -> String {
    gymText("Move down", "Перемістити нижче", "Переместить ниже", languageCode: languageCode)
}

/// "Move up" / "Move down" overflow-menu items. A nil handler means the move is
/// unavailable (first/last exercise) and shows the item disabled.
struct GymExerciseMoveMenuItems: View {
    let onMoveUp: (() -> Void)?
    let onMoveDown: (() -> Void)?

    var body: some View {
        // A lone exercise cannot move either way: no items at all.
        if onMoveUp != nil || onMoveDown != nil {
            Button { onMoveUp?() } label: {
                Label(gymMoveExerciseUpActionTitle(), systemImage: "arrow.up")
            }
            .disabled(onMoveUp == nil)
            Button { onMoveDown?() } label: {
                Label(gymMoveExerciseDownActionTitle(), systemImage: "arrow.down")
            }
            .disabled(onMoveDown == nil)
        }
    }
}

extension View {
    /// VoiceOver custom actions "Move up" / "Move down"; an unavailable move
    /// (nil handler) is not offered at all.
    func gymExerciseMoveAccessibilityActions(
        onMoveUp: (() -> Void)?,
        onMoveDown: (() -> Void)?
    ) -> some View {
        accessibilityActions {
            if let onMoveUp {
                Button(gymMoveExerciseUpActionTitle(), action: onMoveUp)
            }
            if let onMoveDown {
                Button(gymMoveExerciseDownActionTitle(), action: onMoveDown)
            }
        }
    }
}

/// Consequence line of the "Remove exercise?" alert: the exercise name plus how
/// many recorded sets disappear. With no recorded sets only planned ones are
/// affected.
func gymRemoveExerciseAlertMessage(
    name: String,
    recordedSetCount: Int,
    languageCode: String = gymCurrentLanguageCode()
) -> String {
    guard recordedSetCount > 0 else {
        return name + "\n" + gymText(
            "Its planned sets will be removed from this workout.",
            "Її заплановані підходи буде видалено з цього тренування.",
            "Его запланированные подходы будут удалены из этой тренировки.",
            languageCode: languageCode
        )
    }
    let body: String
    switch (languageCode, gymPluralCategory(recordedSetCount, languageCode: languageCode)) {
    case (AppLanguage.ukrainian.rawValue, .one):
        body = "\(recordedSetCount) записаний підхід буде видалено."
    case (AppLanguage.ukrainian.rawValue, .few):
        body = "\(recordedSetCount) записані підходи буде видалено."
    case (AppLanguage.ukrainian.rawValue, .many):
        body = "\(recordedSetCount) записаних підходів буде видалено."
    case (AppLanguage.russian.rawValue, .one):
        body = "\(recordedSetCount) записанный подход будет удалён."
    case (AppLanguage.russian.rawValue, .few):
        body = "\(recordedSetCount) записанных подхода будут удалены."
    case (AppLanguage.russian.rawValue, .many):
        body = "\(recordedSetCount) записанных подходов будут удалены."
    case (_, .one):
        body = "\(recordedSetCount) recorded set will be removed."
    default:
        body = "\(recordedSetCount) recorded sets will be removed."
    }
    return name + "\n" + body
}

/// "Remove exercise" is offered only while the saved workout keeps at least one
/// other exercise and no deletion is waiting on its undo window. Deleting the
/// whole workout stays a separate toolbar action.
func workoutDetailCanRemoveExercise(
    isEditing: Bool,
    exerciseCount: Int,
    hasPendingDeletion: Bool
) -> Bool {
    isEditing && exerciseCount > 1 && !hasPendingDeletion
}

/// A saved set can be saved from the inline editor only with a finite,
/// non-negative weight and at least one repetition.
func workoutDetailCanSaveSet(weight: Double, reps: Int) -> Bool {
    weight.isFinite && weight >= 0 && reps >= 1
}

/// Short Russian prepositions and conjunctions that must not end a line.
private let gymBindingShortWords: Set<String> = [
    "в", "на", "с", "к", "и", "а", "о", "у", "по", "за", "из", "от", "до",
]

/// Display-only copy of an exercise name with a no-break space after every short
/// preposition or conjunction (в, на, с, к, и, а, о, у, по, за, из, от, до), so
/// "Жим штанги лежа на скамье" never leaves "на" alone at a line end. Stored
/// names are never changed.
func gymExerciseDisplayName(_ name: String) -> String {
    let words = name.split(separator: " ", omittingEmptySubsequences: false)
    guard words.count > 1 else { return name }
    var result = ""
    for (index, word) in words.enumerated() {
        result += word
        guard index < words.count - 1 else { break }
        let binds = gymBindingShortWords.contains(word.lowercased())
        result += binds ? "\u{00A0}" : " "
    }
    return result
}

// MARK: - Exercise card shell

/// Exercise panel shell: header (media, name + info, expand/collapse chevron,
/// optional overflow menu) followed by the caller's body and footer.
struct GymExerciseCard<Media: View, Info: View, Overflow: View, Content: View>: View {
    let name: String
    var highlighted = false
    /// False for a card that is always open (the plan editor): no chevron and
    /// no toggle, just the header and the body.
    var collapsible = true
    /// Active-workout header: no chevron (the whole header toggles), a title of up to
    /// two lines, and room beside a small preview instead of a wide one.
    var compact = false
    var isCollapsed = false
    var accessibilityLabelText: String?
    var accessibilityValueText = ""
    var accessibilityHintText: String?
    /// Gap between the header and the body.
    var contentSpacing: CGFloat = 14
    var onToggle: () -> Void = {}
    /// Reorder handlers exposed as VoiceOver actions on the title; nil = unavailable.
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    /// Drag-to-reorder grip at the leading edge of the header; nil = no handle.
    var reorderHandle: GymReorderHandleSource?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder let media: () -> Media
    @ViewBuilder let info: () -> Info
    @ViewBuilder let overflow: () -> Overflow
    @ViewBuilder let content: () -> Content

    var body: some View {
        GymPanel(highlighted: highlighted) {
            VStack(alignment: .leading, spacing: contentSpacing) {
                if dynamicTypeSize.isAccessibilitySize || nameNeedsOwnRow {
                    // Media, grip and menu share one row; the name gets the full
                    // width below instead of breaking mid-word beside them.
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            if let reorderHandle {
                                GymExerciseDragHandle(source: reorderHandle)
                            }
                            media()
                            Spacer(minLength: 8)
                            overflow()
                        }
                        headerTitle
                    }
                } else {
                    HStack(spacing: 10) {
                        if let reorderHandle {
                            GymExerciseDragHandle(source: reorderHandle)
                        }
                        media()
                        headerTitle
                        overflow()
                    }
                }
                content()
            }
        }
    }

    /// Beside the grip, media and menu the title column is about 100pt wide; a
    /// single word wider than that (for example "Приседания") would break
    /// mid-word, so such names take the full-width row below the media instead.
    private var nameNeedsOwnRow: Bool {
        let font = UIFont.systemFont(
            ofSize: UIFont.preferredFont(forTextStyle: .headline).pointSize,
            weight: .semibold
        )
        return name
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" || $0 == "/" })
            .contains { word in
                (String(word) as NSString).size(withAttributes: [.font: font]).width > (compact ? 150 : 96)
            }
    }

    @ViewBuilder
    private var headerTitle: some View {
        if collapsible {
            Button(action: onToggle) {
                HStack(spacing: 8) {
                    titleBlock
                    Spacer(minLength: 8)
                    if !compact {
                        Image(systemName: isCollapsed ? "chevron.down" : "chevron.up")
                            .foregroundStyle(GymTheme.textSecondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityLabelText ?? name)
            .accessibilityValue(accessibilityValueText)
            .accessibilityHint(accessibilityHintText ?? "")
            .gymExerciseMoveAccessibilityActions(onMoveUp: onMoveUp, onMoveDown: onMoveDown)
        } else {
            titleBlock
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .gymExerciseMoveAccessibilityActions(onMoveUp: onMoveUp, onMoveDown: onMoveDown)
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(gymExerciseDisplayName(name))
                .font(.headline)
                .foregroundStyle(GymTheme.textPrimary)
                .lineLimit(compact ? 2 : nil)
                .truncationMode(.tail)
                .multilineTextAlignment(.leading)
            info()
        }
    }
}

/// Ellipsis menu in an exercise header: optional extra items (for example
/// "Replace with similar") above the destructive remove action; the caller
/// decides whether to show it at all.
struct GymExerciseOverflowMenu<Extra: View>: View {
    var disabled = false
    /// Title of the destructive item ("Remove exercise" by default).
    var removeTitle = gymRemoveExerciseActionTitle()
    var accessibilityLabelText: String?
    let onRemove: () -> Void
    @ViewBuilder let extraItems: () -> Extra

    var body: some View {
        Menu {
            extraItems()
            Button(role: .destructive, action: onRemove) {
                Label(removeTitle, systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .foregroundStyle(GymTheme.textSecondary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .disabled(disabled)
        .accessibilityLabel(
            accessibilityLabelText ?? gymText(
                "More exercise options", "Інші дії з вправою", "Другие действия с упражнением",
                languageCode: gymCurrentLanguageCode()
            )
        )
    }
}

extension GymExerciseOverflowMenu where Extra == EmptyView {
    init(
        disabled: Bool = false,
        removeTitle: String = gymRemoveExerciseActionTitle(),
        accessibilityLabelText: String? = nil,
        onRemove: @escaping () -> Void
    ) {
        self.init(
            disabled: disabled,
            removeTitle: removeTitle,
            accessibilityLabelText: accessibilityLabelText,
            onRemove: onRemove,
            extraItems: { EmptyView() }
        )
    }
}

/// Tinted capsule add action ("+ Set", "+ Add exercise"): accent 15% fill, no border.
struct GymDashedAddButton: View {
    let title: String
    let accessibilityLabelText: String
    var accessibilityHintText: String?
    var minHeight: CGFloat = 48
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GymTheme.primary)
                .frame(maxWidth: .infinity, minHeight: minHeight)
                .background(GymTheme.primary.opacity(0.15), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityHint(accessibilityHintText ?? "")
        .disabled(disabled)
    }
}

// MARK: - Set rows

/// "Record" capsule on a set that beats an earlier best: accent fill with white text.
struct GymRecordBadge: View {
    var body: some View {
        Label(
            gymText("Record", "Рекорд", "Рекорд", languageCode: gymCurrentLanguageCode()),
            systemImage: "trophy.fill"
        )
        .font(.caption2.weight(.bold))
        .foregroundStyle(GymTheme.onPrimary)
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(GymTheme.brandFill))
        .fixedSize()
        .accessibilityHidden(true)
    }
}

/// Neutral tonal "Best" capsule on the strongest set of a past workout; same size as `GymRecordBadge`.
struct GymBestSetBadge: View {
    var body: some View {
        Label(
            gymText("Best", "Найкращий", "Лучший", languageCode: gymCurrentLanguageCode()),
            systemImage: "star.fill"
        )
        .font(.caption2.weight(.bold))
        .foregroundStyle(GymTheme.textSecondary)
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(GymTheme.textSecondary.opacity(0.12)))
        .fixedSize()
        .accessibilityHidden(true)
    }
}

/// Checkmark + "weight × reps" (+ record badge): the completed-set summary.
struct GymCompletedSetSummary: View {
    let summary: String
    var isPersonalRecord = false
    var isBestSet = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(GymTheme.secondary)
                .gymScaledFrame(width: 22, height: 22, relativeTo: .subheadline)
                .background(GymTheme.secondary.opacity(0.18), in: Circle())
            Text(summary)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(GymTheme.textSecondary)
                .lineLimit(1)
            if isPersonalRecord {
                GymRecordBadge()
            } else if isBestSet {
                GymBestSetBadge()
            }
        }
    }
}

/// A one-line completed set for read-only lists.
struct GymCompletedSetRow: View {
    let summary: String
    var isPersonalRecord = false
    var isBestSet = false
    let accessibilityLabelText: String

    var body: some View {
        HStack(spacing: 8) {
            GymCompletedSetSummary(summary: summary, isPersonalRecord: isPersonalRecord, isBestSet: isBestSet)
                .layoutPriority(1)
            Spacer(minLength: 8)
        }
        .frame(minHeight: 44)
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabelText)
    }
}

/// Outlined 22pt set-number circle shared by the active, saved, and plan rows.
struct GymSetNumberBadge: View {
    let position: Int

    var body: some View {
        Text("\(position + 1)")
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(GymTheme.textSecondary)
            .gymScaledFrame(width: 22, height: 22, relativeTo: .caption)
            .overlay(
                Circle().strokeBorder(GymTheme.outlineSoft, lineWidth: 1.5)
            )
            .accessibilityHidden(true)
    }
}

/// A set row that expands into an inline editor: numbered circle, summary, an
/// optional record badge and trailing action, and a chevron toggle.
struct GymExpandableSetRow<Trailing: View, Editor: View>: View {
    let position: Int
    let summary: String
    var isPersonalRecord = false
    var isBestSet = false
    let isExpanded: Bool
    let accessibilityLabelText: String
    let accessibilityHintText: String
    let onToggle: () -> Void
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let editor: () -> Editor

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let toggleButton = Button(action: onToggle) {
            HStack(spacing: 8) {
                GymSetNumberBadge(position: position)
                Text(summary)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(GymTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                if isPersonalRecord {
                    GymRecordBadge()
                } else if isBestSet {
                    GymBestSetBadge()
                }
                Spacer(minLength: 8)
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityValue(
            isExpanded
                ? gymText("Expanded", "Розгорнуто", "Развёрнуто", languageCode: gymCurrentLanguageCode())
                : gymText("Collapsed", "Згорнуто", "Свёрнуто", languageCode: gymCurrentLanguageCode())
        )
        .accessibilityHint(accessibilityHintText)

        return VStack(alignment: .leading, spacing: 10) {
            // At accessibility sizes the action drops under the summary so the
            // weight and reps keep the full row width instead of breaking mid-number.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    toggleButton
                    trailing()
                }
            } else {
                HStack(spacing: 8) {
                    toggleButton
                    trailing()
                }
            }

            if isExpanded {
                editor()
            }
        }
        .padding(.vertical, 10)
    }
}

extension View {
    /// Long-press "Delete set" and the matching VoiceOver action. Attached only
    /// when `isEnabled`, so a set that cannot be deleted gets no menu at all.
    /// `accessibilityActionName` lets a screen give VoiceOver a more specific
    /// name than the visible menu title.
    @ViewBuilder
    func gymSetDeleteActions(
        isEnabled: Bool,
        accessibilityActionName: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        if isEnabled {
            let deleteName = gymDeleteSetActionTitle()
            self
                .accessibilityAction(named: accessibilityActionName ?? deleteName, action)
                .contextMenu {
                    Button(role: .destructive, action: action) {
                        Label(deleteName, systemImage: "trash")
                    }
                }
        } else {
            self
        }
    }
}

// MARK: - Steppers

/// Timing for hold-to-repeat steppers (DESIGN.md Components > Steppers). Times are
/// seconds since press-down. Pure, so the schedule is unit-testable.
enum GymStepRepeatSchedule {
    /// First repeat after the press has been held this long.
    static let initialDelay: TimeInterval = 0.35
    /// 8 steps/s from the first repeat.
    static let slowInterval: TimeInterval = 1.0 / 8.0
    /// 16 steps/s once the press has been held this long.
    static let accelerationAfter: TimeInterval = 1.5
    static let fastInterval: TimeInterval = 1.0 / 16.0
    /// Selection haptic cap: at most 10 per second while repeating.
    static let minHapticInterval: TimeInterval = 0.1

    /// Press-relative time of the repeat step after the one at `previous`
    /// (`nil` = no repeat yet, so the first one).
    static func nextStepTime(after previous: TimeInterval?) -> TimeInterval {
        guard let previous else { return initialDelay }
        return previous + (previous >= accelerationAfter ? fastInterval : slowInterval)
    }

    /// How many repeat steps have fired once the press has been held `elapsed`.
    static func repeatStepCount(heldFor elapsed: TimeInterval) -> Int {
        var count = 0
        var time = nextStepTime(after: nil)
        while time <= elapsed {
            count += 1
            time = nextStepTime(after: time)
        }
        return count
    }

    /// Haptic throttle: a tick is allowed when none has played within `minHapticInterval`.
    static func shouldEmitHaptic(lastEmittedAt: TimeInterval?, at time: TimeInterval) -> Bool {
        guard let lastEmittedAt else { return true }
        return time - lastEmittedAt >= minHapticInterval - 0.000_001
    }
}

/// Drives the repeat loop of one step button. Holds the latest step closure so the
/// loop never replays a stale one, and stops as soon as the button is disabled
/// (min/max reached) or released.
@MainActor
private final class GymStepRepeatDriver {
    var step: () -> Void = {}
    var haptic: () -> Void = {}
    var isDisabled = false
    private var task: Task<Void, Never>?
    private var staleClear: Task<Void, Never>?
    private var lastHapticAt: TimeInterval?
    /// True once a repeat fired during the current press, so the Button's release
    /// action does not add one more step.
    private var repeated = false

    func pressChanged(_ pressed: Bool) {
        task?.cancel()
        task = nil
        if !pressed {
            // A cancelled hold (scroll) never runs the action; do not let the flag
            // swallow a later accessibility activation.
            if repeated {
                staleClear = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(400))
                    if !Task.isCancelled { self?.repeated = false }
                }
            }
            return
        }
        staleClear?.cancel()
        repeated = false
        lastHapticAt = nil
        let clock = ContinuousClock()
        let start = clock.now
        task = Task { [weak self] in
            var previous: TimeInterval?
            while !Task.isCancelled {
                let due = GymStepRepeatSchedule.nextStepTime(after: previous)
                try? await Task.sleep(until: start + .seconds(due), clock: clock)
                guard !Task.isCancelled, let self, !self.isDisabled else { return }
                self.repeated = true
                self.fire(at: due)
                previous = due
            }
        }
    }

    /// Release action of the Button: one step unless the hold already repeated.
    func tap() {
        if repeated {
            repeated = false
            return
        }
        lastHapticAt = nil
        fire(at: 0)
    }

    private func fire(at time: TimeInterval) {
        step()
        if GymStepRepeatSchedule.shouldEmitHaptic(lastEmittedAt: lastHapticAt, at: time) {
            lastHapticAt = time
            haptic()
        }
    }
}

/// Step button: a tap is one step; holding repeats (see `GymStepRepeatSchedule`)
/// and releasing stops at once. `step` must apply exactly what a single tap does
/// (same min/max and allowed-weight rules). Each applied step plays the selection
/// haptic in the same update as the value change.
private struct GymRepeatStepButton<Label: View>: View {
    let isDisabled: Bool
    /// Pressed fill for the capsule half this button covers.
    var highlight: GymPressHighlight?
    let step: () -> Void
    @ViewBuilder let label: () -> Label

    @State private var driver = GymStepRepeatDriver()
    @State private var hapticTick = 0

    var body: some View {
        // The repeat loop outlives this render; keep it pointed at the latest closure.
        driver.step = step
        driver.isDisabled = isDisabled
        driver.haptic = { hapticTick &+= 1 }
        return Button(action: driver.tap, label: label)
            .buttonStyle(GymPressableStyle(highlight: highlight, onPressChange: { driver.pressChanged($0) }))
            .disabled(isDisabled)
            .gymSensoryFeedback(.selection, trigger: hapticTick)
    }
}

/// One slim, equal-height pill shared by the weight and reps rows: a step
/// button at each end (44pt tap target via a larger button frame), a tiny
/// center label, and a 32–36pt-tall visual capsule centered within that larger
/// tap frame via `.background(alignment:)`.
struct GymStepCapsule: View {
    let minusLabel: String
    let minusDisabled: Bool
    let minusAction: () -> Void
    let centerLabel: String
    let plusLabel: String
    let plusDisabled: Bool
    let plusAction: () -> Void
    let accessibilityLabelText: String
    let accessibilityValueText: String
    var useSymbolGlyphs = false
    let adjustableAction: (AccessibilityAdjustmentDirection) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption2) private var scaledCapsuleHeight: CGFloat = 34

    /// Visual capsule height: follows the step labels up to ~1.6x so larger
    /// text stays inside the pill without it dwarfing the row.
    private var capsuleHeight: CGFloat { min(scaledCapsuleHeight, 34 * 1.6) }

    var body: some View {
        HStack(spacing: 0) {
            GymRepeatStepButton(
                isDisabled: minusDisabled,
                highlight: GymPressHighlight(side: .leading, color: GymTheme.surfaceVariant, height: capsuleHeight),
                step: minusAction
            ) {
                Group {
                    if useSymbolGlyphs {
                        Image(systemName: minusLabel)
                    } else {
                        Text(minusLabel)
                    }
                }
                .font(useSymbolGlyphs ? .body.weight(.semibold) : .caption2.weight(.bold))
                .frame(minWidth: 44, minHeight: 44)
            }

            Text(centerLabel)
                .font(.caption2)
                .foregroundStyle(GymTheme.textSecondary)
                .frame(maxWidth: .infinity)

            GymRepeatStepButton(
                isDisabled: plusDisabled,
                highlight: GymPressHighlight(side: .trailing, color: GymTheme.surfaceVariant, height: capsuleHeight),
                step: plusAction
            ) {
                Group {
                    if useSymbolGlyphs {
                        Image(systemName: plusLabel)
                    } else {
                        Text(plusLabel)
                    }
                }
                .font(useSymbolGlyphs ? .body.weight(.semibold) : .caption2.weight(.bold))
                .frame(minWidth: 44, minHeight: 44)
            }
        }
        .foregroundStyle(GymTheme.primary)
        .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 10 : 0)
        .background(alignment: .center) {
            Capsule().fill(GymTheme.surface).frame(height: capsuleHeight)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityValue(accessibilityValueText)
        .accessibilityAdjustableAction { direction in
            guard !(minusDisabled && plusDisabled) else { return }
            adjustableAction(direction)
        }
    }
}

/// Rep stepping shared by every reps capsule: never below 1, never above the
/// same cap the stores validate (`ActiveWorkoutStore.maximumReps`, like Android).
enum GymRepsStep {
    static let minimum = 1
    static let maximum = ActiveWorkoutStore.maximumReps

    static func canStepDown(_ reps: Int) -> Bool { reps > minimum }
    static func canStepUp(_ reps: Int) -> Bool { reps < maximum }
    static func steppedDown(_ reps: Int) -> Int { max(minimum, reps - 1) }
    static func steppedUp(_ reps: Int) -> Int { min(maximum, reps + 1) }
}

/// The step shown for a weight direction that cannot move: the default 2.5 kg, or
/// the smallest gap between a machine's allowed weights. Non-finite or
/// non-positive gaps (duplicates, unsorted lists) are ignored.
func gymNominalWeightStep(allowedWeights: [Double]) -> Double {
    guard allowedWeights.count >= 2 else { return 2.5 }
    let gaps = zip(allowedWeights, allowedWeights.dropFirst())
        .map { $1 - $0 }
        .filter { $0.isFinite && $0 > 0 }
    return gaps.min() ?? 2.5
}

/// "−2,5   вес   +2,5" capsule: honors a machine's allowed weights and shows
/// the nominal step even when that direction is blocked.
struct GymWeightStepCapsule: View {
    @Binding var weight: Double
    var allowedWeights: [Double] = []
    var disabled = false

    /// One step, computed from the current weight at call time so hold-to-repeat
    /// never replays a stale value.
    private func step(_ direction: Int) {
        weight = TrainingTools.stepWeight(weight, direction: direction, allowed: allowedWeights)
    }

    var body: some View {
        // Nominal step shown even when that direction is blocked (e.g. at
        // 0 kg or at the machine's lowest stop): the default 2.5 kg
        // increment, or the smallest gap between the machine's allowed
        // weights when it has one.
        let nominalStep = gymNominalWeightStep(allowedWeights: allowedWeights)
        let minusWeight = TrainingTools.stepWeight(weight, direction: -1, allowed: allowedWeights)
        let minusCanMove = minusWeight != weight
        let minusDelta = minusCanMove ? abs(minusWeight - weight) : nominalStep
        let plusWeight = TrainingTools.stepWeight(weight, direction: 1, allowed: allowedWeights)
        let plusCanMove = plusWeight != weight
        let plusDelta = plusCanMove ? abs(plusWeight - weight) : nominalStep
        let minusText = minusDelta.formatted(.number.locale(gymAppLocale()))
        let plusText = plusDelta.formatted(.number.locale(gymAppLocale()))

        return GymStepCapsule(
            minusLabel: "−" + minusText,
            minusDisabled: disabled || !minusCanMove,
            minusAction: { step(-1) },
            centerLabel: gymText("weight", "вага", "вес", languageCode: gymCurrentLanguageCode()),
            plusLabel: "+" + plusText,
            plusDisabled: disabled || !plusCanMove,
            plusAction: { step(1) },
            accessibilityLabelText: gymText("Weight", "Вага", "Вес", languageCode: gymCurrentLanguageCode()),
            accessibilityValueText: "\(weight.formatted(.number.locale(gymAppLocale()))) \(gymLocalized("kg"))",
            adjustableAction: { direction in
                switch direction {
                case .increment: if plusCanMove { step(1) }
                case .decrement: if minusCanMove { step(-1) }
                @unknown default: break
                }
            }
        )
    }
}

/// "−   повт.   +" capsule for reps.
struct GymRepsStepCapsule: View {
    @Binding var reps: Int
    var disabled = false

    var body: some View {
        GymStepCapsule(
            minusLabel: "minus",
            minusDisabled: disabled || !GymRepsStep.canStepDown(reps),
            minusAction: { reps = GymRepsStep.steppedDown(reps) },
            centerLabel: gymText("reps", "повт.", "повт.", languageCode: gymCurrentLanguageCode()),
            plusLabel: "plus",
            plusDisabled: disabled || !GymRepsStep.canStepUp(reps),
            plusAction: { reps = GymRepsStep.steppedUp(reps) },
            accessibilityLabelText: gymText("Reps", "Повторення", "Повторы", languageCode: gymCurrentLanguageCode()),
            accessibilityValueText: reps.formatted(.number.locale(gymAppLocale())),
            useSymbolGlyphs: true,
            adjustableAction: { direction in
                switch direction {
                case .increment: reps = GymRepsStep.steppedUp(reps)
                case .decrement: reps = GymRepsStep.steppedDown(reps)
                @unknown default: break
                }
            }
        )
    }
}

// MARK: - Shared set editor

/// Height of every capsule in the set editor; the trash target beside them is the
/// same 44pt.
let gymSetEditorCapsuleHeight: CGFloat = 44

/// Step targets for a weight capsule: honors a machine's allowed weights (empty
/// means the default 2.5 kg) and keeps the nominal step visible for a blocked
/// direction.
func gymWeightStepTargets(
    weight: Double,
    allowedWeights: [Double]
) -> (minus: Double, minusDelta: Double, plus: Double, plusDelta: Double) {
    let nominalStep = gymNominalWeightStep(allowedWeights: allowedWeights)
    let minus = TrainingTools.stepWeight(weight, direction: -1, allowed: allowedWeights)
    let plus = TrainingTools.stepWeight(weight, direction: 1, allowed: allowedWeights)
    return (
        minus,
        minus != weight ? abs(minus - weight) : nominalStep,
        plus,
        plus != weight ? abs(plus - weight) : nominalStep
    )
}

/// Trash button with a 44pt target and error tint, named for VoiceOver.
struct GymSetDeleteButton: View {
    let accessibilityLabelText: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "trash")
                .font(.body.weight(.semibold))
                .foregroundStyle(GymTheme.error.opacity(disabled ? 0.38 : 1))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(GymPressableStyle())
        .disabled(disabled)
        .accessibilityLabel(accessibilityLabelText)
    }
}

/// The one set editor: a `− 12 kg +` weight capsule and a `− 4 +` reps capsule of
/// equal size and fill, side by side (stacked at accessibility text sizes), with
/// an optional trash button at the end. The weight value is tappable for keyboard
/// entry; stepping follows `allowedWeights` (empty = 2.5 kg). Used by the active
/// workout's upcoming sets and the saved workout's set editor.
struct GymSetEditorCapsules: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var weightFieldFocused: Bool
    @FocusState private var repsFieldFocused: Bool

    let position: Int
    @Binding var weight: Double
    @Binding var reps: Int
    var allowedWeights: [Double] = []
    var disabled = false
    /// Parent-driven focus (the active screen's keyboard Done bar) and its report.
    var externalWeightFocus = false
    var onWeightFocusChange: ((Bool) -> Void)?
    var externalRepsFocus = false
    var onRepsFocusChange: ((Bool) -> Void)?
    var deleteAccessibilityLabel: String?
    var onDelete: (() -> Void)?
    /// Error border on the weight / reps capsule (plan-editor start validation).
    var weightInvalid = false
    var repsInvalid = false

    var body: some View {
        HStack(spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 8) { weightCapsule; repsCapsule }
            } else {
                // The weight capsule carries "102.5 kg" next to the step buttons,
                // so it gets ~1.4x the reps capsule's width at the same height.
                GymWeightedRow(weights: [1.4, 1], spacing: 8) { weightCapsule; repsCapsule }
            }
            if let onDelete, let deleteAccessibilityLabel {
                GymSetDeleteButton(
                    accessibilityLabelText: deleteAccessibilityLabel,
                    disabled: disabled,
                    action: onDelete
                )
            }
        }
        .onChange(of: weightFieldFocused) { _, focused in onWeightFocusChange?(focused) }
        .onChange(of: externalWeightFocus) { _, focused in
            if weightFieldFocused != focused { weightFieldFocused = focused }
        }
        .onChange(of: repsFieldFocused) { _, focused in onRepsFocusChange?(focused) }
        .onChange(of: externalRepsFocus) { _, focused in
            if repsFieldFocused != focused { repsFieldFocused = focused }
        }
    }

    /// Long values ("102.5") shrink a little instead of clipping in the
    /// narrower weight capsule on small phones.
    private var weightValueFontSize: CGFloat {
        let characters = weight.formatted(
            .number.locale(gymAppLocale()).precision(.fractionLength(0 ... 2))
        ).count
        switch characters {
        case ...4: return 17
        case 5: return 15
        default: return 13
        }
    }

    private var weightCapsule: some View {
        let targets = gymWeightStepTargets(weight: weight, allowedWeights: allowedWeights)
        let kg = gymLocalized("kg")
        let minusText = targets.minusDelta.formatted(.number.locale(gymAppLocale()))
        let plusText = targets.plusDelta.formatted(.number.locale(gymAppLocale()))
        let minusCanMove = targets.minus != weight
        let plusCanMove = targets.plus != weight
        return GymSetValueCapsule(
            minusSystemImage: "minus",
            minusDisabled: disabled || !minusCanMove,
            minusAction: { weight = gymWeightStepTargets(weight: weight, allowedWeights: allowedWeights).minus },
            minusAccessibilityLabel: gymText(
                "Decrease weight by \(minusText) \(kg)",
                "Зменшити вагу на \(minusText) \(kg)",
                "Уменьшить вес на \(minusText) \(kg)",
                languageCode: gymCurrentLanguageCode()
            ),
            plusSystemImage: "plus",
            plusDisabled: disabled || !plusCanMove,
            plusAction: { weight = gymWeightStepTargets(weight: weight, allowedWeights: allowedWeights).plus },
            plusAccessibilityLabel: gymText(
                "Increase weight by \(plusText) \(kg)",
                "Збільшити вагу на \(plusText) \(kg)",
                "Увеличить вес на \(plusText) \(kg)",
                languageCode: gymCurrentLanguageCode()
            ),
            isInvalid: weightInvalid
        ) {
            HStack(spacing: 3) {
                GymNumberTextField(
                    value: $weight,
                    isFocused: weightFieldFocused,
                    format: GymWeightFieldFormat(languageCode: gymCurrentLanguageCode()).format,
                    parse: GymWeightFieldFormat.parse
                )
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .gymScaledFont(size: weightValueFontSize, weight: .semibold, monospacedDigit: true, maxScale: 1.6)
                .foregroundStyle(GymTheme.textPrimary)
                .focused($weightFieldFocused)
                .gymWeightFieldEditing(isFocused: weightFieldFocused)
                .fixedSize()
                .disabled(disabled)
                .accessibilityLabel(
                    gymText(
                        "Weight for set \(position + 1), kg",
                        "Вага для підходу \(position + 1), кг",
                        "Вес для подхода \(position + 1), кг",
                        languageCode: gymCurrentLanguageCode()
                    )
                )
                Text(kg)
                    .font(weightValueFontSize < 17 ? .caption2 : .footnote)
                    .foregroundStyle(GymTheme.textSecondary)
                    .lineLimit(1)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .onTapGesture { if !disabled { weightFieldFocused = true } }
        }
    }

    private var repsCapsule: some View {
        GymSetValueCapsule(
            minusSystemImage: "minus",
            minusDisabled: disabled || !GymRepsStep.canStepDown(reps),
            minusAction: { reps = GymRepsStep.steppedDown(reps) },
            minusAccessibilityLabel: gymText(
                "Decrease reps", "Зменшити повторення", "Уменьшить повторения",
                languageCode: gymCurrentLanguageCode()
            ),
            plusSystemImage: "plus",
            plusDisabled: disabled || !GymRepsStep.canStepUp(reps),
            plusAction: { reps = GymRepsStep.steppedUp(reps) },
            plusAccessibilityLabel: gymText(
                "Increase reps", "Збільшити повторення", "Увеличить повторения",
                languageCode: gymCurrentLanguageCode()
            ),
            isInvalid: repsInvalid
        ) {
            GymNumberTextField(
                value: $reps,
                isFocused: repsFieldFocused,
                format: GymRepsFieldFormat(languageCode: gymCurrentLanguageCode()).format,
                parse: GymRepsFieldFormat.parse
            )
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .gymScaledFont(size: 17, weight: .semibold, monospacedDigit: true, maxScale: 1.6)
                .foregroundStyle(GymTheme.textPrimary)
                .focused($repsFieldFocused)
                .gymRepsFieldEditing(isFocused: repsFieldFocused)
                .fixedSize()
                .disabled(disabled)
                .accessibilityLabel(
                    gymText(
                        "Repetitions for set \(position + 1)",
                        "Повторення для підходу \(position + 1)",
                        "Повторения для подхода \(position + 1)",
                        languageCode: gymCurrentLanguageCode()
                    )
                )
                .frame(minWidth: 28, minHeight: gymSetEditorCapsuleHeight)
                .contentShape(Rectangle())
                .onTapGesture { if !disabled { repsFieldFocused = true } }
        }
    }
}

/// Horizontal stack that splits its width between subviews in fixed ratios
/// (every child proposed `weight / total` of the free width).
struct GymWeightedRow: Layout {
    let weights: [CGFloat]
    var spacing: CGFloat = 8

    init(weights: [CGFloat], spacing: CGFloat = 8) {
        self.weights = weights
        self.spacing = spacing
    }

    private func widths(for subviews: Subviews, total: CGFloat) -> [CGFloat] {
        let count = CGFloat(subviews.count)
        let free = max(0, total - spacing * max(0, count - 1))
        let weightSum = subviews.indices.reduce(CGFloat(0)) { $0 + (weights.indices.contains($1) ? weights[$1] : 1) }
        return subviews.indices.map { index in
            free * (weights.indices.contains(index) ? weights[index] : 1) / max(weightSum, 0.001)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.width.map { $0.isFinite ? $0 : 320 } ?? 240
        let columnWidths = widths(for: subviews, total: total)
        let height = zip(subviews, columnWidths).map {
            $0.sizeThatFits(ProposedViewSize(width: $1, height: proposal.height)).height
        }.max() ?? 0
        return CGSize(width: total, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let columnWidths = widths(for: subviews, total: bounds.width)
        var x = bounds.minX
        for (subview, width) in zip(subviews, columnWidths) {
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: width, height: bounds.height)
            )
            x += width + spacing
        }
    }
}

/// Step-button width rule shared by the set-editor capsules (same as Android
/// `SetValueCapsule`): buttons are 36pt and narrow down to 28pt only when the
/// value content needs the room.
enum GymSetValueCapsuleMetrics {
    static let minStepWidth: CGFloat = 28
    static let maxStepWidth: CGFloat = 36

    /// Widest the value content may measure: capsule minus two minimum buttons.
    static func maxContentWidth(capsuleWidth: CGFloat) -> CGFloat {
        max(0, capsuleWidth - 2 * minStepWidth)
    }

    /// Width of each step button: half of the space the content leaves free,
    /// clamped to 28...36.
    static func stepWidth(capsuleWidth: CGFloat, contentWidth: CGFloat) -> CGFloat {
        min(maxStepWidth, max(minStepWidth, (capsuleWidth - contentWidth) / 2))
    }
}

/// Lays out minus button, value content and plus button. The content is
/// measured first (up to capsule - 2x28), then the buttons take
/// `GymSetValueCapsuleMetrics.stepWidth`; the content stays centered.
private struct GymSetValueCapsuleLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 3 else { return .zero }
        let total = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        let value = subviews[1].sizeThatFits(
            ProposedViewSize(width: total.map(GymSetValueCapsuleMetrics.maxContentWidth), height: nil)
        )
        let width = total ?? (2 * GymSetValueCapsuleMetrics.maxStepWidth + value.width)
        return CGSize(width: width, height: max(gymSetEditorCapsuleHeight, value.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let width = bounds.width
        let value = subviews[1].sizeThatFits(
            ProposedViewSize(width: GymSetValueCapsuleMetrics.maxContentWidth(capsuleWidth: width), height: nil)
        )
        let step = GymSetValueCapsuleMetrics.stepWidth(capsuleWidth: width, contentWidth: value.width)
        let stepProposal = ProposedViewSize(width: step, height: bounds.height)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading, proposal: stepProposal)
        subviews[1].place(
            at: CGPoint(x: bounds.minX + step + (width - 2 * step - value.width) / 2, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: value.width, height: nil)
        )
        subviews[2].place(at: CGPoint(x: bounds.maxX - step, y: bounds.minY), anchor: .topLeading, proposal: stepProposal)
    }
}

/// One capsule of the set editor: step button, centered value content, step
/// button. 44pt tall, fully rounded, shared fill.
private struct GymSetValueCapsule<Center: View>: View {
    let minusSystemImage: String
    let minusDisabled: Bool
    let minusAction: () -> Void
    let minusAccessibilityLabel: String
    let plusSystemImage: String
    let plusDisabled: Bool
    let plusAction: () -> Void
    let plusAccessibilityLabel: String
    /// Draws the error border (start validation points at this value).
    var isInvalid = false
    @ViewBuilder let center: () -> Center

    var body: some View {
        GymSetValueCapsuleLayout {
            stepButton(
                side: .leading,
                systemImage: minusSystemImage,
                disabled: minusDisabled,
                label: minusAccessibilityLabel,
                action: minusAction
            )
            center()
            stepButton(
                side: .trailing,
                systemImage: plusSystemImage,
                disabled: plusDisabled,
                label: plusAccessibilityLabel,
                action: plusAction
            )
        }
        .frame(maxWidth: .infinity, minHeight: gymSetEditorCapsuleHeight)
        .background(
            Capsule()
                .fill(GymTheme.surfaceVariant)
                .overlay(
                    Capsule().strokeBorder(
                        isInvalid ? GymTheme.error : GymTheme.outlineSoft,
                        lineWidth: isInvalid ? 2 : GymTheme.hairlineWidth
                    )
                )
        )
    }

    private func stepButton(
        side: GymPressHighlight.Side,
        systemImage: String,
        disabled: Bool,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        // The capsule is already `surfaceVariant`, so the pressed half gets a primary wash.
        GymRepeatStepButton(
            isDisabled: disabled,
            highlight: GymPressHighlight(
                side: side, color: GymTheme.primary.opacity(0.14), height: gymSetEditorCapsuleHeight, inset: 2
            ),
            step: action
        ) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(GymTheme.primary.opacity(disabled ? 0.38 : 1))
                .frame(maxWidth: .infinity, minHeight: gymSetEditorCapsuleHeight, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}

/// Inline editor for one saved set: the shared capsule editor (with the trash
/// button when deletion is allowed) and a primary action ("Save") under it. Holds
/// the draft values locally and re-syncs when the stored set changes underneath it.
struct GymSetStepperEditor: View {
    @State private var weight: Double
    @State private var reps: Int

    let position: Int
    let storedWeight: Double
    let storedReps: Int
    var allowedWeights: [Double] = []
    var disabled = false
    let actionTitle: String
    let actionAccessibilityLabel: String
    var deleteAccessibilityLabel: String?
    var onDelete: (() -> Void)?
    let onSave: (Double, Int) -> Void

    init(
        position: Int,
        storedWeight: Double,
        storedReps: Int,
        allowedWeights: [Double] = [],
        disabled: Bool = false,
        actionTitle: String,
        actionAccessibilityLabel: String,
        deleteAccessibilityLabel: String? = nil,
        onDelete: (() -> Void)? = nil,
        onSave: @escaping (Double, Int) -> Void
    ) {
        self.position = position
        self.storedWeight = storedWeight
        self.storedReps = storedReps
        self.allowedWeights = allowedWeights
        self.disabled = disabled
        self.actionTitle = actionTitle
        self.actionAccessibilityLabel = actionAccessibilityLabel
        self.deleteAccessibilityLabel = deleteAccessibilityLabel
        self.onDelete = onDelete
        self.onSave = onSave
        _weight = State(initialValue: storedWeight)
        _reps = State(initialValue: storedReps)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GymSetEditorCapsules(
                position: position,
                weight: $weight,
                reps: $reps,
                allowedWeights: allowedWeights,
                disabled: disabled,
                deleteAccessibilityLabel: deleteAccessibilityLabel,
                onDelete: onDelete
            )

            Button {
                onSave(weight, reps)
            } label: {
                Text(actionTitle)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(GymPrimaryButtonStyle())
            .disabled(disabled || !workoutDetailCanSaveSet(weight: weight, reps: reps))
            .accessibilityLabel(actionAccessibilityLabel)
        }
        .onChange(of: storedWeight) { _, newValue in weight = newValue }
        .onChange(of: storedReps) { _, newValue in reps = newValue }
    }
}
