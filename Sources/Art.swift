import AppKit

extension NSColor {
    convenience init(_ rgb: Int) {
        self.init(srgbRed: Double(rgb >> 16)/255, green: Double((rgb >> 8)&255)/255,
                  blue: Double(rgb&255)/255, alpha: 1)
    }
    func alpha(_ a: Double) -> NSColor { withAlphaComponent(a) }
}
let paper = NSColor(0xf7f7f4), black = NSColor(0x20211f), muted = NSColor(0x616560)
let face = NSColor(0xecece8), grid = NSColor(0xced0c9), white = NSColor.white
let accent = NSColor(0x1f45ce), wash = NSColor(0xe6ebfa), hot = NSColor(0xed5324)
func box(_ r: CGRect, _ c: NSColor, _ radius: Double = 0) {
    c.setFill()
    if radius == 0 { r.fill() }
    else { NSBezierPath(roundedRect:r,xRadius:radius,yRadius:radius).fill() }
}
func frameBox(_ r: CGRect,_ fill: NSColor = white,_ border: NSColor = black,_ width: Double = 1) {
    box(r,border)
    box(r.insetBy(dx:width,dy:width),fill)
}
func dot(_ p: CGPoint, _ r: Double, _ c: NSColor) {
    c.setFill()
    NSBezierPath(ovalIn:CGRect(x:p.x-r,y:p.y-r,width:r*2,height:r*2)).fill()
}
func label(_ text: String,_ x: Double,_ y: Double,_ size: Double = 13,_ color: NSColor = black,
           _ bold: Bool = false,_ align: Double = 0,_ mono: Bool = false) {
    let font = mono ? NSFont.monospacedSystemFont(ofSize:size,weight:bold ? .semibold:.regular) :
        NSFont.systemFont(ofSize:size,weight:bold ? .semibold:.regular)
    let a: [NSAttributedString.Key:Any] = [.font:font,.foregroundColor:color]
    let s = text.size(withAttributes:a)
    text.draw(at:CGPoint(x:(x-align*s.width).rounded(),y:(y-s.height/2).rounded()),withAttributes:a)
}
func polygon(_ points: [CGPoint],_ color: NSColor) {
    let p = NSBezierPath()
    p.move(to:points[0])
    for v in points.dropFirst() { p.line(to:v) }
    p.close()
    color.setFill()
    p.fill()
}
// The app mark uses the same short and long marks as the rhythm editor.
func emblem(_ cg: CGContext,_ p: CGPoint,_ scale: Double,_ color: NSColor) {
    cg.saveGState()
    cg.translateBy(x:p.x,y:p.y)
    cg.scaleBy(x:scale,y:scale)
    for (i,pair) in [(-9,11),(-12,12),(-13,9),(-10,8),(-6,9),(-3,9),(-1,11),(1,12),(2,10)].enumerated() {
        let x = Double(i*3)-12
        box(CGRect(x:x-1.1,y:Double(pair.0),width:2.2,height:Double(pair.1)),color,0.7)
    }
    cg.restoreGState()
}

func outline(_ r: CGRect,_ fill: NSColor,_ stroke: NSColor = grid,_ radius: Double = 5) {
    box(r,stroke,radius)
    box(r.insetBy(dx:1,dy:1),fill,max(0,radius-1))
}

func chevron(_ x: Double,_ y: Double,_ c: NSColor = muted) {
    let path=NSBezierPath()
    path.move(to:CGPoint(x:x-3.5,y:y-1.5))
    path.line(to:CGPoint(x:x,y:y+1.5))
    path.line(to:CGPoint(x:x+3.5,y:y-1.5))
    path.lineWidth=1.4
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    c.setStroke()
    path.stroke()
}

// Render a dry strike with the instrument itself. Reuse peaks until one of
// the parameters that shapes the sound actually changes.
final class Waveform {
    private static let queue=DispatchQueue(label:"Silmarillion.Waveforms",qos:.userInitiated)
    private var inFlight=false
    private var pending:(()->Void)?
    var key = [Int]()
    weak var lastClip:AudioClip?
    var peaks = [CGPoint.zero]
    var duration = 1.0
    func update(_ i: Int,_ lane: Lane,_ machine: Machine,_ owner:Surface) {
        let v = lane.voice
        if lane.instrument(i) == .sample, let clip=machine.clips[i] {
            if clip !== lastClip || key != [-1] {
                lastClip=clip; key=[-1]; peaks=clip.peaks; duration=clip.seconds
            }
            return
        }
        let type=lane.instrument(i).rawValue
        var next=[Int(lane.tone*40),Int(v.tail*40),machine.root,machine.scale,
                  machine.groove.transpose,machine.degreeShift(machine.section),type,lane.patch.tune,Int(lane.patch.colour*40)]
        if lane.isNative {
            let d=lane.design
            next += [d.attack,d.texture,d.gate,d.drift,d.drive,d.response,d.layer,d.scan,d.window,Double(d.reel.rawValue)].map { Int($0*32) }
            next += [d.play.rawValue,d.harmony.rawValue]
        }
        if next == key { return }
        key=next
        let scale=machine.scale,shift=machine.degreeShift(machine.section)
        let transpose=machine.groove.transpose,root=machine.root
        var dry=lane
        dry.voice.muted=false; dry.voice.gain=0.8; dry.patch.pan=0
        // Keep only the newest request during a continuous drag. AppKit
        // never waits for a full audio preview. Headless captures are exact.
        let job={ Self.render(dry,i,scale,shift,transpose,root,type) }
        if owner.stillTime != nil || owner.window==nil {
            (duration,peaks)=job()
            return
        }
        pending={ [weak self,weak owner] in
            guard let self else {return}
            self.inFlight=true
            Self.queue.async {
                let value=job()
                DispatchQueue.main.async {
                    if self.key==next {
                        (self.duration,self.peaks)=value
                        owner?.needsDisplay=true
                    }
                    self.inFlight=false
                    self.runPending()
                }
            }
        }
        runPending()
    }
    private func runPending() {
        if !inFlight,let work=pending {pending=nil;work()}
    }
    private static func render(_ dry:Lane,_ i:Int,_ scale:Int,_ shift:Int,_ transpose:Int,_ root:Int,_ type:Int)->(Double,[CGPoint]) {
        let preview=Sound()
        preview.setMix(room:0,volume:1)
        preview.sendLane(dry,i,preview:true)
        preview.send(.scale,scale,Double(transpose))
        synthSetForm(preview.core,[0],1,[1,1,1,1],[Int32(shift),0,0,0])
        preview.send(.chord,0,Double(root))
        preview.send(.tap,i,0,dry.tone,1)
        let count=320,stride=dry.isNative ? (dry.design.play.gated ? max(224,Int(900*pow(dry.design.attack,3))):110):[42,48,24,52,56,68,108,86,42][type]
        let duration=Double(stride*count)/48000
        var l = Array(repeating:Float(0),count:stride*count), r = l
        synthRender(preview.core,&l,&r,Int32(l.count))
        let top = max(0.001,l.reduce(Float(0)) { max($0,abs($1)) })
        let peaks = (0..<count).map { j in
            let start = j*stride
            let block = l[start..<(start+stride)]
            return CGPoint(x:CGFloat(block.min()!/top),y:CGFloat(block.max()!/top))
        }
        return (duration,peaks)
    }
}

func clipped(_ value:String,width:Double,size:Double) -> String {
    let attributes:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:size)]
    if value.size(withAttributes:attributes).width <= width { return value }
    var text=String(value.prefix(128))
    while !text.isEmpty && (text+"…").size(withAttributes:attributes).width > width { text.removeLast() }
    return text+"…"
}
