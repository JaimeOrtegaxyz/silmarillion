// Render the actual AppKit instrument while a deterministic performance drives
// the same gesture, grid, sample and audio paths as a live session.
import AppKit
import AVFoundation

_ = NSApplication.shared
let rate=Sound.rate, fps=24, width=1180, height=724
let quantum=rate/fps
let surface=Surface(frame:CGRect(x:0,y:0,width:width,height:height))
let m=surface.m
let coreTour=CommandLine.arguments.contains("--sounds")
let root=URL(fileURLWithPath:coreTour ? "build/Soundcheck":"build/Walkthrough")
try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
var audio=[Float]()
var l=[Float](repeating:0,count:quantum),r=l
func choose(_ a:Action,_ n:Int) {
    let item=NSMenuItem()
    item.representedObject=a;item.tag=n
    surface.choose(item)
}
func guide(_ line:String) {
    surface.changed(line)
    surface.noticeUntil=Double.greatestFiniteMagnitude
}
func paint(_ frame:Int) throws {
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width,pixelsHigh:height,bitsPerSample:8,samplesPerPixel:4,
                               hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let graphics=NSGraphicsContext(bitmapImageRep:bitmap)!
    graphics.cgContext.translateBy(x:0,y:CGFloat(height))
    graphics.cgContext.scaleBy(x:1,y:-1)
    
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(cgContext:graphics.cgContext,flipped:true)
    surface.draw(surface.bounds)
    NSGraphicsContext.restoreGraphicsState()
    let png=bitmap.representation(using:.png,properties:[:])!
    try png.write(to:root.appendingPathComponent(String(format:"%04d.png",frame)))
}

func showNewBank() throws {
    let seconds=38
    let audioOnly=CommandLine.arguments.contains("--audio-only")
    m.load(Pieces.first)
    surface.blankScore()
    m.bpm=120;m.groove.transpose=2;m.scatter=0.045;m.title="Jetty"
    m.syncBank()
    surface.rowKeys=true
    surface.stillTime=0
    synthRender(m.sound.core,&l,&r,Int32(quantum))
    func pattern(_ row:Int,_ family:PhraseFamily,_ index:Int) {
        surface.openBrowser(row,phrases:true)
        surface.chooseGroup(family.rawValue)
        surface.trySound(index)
    }
    func trial(_ control:Int,_ amount:Double) {
        let zone=surface.targets.first(where:{$0.action == .phraseDial(control)})?.rect ?? CGRect(x:0,y:0,width:200,height:24)
        surface.editPhrase(Target(rect:zone,action:.phraseDial(control)),
                           CGPoint(x:zone.minX+amount*zone.width,y:zone.midY),control)
    }
    for frame in 0..<(seconds*fps) {
        let time=Double(frame)/Double(fps)
        surface.stillTime=time
        switch frame {
        case 0:
            pattern(0,.kit,4)
            guide("01    Start with no notes. Press Y and try a rhythm on the first pad.")
        case 48:
            surface.closeBrowser(true)
            surface.changeEditor(.notes)
            guide("02    One pad holds the whole kit. Put a hat on top of the kick.")
        case 59:surface.changeStack(0,2)
        case 68:surface.changeStack(4,2)
        case 96:
            pattern(1,.bass,3)
            guide("03    Try a bass phrase on W. Add a little density, then bend the phrasing.")
        case 174:
            surface.closeBrowser(true)
            guide("03    Return keeps the version you heard.")
        case 192:
            pattern(2,.chords,1)
            guide("04    Use the same scale to add four chords on E.")
        case 236:
            surface.closeBrowser(true)
            surface.select(2);surface.changeEditor(.notes)
            guide("04    The chords are editable. Drag a note’s edge to change its length.")
        case 264:surface.upper=true
        case 288:
            surface.select(3);surface.changeEditor(.motion)
            m.edit(3) { $0.length=32;$0.route=Connection(mode:.duck,input:0,amount:0.49) }
            surface.toggleRecording()
            m.start("hold",3,0.07,0.33,time)
            guide("05    Record two held notes on R. The movement of your finger becomes a curve.")
        case 332:
            m.end("hold")
            surface.page=1
        case 336:
            m.start("hold",3,0.49,0.48,time)
        case 378:
            m.end("hold")
            surface.toggleRecording()
        case 384:
            surface.changeEditor(.steps);surface.page=0
            guide("06    Let all four pads play. Listen for the field opening between the drums.")
        case 432:
            surface.changeEditor(.design)
            guide("07    Blend in a different grain source. The notes stay where you played them.")
        case 456:choose(.material,1)
        case 528:
            surface.select(0);surface.changeEditor(.design)
            guide("08    Keep the beat. Change the kit that plays it.")
        case 553:
            surface.openBrowser(0)
            surface.chooseGroup(SoundBrowser.kits)
            guide("08    Choose a heavier kit. Press O to compare it with the original.")
        case 575:surface.trySound(1)
        case 624:surface.compareSound(true)
        case 671:surface.compareSound(false)
        case 672:
            surface.closeBrowser(true);surface.changeEditor(.steps)
            guide("09    The same rhythm through a different set of sounds.")
        case 696:
            m.edit(0){$0.voice.muted=true}
            m.edit(1){$0.voice.muted=true}
            surface.select(2)
            guide("10    Mute the rhythm and the sub. The held notes continue underneath.")
        case 768:
            m.edit(0){$0.voice.muted=false}
            m.edit(1){$0.voice.muted=false}
            surface.select(0)
            surface.changeEditor(.design)
            guide("11    Bring the kit back. Change just the second key’s level and tuning.")
        case 776:surface.kitSlot=1
        case 817:
            surface.changeEditor(.steps);surface.page=1
            guide("12    Jetty is an editable sketch. Open it with ⌘O and take it elsewhere.")
        case 864:
            m.play()
            try Pattern(m).write(root.appendingPathComponent("Jetty.json"))
        default:break
        }
        if (112...139).contains(frame) { trial(0,0.5+0.12*Double(frame-112)/27) }
        if (140...169).contains(frame) { trial(1,0.61*Double(frame-140)/29) }
        if (289..<332).contains(frame) {
            let f=Double(frame-288)/44
            m.move("hold",0.06,0.25+0.52*sin(f*Double.pi))
        }
        if (337..<378).contains(frame) {
            let f=Double(frame-336)/42
            m.move("hold",0.48,0.38+0.32*sin(f*Double.pi*1.4))
        }
        if (457...521).contains(frame) {
            let f=Double(frame-457)/64
            m.edit(3){$0.design.layer=0.52+0.36*f;$0.design.scan=0.66-0.45*f}
        }
        if (779...813).contains(frame) {
            let f=Double(frame-779)/34
            surface.adjust(.kitTrim(0),100-Int(18*f))
            surface.adjust(.kitTrim(1),Int(4*f))
        }
        m.update(time)
        synthRender(m.sound.core,&l,&r,Int32(quantum))
        for i in 0..<quantum {
            let fade=Float(min(1,(Double(seconds)-time-Double(i)/Double(rate))*1.5))
            audio.append(l[i]*fade);audio.append(r[i]*fade)
        }
        if !audioOnly {
            for i in 0..<4 {
                let hits=synthHit(m.sound.core,Int32(i))
                if hits != surface.counts[i] {surface.last[i]=time;surface.counts[i]=hits}
            }
            _=surface.feel.advance(time,surface.hover)
            try autoreleasepool {try paint(frame)}
        }
    }
    let restored=Machine()
    try Pattern.read(root.appendingPathComponent("Jetty.json")).restore(restored)
    precondition(restored.bank==m.bank && synthDrops(m.sound.core)==0)
    try Wave.data(audio).write(to:root.appendingPathComponent("Performance.wav"))
}
if coreTour {
    try showNewBank()
    exit(0)
}

m.load(4)
m.bpm=120
m.tempo()
try m.sound.enableMemory(seconds:32)
surface.stillTime=0
m.play()
guide("01    Start with Latch. The bass takes two bars. The pluck turns every 15 steps.")
for frame in 0..<(26*fps) {
    let time=Double(frame)/Double(fps)
    surface.stillTime=time
    switch frame {
    case 48:
        surface.select(3)
        surface.changeEditor(.notes)
        surface.toggleRecording()
        guide("02    Record a melody. Slide across the pad for pitch and up for a brighter strike.")
    case 54: m.start("finger",3,0.25,0.63,time)
    case 72: m.end("finger")
    case 81: m.start("finger",3,0.43,0.81,time)
    case 90: m.end("finger")
    case 96:
        surface.toggleRecording()
        surface.changeEditor(.shape);surface.parameter = .tone
        guide("03    Draw a tone curve across the notes. The rests stay silent.")
    case 144:
        surface.changeEditor(.steps)
        surface.toggleGlobalMode(2)
        m.start("anchor",0,0.78,0.5,time)
        surface.select(1)
        guide("04    Link the snare to the kick. Bring two fingers together to align the rows.")
    case 150: m.start("reply",1,0.98,0.3,time)
    case 192:
        m.end("reply");m.end("anchor")
        surface.toggleGlobalMode(3)
        surface.select(3)
        surface.toggleStage()
        guide("05    Blend the pluck into section B. Move up to add repeats. Lift to return.")
    case 198: m.start("blend",3,0.02,0.5,time)
    case 276: m.end("blend")
    case 288:
        surface.toggleStage()
        surface.toggleGlobalMode(3)
        let take=try Take.catchRecent(m,bars:4,title:"Latch · performance")
        surface.show(take,url:nil)
        surface.editor = .takes
        guide("06    Catch the last four bars, including gestures made with Record off.")
    case 336:
        guide("07    Select one bar of the actual mix and put it on a pad.")
    case 384:
        surface.resample(3)
        for i in 0..<3 { m.edit(i) { $0.voice.muted=true } }
        choose(.slices,5)
        surface.inspectorTab=0
        guide("08    Chop that bar into 16 slices. Only the sampled pad is playing now.")
    case 432:
        surface.editor = .notes
        surface.upper=true
        guide("09    Rewrite the break by changing the order of its slices.")
    case 480:
        surface.editor = .steps
        m.edit(3) { row in
            row.patch.reverse=true
            row.cells[6].rolls=3;row.cells[14].rolls=4
        }
        guide("10    Reverse the slices and repeat selected hits. The original take stays intact.")
    case 528:
        surface.editor = .form
        m.setChain(true);m.launch(1)
        guide("11    Queue B for the next bar. Use Form to decide what plays after it.")
    case 576:
        surface.toggleStage()
        guide("12    Export the sequence as MIDI and stems, or catch a live take.")
    default:break
    }
    if (55..<72).contains(frame) {
        let f=Double(frame-54)/18
        m.move("finger",0.25+0.45*f,0.5+0.38*sin(f*Double.pi))
    }
    if (82..<90).contains(frame) {
        let f=Double(frame-81)/9
        m.move("finger",0.43-0.28*f,0.87-f*0.35)
    }
    if (101..<141).contains(frame) {
        let fraction=Double(frame-101)/39
        let n=Int((fraction*14).rounded())
        let rect=surface.targets.first { $0.action == .shape(n) }!.rect
        let point=CGPoint(x:rect.midX,y:rect.maxY-rect.height*(0.1+0.87*fraction))
        surface.hover = .shape(n);surface.feel.pointer=point
        surface.detailDrag(point)
    }
    if (151..<192).contains(frame) {
        let f=Double(frame-150)/42
        m.move("reply",1-f,0.3+0.7*f)
        m.move("anchor",0.75+0.23*f,0.48)
    }
    if (199..<276).contains(frame) {
        let f=Double(frame-198)/78
        m.move("blend",f,0.5+0.5*sin(f*Double.pi))
    }
    if (337..<384).contains(frame),let take=surface.selectedTake {
        let n=max(1,4-(frame-336)/10)
        surface.cut=(take.frames-n*2*rate)..<take.frames
    }
    if (434..<480).contains(frame) && frame%3==0 {
        let i=(frame-432)/3
        let order=[0,10,3,14,6,12,11,7,4,13,8,15,2,14,9,12]
        m.edit(3) { $0.cells[i].note=order[i] }
    }
    m.update(time)
    synthRender(m.sound.core,&l,&r,Int32(quantum))
    for i in 0..<quantum {
        let fade=Float(min(1,(26-time-Double(i)/Double(rate))*2.6))
        audio.append(l[i]*fade);audio.append(r[i]*fade)
    }
    for i in 0..<4 {
        let hits=synthHit(m.sound.core,Int32(i))
        if hits != surface.counts[i] {surface.last[i]=time;surface.counts[i]=hits}
    }
    _=surface.feel.advance(time,surface.hover)
    try autoreleasepool { try paint(frame) }
}
try Wave.data(audio).write(to:root.appendingPathComponent("Performance.wav"))
