import AppKit

// All motion here is visual. Gesture values and triggers go straight to audio.
struct Feedback {
    struct Change {
        let previous: Int
        let value: Int
        let start: Double
    }
    var numbers = [Action:Change]()
    var pointer: CGPoint?
    var until = 0.0
    var reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    func isMoving(_ time:Double)->Bool {
        !reduced && time<until
    }
}
