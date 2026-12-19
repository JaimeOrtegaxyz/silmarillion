import AppKit

// Play the same input sequence for the WAV and the movie. The instrument
// lives in an offscreen view, with a clock driven by rendered samples.
_ = NSApplication.shared
NSApp.appearance = NSAppearance(named: .aqua)

final class PerformanceView: Surface {
    override var now: Double { stillTime ?? 0 }
}

let view = PerformanceView(frame: CGRect(x: 0, y: 0, width: 1180, height: 724))
let m = view.m
let hz = Sound.rate
let fps = 60
let clockRate = Double(hz)
let drop = 7.8
let step = 15.0 / Double(Machine.presets[Pieces.first].tempo)
let length = 43.75
let frames = Int(length * Double(fps))
let video = CommandLine.arguments.contains("--frames")

// Stream the offscreen instrument directly to FFmpeg. The view and the
// system pointer provide every pixel, even on a machine with no demo assets.
let canvas = CGContext(
    data: nil, width: 2360, height: 1448, bitsPerComponent: 8,
    bytesPerRow: 2360 * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue)!
canvas.translateBy(x: 0, y: CGFloat(canvas.height))
canvas.scaleBy(x: 2, y: -2)
let context = NSGraphicsContext(cgContext: canvas, flipped: true)
let hand = NSCursor.pointingHand
func draw(_ pointer: CGPoint?, output: Bool) throws {
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = context
    view.draw(view.bounds)
    guard output else { return }
    if let pointer {
        let scale = 4.0
        let rect = CGRect(
            x: pointer.x - hand.hotSpot.x * scale,
            y: pointer.y - hand.hotSpot.y * scale,
            width: hand.image.size.width * scale, height: hand.image.size.height * scale)
        hand.image.draw(
            in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
    canvas.flush()
    let data = Data(bytesNoCopy: canvas.data!, count: canvas.bytesPerRow * canvas.height, deallocator: .none)
    try FileHandle.standardOutput.write(contentsOf: data)
}

// Notes, trackpad paths and edits are scheduled on the audio timeline.
// Human timing offsets are independent of both playback and render speeds.
struct Moment { let time: Double, run: () -> Void }
struct Touch {
    let tag: Int
    let pad: Int
    let begin: Double, end: Double
    let points: [(Double, Double, Double)]
    func sample(_ t: Double) -> (Double, Double) {
        let u = max(0, min(1, (t - begin) / (end - begin)))
        for i in 1..<points.count where u <= points[i].0 {
            let a = points[i - 1]
            let b = points[i]
            let k = (u - a.0) / (b.0 - a.0)
            let f = k * k * (3 - 2 * k)
            return (a.1 + (b.1 - a.1) * f, a.2 + (b.2 - a.2) * f)
        }
        return (points.last!.1, points.last!.2)
    }
}
var moments = [Moment]()
var touches = [Touch]()
var mouse = CGPoint(x: 590, y: 362)
func at(_ seconds: Double, _ handler: @escaping () -> Void) { moments.append(Moment(time: seconds, run: handler)) }
func playStroke(_ when: Double, _ duration: Double, _ pad: Int, _ poses: [(Double, Double, Double)]) {
    precondition(duration > 0 && poses.first?.0 == 0 && poses.last?.0 == 1)
    let t = Touch(tag: touches.count, pad: pad, begin: when, end: when + duration, points: poses)
    touches.append(t)
    at(when) {
        precondition(view.track, "A finger needs Trackpad")
        let (x, y) = t.sample(when)
        view.select(pad)
        m.start(t.tag, pad, x, y, when)
    }
    at(t.end) { m.end(t.tag) }
}
func hit(_ time: Double, _ pad: Int, _ degree: Int, _ force: Double, _ duration: Double = 0.136) {
    let x = (Double(degree) + 0.5) / 8
    let drift = 0.008 * sin(time * 12.81)
    playStroke(
        time, duration, pad, [(0, x + drift, force), (0.42, x, force + 0.018), (1, x - drift, force - 0.033)])
}
func gesture(_ when: Double, _ n: Double, _ pad: Int, _ poses: [(Double, Double, Double)]) {
    playStroke(drop + when * step, n * step, pad, poses)
}
func tap(_ when: Double, _ pad: Int, _ degree: Int, _ force: Double, _ n: Double = 1.13) {
    hit(drop + when * step, pad, degree, force, n * step)
}
func key(_ text: String, _ code: UInt16 = 0) {
    for state in [NSEvent.EventType.keyDown, .keyUp] {
        let e = NSEvent.keyEvent(
            with: state, location: .zero, modifierFlags: [], timestamp: view.now, windowNumber: 0,
            context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
        if state == .keyDown { view.keyDown(with: e) } else { view.keyUp(with: e) }
    }
}
func holdSlice(_ position: Double, _ n: Double) {
    at(drop + step * position) { m.freeze(true) }
    at(drop + step * (position + n)) { m.freeze(false) }
}
func point(_ kind: NSEvent.EventType, _ p: CGPoint) {
    let e = NSEvent.mouseEvent(
        with: kind, location: view.convert(p, to: nil), modifierFlags: [], timestamp: view.now,
        windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1, pressure: kind == .leftMouseDown ? 1 : 0)!
    switch kind {
    case .leftMouseDown: view.mouseDown(with: e)
    case .leftMouseUp: view.mouseUp(with: e)
    default: view.mouseMoved(with: e)
    }
}
func click(_ seconds: Double, _ target: Action?, _ select: Bool = false, _ length: Double = 0.106) {
    at(seconds) {
        if let target { precondition(view.find(mouse)?.action == target, "Missed \(target) at \(mouse)") }
        if select { precondition(view.picker?.index(at: mouse) == 0) }
        point(.leftMouseDown, mouse)
    }
    at(seconds + length) {
        point(.leftMouseUp, mouse)
        if select { precondition(m.name == "Inlet" && m.chain) }
    }
}
struct MouseTravel {
    let start: Double, end: Double
    let a, b, c, d: CGPoint
    func pose(_ seconds: Double) -> CGPoint {
        let u = min(1, max(0, (seconds - start) / (end - start)))
        let f = 1.0 - pow(1 - u, 3.25) * (1 + 3.25 * u)
        let v = 1 - f
        return CGPoint(
            x: a.x * v * v * v + 3 * b.x * f * v * v + 3 * c.x * f * f * v + d.x * f * f * f,
            y: a.y * v * v * v + 3 * b.y * f * v * v + 3 * c.y * f * f * v + d.y * f * f * f)
    }
}
var movements = [MouseTravel]()
func movePointer(
    _ from: Double, _ to: Double, _ p1: (Double, Double), _ p2: (Double, Double), _ p3: (Double, Double)
) {
    func p(_ a: (Double, Double)) -> CGPoint { CGPoint(x: a.0, y: a.1) }
    let t = MouseTravel(start: from, end: to, a: movements.last?.d ?? mouse, b: p(p1), c: p(p2), d: p(p3))
    movements.append(t)
}

// Build up a chord on Blue hour. Switch pieces using the actual preset menu.
func prelude() {
    m.load(Pieces.first + 1)
    precondition(m.name == "Blue hour")
    m.setChain(false)
    view.rowKeys = true
    view.trackingMode(true)
    playStroke(
        0.105, 2.961, 0,
        [
            (0, 0.06, 0.29), (0.32, 0.064, 0.72), (0.60, 0.085, 0.60), (0.74, 0.086, 0.21), (0.87, 0.3, 0.58),
            (1, 0.30, 0.12),
        ])
    playStroke(0.56, 2.38, 1, [(0, 0.07, 0.31), (0.41, 0.083, 0.58), (0.71, 0.062, 0.48), (1, 0.043, 0.20)])
    playStroke(1.355, 3.02, 2, [(0, 0.571, 0.27), (0.31, 0.57, 0.76), (0.56, 0.57, 0.44), (1, 0.53, 0.20)])
    playStroke(3.08, 2.74, 0, [(0, 0.451, 0.21), (0.31, 0.42, 0.62), (0.78, 0.463, 0.43), (1, 0.463, 0.21)])
    playStroke(3.23, 2.01, 1, [(0, 0.45, 0.28), (0.62, 0.448, 0.62), (1, 0.429, 0.21)])
    playStroke(4.155, 1.44, 3, [(0, 0.162, 0.34), (0.46, 0.173, 0.46), (1, 0.172, 0.17)])
    at(5.88) { key("", 53) }
    movePointer(5.92, 6.40, (508, 299), (344, 63), (306, 34))
    movePointer(6.41, 6.53, (304, 32), (298, 32), (296, 32))
    click(6.55, .preset)
    movePointer(6.80, 7.099, (301, 44), (324, 59), (332, 71))
    movePointer(7.116, 7.216, (332, 72), (330, 72), (328, 72))
    click(7.256, nil, true, 0.094)
    movePointer(7.392, 7.735, (249, 86), (64, 19), (39, 33))
    click(drop, .play)
    movePointer(8.242, 8.998, (134, 111), (680, 309), (828, 275))
    movePointer(9.02, 9.156, (830, 272), (833, 271), (835, 271))
    click(9.184, .follow)
    movePointer(9.583, 10.24, (891, 209), (982, 45), (997, 34))
    click(10.321, .track)
}

// All beat addresses below are sixteenths relative to the downbeat.
func performance() {
    // A and B. Let Inlet establish itself. A few very light answering strokes.
    tap(50.04, 0, 5, 0.34, 0.87)
    tap(52.10, 0, 4, 0.39)
    tap(55.27, 0, 6, 0.35, 1.38)
    at(drop + 60.83 * step) { key("\t", 48) }
    // C. The bass hangs in the air. The right hand opens a note, the
    // other hand answers. A quick fill takes us back into the break.
    gesture(65.70, 11.54, 3, [(0, 0.064, 0.23), (0.33, 0.066, 0.48), (0.6, 0.092, 0.67), (1, 0.043, 0.22)])
    tap(67.1, 2, 7, 0.50, 1.31)
    tap(70.14, 2, 4, 0.39, 1.13)
    tap(73.02, 2, 2, 0.58, 1.45)
    gesture(
        78, 7.91, 1,
        [(0, 0.686, 0.27), (0.23, 0.693, 0.47), (0.54, 0.614, 0.55), (0.83, 0.53, 0.4), (1, 0.457, 0.24)])
    tap(81.78, 2, 5, 0.43)
    tap(85.12, 2, 2, 0.48)
    tap(88.00, 2, 0, 0.58, 1.26)
    tap(91.01, 0, 5, 0.42, 0.87)
    tap(92.09, 0, 1, 0.63)
    holdSlice(92.48, 2.98)
    // A again. Change the blend and roll density in two rows by hand.
    at(drop + 100.92 * step) { key("b") }
    gesture(
        103.05, 23.8, 0,
        [
            (0, 0.08, 0.49), (0.21, 0.42, 0.31), (0.44, 0.73, 0.51),
            (0.60, 0.82, 0.66), (0.78, 0.54, 0.62), (0.92, 0.65, 0.89), (1, 0.83, 0.91),
        ])
    gesture(
        109.35, 16.05, 2,
        [
            (0, 0.12, 0.51), (0.22, 0.29, 0.48), (0.55, 0.86, 0.52),
            (0.77, 0.91, 0.59), (1, 0.49, 0.45),
        ])
    at(drop + 127.41 * step) { key("b") }
    // D. Answer the lead with a small travelling figure on Wick.
    tap(134.09, 2, 0, 0.35)
    tap(137.13, 2, 4, 0.46, 1.32)
    tap(140.27, 2, 6, 0.39)
    tap(142.13, 2, 7, 0.39)
    tap(149.27, 0, 5, 0.41)
    tap(153.98, 0, 4, 0.53)
    tap(157.29, 0, 7, 0.49, 1.89)
    // Second lap. Solo only the kit, thin it under one finger and wind
    // it back up, then let the other pads return on the next downbeat.
    at(drop + 159.80 * step) {
        precondition(view.selected == 0)
        key("x")
    }
    tap(161.92, 0, 5, 0.42)
    tap(165.84, 0, 6, 0.35, 1.33)
    at(drop + 167.23 * step) { key("p") }
    gesture(167.64, 7.32, 0, [(0, 0.34, 0.14), (0.45, 0.46, 0.29), (0.74, 0.68, 0.60), (1, 0.88, 0.82)])
    at(drop + 175.39 * step) { key("p") }
    at(drop + 175.58 * step) { key("x") }
    tap(180.14, 0, 4, 0.33)
    tap(185.07, 2, 0, 0.24)
    tap(187.27, 2, 2, 0.37)
    tap(190.2, 2, 4, 0.51)
    // B. Pull the rhythm of a slow chord across to the drums, then let go.
    at(drop + 194.09 * step) { key("l") }
    gesture(195.35, 23.46, 3, [(0, 0.62, 0.43), (0.36, 0.45, 0.57), (0.64, 0.35, 0.62), (1, 0.23, 0.49)])
    gesture(
        196.31, 21.51, 0,
        [
            (0, 0.12, 0.11), (0.22, 0.36, 0.29), (0.49, 0.57, 0.94), (0.66, 0.73, 0.81), (0.83, 0.64, 0.4),
            (1, 0.52, 0.14),
        ])
    at(drop + 219.33 * step) { key("l") }
    // C to A. Bloom, draw a fill and bring the full kit back.
    at(drop + 223.05 * step) { key("\t", 48) }
    gesture(224.4, 20.3, 3, [(0, 0.066, 0.23), (0.41, 0.069, 0.78), (0.62, 0.086, 0.6), (1, 0.069, 0.19)])
    tap(226.08, 2, 7, 0.52, 1.43)
    tap(230.11, 2, 4, 0.38, 1.2)
    tap(233.08, 2, 2, 0.54, 1.38)
    tap(241.07, 2, 5, 0.44)
    tap(244.2, 2, 2, 0.5)
    tap(246.04, 2, 0, 0.63)
    tap(248.12, 0, 5, 0.39)
    tap(250.11, 0, 4, 0.38)
    tap(252.10, 0, 1, 0.69, 1.12)
    holdSlice(252.51, 1.1)
    tap(254.11, 0, 5, 0.5, 0.93)
    holdSlice(254.63, 1.08)
    // A last chord over the downbeat. Give the instrument's own space time
    // to decay with the transport stopped and the scope still moving.
    tap(262.2, 2, 0, 0.32)
    tap(265.13, 2, 4, 0.51)
    tap(270.21, 2, 7, 0.57)
    tap(278.15, 0, 5, 0.32)
    tap(283.09, 0, 6, 0.43)
    at(drop + 287.88 * step) { key(" ", 49) }
    tap(288, 0, 0, 0.78, 1.62)
    tap(288.046, 2, 0, 0.53, 1.73)
    tap(288.18, 2, 4, 0.46, 1.66)
    tap(288.29, 2, 7, 0.43, 1.58)
}

view.stillTime = 0
view.feel.reduced = false
try m.sound.enableMemory(seconds: 50)
prelude()
performance()
let schedule = moments.sorted { $0.time < $1.time }
let frameSamples = hz / fps
var audio = [Float]()
audio.reserveCapacity(frames * frameSamples * 2)
var left = [Float](repeating: 0, count: frameSamples)
var right = left
var position = 0
var next = 0
var part = -1
var history = [Int]()
func render(_ count: Int) {
    if count <= 0 { return }
    synthRender(m.sound.core, &left, &right, Int32(count))
    for i in 0..<count {
        audio.append(left[i])
        audio.append(right[i])
    }
    position += count
}
func update(_ time: Double) {
    view.stillTime = time
    if !view.track {
        if let item = movements.last(where: { $0.start <= time }) {
            let p = item.pose(time)
            if mouse != p {
                mouse = p
                point(.mouseMoved, p)
            }
        }
    }
    for t in touches where time >= t.begin && time < t.end {
        if m.gestures[t.tag] != nil {
            let (x, y) = t.sample(time)
            m.move(t.tag, x, y, absolute: (Double(t.pad) + x) / 4)
        }
    }
    m.update(time)
}
try draw(nil, output: false)
for frame in 0..<frames {
    let time = Double(frame) / Double(fps)
    let end = (frame + 1) * frameSamples
    update(time)
    while next < schedule.count {
        let event = schedule[next]
        let n = Int((event.time * clockRate).rounded())
        if n >= end { break }
        render(n - position)
        update(event.time)
        event.run()
        next += 1
        m.update(event.time)
    }
    render(end - position)
    view.stillTime = time
    m.update(time + 1 / Double(fps))
    if m.playing {
        if view.follow {
            let row = m.lanes[view.selected]
            view.page = row.length > 16 ? row.index(Int(m.position), m.origin) / 16 : m.partBar % 4
        }
        if part != m.formIndex {
            part = m.formIndex
            history.append(m.section)
        }
    }
    if view.now > view.noticeUntil { view.notice = "" }
    for pad in 0..<4 {
        let hits = synthHit(m.sound.core, Int32(pad))
        if view.counts[pad] != hits {
            view.last[pad] = time
            view.counts[pad] = hits
        }
    }
    // During an audio-only run, refresh hit targets for the menu and buttons.
    if video || !view.track {
        try autoreleasepool { try draw(view.track ? nil : mouse, output: video) }
    }
}

let events = Event.read(m.sound.core)
precondition(next == schedule.count && history == [0, 1, 2, 0, 3, 0, 1, 2, 0])
precondition(events.filter { $0.kind == .bar }.count == 18 && synthDrops(m.sound.core) == 0)
precondition(audio.count == frames * frameSamples * 2 && audio.allSatisfy { $0.isFinite && abs($0) <= 1 })
precondition(
    !m.playing && !m.repeating && m.gestures.isEmpty && m.chain && view.picker == nil && m.solo == nil
        && !m.lanes[0].voice.muted)

// Ease the ambient tail to silence just before the new preset clears its
// delay buffer. Retain all of Inlet's transients and the room at the close.
func release(_ until: Double, _ duration: Double) {
    let end = Int((until * clockRate).rounded())
    let n = Int((duration * clockRate).rounded())
    for sample in (end - n)..<end {
        let fade = Float(0.5 - 0.5 * cos(Double.pi * Double(end - sample - 1) / Double(n)))
        audio[sample * 2] *= fade
        audio[sample * 2 + 1] *= fade
    }
}
release(7.350, 0.174)
release(length, 0.54)
let take = URL(fileURLWithPath: "build/Inlet/Performance.wav")
try Wave.data(audio).write(to: take, options: .atomic)
