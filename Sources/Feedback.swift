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
    var highlight = -1.0
    var lift = 0.0
    var wake = Array(repeating:0.0,count:48)
    var lane = -1
    var previous = -1.0
    var lastDrag = 0.0
    var lastFrame = 0.0
    var until = 0.0
    var reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    mutating func sweep(_ i: Int,_ value: Double,_ time: Double) {
        if lane != i || time-lastDrag>0.25 {
            wake = wake.map { _ in 0 }
            previous = value
        }
        lane = i
        let speed = min(1,abs(value-previous)/max(0.008,time-lastDrag)*0.65)
        let lo = min(value,previous), hi = max(value,previous)
        for j in wake.indices {
            let x=Double(j)/Double(wake.count-1)
            if x>=lo && x<=hi { wake[j] = speed }
        }
        previous=value
        lastDrag=time
        until=time+0.32
    }

    mutating func advance(_ time: Double,_ hover: Action?) -> Bool {
        let dt = min(0.05,max(0,time-lastFrame))
        lastFrame=time
        let oldLift = lift, oldFocus = highlight
        if case .step(_,let j) = hover, !reduced {
            if lift<0.01 { highlight=Double(j%16) }
            highlight += (Double(j%16)-highlight)*(1-exp(-dt*42))
            lift += (1-lift)*(1-exp(-dt*30))
        } else { lift *= exp(-dt*28) }
        if time<until {
            for j in wake.indices { wake[j] *= exp(-dt*20) }
        } else if lane != -1 { lane = -1 }
        return !reduced && (time<until || abs(oldLift-lift)>0.001 || (lift>0.01 && abs(highlight-oldFocus)>0.001))
    }
}
