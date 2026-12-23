import Foundation
import WidgetKit

/// What Today's main card shows as the next workout, kept language-independent.
struct TodayWidgetTitle: Codable, Equatable {
    let accountStorageKey: String
    /// Nil when the card names no workout.
    let title: TodayNextTitle?
    let epochDay: Int64
}

/// Writes the home-screen widget's snapshot: debounced, only when the content differs.
@MainActor
final class HomeWidgetPublisher {
    private static let titleKey = "gymapp.home-widget.today-title.v1"

    private let directoryURL: URL?
    private let defaults: UserDefaults
    private let debounce: Duration
    private let reload: () -> Void
    private var pending: Task<Void, Never>?

    init(
        directoryURL: URL? = HomeWidgetStore.containerDirectory(),
        defaults: UserDefaults = .standard,
        debounce: Duration = .milliseconds(500),
        reload: @escaping () -> Void = {
            WidgetCenter.shared.reloadTimelines(ofKind: HomeWidgetStore.widgetKind)
        }
    ) {
        self.directoryURL = directoryURL
        self.defaults = defaults
        self.debounce = debounce
        self.reload = reload
    }

    /// Kept in the app's own defaults (never the shared file) so a launch does not blank the
    /// title before Today has been drawn.
    func noteTitle(_ report: TodayWidgetTitle) {
        guard let data = try? JSONEncoder().encode(report) else { return }
        defaults.set(data, forKey: Self.titleKey)
    }

    func title(accountStorageKey: String) -> TodayWidgetTitle? {
        guard let data = defaults.data(forKey: Self.titleKey),
              let report = try? JSONDecoder().decode(TodayWidgetTitle.self, from: data),
              report.accountStorageKey == accountStorageKey else { return nil }
        return report
    }

    /// Reads the state after the debounce, so a burst of changes writes once.
    /// A nil snapshot means "leave the file alone".
    @discardableResult
    func schedule(_ makeSnapshot: @escaping @MainActor () -> HomeWidgetSnapshot?) -> Task<Void, Never> {
        pending?.cancel()
        let debounce = debounce
        let task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled, let self, let snapshot = makeSnapshot() else { return }
            self.write(snapshot)
        }
        pending = task
        return task
    }

    /// Sign-out, owner switch and deletion: drops any pending write and replaces the old
    /// owner's data now.
    func eraseOwner(language: String) {
        pending?.cancel()
        pending = nil
        defaults.removeObject(forKey: Self.titleKey)
        write(HomeWidgetSnapshot(language: language, week: nil))
    }

    func write(_ snapshot: HomeWidgetSnapshot) {
        guard let directoryURL, HomeWidgetStore.load(directory: directoryURL) != snapshot else { return }
        do {
            try HomeWidgetStore.save(snapshot, directory: directoryURL)
        } catch {
            // Never leave stale data behind: without a file the widget shows the signed-out line.
            HomeWidgetStore.remove(directory: directoryURL)
        }
        reload()
    }
}
