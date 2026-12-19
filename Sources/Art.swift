import AppKit
import CoreText

extension NSColor {
    convenience init(_ rgb: Int) {
        self.init(srgbRed: Double(rgb >> 16)/255, green: Double((rgb >> 8)&255)/255,
                  blue: Double(rgb&255)/255, alpha: 1)
    }
    func alpha(_ a: Double) -> NSColor { withAlphaComponent(a) }
}
let paper=NSColor(0xf7f7f5), white=NSColor.white
let black=NSColor(0x20211f), muted=NSColor(0x62645f), secondary=NSColor(0x484a46)
let face=NSColor(0xefefec), grid=NSColor(0xd7d8d3), edge=NSColor(0xc9cbc5)
let accent=NSColor(0x2249cf), wash=NSColor(0xe4ebff), hot=NSColor(0xef521f)
let selectedPaper=NSColor(0xf2f5ff), pressedFace=NSColor(0xe5e6e2)
let inactiveTrack=NSColor(0xd0d2cc)

// AppKit coordinates are points. Snap opposite edges independently so
// adjacent columns meet at the same device pixel, even during resizes.
func snap(_ x:Double)->Double {
    guard let c=NSGraphicsContext.current?.cgContext else {return x.rounded()}
    let s=abs(c.ctm.a)
    return s>0 ? (x*s).rounded()/s:x.rounded()
}
extension CGRect {
    var aligned:CGRect {
        let a=snap(minX),b=snap(minY)
        return CGRect(x:a,y:b,width:snap(maxX)-a,height:snap(maxY)-b)
    }
    func height(_ h:Double)->CGRect {
        CGRect(x:minX,y:midY-h*0.5,width:width,height:h).aligned
    }
    func column(_ n:Int,of count:Int,gap:Double)->CGRect {
        let w=(width+gap)/Double(count)
        return CGRect(x:minX+w*Double(n),y:minY,width:w-gap,height:height).aligned
    }
}
func box(_ r: CGRect, _ c: NSColor, _ radius: Double = 0) {
    c.setFill()
    if radius == 0 { r.fill() }
    else { NSBezierPath(roundedRect:r,xRadius:radius,yRadius:radius).fill() }
}
func dot(_ p: CGPoint, _ r: Double, _ c: NSColor) {
    c.setFill()
    NSBezierPath(ovalIn:CGRect(x:p.x-r,y:p.y-r,width:r*2,height:r*2)).fill()
}
// Shape once for both measurement and drawing. The upper and lower edges of
// the visible letters are different from AppKit's line fragment bounds.
private final class Typeset {
    struct Run {
        let line:CTLine
        let width:Double
        let baseline:Double
    }
    static let shared=Typeset()
    struct Face:Hashable {let size:Double;let strong,mono,digits:Bool}
    struct Key:Hashable {let text:String;let face:Face}
    var cache=[Key:Run]()
    var fonts=[Face:NSFont]()
    func run(_ text:String,_ size:Double,_ strong:Bool,_ mono:Bool)->Run {
        let digits=mono && text.utf8.allSatisfy {($0>=48 && $0<=57) || $0==45 || $0==46 || $0==43 || $0==37}
        let face=Face(size:size,strong:strong,mono:mono,digits:digits)
        let index=Key(text:text,face:face)
        if let run=cache[index] {return run}
        let weight:NSFont.Weight=strong ? .medium:.regular
        let font=fonts[face] ?? (digits ? NSFont.monospacedDigitSystemFont(ofSize:size,weight:weight):
                                mono ? NSFont.monospacedSystemFont(ofSize:size,weight:weight):
                                NSFont.systemFont(ofSize:size,weight:weight))
        fonts[face]=font
        let attributed=NSAttributedString(string:text,attributes:[
            .font:font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String):true
        ])
        let line=CTLineCreateWithAttributedString(attributed)
        let width=CTLineGetTypographicBounds(line,nil,nil,nil)
        let result=Run(line:line,width:width,baseline:font.capHeight*0.5)
        if cache.count>2400 {cache.removeAll(keepingCapacity:true)}
        cache[index]=result
        return result
    }
}
func measure(_ text:String,_ size:Double=13,_ strong:Bool=false,_ mono:Bool=false)->Double {
    Typeset.shared.run(text,size,strong,mono).width
}
func label(_ text:String,_ x:Double,_ y:Double,_ size:Double=13,_ color:NSColor=black,
           _ strong:Bool=false,_ align:Double=0,_ mono:Bool=false) {
    guard !text.isEmpty,let cg=NSGraphicsContext.current?.cgContext else {return}
    let run=Typeset.shared.run(text,size,strong,mono)
    let origin=snap(x-align*run.width),base=snap(y+run.baseline)
    cg.saveGState()
    cg.setFillColor(color.cgColor)
    cg.translateBy(x:origin,y:base)
    cg.scaleBy(x:1,y:-1)
    cg.textMatrix = .identity
    cg.textPosition = .zero
    CTLineDraw(run.line,cg)
    cg.restoreGState()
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

func outline(_ r:CGRect,_ fill:NSColor,_ stroke:NSColor=edge,_ radius:Double=6) {
    let rect=r.aligned
    box(rect,stroke,radius)
    box(rect.insetBy(dx:1,dy:1),fill,max(0,radius-1))
}

func pen(_ points:[CGPoint],_ color:NSColor,_ width:Double=1.4,closed:Bool=false) {
    let path=NSBezierPath()
    path.move(to:points[0]);for p in points.dropFirst(){path.line(to:p)}
    if closed {path.close()}
    path.lineWidth=width;path.lineCapStyle = .round;path.lineJoinStyle = .round
    color.setStroke();path.stroke()
}
func chevron(_ x:Double,_ y:Double,_ c:NSColor=muted,up:Bool=false) {
    let h:Double=up ? -1:1
    pen([CGPoint(x:x-3.5,y:y-1.5*h),CGPoint(x:x,y:y+1.75*h),CGPoint(x:x+3.5,y:y-1.5*h)],c,1.4)
}
func tickMark(_ x:Double,_ y:Double,_ c:NSColor) {
    pen([CGPoint(x:x-4.5,y:y),CGPoint(x:x-1.6,y:y+3),CGPoint(x:x+4.5,y:y-3.5)],c,1.65)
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

func clipped(_ value:String,width:Double,size:Double,strong:Bool=false,mono:Bool=false)->String {
    if measure(value,size,strong,mono)<=width {return value}
    let ellipsis="…"
    if measure(ellipsis,size,strong,mono)>width {return ""}
    var left=0,right=min(128,value.count)
    while left<right {
        let mid=(left+right+1)/2
        if measure(String(value.prefix(mid))+ellipsis,size,strong,mono)<=width {left=mid}
        else {right=mid-1}
    }
    return String(value.prefix(left))+ellipsis
}
