import SwiftUI
import WidgetKit

@main
struct GymAppLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivityWidget()
        GymAppHomeWidget()
    }
}
