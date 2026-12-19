import AppKit
import AVFoundation

func preview() throws {
    try makeIcon()
    let surface = Surface(frame:CGRect(x:0,y:0,width:1200,height:756))
    surface.stillTime = 0
    func draw(_ w:Int,_ h:Int,_ name:String,verify:Bool=true) throws {
        surface.setFrameSize(NSSize(width:w,height:h))
        surface.feel=Feedback()
        let b = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,
                                 hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep:b)!
        context.cgContext.translateBy(x:0,y:CGFloat(h))
        context.cgContext.scaleBy(x:1,y:-1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext:context.cgContext,flipped:true)
        let t = surface.now
        surface.draw(surface.bounds)
        print(name,(surface.now-t)*1000,"ms")
        if name == "preview" {
            let start = surface.now
            for _ in 0..<10 { surface.draw(surface.bounds) }
            print("Cached redraw", (surface.now-start)*100, "ms")
        }
        NSGraphicsContext.restoreGraphicsState()
        try b.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/"+name+".png"))
        if verify {
            for region in surface.targets {
                precondition(surface.bounds.contains(region.rect),"Offscreen control \(region.action)")
                let p=CGPoint(x:region.rect.midX,y:region.rect.midY)
                precondition(surface.find(p)?.action==region.action,"Obstructed control \(region.action)")
            }
        }
    }
    surface.m.load(4)
    try draw(1200,756,"preview")
    try draw(920,622,"compact")
    surface.help=true
    try draw(980,660,"help")
    surface.help=false
    try surface.m.sound.enableMemory(seconds:12)
    surface.m.launch(2)
    surface.m.setChain(true)
    surface.m.play()
    surface.selected=3
    advance(surface.m,48800)
    surface.last[2] = -0.065
    surface.inspectorTab=1
    try draw(1180,724,"playing")
    surface.editor = .notes
    surface.inspectorTab=2
    surface.selected=2
    try draw(1180,724,"notes")
    try draw(920,622,"small-notes")
    surface.editor = .shape;surface.parameter = .nudge
    try draw(920,622,"timing")
    surface.parameter = .tone
    try draw(1180,724,"shape")
    surface.editor = .form
    try draw(920,622,"small-form")
    try draw(1180,724,"form")
    advance(surface.m,155000)
    surface.editor = .takes
    let take=try Take.catchRecent(surface.m,bars:2,title:"Silmarillion performance")
    surface.show(take,url:nil)
    try draw(1180,724,"takes")
    surface.cut=0..<(take.frames/2)
    try draw(920,622,"cut")
    surface.cut=nil
    surface.onStage=true
    try draw(1180,724,"perform")
    try draw(920,622,"small-perform")
    surface.onStage=false
    surface.inspectorTab=0
    surface.resample(3)
    surface.m.edit(3) { $0.patch.slices=8 }
    surface.editor = .takes
    try draw(920,622,"small-takes")
    surface.editor = .steps;surface.m.play()
    surface.m.load(0);surface.selected=0
    try draw(1180,724,"steps")
    // Use the actual drawn row bounds and command handlers.
    let rows=surface.rows
    let end=CGPoint(x:rows[1].midX,y:rows[1].midY)
    let before=surface.m.lanes[1]
    surface.finishRoute(from:2,at:end)
    precondition(surface.isLinked(2,1) && surface.m.lanes[1].bits==before.bits)
    surface.finishRoute(from:2,at:end)
    precondition(!surface.isLinked(2,1))
    surface.revertEdit()
    precondition(surface.isLinked(2,1))
    surface.choose(.source,0)
    precondition(!surface.isLinked(2,1))
    var feedback=Feedback()
    feedback.reduced=false;feedback.until=1.25
    precondition(feedback.isMoving(1.1))
    precondition(surface.faderValue(33,in:CGRect(x:30,y:0,width:100,height:28))==0)
    precondition(surface.faderValue(127,in:CGRect(x:30,y:0,width:100,height:28))==1)
    feedback.reduced=true
    precondition(!feedback.isMoving(1.1))
    print("Row routing, disconnection, undo and fader endpoints passed.")
    checkCommands(surface)
    try interactionCheck(surface) { name in try draw(1180,724,name) }
    surface.resetInput()
    if surface.m.playing {surface.m.play()}
    surface.m.load(9)
    surface.noticeUntil=0;surface.selectedTake=nil;surface.hover=nil;surface.m.panic()
    surface.last=Array(repeating:-100,count:4)
    advance(surface.m,512)
    surface.editor = .steps;surface.inspectorTab=0
    surface.selected=0;surface.rowKeys=true;surface.upper=false;surface.page=0
    try draw(1180,724,"inlet")
    func showMenu(_ a:Action,_ name:String,_ width:Int=1180,_ height:Int=724) throws {
        let trigger=surface.targets.first { $0.action==a }!
        _=surface.designMenu(trigger) || surface.menu(for:trigger)
        guard let menu=surface.picker else {preconditionFailure("missing menu")}
        precondition(!menu.anchor.rect.intersects(menu.frame) && surface.bounds.contains(menu.frame))
        surface.moveInMenu(CGPoint(x:menu.frame.midX,y:menu.row(min(2,menu.names.count-1)).midY))
        try draw(width,height,name)
        surface.dismissMenu()
    }
    try showMenu(.derive,"derive-open")
    try showMenu(.preset,"preset-open")
    try showMenu(.scale,"scale-open")
    try draw(920,622,"inlet-compact")
    surface.editor = .design
    try draw(1180,724,"kit")
    try draw(920,622,"compact-kit")
    surface.openBrowser(0,slot:1)
    surface.chooseGroup(0)
    surface.trySound(7)
    try draw(920,622,"replace-slot")
    surface.closeBrowser(false)
    surface.selected=1
    try draw(1180,724,"design")
    try draw(920,622,"design-compact")
    surface.openBrowser(1)
    surface.chooseGroup(3)
    surface.trySound(2)
    try draw(1180,724,"sounds")
    try draw(920,622,"sounds-compact")
    surface.closeBrowser(false)
    surface.openBrowser(1,phrases:true)
    surface.trySound(2)
    advance(surface.m,15001)
    try draw(920,622,"phrases-compact")
    try draw(1180,724,"phrases")
    surface.closeBrowser(false)
    surface.editor = .motion
    try draw(1180,724,"motion")
    try draw(920,622,"motion-compact")
    surface.editor = .notes;surface.selected=2
    try draw(1180,724,"chords")
    surface.selected=0
    try draw(920,622,"kit-notes")
    surface.editor = .shape;surface.selected=1;surface.parameter = .gate
    try draw(920,622,"gate")
    surface.editor = .steps;surface.selected=0
    surface.m.load(10)
    try draw(1440,900,"blue-hour")
}
func selfTest() throws {
    try testRules()
    try timingTests()
    gestureTests()
    try performanceTests()
    try interchangeTests()
    try studioTests()
    for n in 1...16 {
        for hits in 1...n {
            let bits = Lane.rhythm(length:n,pulses:hits,offset:n-1)
            precondition(bits.nonzeroBitCount==hits && bits < (1<<n))
        }
    }
    let m = Machine()
    m.load(3)
    m.record()
    m.start("tap",2,0.4,0.6,0)
    m.end("tap")
    precondition(m.lanes[2].bits==1)
    m.start("hold",0,0.3,0.2,0)
    m.update(0.3)
    precondition(m.lanes[0].bits.nonzeroBitCount==1)
    m.end("hold")
    m.record()
    m.start("roll",0,0.9,1,1)
    m.update(1.3)
    precondition(m.effective(0).bits==65535)
    m.end("roll")
    precondition(m.effective(0).bits.nonzeroBitCount==1)

    let restored = Machine()
    let data = try JSONEncoder().encode(Pattern(m))
    try JSONDecoder().decode(Pattern.self,from:data).restore(restored)
    precondition(restored.lanes[2].cells[0].velocity > 0 && restored.lanes[0].bits==m.lanes[0].bits)
    let machine = Machine()
    let synth = machine.sound.core
    let format = AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
    let out = try AVAudioFile(forWriting:URL(fileURLWithPath:"build/Silmarillion.wav"),settings:format.settings.merging([AVLinearPCMIsNonInterleaved:false]) { _,new in new })
    let buf = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:480)!
    buf.frameLength = 480
    let a = buf.floatChannelData![0], b = buf.floatChannelData![1]
    machine.setChain(true)
    machine.play()
    var peak: Float = 0, energy: Double = 0
    for t in 0..<1600 {
        switch t {
        case 300: machine.note(1,true)
        case 375: machine.note(4,true)
        case 450: machine.note(6,true)
        case 570: machine.releaseAll()
        case 620: machine.scatter = 0.75; machine.tempo()
        case 710: machine.freeze(true)
        case 741: machine.freeze(false)
        case 840: machine.start("swipe",2,0.6,0.3,8.4)
        case 865...980: machine.move("swipe",0.7,Double(t-865)/145+0.15)
        case 981: machine.end("swipe")
        case 1000: machine.note(2,true)
        case 1090: machine.note(3,true)
        case 1150: machine.note(7,true)
        case 1260: machine.releaseAll()
        case 1390: machine.play()
        default: break
        }
        machine.update(Double(t)/100)
        synthRender(synth,a,b,480)
        try out.write(from:buf)
        for i in 0..<480 {
            precondition(a[i].isFinite && b[i].isFinite)
            peak = max(peak,abs(a[i]),abs(b[i]))
            energy += Double(a[i]*a[i]+b[i]*b[i])
        }
        if t==200 { precondition(abs(machine.position-2.01*112/15)<0.002) }
    }
    for i in 0..<4 { precondition(synthHit(synth,Int32(i))>5) }
    precondition(peak < 1 && peak > 0.15 && energy>100 && synthPosition(synth) < 0)
    print("Rhythms, gestures, recording, timing and stereo render passed. Peak",peak,"RMS",sqrt(energy/1536000))
}

func makeIcon() throws {
    let folder = URL(fileURLWithPath:"build/Icon.iconset")
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    for size in [16,32,128,256,512] {
        for scale in 1...2 {
            let w = size*scale
            let b = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:w,bitsPerSample:8,samplesPerPixel:4,
                                     hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:b)
            let cg = NSGraphicsContext.current!.cgContext
            cg.scaleBy(x:Double(w)/128,y:Double(w)/128)
            box(CGRect(x:11,y:11,width:106,height:106),accent,24)
            cg.scaleBy(x:1,y:-1)
            emblem(cg,CGPoint(x:64,y:-64),2.85,white)
            NSGraphicsContext.restoreGraphicsState()
            let name = "icon_\(size)x\(size)"+(scale==1 ? "":"@2x")+".png"
            try b.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
        }
    }
}

// Offline tests use the same command queue, section clock and renderer as the app.
private func advance(_ machine: Machine, _ frames: Int) {
    var l = [Float](repeating:0,count:frames), r=l
    synthRender(machine.sound.core,&l,&r,Int32(frames))
    machine.update(0)
    precondition(l.allSatisfy { $0.isFinite && abs($0)<1 })
}
func testRules() throws {
    let m = Machine()
    m.load(3)
    m.bpm = 120
    m.scatter = 0
    m.edit(0) { lane in lane.bits=1; lane.length=5; lane.voice.muted=true }
    m.edit(1) { lane in lane.voice.rule=1; lane.voice.source=0; lane.voice.delay=2 }
    m.edit(2) { lane in lane.bits=65535; lane.voice.rule=2; lane.voice.source=0 }
    m.play()
    advance(m,12000)
    let core = m.sound.core
    precondition(synthHit(core,0)==0 && synthHit(core,1)==0 && synthHit(core,2)==1)
    advance(m,300)
    precondition(synthHit(core,1)==1 && m.lanes[1].bits==0 && m.lanes[2].bits==65535)
    m.derive(0)
    advance(m,83000)
    precondition(m.section==0)
    advance(m,900)
    precondition(m.section==1 && m.queued==nil)
    // At step 16 the five-step source is on its second step.
    precondition(synthHit(core,1)==3 && synthHit(core,2)==13)
    advance(m,6000)
    precondition(synthHit(core,1)==4)
    m.setChain(true)
    advance(m,96000)
    precondition(m.section==2)
    m.play()
    m.launch(1)
    m.axes = [.decay,.rotation]
    m.changeScale(3)
    m.start("touch",0,0.75,0.5,0)
    m.update(1)
    precondition(m.effective(0).voice.tail==0.75 && m.effective(0).bits==4)
    m.end("touch")
    precondition(m.effective(0).bits==1)
    let encoder=JSONEncoder()
    let data = try encoder.encode(Pattern(m))
    let copy=Machine()
    try JSONDecoder().decode(Pattern.self,from:data).restore(copy)
    precondition(copy.bank==m.bank && copy.chain && copy.axes==m.axes && copy.section==1 && copy.scale==3)
    let legacy = """
    {"version":1,"preset":0,"bpm":112,"root":0,"scatter":0.4,"room":0.3,"volume":0.7,
    "lanes":[\(Array(repeating:"{\"accents\":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],\"bits\":5,\"length\":12,\"tone\":0.5}",count:4).joined(separator:","))]}
    """
    try JSONDecoder().decode(Pattern.self,from:Data(legacy.utf8)).restore(copy)
    precondition(copy.bank.count==4 && copy.lanes[0].bits==5 && !copy.chain)
    print("Voice rules, polymeter, bar transitions, live mapping and both save formats passed.")
}

/// Exercise the view's own input handlers with local events. Events are
/// never posted globally and no windows or device permissions are needed.
private func checkCommands(_ surface:Surface) {
    func key(_ char:String,_ on:Bool) {
        let event=NSEvent.keyEvent(with:on ? .keyDown:.keyUp,location:.zero,modifierFlags:[],timestamp:0,
                                   windowNumber:0,context:nil,characters:char,charactersIgnoringModifiers:char,
                                   isARepeat:false,keyCode:0)!
        if on { surface.keyDown(with:event) } else { surface.keyUp(with:event) }
    }
    func press(_ char:String) { key(char,true);key(char,false) }
    surface.resetInput()
    advance(surface.m,256)
    surface.m.load(4)
    for (n,keycap) in noteKeys.enumerated() {
        key(keycap.lowercased(),true)
        precondition(surface.m.chord==[n])
        key(keycap.lowercased(),false)
        precondition(surface.m.chord.isEmpty)
    }
    for (n,keycap) in padKeys.enumerated() {
        key(keycap.lowercased(),true)
        precondition(surface.m.gestures.count==1 && surface.selected==n)
        key(keycap.lowercased(),false)
    }
    press("u");precondition(surface.widePad)
    press("l");precondition(!surface.widePad && surface.m.mode(3)==2)
    key("q",true)
    key("r",true)
    surface.m.update(surface.now)
    precondition(surface.m.gestures["r"]?.linked==true && surface.m.section==0)
    advance(surface.m,256)
    key("r",false);key("q",false)
    press("b")
    let row=surface.m.lanes[3]
    key("r",true)
    surface.m.move("r",1,0.5)
    surface.m.update(surface.now)
    let blended=surface.m.effective(3)
    precondition(blended.bits==surface.m.bank[1][3].bits)
    surface.m.move("r",0,0.5)
    surface.m.update(surface.now)
    precondition(surface.m.effective(3)==row)
    surface.m.move("r",1,0.5)
    surface.m.update(surface.now)
    press("v");key("r",false)
    precondition(surface.m.lanes[3]==blended)
    surface.revertEdit()
    precondition(surface.m.lanes[3]==row)
    surface.redoEdit()
    precondition(surface.m.lanes[3]==blended)
    press("0")
    press("\t");precondition(surface.onStage)
    press("\t");precondition(!surface.onStage)
    print("All pad and resonator keys, full width, Link, reversible Blend, Keep and redo passed.")
}
