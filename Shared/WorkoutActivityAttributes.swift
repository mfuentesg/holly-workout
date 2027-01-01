import ActivityKit
import Foundation

struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var isPrep: Bool
        var isWork: Bool
        var round: Int
        /// When the current phase ends; the system counts down to it on its own.
        var phaseEnd: Date
        var isPaused: Bool
        var secondsLeft: Int
        /// `Theme.id`; the widget can't read the app's settings.
        var theme: String
    }
}
