import AppKit
import AVFoundation

enum Editor:Int,CaseIterable {
    case steps,notes,shape,motion,design,form,takes
    var name:String { ["Steps","Notes","Shape","Motion","Design","Form","Takes"][rawValue] }
}
enum Parameter:Int,CaseIterable {
    case velocity,tone,decay,nudge,chance,rolls,condition,gate
    var name:String { ["Accent","Tone","Decay","Timing","Chance","Repeats","Cycle","Gate"][rawValue] }
}
enum Action: Hashable {
    case preset, bpm, play, record, track, help, pad(Int), step(Int,Int), select(Int), mute(Int)
    case note(Int), slider(Int), freeze, number(Int,Int), axis(Int), scale, section(Int), chain, derive
    case contour, rule, source, delay, clear
    case instrument(Int), padSelect(Int), mode(Int), inspector(Int), tune, pin, solo, key, keyTarget
    case tab(Editor), page(Int), rowMenu, field, upper, pitch(Int), shape(Int), resetField, laneMenu
    case seed, reroll, cycle, slices, reverse, trim(Int,Bool), importSample
    case order(Int), addPart(Int), shorten, duration(Int), degreeShift(Int), duplicate(Int)
    case take, trimTake, takeAudio, takeMIDI, saveCut, takeLength, browseTakes, playTake, putTake, printTake, revealTake, export
    case commit, focus, wide, blendTarget, helpPage(Int), follow
    case bankGroup(Int), bankEntry(Int), bankUse, bankCancel, bankTransport, bankCompare, bankPage(Int), bankLoad, bankScope(Int), audition, storeSound
    case kitTrim(Int), kitReset, style, interval, engine, material, routeInput, routeMode, design(Int), slot(Int), playSlot(Int)
    case curve(Int), motionPoint(Int), resetCurve, sustain(Int), phrases, savePhrase, phraseDial(Int)
}
struct Target:Equatable {
    let rect: CGRect
    let action: Action
}
let sections = ["A","B","C","D"]
let padKeys = ["Q","W","E","R"]
let noteKeys = ["A","S","D","F","G","H","J","K"]
let settings = ["Tone","Decay","Level","Scatter","Room","Volume","Pan","Colour","Swing","Snap","Echo","Return"]

class Surface: NSView {
    let m = Machine()
    var targets = [Target]()
    var feel = Feedback()
    var hover: Action?, pressed: Target?
    var last = [Double](repeating:-100,count:4), counts = [Int32](repeating:0,count:4)
    var held = Set<String>()
    var track = false, help = false, pointerHidden = false
    var touches = Set<AnyHashable>()
    var tracking: NSTrackingArea?
    var now: Double { ProcessInfo.processInfo.systemUptime }
    var stillTime: Double?
    var scopeUntil: Double = 0
    var menuSection = 0, menuAll = false
    var picker:ChoiceMenu?
    var history = [Checkpoint](), future = [Checkpoint]()
    var fileURL:URL?
    let recovery = Recovery()
    var editor = Editor.steps, parameter = Parameter.velocity
    var inspectorTab=0, page=0, helpPage=0, upper=false, rowKeys=false, follow=false
    var clipboard:Lane?
    var browser:SoundBrowser?
    var motionAxis=Motion.tone
    var polyEditing=false
    var kitSlot=0
    let previewWave=Waveform()
    var hotCell:Int?, lastPitch:Int?, lastFraction:Double?, erasing=false, mouseKey:Int?
    var padFrames=Array(repeating:CGRect.zero,count:4)
    var notice="", noticeUntil=0.0, dropPad:Int?
    var storage = Library()
    let takeQueue=DispatchQueue(label:"Silmarillion.Takes",qos:.userInitiated)
    let renderQueue=DispatchQueue(label:"Silmarillion.Export",qos:.userInitiated)
    var takePeaks=[Float]()
    var writingTake=false, exporting=false, exportProgress=0.0
    var selectedTake:Take?, takeURL:URL?, takePlayer:AVAudioPlayer?
    var takeBars=4
    var cut:Range<Int>?, dragAnchor:Int?, freeTrim=false
    var onStage=false, widePad=false
    var lastRecoveryCheck=0.0
    func changed(_ message:String) {
        notice=message
        noticeUntil=now+3.0
        needsDisplay=true
    }
    func report(_ error:Error) {
        resetInput()
        NSAlert(error:error).runModal()
    }
    var rows = Array(repeating:CGRect.zero,count:4)
    var selected = 0
    var traces = (0..<4).map { _ in Waveform() }
    var kitWaves=(0..<4).map { _ in (0..<8).map { _ in Waveform() } }
    var scope = [Float](repeating:0,count:256)
    var downPoint = CGPoint.zero, initial = 0, painted = false, moved = false
    var paintLane = -1, paintStep = -1
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override init(frame: NSRect) {
        super.init(frame:frame)
        allowedTouchTypes = [.indirect]
        wantsRestingTouches = true
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }
    func target(_ r: CGRect, _ a: Action) { targets.append(Target(rect:r,action:a)) }
    func button(_ r: CGRect,_ action: Action,_ name: String,_ active: Bool = false,_ menu: Bool = false) {
        target(r,action)
        let over = hover == action, held = pressed?.action == action
        let fill = active ? accent:held ? grid:over ? wash:white
        let ink = active ? white:black
        let zone = held && !feel.reduced ? r.insetBy(dx:0.7,dy:0.7):r
        outline(zone,fill,active ? accent:over ? muted:grid)
        if menu {
            label(name,r.minX+9,r.midY,13,ink)
            chevron(r.maxX-13,r.midY)
        } else { label(name,r.midX,r.midY,13,ink,true,0.5) }
    }

    func number(_ r: CGRect,_ a: Action,_ n: Int) {
        target(r,a)
        let focus = pressed?.action == a || hover == a
        let t=stillTime ?? now
        if feel.numbers[a]?.value != n {
            let old = feel.numbers[a]?.value ?? n
            feel.numbers[a] = Feedback.Change(previous:old,value:n,start:t)
            if n != old { feel.until = t+0.17 }
        }
        let change=feel.numbers[a]!
        let scrub = pressed?.action == a && moved
        let fraction = (feel.reduced || scrub || abs(n-change.previous)>1 || change.previous==n)
            ? 1 : min(1,max(0,(t-change.start)/0.13))
        let offset = (n>change.previous ? 1.0:-1.0)*r.height
        let remain = pow(1-fraction,3)
        outline(r,focus ? wash:white,focus ? accent:grid,4)
        let x=r.maxX-10
        for sign in [-1.0,1.0] {
            let y=r.midY+sign*4
            polygon([CGPoint(x:x-3,y:y-sign),CGPoint(x:x+3,y:y-sign),CGPoint(x:x,y:y+2*sign)],focus ? accent:muted)
        }
        NSGraphicsContext.saveGraphicsState()
        r.insetBy(dx:1,dy:1).clip()
        if remain>0 { label(String(change.previous),r.midX-5,r.midY-offset*(1-remain),13,muted,false,0.5,true) }
        label(String(n),r.midX-5,r.midY+offset*remain,13,focus ? accent:black,false,0.5,true)
        NSGraphicsContext.restoreGraphicsState()
    }

    func slider(_ i: Int,_ x: Double,_ y: Double,_ w: Double) {
        let l=m.effective(selected)
        let v=[l.tone,l.voice.tail,l.voice.gain,m.scatter,m.room,m.volume,
               (l.patch.pan+1)/2,l.patch.colour,m.groove.swing,m.groove.quantize,m.groove.echo,m.groove.feedback/0.85][i]
        let a=Action.slider(i)
        let r=CGRect(x:x+62,y:y-11,width:w-101,height:22)
        target(r,a)
        let focus=hover==a || pressed?.action==a
        let ink=focus ? accent:black
        label(i==7 && l.patch.kit==nil ? l.instrument(selected).colourName:settings[i],x,y,13)
        let n=min(48,Int(r.width/3.2))
        let pitch=(r.width-2)/Double(n-1)
        for j in 0..<n {
            let phase=Double(j)/Double(n-1)
            let px=r.minX+pitch*Double(j)
            let wake = feel.lane==i && !feel.reduced ? feel.wake[Int((phase*47).rounded())] : 0
            var h = (j%5==0 ? 10.0:7.0)+wake*5
            if focus, let point=feel.pointer,!feel.reduced {
                h += 4*exp(-pow((point.x-px)/9,2))
            }
            box(CGRect(x:px,y:y-h/2,width:1.5,height:h),phase<v ? ink:grid)
        }
        box(CGRect(x:r.minX+v*(r.width-3),y:y-9,width:3,height:18),ink,1)
        var readout=String(Int((v*100).rounded()))
        if i==6 { readout=String(Int((l.patch.pan*100).rounded())) }
        if i==11 { readout=String(Int((m.groove.feedback*100).rounded())) }
        label(readout,x+w,y,12,ink,false,1,true)
    }

    override func setFrameSize(_ size:NSSize) {
        if size != frame.size { dismissMenu() }
        super.setFrameSize(size)
    }
    override func draw(_ dirtyRect: NSRect) {
        let w=bounds.width, h=bounds.height
        let compact=w<1040, inset=compact ? 15.0:22.0
        let side = max(254,min(330,round(w*0.258)))
        let split = w-side, left=split-inset*2, x=split+inset
        let top=60.0, bottom=h-32
        let lower=bottom-max(132,min(176,round(h*0.205)))
        let middle=top+floor((lower-top)*0.405)
        let time=stillTime ?? now
        targets.removeAll(keepingCapacity:true)
        defer {picker?.draw()}
        box(bounds,paper)
        if onStage {
            toolbar(inset,w,split)
            stage(inset,time)
            if browser != nil { drawBrowser(CGRect(x:0,y:top,width:w,height:h-top)) }
            if help { drawHelp() }
            return
        }
        box(CGRect(x:split,y:top,width:side,height:bottom-top),face)
        box(CGRect(x:split,y:top,width:1,height:bottom-top),grid)
        toolbar(inset,w,split)
        let gap = compact ? 7.0:10.0, padW=(left-3*gap)/4
        for i in 0..<4 {
            let pad=CGRect(x:inset+Double(i)*(padW+gap),y:top+inset,width:padW,height:middle-top-inset*1.7)
            drawPad(i,pad,time)
        }
        mapping(CGRect(x:x,y:top+inset,width:side-2*inset,height:middle-top-inset*1.7))
        drawEditor(CGRect(x:inset,y:middle,width:left,height:lower-middle-inset))
        inspector(CGRect(x:x,y:middle,width:side-2*inset,height:lower-middle-inset))
        box(CGRect(x:0,y:lower,width:w,height:1),grid)
        let thirdY=lower+16, thirdH=bottom-thirdY-16, keyW=round(left*0.61)
        drawKeys(CGRect(x:inset,y:thirdY,width:keyW,height:thirdH))
        drawScope(CGRect(x:inset+keyW+inset,y:thirdY,width:left-keyW-inset,height:thirdH))
        label("Output",x,thirdY+11,14,black,true)
        for i in 0..<3 { slider(i+3,x,thirdY+36+(thirdH-47)/2*Double(i),side-2*inset) }
        box(CGRect(x:0,y:bottom,width:w,height:32),paper)
        box(CGRect(x:0,y:bottom,width:w,height:1),grid)
        let status=now<noticeUntil ? notice:hint()
        label(clipped(status,width:w-inset*2-249,size:12),inset,bottom+16,12,now<noticeUntil ? accent:muted)
        label("Space   Play     ↵   Record",w-inset-99,bottom+16,12,muted,false,1)
        let focus=CGRect(x:w-inset-88,y:bottom+4,width:88,height:24)
        target(focus,.focus)
        box(focus,hover == .focus ? wash:face,4)
        label("⇥   Perform",focus.midX,focus.midY,12,black,true,0.5)
        drawRoute()
        if browser != nil { drawBrowser(CGRect(x:0,y:top,width:w,height:lower-top)) }
        if help { drawHelp() }
    }

    func toolbar(_ margin: Double,_ w: Double,_ split: Double) {
        let y=30.0
        box(CGRect(x:0,y:59,width:w,height:1),grid)
        let play=CGRect(x:margin,y:y-17,width:40,height:34)
        target(play,.play)
        box(play,hover == .play ? accent:black,6)
        if m.playing { box(CGRect(x:play.midX-6,y:y-6,width:12,height:12),white,1.5) }
        else { polygon([CGPoint(x:play.midX-5,y:y-7),CGPoint(x:play.midX+7,y:y),CGPoint(x:play.midX-5,y:y+7)],white) }
        let rec=play.offsetBy(dx:46,dy:0)
        target(rec,.record)
        outline(rec,m.recording ? hot:hover == .record ? NSColor(0xffe6dd):white,m.recording ? hot:grid,6)
        if m.recording { box(CGRect(x:rec.midX-6,y:y-6,width:12,height:12),white,1.5) }
        else { dot(CGPoint(x:rec.midX,y:y),7,hot) }
        number(CGRect(x:margin+98,y:y-15,width:54,height:30),.bpm,m.bpm)
        label("bpm",margin+158,y,12,muted)
        let sx=margin+201
        box(CGRect(x:sx,y:y-12,width:1,height:24),grid)
        let preset=CGRect(x:sx+8,y:y-16,width:116,height:32)
        target(preset,.preset)
        if hover == .preset { box(preset,face,5) }
        label(clipped(m.name,width:75,size:15),preset.minX+8,y,14,black,true)
        if m.edited { dot(CGPoint(x:preset.maxX-29,y:y),2.4,muted) }
        chevron(preset.maxX-12,y)
        let finish=split-margin
        let length=min(304.0,finish-preset.maxX-171)
        let start=finish-155-length
        let cw=length/4
        let progress=(Double(m.partBar)+m.position.truncatingRemainder(dividingBy:16)/16)/Double(m.bars(m.section))
        for i in 0..<4 {
            let r=CGRect(x:start+Double(i)*cw,y:y-17,width:cw-3,height:34)
            let active=m.section==i, queued=m.queued==i
            target(r,.section(i))
            let ink=active ? white:queued ? accent:black
            box(r,active ? accent:hover == .section(i) || queued ? wash:face,5)
            label(sections[i],r.width<44 ? r.midX:r.minX+13,y-1,13,ink,true,0.5)
            if r.width>=44 {
                // An eight-bin preview shows the distribution of written hits.
                let unit=(r.width-29)/8
                for j in 0..<8 {
                    var hits=0
                    for lane in m.bank[i] where !lane.voice.muted {
                        for step in [2*j,2*j+1] where lane.has(step%lane.length) { hits+=1 }
                    }
                    let h=Double(2+hits*2)
                    box(CGRect(x:r.minX+23+Double(j)*unit,y:y+6-h,width:max(1,unit-1.25),height:h),ink.alpha(0.72))
                }
            }
            if active && m.playing {
                box(CGRect(x:r.minX+4,y:r.maxY-5,width:(r.width-8)*progress,height:2),white,1)
            }
            if queued { box(CGRect(x:r.minX+4,y:r.maxY-5,width:r.width-8,height:2),hot,1) }
        }
        button(CGRect(x:finish-147,y:y-15,width:59,height:30),.chain,"Chain",m.chain)
        button(CGRect(x:finish-81,y:y-15,width:81,height:30),.derive,"Derive",false,true)
        let x=split+margin
        button(CGRect(x:x,y:y-15,width:w-x-margin-132,height:30),.track,track ? "Exit   esc":"Trackpad  T",track)
        button(CGRect(x:w-margin-122,y:y-15,width:84,height:30),.take,writingTake ? "Saving…":"Catch  C",writingTake)
        button(CGRect(x:w-margin-30,y:y-15,width:30,height:30),.help,"?")
    }

    func drawPad(_ i: Int,_ r: CGRect,_ t: Double) {
        let lane=m.effective(i), chosen=i==selected, age=t-last[i]
        let ink=lane.voice.muted ? grid:chosen ? accent:black
        let over=hover == .pad(i)
        padFrames[i]=r
        target(r,.pad(i))
        target(CGRect(x:r.minX+2,y:r.minY+2,width:35,height:33),.padSelect(i))
        let title=CGRect(x:r.minX+34,y:r.minY+2,width:r.width-66,height:33)
        target(title,.instrument(i))
        outline(r,chosen ? NSColor(0xf1f4ff):white,chosen ? accent:over ? muted:grid,7)
        let x=r.minX+12,y=r.minY+21
        box(CGRect(x:x,y:y-10,width:21,height:20),chosen ? accent:face,4)
        label(padKeys[i],x+10.5,y,12,chosen ? white:muted,true,0.5,true)
        let name=clipped(m.name(i),width:r.width-91,size:15)
        label(name,x+30,y,14,chosen || hover == .instrument(i) ? accent:black,true)
        let tw=(name as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:14,weight:.semibold)]).width
        chevron(x+40+tw,y,chosen ? accent:muted)
        let hit=max(0,1-age/0.18)
        for j in 0...3 {
            box(CGRect(x:r.maxX-30+Double(j*5),y:y-4,width:3,height:8),hit>Double(j)*0.24 ? hot:grid,0.8)
        }
        let area=CGRect(x:r.minX+12,y:r.minY+42,width:r.width-24,height:r.height-74)
        let mode=m.mode(i)
        let modeName=mode==3 ? "→ "+sections[m.blendSection]:widePad && chosen ? "Full width":Machine.modes[mode]
        label(modeName,x,r.maxY-15,11,chosen ? accent:muted,true)
        let extra:String
        if lane.patch.kit != nil {extra="Kit  ·  8"}
        else if lane.isNative {extra=lane.instrument(i).name+" · "+lane.design.play.name}
        else if lane.instrument(i) == .sample {extra=m.clips[i]?.name ?? ""}
        else {extra=lane.patch.pinned ? "Pinned":mode==1 ? m.noteName(0,lane,i)+" – "+m.noteName(7,lane,i):""}
        label(clipped(extra,width:r.width-78,size:11),r.maxX-11,r.maxY-15,11,muted,false,1)
        let mid=area.midY,a=area.height/2
        if let kit=lane.patch.kit {
            drawKit(kit,lane,i,r,area,ink,age)
        } else {
        box(CGRect(x:area.minX,y:mid,width:area.width,height:1),grid)
        traces[i].update(i,lane,m,self)
        let path=NSBezierPath(), played=NSBezierPath()
        let dx=area.width/Double(traces[i].peaks.count)
        path.lineWidth=max(0.9,dx); played.lineWidth=path.lineWidth
        var from=0.0,to=1.0, duration=traces[i].duration
        var reverse=false
        if lane.instrument(i) == .sample {
            let n=Int(synthLastDegree(m.sound.core,Int32(i)))
            let part=n%lane.patch.slices
            let span=(lane.patch.end-lane.patch.start)/Double(lane.patch.slices)
            from=lane.patch.start+Double(part)*span; to=from+span
            let rootOffset=lane.patch.slices==1 ? Int(synthPitch(Int32(m.scale),Int32(n)))-38:0
            let fit=Double(lane.patch.fitBars ?? 0)
            let base=fit>0 ? fit*240/Double(m.bpm)/Double(lane.patch.slices):span*duration
            duration=base/exp2(Double(lane.patch.tune+rootOffset)/12)
            reverse=lane.patch.reverse
        }
        let active=age>=0 && age<duration && !feel.reduced
        let phase=age/max(0.0001,duration)
        let cursor=area.minX+area.width*(reverse ? to-phase*(to-from):from+phase*(to-from))
        for (n,v) in traces[i].peaks.enumerated() {
            let px=area.minX+Double(n)*dx
            let inside=px>=area.minX+area.width*from && px<area.minX+area.width*to
            let stroke=active && inside && (reverse ? px>=cursor:px<cursor) ? played:path
            stroke.move(to:CGPoint(x:px,y:mid-a*v.y-0.5))
            stroke.line(to:CGPoint(x:px,y:mid-a*v.x+0.5))
        }
        ink.setStroke(); path.stroke()
        hot.setStroke(); played.stroke()
        if active { box(CGRect(x:cursor,y:area.minY,width:1,height:area.height),hot) }
        if lane.instrument(i) == .sample {
            for right in [false,true] {
                let px=area.minX+area.width*(right ? lane.patch.end:lane.patch.start)
                let minX=right ? px:area.minX
                box(CGRect(x:minX,y:area.minY,width:(right ? area.maxX-px:px-area.minX),height:area.height),white.alpha(0.75))
                box(CGRect(x:px-1,y:area.minY,width:2,height:area.height),accent)
                let knob=CGRect(x:px-4,y:area.minY-2,width:8,height:13)
                box(knob,accent,2)
                target(knob.insetBy(dx:-4,dy:-3),.trim(i,right))
            }
            for j in 1..<lane.patch.slices {
                let f=lane.patch.start+(lane.patch.end-lane.patch.start)*Double(j)/Double(lane.patch.slices)
                box(CGRect(x:area.minX+area.width*f,y:area.minY,width:1,height:area.height),accent.alpha(0.7))
            }
        }
        }
        if dropPad==i {
            box(r,wash.alpha(0.93),7)
            label("Load sample",r.midX,r.midY,14,accent,true,0.5)
        }
        let gestures=m.gestures.values.filter { $0.lane==i }
        if gestures.isEmpty && over && lane.patch.kit==nil,let p=feel.pointer {
            box(CGRect(x:p.x,y:area.minY,width:1,height:area.height),accent.alpha(0.5))
        }
        for g in gestures {
            let p=CGPoint(x:r.minX+g.x*r.width,y:r.maxY-r.height*g.y)
            if let n=g.lastNote {
                let w=lane.patch.kit==nil ? 44.0:min(r.width-12,110)
                let badge=CGRect(x:r.midX-w/2,y:mid-12,width:w,height:24)
                box(badge,black,4)
                label(clipped(m.noteName(n,lane,i),width:w-6,size:13.5),badge.midX,mid,13,white,true,0.5)
            }
            box(CGRect(x:r.minX,y:p.y,width:r.width,height:1),hot)
            box(CGRect(x:p.x,y:r.minY,width:1,height:r.height),hot)
            dot(p,6,white); dot(p,4,hot)
        }
    }
    func drawKit(_ kit:Kit,_ lane:Lane,_ row:Int,_ pad:CGRect,_ area:CGRect,_ ink:NSColor,_ age:Double) {
        let dx=pad.width/8
        let latest=Int(synthLastDegree(m.sound.core,Int32(row)))%8
        let active=age>=0 && age<0.16 && !feel.reduced
        for i in 0..<8 {
            var single=lane
            kit.slots[i].apply(to:&single)
            single.patch.tune=max(-24,min(24,single.patch.tune+kit[i].tune+lane.patch.tune))
            let trace=kitWaves[row][i]
            trace.update(row,single,m,self)
            let x=pad.minX+dx*Double(i)
            let rect=CGRect(x:x+1,y:area.minY,width:dx-2,height:area.height)
            let over=hover == .pad(row) && rect.contains(feel.pointer ?? .zero)
            let playing=active && latest==i
            let touch=m.gestures.values.contains(where:{$0.lane==row && $0.lastNote==i})
            let color=playing || touch ? hot:over ? accent:kit[i].level==0 ? grid:ink
            if over || touch {box(rect,accent.alpha(0.08),3)}
            if i>0 {box(CGRect(x:x,y:rect.minY+2,width:1,height:rect.height-17),grid.alpha(0.77))}
            let h=rect.height-19
            let samples=trace.peaks
            let path=NSBezierPath()
            let bars=max(6,Int(dx-5))
            // The eight timelines correspond to the eight horizontal touch
            // zones, with their own measured amplitudes and key labels.
            let length=max(1,Int(Double(samples.count)*0.52))
            for j in 0..<bars {
                let a=j*length/bars,b=max(a+1,(j+1)*length/bars)
                let v=samples[a..<b].reduce(0.0) { max($0,abs($1.x),abs($1.y)) }
                let radius=max(0.5,pow(v,0.69)*h*0.46*min(1,Double(kit[i].level)/100))
                let y=rect.minY+2+h*0.5
                let px=rect.minX+2+Double(j)
                path.move(to:CGPoint(x:px,y:y-radius));path.line(to:CGPoint(x:px,y:y+radius))
            }
            path.lineWidth=0.88;path.lineCapStyle = .round
            color.setStroke();path.stroke()
            label(noteKeys[i],rect.midX,rect.maxY-5,10,playing || touch ? hot:muted,true,0.5,true)
        }
    }
    func drawKeys(_ r: CGRect) {
        button(CGRect(x:r.minX,y:r.minY-2,width:114,height:26),.keyTarget,rowKeys ? padKeys[selected]+"   "+clipped(m.name(selected),width:79,size:14):"Resonator",rowKeys)
        button(CGRect(x:r.maxX-202,y:r.minY-2,width:62,height:26),.key,Machine.noteNames[m.key],false,true)
        button(CGRect(x:r.maxX-134,y:r.minY-2,width:134,height:26),.scale,Machine.scales[m.scale],false,true)
        let dx=(r.width+4)/8
        for i in 0..<8 {
            var rect=CGRect(x:r.minX+dx*Double(i),y:r.minY+36,width:dx-4,height:r.height-36)
            let action=Action.note(i)
            target(rect.insetBy(dx:-2,dy:0),action)
            let down=rowKeys ? held.contains(noteKeys[i].lowercased()) || mouseKey==i:m.chord.contains(i), root=(!rowKeys && m.root==i)
            if down && !feel.reduced { rect=rect.insetBy(dx:0,dy:1).offsetBy(dx:0,dy:1) }
            let color = down ? black:root ? accent:hover==action ? wash:white
            let stroke = down ? black:root ? accent:grid
            box(rect,stroke,5)
            outline(CGRect(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height-(down ? 0:2)),color,stroke,5)
            let midi=m.pitch(i)
            let note=rowKeys ? m.noteName(i+(upper ? 8:0),m.effective(selected),selected):Machine.name(midi)
            let kit=rowKeys && m.effective(selected).patch.kit != nil
            let size=kit ? (rect.width<51 ? 10.0:11.0):14.0
            let lines=kit && rect.width<55 ? note.split(separator:" ").map(String.init):[note]
            for (j,line) in lines.prefix(2).enumerated() {
                let y=rect.minY+rect.height*0.3+(lines.count>1 ? Double(j)*12-5:0)
                label(clipped(line,width:rect.width-3,size:size+0.2),rect.midX,y,size,down || root ? white:black,true,0.5)
            }
            label(noteKeys[i],rect.midX,rect.minY+rect.height*0.72,12,down || root ? white:muted,false,0.5,true)
        }
    }
    func drawScope(_ r: CGRect) {
        label("Signal",r.minX,r.minY+11,14,black,true)
        button(CGRect(x:r.maxX-96,y:r.minY-2,width:96,height:26),.export,
               exporting ? "\(Int(exportProgress*100))%":"Export",false,!exporting)
        let area=CGRect(x:r.minX,y:r.minY+36,width:r.width,height:r.height-36)
        box(area,black,5)
        for n in 1...7 {
            box(CGRect(x:area.minX+area.width*Double(n)/8,y:area.minY,width:1,height:area.height),NSColor(0x3e403b))
        }
        synthScope(m.sound.core,&scope)
        let path=NSBezierPath()
        for (n,v) in scope.enumerated() {
            let p=CGPoint(x:area.minX+Double(n)*area.width/255,y:area.midY-Double(v)*area.height*0.47)
            if n==0 { path.move(to:p) } else { path.line(to:p) }
        }
        white.setStroke(); path.lineWidth=1.25; path.stroke()
    }
}
