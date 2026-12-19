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
    var cursorLayout=[Target]()
    var fineStart:Double?
    var clippedControl:((Action,String)->Void)?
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
    override func setFrameSize(_ size:NSSize) {
        if size != frame.size { dismissMenu() }
        super.setFrameSize(size)
    }
    override func draw(_ dirtyRect: NSRect) {
        let w=bounds.width, h=bounds.height
        let metrics=layoutMetrics
        let compact=metrics.compact,inset=metrics.inset
        let side=metrics.inspector,split=metrics.split,left=split-2*inset,x=split+inset
        let top=Layout.header,bottom=h-Layout.foot
        let lower=bottom-max(136,min(188,round(h*0.21)))
        let middle=top+round((lower-top)*0.408)
        let time=stillTime ?? now
        targets.removeAll(keepingCapacity:true)
        defer {
            picker?.draw()
            if let window {
                let next=picker==nil && !track ? targets:[]
                if cursorLayout != next {
                    cursorLayout=next
                    window.invalidateCursorRects(for:self)
                }
            }
        }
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
        let gutter=compact ? 8.0:12.0
        // Short, wide windows need the same clearance between the two
        // axis selectors as narrow ones. Vertical padding responds to height.
        let vertical=min(inset,max(12,floor((middle-top-136)/2)))
        let padArea=CGRect(x:inset,y:top+vertical,width:left,height:middle-top-2*vertical)
        for i in 0..<4 {drawPad(i,padArea.column(i,of:4,gap:gutter),time)}
        mapping(CGRect(x:x,y:padArea.minY,width:side-2*inset,height:padArea.height))
        drawEditor(CGRect(x:inset,y:middle,width:left,height:lower-middle-vertical))
        inspector(CGRect(x:x,y:middle,width:side-2*inset,height:lower-middle-vertical))
        box(CGRect(x:0,y:lower,width:w,height:1),grid)
        let thirdY=lower+14,thirdH=bottom-thirdY-14,keyW=round(left*0.615)
        drawKeys(CGRect(x:inset,y:thirdY,width:keyW,height:thirdH))
        drawScope(CGRect(x:inset+keyW+inset,y:thirdY,width:left-keyW-inset,height:thirdH))
        label("Output",x,thirdY+14,14,black,true)
        let band=(thirdH-26)/3
        for i in 0..<3 {slider(i+3,x,thirdY+26+band*(Double(i)+0.5),side-2*inset)}
        footer(inset,bottom)
        drawRoute()
        if browser != nil { drawBrowser(CGRect(x:0,y:top,width:w,height:lower-top)) }
        if help { drawHelp() }
    }

    func footer(_ margin:Double,_ y:Double) {
        let w=bounds.width,cy=y+Layout.foot/2
        box(CGRect(x:0,y:y,width:w,height:Layout.foot),paper)
        box(CGRect(x:0,y:y,width:w,height:1),grid)
        let right=w-margin
        if browser != nil {
            let status=now<noticeUntil ? notice:hint()
            label(clipped(status,width:Double(w)-margin*2-120,size:12),margin,cy,12,muted)
            shortcutLegend([(.letter("Space"),m.playing ? "Stop":"Play")],right-80,cy)
            return
        }
        button(CGRect(x:right-96,y:cy-12,width:96,height:24),.focus,"Perform",key:.tab,small:true)
        let enter=KeyHint.enter
        enter.draw(right-180,cy,secondary,pressedFace)
        label("Record",right-156,cy,12,muted)
        let space=KeyHint.letter("Space")
        space.draw(right-268,cy,secondary,pressedFace)
        label("Play",right-268+space.width+6,cy,12,muted)
        let status=now<noticeUntil ? notice:hint()
        if editor == .steps && browser==nil && picker==nil && hover==nil && !track && now>=noticeUntil && pressed==nil {
            let hints:[(KeyHint,String)]=[(.letter("QWER"),"Pads"),(.letter("A–K"),rowKeys ? "Play pad":"Tune"),
                                         (.letter("I"),"Sounds"),(.letter("Y"),"Phrases"),
                                         (.letter("N"),rowKeys ? "Resonator":"Play pad")]
            shortcutLegend(hints,margin,cy)
        } else {
            label(clipped(status,width:Double(w)-margin*2-286,size:12),margin,cy,12,now<noticeUntil ? accent:muted)
        }
    }

    func toolbar(_ margin:Double,_ w:Double,_ split:Double) {
        let h=Layout.tool,y=Layout.header/2
        box(CGRect(x:0,y:Layout.header-1,width:w,height:1),grid)
        let compact=layoutMetrics.compact
        let play=CGRect(x:margin,y:y-h/2,width:38,height:h)
        target(play,.play)
        box(play,isOver(.play) || engaged(.play) ? accent:black,6)
        if m.playing {box(CGRect(x:play.midX-5.5,y:y-5.5,width:11,height:11),white,1)}
        else {
            polygon([CGPoint(x:play.midX-4.5,y:y-6.5),CGPoint(x:play.midX+6.5,y:y),CGPoint(x:play.midX-4.5,y:y+6.5)],white)
        }
        let rec=play.offsetBy(dx:44,dy:0)
        target(rec,.record)
        outline(rec,m.recording ? hot:isOver(.record) ? NSColor(0xffeee8):white,m.recording ? hot:edge)
        if m.recording {box(CGRect(x:rec.midX-5.5,y:y-5.5,width:11,height:11),white,1)}
        else {dot(CGPoint(x:rec.midX,y:y),6.5,hot)}
        let tempo=CGRect(x:rec.maxX+8,y:play.minY,width:84,height:h)
        number(tempo,.bpm,m.bpm)
        let sep=tempo.maxX+(compact ? 12:16)
        box(CGRect(x:sep,y:y-11,width:1,height:22),edge)
        let end=split-margin
        let nameStart=sep+8
        let reservedName=compact ? 115.0:142.0
        let available=end-nameStart-154-8-reservedName
        let sectionWidth=min(336,max(136,available-20))
        let excess=max(0,available-sectionWidth)
        let endPoint=end-max(0,round((excess-50)/2))
        let controls=CGRect(x:endPoint-154,y:play.minY,width:154,height:h)
        let stages=CGRect(x:controls.minX-8-sectionWidth,y:play.minY,width:sectionWidth,height:h)
        let desired=ceil(measure(m.name,14,true))+(m.edited ? 50:40)
        let preset=CGRect(x:nameStart,y:play.minY,width:min(max(80,desired),180,stages.minX-nameStart-10),height:h)
        target(preset,.preset)
        let open=picker?.anchor.action == .preset
        if isOver(.preset) || open {box(preset,open ? wash:face,6)}
        let name=clipped(m.name,width:preset.width-(m.edited ? 40:30),size:14,strong:true)
        label(name,preset.minX+9,y,14,open ? accent:black,true)
        if m.edited {dot(CGPoint(x:preset.minX+measure(name,14,true)+16,y:y),2.25,muted)}
        chevron(preset.maxX-14,y,open ? accent:muted,up:open)
        let progress=(Double(m.partBar)+m.position.truncatingRemainder(dividingBy:16)/16)/Double(m.bars(m.section))
        for i in 0..<4 {
            let r=stages.column(i,of:4,gap:4)
            let active=m.section==i,queued=m.queued==i
            target(r,.section(i))
            box(r,active ? accent:isOver(.section(i)) || queued ? wash:NSColor(0xe8e9e5),6)
            let ink=active ? white:queued ? accent:black
            let preview=r.width>=57
            label(sections[i],preview ? r.minX+13:r.midX,y,13,ink,true,0.5,true)
            if preview {
                let area=CGRect(x:r.minX+25,y:y-6,width:r.width-33,height:12)
                for j in 0..<8 {
                    var hits=0
                    for lane in m.bank[i] where !lane.voice.muted {
                        for step in [2*j,2*j+1] where lane.has(step%lane.length) {hits+=1}
                    }
                    let bar=area.column(j,of:8,gap:1)
                    let size=Double(2+hits)
                    box(CGRect(x:bar.minX,y:bar.maxY-size,width:bar.width,height:size),ink.alpha(hits>0 ? 0.77:0.25),0.5)
                }
            }
            if active && m.playing {
                box(CGRect(x:r.minX+5,y:r.maxY-4,width:(r.width-10)*min(1,progress),height:2),white,1)
            }
            if queued {box(CGRect(x:r.minX+5,y:r.maxY-4,width:r.width-10,height:2),hot,1)}
        }
        button(CGRect(x:controls.minX,y:play.minY,width:61,height:h),.chain,"Chain",m.chain)
        button(CGRect(x:endPoint-87,y:play.minY,width:87,height:h),.derive,"Derive",false,true)
        let x=split+margin
        let room=w-x-margin
        let catchWidth=compact ? 81.0:86.0
        let gap=room<246 ? 6.0:8.0
        let last=w-margin-h
        button(CGRect(x:x,y:play.minY,width:room-catchWidth-h-2*gap,height:h),
               .track,track ? "Exit":"Trackpad",track,key:.letter(track ? "Esc":"T"))
        button(CGRect(x:last-gap-catchWidth,y:play.minY,width:catchWidth,height:h),
               .take,writingTake ? "Saving…":"Catch",writingTake,key:writingTake ? nil:.letter("C"))
        button(CGRect(x:last,y:play.minY,width:h,height:h),.help,"?")
    }

    // A mouse traverses the printed strip. The trackpad still gets its
    // entire physical range. Use the same strip to place both touch markers.
    func playSpan(_ i:Int,_ r:CGRect)->CGRect {
        let lane=m.lanes[i]
        guard m.mode(i)==1 else {return r}
        let area=r.insetBy(dx:12,dy:0)
        if lane.patch.kit != nil {return area}
        if lane.instrument(i) == .sample && lane.patch.slices>1 {
            return CGRect(x:area.minX+lane.patch.start*area.width,y:area.minY,
                          width:max(1,area.width*(lane.patch.end-lane.patch.start)),height:area.height)
        }
        return r
    }

    func drawPad(_ i: Int,_ r: CGRect,_ t: Double) {
        let lane=m.effective(i), chosen=i==selected, age=t-last[i]
        let ink=lane.voice.muted ? edge:chosen ? accent:black
        let over=hover == .pad(i)
        padFrames[i]=r
        target(r,.pad(i))
        target(CGRect(x:r.minX+2,y:r.minY+2,width:35,height:33),.padSelect(i))
        let title=CGRect(x:r.minX+37,y:r.minY+3,width:r.width-64,height:33)
        target(title,.instrument(i))
        outline(r,chosen ? selectedPaper:white,chosen ? accent:over ? muted:edge,8)
        let x=r.minX+12,y=r.minY+21
        box(CGRect(x:x,y:y-10,width:22,height:20),chosen ? accent:face,4)
        label(padKeys[i],x+11,y,12,chosen ? white:muted,true,0.5,true)
        let name=clipped(m.name(i),width:r.width-79,size:14,strong:true)
        label(name,x+30,y,14,chosen || hover == .instrument(i) ? accent:black,true)
        let tw=measure(name,14,true)
        chevron(x+40+tw,y,chosen ? accent:muted)
        let triggered=age>=0 && age<0.14
        let solo=m.solo==i
        if solo || lane.voice.muted {
            label(solo ? "S":"M",r.maxX-16,y,11,solo ? accent:muted,true,0.5,true)
        } else {
            let lamp=CGPoint(x:r.maxX-16,y:y)
            dot(lamp,3.25,triggered ? hot:grid)
        }
        let area=CGRect(x:r.minX+12,y:r.minY+42,width:r.width-24,height:r.height-74).aligned
        let mode=m.mode(i)
        let modeName=mode==3 ? "→ "+sections[m.blendSection]:widePad && chosen ? "Full width":Machine.modes[mode]
        label(modeName,x,r.maxY-16,11,chosen ? accent:muted,true)
        let extra:String
        if lane.patch.kit != nil {extra="Kit  ·  8"}
        else if lane.isNative {extra=lane.instrument(i).name+" · "+lane.design.play.name}
        else if lane.instrument(i) == .sample {extra=m.clips[i]?.name ?? ""}
        else {extra=lane.patch.pinned ? "Pinned":mode==1 ? m.noteName(0,lane,i)+" – "+m.noteName(7,lane,i):""}
        label(clipped(extra,width:r.width-32-measure(modeName,11,true),size:11),r.maxX-12,r.maxY-16,11,muted,false,1)
        let mid=snap(area.midY)
        if let kit=lane.patch.kit {drawKit(kit,lane,i,area,ink,age)}
        else {drawWaveform(lane,i,area,ink,age)}
        if dropPad==i {
            box(r,wash.alpha(0.93),7)
            label("Load sample",r.midX,r.midY,14,accent,true,0.5)
        }
        let gestures=m.gestures.values.filter { $0.lane==i }
        if gestures.isEmpty && over && lane.patch.kit==nil,let p=feel.pointer {
            box(CGRect(x:p.x,y:area.minY,width:1,height:area.height),accent.alpha(0.5))
        }
        for g in gestures {
            let strip=playSpan(i,r)
            let p=CGPoint(x:strip.minX+g.x*strip.width,y:r.maxY-r.height*g.y)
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
    private func drawWaveform(_ lane:Lane,_ i:Int,_ area:CGRect,_ ink:NSColor,_ age:Double) {
        let mid=snap(area.midY),a=area.height/2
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
            let px=area.minX+(Double(n)+0.5)*dx
            let inside=px>=area.minX+area.width*from && px<area.minX+area.width*to
            let stroke=active && inside && (reverse ? px>=cursor:px<cursor) ? played:path
            stroke.move(to:CGPoint(x:px,y:mid-a*v.y-0.5))
            stroke.line(to:CGPoint(x:px,y:mid-a*v.x+0.5))
        }
        ink.setStroke(); path.stroke()
        ink.alpha(0.53).setStroke(); played.stroke()
        if active {
            box(CGRect(x:snap(cursor),y:area.minY,width:1.5,height:area.height),hot,0.5)
        }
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
    func drawKit(_ kit:Kit,_ lane:Lane,_ row:Int,_ area:CGRect,_ ink:NSColor,_ age:Double,preview:Bool=false) {
        let dx=area.width/8
        let latest=Int(synthLastDegree(m.sound.core,Int32(row)))%8
        let active=age>=0 && age<0.16 && !feel.reduced
        for i in 0..<8 {
            var single=lane
            kit.slots[i].apply(to:&single)
            single.patch.tune=max(-24,min(24,single.patch.tune+kit[i].tune+lane.patch.tune))
            let trace=kitWaves[row][i]
            trace.update(row,single,m,self)
            let x=area.minX+dx*Double(i)
            let rect=CGRect(x:x+1,y:area.minY,width:dx-2,height:area.height).aligned
            if preview {target(area.column(i,of:8,gap:0),.note(i))}
            let over=preview ? hover == .note(i):m.mode(row)==1 && hover == .pad(row) && rect.contains(feel.pointer ?? .zero)
            let playing=active && latest==i
            let touch=m.gestures.values.contains(where:{$0.lane==row && $0.lastNote==i}) || (preview && (held.contains(noteKeys[i].lowercased()) || mouseKey==i))
            let color=playing || touch ? hot:over ? accent:kit[i].level==0 ? grid:ink
            if over || touch {box(rect,accent.alpha(0.08),3)}
            if i>0 {box(CGRect(x:snap(x),y:Double(rect.minY)+2,width:1,height:Double(rect.height)-17),grid.alpha(0.77))}
            let h=rect.height-19
            let samples=trace.peaks
            let path=NSBezierPath()
            let bars=max(6,Int(rect.width-4))
            // The eight timelines correspond to the eight horizontal touch
            // zones, with their own measured amplitudes and key labels.
            let length=max(1,Int(Double(samples.count)*0.52))
            for j in 0..<bars {
                let a=j*length/bars,b=max(a+1,(j+1)*length/bars)
                let v=samples[a..<b].reduce(0.0) { max($0,abs($1.x),abs($1.y)) }
                let radius=max(0.5,pow(v,0.69)*h*0.46*min(1,Double(kit[i].level)/100))
                let y=rect.minY+2+h*0.5
                let px=rect.midX+(Double(j)-Double(bars-1)*0.5)
                path.move(to:CGPoint(x:px,y:y-radius));path.line(to:CGPoint(x:px,y:y+radius))
            }
            path.lineWidth=1;path.lineCapStyle = .round
            color.setStroke();path.stroke()
            label(noteKeys[i],rect.midX,rect.maxY-5,10,playing || touch ? hot:muted,true,0.5,true)
        }
    }
    func drawKeys(_ r: CGRect) {
        button(CGRect(x:r.minX,y:r.minY,width:114,height:28),.keyTarget,rowKeys ? padKeys[selected]+"   "+clipped(m.name(selected),width:79,size:14):"Resonator",rowKeys)
        button(CGRect(x:r.maxX-202,y:r.minY,width:62,height:28),.key,Machine.noteNames[m.key],false,true)
        button(CGRect(x:r.maxX-134,y:r.minY,width:134,height:28),.scale,Machine.scales[m.scale],false,true)
        let keys=CGRect(x:r.minX,y:r.minY+38,width:r.width,height:r.height-38)
        for i in 0..<8 {
            var rect=keys.column(i,of:8,gap:4)
            let action=Action.note(i)
            target(rect.insetBy(dx:-2,dy:0),action)
            let down=rowKeys ? held.contains(noteKeys[i].lowercased()) || mouseKey==i:m.chord.contains(i), root=(!rowKeys && m.root==i)
            if down && !feel.reduced { rect=rect.insetBy(dx:0,dy:1).offsetBy(dx:0,dy:1) }
            let color = down ? black:root ? accent:hover==action ? wash:white
            let stroke = down ? black:root ? accent:edge
            box(rect,stroke,5)
            outline(CGRect(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height-(down ? 0:2)),color,stroke,5)
            let midi=m.pitch(i)
            let note=rowKeys ? m.noteName(i+(upper ? 8:0),m.effective(selected),selected):Machine.name(midi)
            let kit=rowKeys && m.effective(selected).patch.kit != nil
            let size=kit ? (rect.width<51 ? 10.0:11.0):14.0
            let lines=kit && measure(note,size,true)>rect.width-8 ? note.split(separator:" ").map(String.init):[note]
            for (j,line) in lines.prefix(2).enumerated() {
                let y=rect.minY+rect.height*0.3+(lines.count>1 ? Double(j)*12-5:0)
                label(clipped(line,width:rect.width-5,size:size,strong:true),rect.midX,y,size,down || root ? white:black,true,0.5)
            }
            label(noteKeys[i],rect.midX,rect.minY+rect.height*0.72,12,down || root ? white:muted,false,0.5,true)
        }
    }
    func drawScope(_ r: CGRect) {
        label("Signal",r.minX,r.minY+14,14,black,true)
        button(CGRect(x:r.maxX-96,y:r.minY,width:96,height:28),.export,
               exporting ? "\(Int(exportProgress*100))%":"Export",false,!exporting)
        let area=CGRect(x:r.minX,y:r.minY+38,width:r.width,height:r.height-38)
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
